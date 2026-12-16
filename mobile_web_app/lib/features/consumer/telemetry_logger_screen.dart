import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/propagation.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../services/local_telemetry_store.dart';
import '../../services/offline_tower_service.dart';
import '../../services/telemetry_service.dart';
import '../../state/location_state.dart';
import '../../widgets/glass.dart';

/// Live Android modem signal monitor.
///
/// Polls the registered serving cell automatically (no manual buttons) and
/// keeps a rolling 24-hour RSRP history sparkline stored purely on-device
/// via sqflite — no backend, no `localhost`, nothing leaves the phone. The
/// modem samples come from MainActivity's TelephonyManager channel, which
/// locks strictly to `cellInfo.isRegistered == true`.
class TelemetryLoggerScreen extends StatefulWidget {
  const TelemetryLoggerScreen({super.key});

  @override
  State<TelemetryLoggerScreen> createState() => _TelemetryLoggerScreenState();
}

class _TelemetryLoggerScreenState extends State<TelemetryLoggerScreen> {
  static const _pollInterval = Duration(seconds: 15);
  static const _autoSaveMinInterval = Duration(minutes: 2);
  static const _autoSaveDbmDelta = 3;

  Timer? _timer;
  CellSample? _sample;
  TelemetryAvailability _availability = TelemetryService.isSupportedPlatform
      ? TelemetryAvailability.permissionRequired
      : TelemetryAvailability.unsupportedPlatform;
  String? _availabilityMessage = TelemetryService.isSupportedPlatform
      ? null
      : TelemetryService.unsupportedMessage;

  List<TelemetryEntry>? _history;
  String? _historyError;
  DateTime? _lastSavedAt;
  int? _lastSavedDbm;

  @override
  void initState() {
    super.initState();
    _initTelemetryState();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _initTelemetryState() async {
    final perm = await TelemetryService.checkPermissions();
    if (!mounted) return;
    setState(() {
      _availability = perm;
      if (perm == TelemetryAvailability.unsupportedPlatform) {
        _availabilityMessage = TelemetryService.unsupportedMessage;
      }
    });
    if (perm == TelemetryAvailability.ready) {
      await _poll();
      await _loadHistory();
      _timer = Timer.periodic(_pollInterval, (_) => _poll());
    }
  }

  Future<void> _requestPermissionsAndRead() async {
    final next = await TelemetryService.requestPermissions();
    if (!mounted) return;
    setState(() {
      _availability = next;
      _availabilityMessage = switch (next) {
        TelemetryAvailability.unsupportedPlatform =>
          TelemetryService.unsupportedMessage,
        TelemetryAvailability.permissionPermanentlyDenied =>
          'Location and Phone State permissions are permanently denied. Open App Settings to allow live radio readings.',
        TelemetryAvailability.permissionRequired =>
          'Grant Location and Phone State access to read live RSRP and cell info.',
        TelemetryAvailability.unavailable =>
          'Cellular radio telemetry is unavailable on this device.',
        TelemetryAvailability.ready => null,
      };
    });
    if (next == TelemetryAvailability.ready) {
      await _poll();
      await _loadHistory();
      _timer ??= Timer.periodic(_pollInterval, (_) => _poll());
    }
  }

  Future<void> _poll() async {
    final result = await TelemetryService.readCellInfo();
    if (!mounted) return;
    setState(() {
      _availability = result.availability;
      _availabilityMessage = result.message;
      if (result.sample != null) {
        _sample = result.sample;
      }
    });
    final sample = result.sample;
    if (sample != null) {
      await _recordDiscoveredCell(sample);
      await _maybeAutoSave(sample);
    }
  }

  Future<void> _recordDiscoveredCell(CellSample sample) async {
    if (sample.mnc == null || sample.lat == null || sample.lon == null) {
      return;
    }
    final location = context.read<LocationState>().current;
    try {
      await OfflineTowerService.instance.recordDiscoveredCell(
        sample,
        district: location.district.isEmpty ? null : location.district,
        state: location.state.isEmpty ? null : location.state,
      );
    } on Exception {
      // Discovered-tower tracking silently degrades off-device.
    }
  }

  Future<void> _maybeAutoSave(CellSample sample) async {
    final dbm = sample.dbm;
    final mnc = sample.mnc;
    if (dbm == null || mnc == null) return;
    final last = _lastSavedAt;
    final lastDbm = _lastSavedDbm;
    final dueByTime =
        last == null || DateTime.now().difference(last) >= _autoSaveMinInterval;
    final dueByChange = lastDbm == null || (dbm - lastDbm).abs() >= _autoSaveDbmDelta;
    if (!dueByTime && !dueByChange) return;
    try {
      await LocalTelemetryStore.instance.log(
        sample,
        deviceLabel: 'this device',
      );
      _lastSavedAt = DateTime.now();
      _lastSavedDbm = dbm;
      await _loadHistory();
    } on Exception {
      // On-device storage unavailable (web/test host): history degrades.
    }
  }

  Future<void> _loadHistory() async {
    try {
      await LocalTelemetryStore.instance.pruneOlderThan24h();
      final entries = await LocalTelemetryStore.instance.last24h();
      if (!mounted) return;
      setState(() {
        _history = entries;
        _historyError = null;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _historyError = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
        children: [
          Text(
            'Live Signal',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            'Real-time cellular RSRP, network generation, and MCC/MNC from '
            'your Android modem. Readings are saved on-device every few '
            'minutes to build the 24-hour history below.',
            style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          _buildPrimaryCard(context),
          if (_availability == TelemetryAvailability.ready) ...[
            const SizedBox(height: 18),
            _historyCard(context),
          ],
        ],
      ),
    );
  }

  Widget _buildPrimaryCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_availability == TelemetryAvailability.unsupportedPlatform) {
      return GlassCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(
              Icons.phonelink_off_rounded,
              size: 36,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'Android Device Required for Live Modem Telemetry',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.textPrimary,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              _availabilityMessage ?? TelemetryService.unsupportedMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
        ),
      );
    }

    if (_availability == TelemetryAvailability.permissionRequired ||
        _availability == TelemetryAvailability.permissionPermanentlyDenied) {
      final permanent =
          _availability == TelemetryAvailability.permissionPermanentlyDenied;
      return GlassCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(
              Icons.security_rounded,
              size: 36,
              color: kEmeraldLight,
            ),
            const SizedBox(height: 12),
            Text(
              'Radio & Location Permission Required',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.textPrimary,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              _availabilityMessage ??
                  'WaveMeshMY needs Location and Phone State permissions to '
                      'read live RSRP (dBm), 4G/5G network type, and MCC/MNC '
                      'via TelephonyManager.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: permanent
                    ? () => openAppSettings()
                    : _requestPermissionsAndRead,
                icon: Icon(
                  permanent ? Icons.settings_rounded : Icons.sensors_rounded,
                ),
                label: Text(
                  permanent
                      ? 'Open App Settings'
                      : 'Grant Radio & Location Access',
                ),
              ),
            ),
          ],
        ),
      );
    }

    final sample = _sample;
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          if (sample == null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    _availabilityMessage ?? 'Reading your cellular modem…',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            )
          else ...[
            Text(
              carrierLabel(sample),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              '${sample.networkType ?? 'Cellular'} · '
                  'MCC ${sample.mcc ?? 502} / MNC ${sample.mnc ?? '—'}',
              style: TextStyle(
                fontSize: 12.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            _bars(context, sample.dbm),
            const SizedBox(height: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              switchInCurve: Curves.easeOutCubic,
              child: Text(
                key: ValueKey('rsrp-${sample.dbm}'),
                sample.dbm != null
                    ? '${sample.dbm} dBm RSRP · ${qualityLabel(sample.dbm)}'
                    : 'RSRP unavailable',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: qualityColor(sample.dbm),
                    ),
              ),
            ),
            if (sample.dbm != null) ...[
              const SizedBox(height: 4),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                switchInCurve: Curves.easeOutCubic,
                child: Text(
                  key: ValueKey(
                    'throughput-${sample.dbm}-${sample.networkType}',
                  ),
                  'Est. throughput ~${estimateThroughputMbps(sample.dbm!, radio: sample.networkType ?? 'LTE').toStringAsFixed(1)} Mbps',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            if (sample.cellId != null || sample.pci != null) ...[
              const SizedBox(height: 6),
              Text(
                [
                  if (sample.cellId != null) 'Cell ID ${sample.cellId}',
                  if (sample.pci != null) 'PCI ${sample.pci}',
                  if (sample.lat != null && sample.lon != null)
                    'GPS ${sample.lat!.toStringAsFixed(4)}, ${sample.lon!.toStringAsFixed(4)}',
                ].join(' · '),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _historyCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final history = _history;
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.show_chart_rounded, size: 18, color: kEmeraldLight),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'RSRP · LAST 24 HOURS (ON THIS DEVICE)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_historyError != null)
            Text(
              'On-device history is unavailable on this device.',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            )
          else if (history == null)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
              ),
            )
          else if (history.isEmpty)
            Text(
              'No readings recorded yet. History builds automatically as '
              'the app runs — nothing is uploaded.',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            )
          else ...[
            SizedBox(
              height: 88,
              width: double.infinity,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutCubic,
                child: CustomPaint(
                  key: ValueKey('sparkline-${history.length}-'
                      '${history.first.signalDbm}-${history.last.signalDbm}'),
                  size: Size.infinite,
                  painter: _RsrpSparklinePainter(
                    levels: [
                      for (final entry in history) entry.signalDbm,
                    ],
                    lineColor: qualityColor(history.last.signalDbm),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _historyStats(history),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Latest ${history.length} registered-cell readings · stored '
              'locally via sqflite.',
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  String _historyStats(List<TelemetryEntry> history) {
    final levels = [
      for (final entry in history)
        if (entry.signalDbm != null) entry.signalDbm!,
    ];
    if (levels.isEmpty) return 'No dBm readings yet.';
    final min = levels.reduce((a, b) => a < b ? a : b);
    final max = levels.reduce((a, b) => a > b ? a : b);
    final avg = levels.reduce((a, b) => a + b) / levels.length;
    return 'Min $min · avg ${avg.toStringAsFixed(1)} · max $max dBm';
  }

  String carrierLabel(CellSample sample) {
    if (sample.mnc == null) {
      return sample.operatorName ?? 'Unknown network';
    }
    return carrierByMnc[sample.mnc] ??
        sample.operatorName ??
        'Unknown network (MNC ${sample.mnc})';
  }

  String qualityLabel(int? dbm) {
    if (dbm == null) return 'Signal strength unknown';
    return SignalBars.labelFor(SignalBars.fromDbm(dbm));
  }

  Color qualityColor(int? dbm) {
    if (dbm == null) return Theme.of(context).colorScheme.onSurfaceVariant;
    return switch (SignalBars.fromDbm(dbm)) {
      5 => kEmeraldLight,
      4 => kEmeraldLight,
      3 => const Color(0xFF65A30D),
      2 => kAmber,
      1 => const Color(0xFFEA580C),
      _ => kCrimson,
    };
  }

  Widget _bars(BuildContext context, int? dbm) {
    final bars = dbm == null ? 0 : SignalBars.fromDbm(dbm);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 1; i <= 5; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(
              Icons.signal_cellular_alt,
              size: 18 + i * 7.0,
              color: i <= bars
                  ? qualityColor(dbm)
                  : Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant
                      .withValues(alpha: 0.35),
            ),
          ),
      ],
    );
  }
}

/// Smooth RSRP sparkline with a soft area fill, drawn from the on-device
/// 24-hour history.
class _RsrpSparklinePainter extends CustomPainter {
  final List<int?> levels;
  final Color lineColor;

  _RsrpSparklinePainter({required this.levels, required this.lineColor});

  @override
  void paint(Canvas canvas, Size size) {
    final points = <Offset>[];
    final values = <int>[];
    for (final level in levels) {
      if (level != null) values.add(level);
    }
    if (values.length < 2) {
      if (values.length == 1) {
        final y = _yFor(values.first, size.height);
        final paint = Paint()
          ..color = lineColor
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(4, y), Offset(size.width - 4, y), paint);
      }
      return;
    }
    var min = values.reduce((a, b) => a < b ? a : b);
    var max = values.reduce((a, b) => a > b ? a : b);
    if (max - min < 6) {
      min -= 3;
      max += 3;
    }
    var index = 0;
    for (final level in levels) {
      if (level == null) continue;
      final x = 4 + (size.width - 8) * (index / (values.length - 1));
      final t = (level - min) / (max - min);
      final y = 8 + (size.height - 16) * (1 - t);
      points.add(Offset(x, y));
      index += 1;
    }

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final previous = points[i - 1];
      final current = points[i];
      path.quadraticBezierTo(
        previous.dx + (current.dx - previous.dx) / 2,
        previous.dy,
        current.dx,
        current.dy,
      );
    }

    final area = Path.from(path)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.22),
          lineColor.withValues(alpha: 0.02),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(area, areaPaint);

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, linePaint);

    final dotPaint = Paint()..color = lineColor;
    canvas.drawCircle(points.last, 3.4, dotPaint);
    canvas.drawCircle(
      points.last,
      6.0,
      Paint()..color = lineColor.withValues(alpha: 0.25),
    );
  }

  double _yFor(int level, double height) {
    const mid = -90;
    const span = 30;
    final t = ((level - mid + span / 2) / span).clamp(0.0, 1.0);
    return 8 + (height - 16) * (1 - t);
  }

  @override
  bool shouldRepaint(_RsrpSparklinePainter oldDelegate) {
    return oldDelegate.levels != levels || oldDelegate.lineColor != lineColor;
  }
}
