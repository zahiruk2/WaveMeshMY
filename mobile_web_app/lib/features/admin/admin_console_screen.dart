import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../state/app_state.dart';
import '../../widgets/hydrograph.dart';

class AdminConsoleScreen extends StatelessWidget {
  const AdminConsoleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text('WaveMeshMY Console — ${appState.email ?? 'Admin'}'),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Sign out',
              onPressed: () => context.read<AppState>().signOut(),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Raw telemetry'),
              Tab(text: 'Tower coordinates'),
              Tab(text: 'JPS hydrographs'),
              Tab(text: 'Failover (v2.0)'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _TelemetryTab(),
            _TowersTab(),
            _GaugesTab(),
            _FailoverTab(),
          ],
        ),
      ),
    );
  }
}

class _TelemetryTab extends StatefulWidget {
  const _TelemetryTab();

  @override
  State<_TelemetryTab> createState() => _TelemetryTabState();
}

class _TelemetryTabState extends State<_TelemetryTab> {
  Future<List<TelemetryEntry>>? _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.adminTelemetry(limit: 200);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        final future = ApiService.adminTelemetry(limit: 200);
        setState(() => _future = future);
        await future;
      },
      child: FutureBuilder<List<TelemetryEntry>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ListView(children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text('${snapshot.error}'),
              ),
            ]);
          }
          final entries = snapshot.data ?? const [];
          if (entries.isEmpty) {
            return ListView(children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No telemetry logged yet. Submit readings from the consumer '
                  'app ("My signal" → Log reading) or POST /api/telemetry.',
                ),
              ),
            ]);
          }
          return ListView.builder(
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              return Card(
                child: ListTile(
                  title: Text(
                    '${entry.carrierLabel} · MNC ${entry.mnc} · '
                    '${entry.signalDbm ?? '?'} dBm'
                    '${entry.simulated ? ' (simulated)' : ''}',
                  ),
                  subtitle: Text(
                    [
                      'MCC ${entry.mcc ?? 502}',
                      if (entry.networkType != null) entry.networkType!,
                      if (entry.lat != null && entry.lon != null)
                        '(${entry.lat!.toStringAsFixed(5)}, '
                        '${entry.lon!.toStringAsFixed(5)})',
                      if (entry.deviceLabel != null) entry.deviceLabel!,
                      entry.recordedAt ?? '',
                    ].join(' · '),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _TowersTab extends StatefulWidget {
  const _TowersTab();

  @override
  State<_TowersTab> createState() => _TowersTabState();
}

class _TowersTabState extends State<_TowersTab> {
  Future<List<TowerRecord>>? _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.adminTowers();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        final future = ApiService.adminTowers();
        setState(() => _future = future);
        await future;
      },
      child: FutureBuilder<List<TowerRecord>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ListView(children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text('${snapshot.error}'),
              ),
            ]);
          }
          final towers = snapshot.data ?? const [];
          return ListView.builder(
            itemCount: towers.length,
            itemBuilder: (context, index) {
              final tower = towers[index];
              return Card(
                child: ListTile(
                  title: Text(
                    '${tower.siteName ?? 'Unnamed site'} · '
                    '${tower.carrierLabel} (MNC ${tower.mnc})',
                  ),
                  subtitle: Text(
                    '${tower.radio} · ${tower.district}, ${tower.state} · '
                    '(${tower.lat.toStringAsFixed(5)}, '
                    '${tower.lon.toStringAsFixed(5)})'
                    '${tower.rangeM != null ? ' · range ${tower.rangeM} m' : ''}',
                  ),
                  trailing: Text('MCC ${tower.mcc}'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _GaugesTab extends StatefulWidget {
  const _GaugesTab();

  @override
  State<_GaugesTab> createState() => _GaugesTabState();
}

class _GaugesTabState extends State<_GaugesTab> {
  List<Gauge>? _gauges;
  String? _selectedCode;
  GaugeDetail? _detail;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadGauges();
  }

  Future<void> _loadGauges() async {
    try {
      final gauges = await ApiService.adminGauges();
      setState(() {
        _gauges = gauges;
        _error = null;
        _selectedCode = _selectedCode ??
            (gauges.isNotEmpty ? gauges.first.stationCode : null);
      });
      if (_selectedCode != null) {
        await _loadDetail(_selectedCode!);
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _loadDetail(String code) async {
    try {
      final detail = await ApiService.adminGaugeReadings(code);
      setState(() {
        _detail = detail;
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gauges = _gauges;
    final detail = _detail;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_error != null)
          Text(_error!, style: TextStyle(
            color: Theme.of(context).colorScheme.error,
          )),
        if (gauges != null && gauges.isNotEmpty) ...[
          DropdownButton<String>(
            isExpanded: true,
            value: _selectedCode,
            items: [
              for (final gauge in gauges)
                DropdownMenuItem(
                  value: gauge.stationCode,
                  child: Text('${gauge.label} — ${gauge.district}, ${gauge.state}'),
                ),
            ],
            onChanged: (code) {
              if (code == null) return;
              setState(() => _selectedCode = code);
              _loadDetail(code);
            },
          ),
          const SizedBox(height: 16),
          if (detail != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(detail.stationName,
                        style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      '${detail.river} · ${detail.district}, ${detail.state}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      detail.latestLevelM == null
                          ? 'No readings'
                          : 'Latest level: ${detail.latestLevelM!.toStringAsFixed(2)} m',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: _levelColor(detail),
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Alert ${detail.alertM?.toStringAsFixed(2) ?? '—'} m · '
                      'Warning ${detail.warningM?.toStringAsFixed(2) ?? '—'} m · '
                      'Danger ${detail.dangerM?.toStringAsFixed(2) ?? '—'} m',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Hydrograph(detail: detail),
          ],
        ] else if (_error == null)
          const Center(child: CircularProgressIndicator()),
      ],
    );
  }

  Color _levelColor(GaugeDetail detail) {
    final level = detail.latestLevelM;
    if (level == null) return Colors.grey;
    if (detail.dangerM != null && level >= detail.dangerM!) {
      return Colors.red.shade700;
    }
    if (detail.warningM != null && level >= detail.warningM!) {
      return Colors.orange.shade800;
    }
    if (detail.alertM != null && level >= detail.alertM!) {
      return Colors.amber.shade800;
    }
    return Colors.green.shade700;
  }
}

class _FailoverTab extends StatelessWidget {
  const _FailoverTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.shield_outlined,
                        color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 8),
                    Text('Monsoon Failover',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(width: 8),
                    const _V2Badge(),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'When a JPS gauge crosses danger level and local towers '
                  'degrade, this module will list failover candidates: '
                  'alternate towers, neighbouring districts, and mesh relay '
                  'nodes.',
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.hub_outlined,
                        color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 8),
                    Text('Mesh Routing',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(width: 8),
                    const _V2Badge(),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Wi-Fi Direct / BLE relay routing for consumer devices in '
                  'dead zones. The live routing table will be surfaced here.',
                ),
              ],
            ),
          ),
        ),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Wired for v2.0: the ingestion endpoint (/api/jps/ingest) and '
              'this console are already connected — the failover decision '
              'engine and mesh transport land in v2.0.',
            ),
          ),
        ),
      ],
    );
  }
}

class _V2Badge extends StatelessWidget {
  const _V2Badge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'v2.0',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSecondaryContainer,
        ),
      ),
    );
  }
}
