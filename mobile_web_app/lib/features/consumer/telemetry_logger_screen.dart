import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/time.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/telemetry_service.dart';
import '../../state/app_state.dart';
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
  bool _running = false;
  String? _status;
  int _logged = 0;
  List<TelemetryEntry>? _recent;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    try {
      final recent = await ApiService.recentTelemetry(limit: 8);
      if (mounted) setState(() => _recent = recent);
    } on ApiException {
      if (mounted) setState(() => _recent = []);
    }
  }

  Future<void> _poll() async {
    var sample = await TelemetryService.readCellInfo();
    sample ??= TelemetryService.simulate();
    setState(() => _sample = sample);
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

  Future<void> _logToServer() async {
    final sample = _sample;
    if (sample == null) return;
    final email = context.read<AppState>().email;
    setState(() => _status = 'Sending…');
    try {
      final ok = await ApiService.submitTelemetry({
        ...sample.toPayload(),
        if (email != null) 'user_email': email,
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
    final sample = _sample;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Text('My live signal', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'See how good your current connection is, in plain language. '
          'Readings can be logged to help map real coverage across Malaysia.',
          style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              if (sample == null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Press "Read my signal" to get a reading.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              else ...[
                Text(
                  carrierLabel(sample),
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${sample.networkType ?? 'Cellular'} network',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                _bars(context, sample.dbm),
                const SizedBox(height: 8),
                Text(
                  qualityLabel(sample.dbm),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: qualityColor(sample.dbm),
                      ),
                ),
                if (sample.simulated) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Simulated reading — live cell info is only available '
                    'in the Android app.',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _toggle,
                icon: Icon(_running ? Icons.stop : Icons.play_arrow),
                label: Text(_running ? 'Stop' : 'Read my signal'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: sample == null ? null : _logToServer,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Log reading'),
              ),
            ),
          ],
        ),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_status!),
          ),
        if (_logged > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '$_logged reading(s) logged this session.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 16),
        Text(
          'Recent readings across Malaysia',
          style: Theme.of(context).textTheme.titleSmall,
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
    if (sample.mnc == null) return 'Unknown network';
    return carrierByMnc[sample.mnc] ?? 'Unknown network (MNC ${sample.mnc})';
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
