import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/propagation.dart';
import '../../core/theme.dart';
import '../../core/time.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../state/app_state.dart';
import '../../widgets/carrier_pill.dart';
import '../../widgets/glass.dart';
import '../../widgets/hydrograph.dart';
import '../../widgets/source_pill.dart';
import '../consumer/signal_checker_screen.dart';

class AdminConsoleScreen extends StatelessWidget {
  const AdminConsoleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 16,
          title: Row(
            children: [
              Flexible(
                child: Text(
                  'WaveMeshMY Console',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.secondary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: scheme.secondary.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  appState.email == null ? 'Demo' : 'Admin',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: scheme.secondary,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Sign out',
              onPressed: () => context.read<AppState>().signOut(),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: EdgeInsets.symmetric(horizontal: 12),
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
            return ListView(children: const [
              Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No telemetry logged yet. Submit readings from the consumer '
                  'app ("My signal" → Log reading) or POST /api/telemetry.',
                ),
              ),
            ]);
          }
          return ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 6),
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
                      formatMyt(entry.recordedAt),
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
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 6),
            children: [
              const _DatasetStatusCard(),
              const SizedBox(height: 6),
              for (final tower in towers)
                Card(
                  child: ListTile(
                    onTap: () => _showTowerSheet(context, tower),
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
                    trailing: const Icon(Icons.chevron_right),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  void _showTowerSheet(BuildContext context, TowerRecord tower) {
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tower.siteName ?? 'Unnamed site',
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                  CarrierPill(carrier: tower.carrierLabel),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${tower.radio} · ${tower.district}, ${tower.state} · '
                'MCC ${tower.mcc} · MNC ${tower.mnc}',
                style: Theme.of(sheetContext).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              const SourcePill(source: 'Field Kit / OpenCelliD MCC 502'),
              const SizedBox(height: 16),
              _sheetSection(sheetContext, 'Exact coordinates'),
              Text(
                'lat ${tower.lat.toStringAsFixed(5)}, '
                'lon ${tower.lon.toStringAsFixed(5)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              _sheetSection(sheetContext, 'Antenna'),
              Text(
                'Height ${tower.heightM ?? 30} m · '
                'Range ${tower.rangeM ?? '—'} m',
              ),
              const SizedBox(height: 16),
              _sheetSection(
                sheetContext,
                'Estimated signal (Okumura-Hata path loss)',
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final distance in const [250.0, 500.0, 1000.0])
                    Expanded(
                      child: _rangeEstimateCard(tower, distance),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Estimated received power from a '
                '${tower.heightM ?? 30} m antenna at '
                '${(freqByRadio[tower.radio] ?? 1800).toStringAsFixed(0)} MHz.',
                style: Theme.of(sheetContext).textTheme.bodySmall,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.pin_drop),
                  label: Text(
                    'Jump to ${tower.siteName ?? "tower"} in signal checker',
                  ),
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SignalCheckerScreen(
                          initialLat: tower.lat,
                          initialLon: tower.lon,
                          initialLabel: tower.siteName ?? 'Tower',
                          standalone: true,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sheetSection(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );

  Widget _rangeEstimateCard(TowerRecord tower, double distanceM) {
    final scheme = Theme.of(context).colorScheme;
    final dbm = estimateRxDbm(
      distanceM,
      tower.radio,
      hbM: (tower.heightM ?? 30).toDouble(),
    );
    final tier = tierForDbm(dbm);
    final color = switch (tier) {
      'Strong' => kEmeraldLight,
      'Fair' => kAmber,
      _ => kCrimson,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Column(
          children: [
            Text(
              distanceM >= 1000
                  ? '${(distanceM / 1000).toStringAsFixed(1)} km'
                  : '${distanceM.round()} m',
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            Text(
              '$dbm dBm',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              tier,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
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
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${gauge.label} — ${gauge.district}, ${gauge.state}',
                    ),
                  ),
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
    if (level == null) {
      return Theme.of(context).colorScheme.onSurfaceVariant;
    }
    if (detail.dangerM != null && level >= detail.dangerM!) {
      return kCrimson;
    }
    if (detail.warningM != null && level >= detail.warningM!) {
      return Colors.orange.shade400;
    }
    if (detail.alertM != null && level >= detail.alertM!) {
      return kAmber;
    }
    return kEmeraldLight;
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
                    const Icon(Icons.shield_outlined, color: kEmeraldLight),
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
                const Icon(Icons.hub_outlined, color: kEmeraldLight),
                const SizedBox(width: 8),
                Text('Mesh Routing',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(width: 8),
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
        color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'v2.0',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.secondary,
        ),
      ),
    );
  }
}

String _fmtCount(int n) => n.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => ',',
    );

class _DatasetStatusCard extends StatefulWidget {
  const _DatasetStatusCard();

  @override
  State<_DatasetStatusCard> createState() => _DatasetStatusCardState();
}

class _DatasetStatusCardState extends State<_DatasetStatusCard> {
  DatasetSummary? _summary;
  String? _error;
  bool _importing = false;
  ImportStats? _lastImport;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final summary = await ApiService.towersDatasetSummary();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _pickAndImport() async {
    if (_importing) return;
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'gz'],
    );
    if (files.isEmpty) return;
    final file = files.single;
    Uint8List? bytes;
    try {
      bytes = await file.readAsBytes();
    } on Exception {
      bytes = null;
    }
    if (bytes == null || bytes.isEmpty) return;
    setState(() => _importing = true);
    try {
      final stats = await ApiService.adminImportTowersCsv(bytes, file.name);
      if (!mounted) return;
      setState(() => _lastImport = stats);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported ${_fmtCount(stats.towersInserted)} towers from '
              '${file.name} (${_fmtCount(stats.totalTowersInDb)} total in '
              'database).',
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import failed: ${e.message}')),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final summary = _summary;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.dataset_outlined, color: kEmeraldLight),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'OpenCelliD MCC 502 dataset',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (summary?.dbAvailable ?? false)
                      ? kEmerald.withValues(alpha: 0.14)
                      : kAmber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: (summary?.dbAvailable ?? false)
                        ? kEmerald.withValues(alpha: 0.4)
                        : kAmber.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  (summary?.dbAvailable ?? false) ? 'Imported' : 'Seed fallback',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: (summary?.dbAvailable ?? false)
                        ? kEmeraldLight
                        : kAmber,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_error != null)
            Text(_error!, style: TextStyle(color: scheme.error))
          else if (summary == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(minHeight: 3),
            )
          else ...[
            Text(
              '${_fmtCount(summary.totalTowers)} towers imported'
              '${summary.sourceFile != null ? ' from ${summary.sourceFile}' : ''}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              summary.generatedAt == null
                  ? summary.dataset
                  : '${summary.dataset} · updated ${formatMyt(summary.generatedAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            _carrierBars(context, summary),
            if (_lastImport != null) ...[
              const SizedBox(height: 6),
              Text(
                'Last import: ${_lastImport!.rowsParsed} rows parsed, '
                '${_lastImport!.towersInserted} inserted, '
                '${_lastImport!.duplicatesSkipped} duplicates skipped.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _importing ? null : _pickAndImport,
              icon: _importing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file),
              label: Text(_importing ? 'Importing…' : 'Import OpenCelliD CSV'),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Upload a nationwide OpenCelliD MCC 502 export (.csv or .csv.gz) '
            'to POST /api/admin/towers/import-csv and rebuild the spatial '
            'database live.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _carrierBars(BuildContext context, DatasetSummary summary) {
    final scheme = Theme.of(context).colorScheme;
    final entries = [
      ...summary.carrierCounts.entries,
    ]..sort((a, b) => b.value.compareTo(a.value));
    if (entries.isEmpty) return const SizedBox.shrink();
    final maxCount = entries.first.value;
    return Column(
      children: [
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    entry.key,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: SizedBox(
                      height: 10,
                      child: Row(
                        children: [
                          FractionallySizedBox(
                            widthFactor: maxCount == 0
                                ? 0
                                : (entry.value / maxCount).clamp(0.02, 1.0),
                            child: Container(
                              color: carrierColor(entry.key),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 56,
                  child: Text(
                    _fmtCount(entry.value),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
