import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/constants.dart';
import '../../core/propagation.dart';
import '../../core/theme.dart';
import '../../core/time.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/local_telemetry_store.dart';
import '../../services/telemetry_service.dart';
import '../../widgets/carrier_pill.dart';
import '../../widgets/glass.dart';

class TelemetryLoggerScreen extends StatefulWidget {
  const TelemetryLoggerScreen({super.key});

  @override
  State<TelemetryLoggerScreen> createState() => _TelemetryLoggerScreenState();
}

class _TelemetryLoggerScreenState extends State<TelemetryLoggerScreen> {
  Timer? _timer;
  CellSample? _sample;
  TelemetryAvailability _availability = TelemetryService.isSupportedPlatform
      ? TelemetryAvailability.permissionRequired
      : TelemetryAvailability.unsupportedPlatform;
  String? _availabilityMessage = TelemetryService.isSupportedPlatform
      ? null
      : TelemetryService.unsupportedMessage;
  bool _running = false;
  String? _status;
  int _logged = 0;
  List<TelemetryEntry>? _recent;

  @override
  void initState() {
    super.initState();
    _initTelemetryState();
    _loadRecent();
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
    }
  }

  Future<void> _loadRecent() async {
    if (ApiService.offlineFirst) {
      try {
        final recent = await LocalTelemetryStore.instance.recent(limit: 8);
        if (mounted) setState(() => _recent = recent);
      } on Exception {
        if (mounted) setState(() => _recent = []);
      }
      return;
    }
    try {
      final recent = await ApiService.recentTelemetry(limit: 8);
      if (mounted) setState(() => _recent = recent);
    } on ApiException {
      if (mounted) setState(() => _recent = []);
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
      } else if (_running) {
        _timer?.cancel();
        _running = false;
      }
    });
  }

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() {
        _running = false;
        _status = null;
      });
    } else {
      _poll();
      _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
      setState(() => _running = true);
    }
  }

  Future<void> _logReading() async {
    final sample = _sample;
    if (sample == null || sample.dbm == null || sample.mnc == null) return;
    if (ApiService.offlineFirst) {
      setState(() => _status = 'Saving…');
      try {
        await LocalTelemetryStore.instance.log(
          sample,
          deviceLabel: 'this device',
        );
        setState(() {
          _status = 'Saved on device.';
          _logged += 1;
        });
        await _loadRecent();
      } on Exception {
        setState(() => _status = 'Could not save the reading on device.');
      }
      return;
    }
    setState(() => _status = 'Sending…');
    try {
      final ok = await ApiService.submitTelemetry({
        ...sample.toPayload(),
        'device_label': 'wavemesh-android',
      });
      setState(() {
        _status = ok ? 'Logged to server.' : 'Server rejected the reading.';
        if (ok) _logged += 1;
      });
      if (ok) await _loadRecent();
    } on ApiException catch (e) {
      setState(() => _status = e.message);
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
            'your Android modem.',
            style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          _buildPrimaryCard(context),
          const SizedBox(height: 18),
          Text(
            'Recent readings across Malaysia',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 4),
          if (_recent == null)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_recent!.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No readings logged yet. Be the first to map real coverage.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            )
          else
            for (final entry in _recent!) _recentTile(entry),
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
              style: Theme.of(context).textTheme.titleMedium,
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
              style: Theme.of(context).textTheme.titleMedium,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              if (sample == null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _availabilityMessage ??
                        'Press "Read live signal" to query your cellular modem.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant),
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
                Text(
                  sample.dbm != null
                      ? '${sample.dbm} dBm RSRP · ${qualityLabel(sample.dbm)}'
                      : 'RSRP unavailable',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: qualityColor(sample.dbm),
                      ),
                ),
                if (sample.dbm != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Est. throughput ~${estimateThroughputMbps(sample.dbm!, radio: sample.networkType ?? 'LTE').toStringAsFixed(1)} Mbps',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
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
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _toggle,
                icon: Icon(_running ? Icons.stop : Icons.play_arrow),
                label: Text(_running ? 'Stop' : 'Read live signal'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: sample == null ||
                        sample.dbm == null ||
                        sample.mnc == null
                    ? null
                    : _logReading,
                icon: Icon(
                  ApiService.offlineFirst
                      ? Icons.save_outlined
                      : Icons.cloud_upload_outlined,
                ),
                label: const Text('Log reading'),
              ),
            ),
          ],
        ),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _status!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        if (_logged > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '$_logged reading(s) logged this session.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  Widget _recentTile(TelemetryEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            CarrierPill(carrier: entry.carrierLabel),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${entry.signalDbm ?? '?'} dBm'
                    '${entry.networkType != null ? ' · ${entry.networkType}' : ''}',
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    [
                      if (entry.deviceLabel != null) entry.deviceLabel!,
                      formatMyt(entry.recordedAt),
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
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
