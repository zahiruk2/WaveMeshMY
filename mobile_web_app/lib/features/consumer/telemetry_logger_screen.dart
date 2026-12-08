import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../services/api_service.dart';
import '../../services/telemetry_service.dart';
import '../../state/app_state.dart';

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

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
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
    } on ApiException catch (e) {
      setState(() => _status = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sample = _sample;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'My live signal',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text(
          'See how good your current connection is, in plain language. '
          'Readings can be logged to help map real coverage across Malaysia.',
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                if (sample == null)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Press "Read my signal" to get a reading.'),
                  )
                else ...[
                  Text(
                    carrierLabel(sample),
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${sample.networkType ?? 'Cellular'} network',
                    style: Theme.of(context).textTheme.bodySmall,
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
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.grey.shade600,
                          ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ],
            ),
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
      ],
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
    if (dbm == null) return Colors.grey;
    return switch (SignalBars.fromDbm(dbm)) {
      4 => Colors.green.shade700,
      3 => Colors.lightGreen.shade700,
      2 => Colors.amber.shade800,
      1 => Colors.orange.shade800,
      _ => Colors.red.shade700,
    };
  }

  Widget _bars(BuildContext context, int? dbm) {
    final bars = dbm == null ? 0 : SignalBars.fromDbm(dbm);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 1; i <= 4; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(
              Icons.signal_cellular_alt,
              size: 20 + i * 8.0,
              color: i <= bars ? qualityColor(dbm) : Colors.grey.shade300,
            ),
          ),
      ],
    );
  }
}
