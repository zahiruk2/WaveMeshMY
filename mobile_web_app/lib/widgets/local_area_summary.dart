import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../state/jps_sync_state.dart';
import '../state/location_state.dart';
import 'glass.dart';
import 'state_flood_banner.dart';

/// Local-only area summary: the current area's flood advisory and district
/// signal health. Never lists every state or district.
class LocalAreaSummary extends StatefulWidget {
  final void Function(DistrictHealth district)? onDistrictTap;

  const LocalAreaSummary({super.key, this.onDistrictTap});

  @override
  State<LocalAreaSummary> createState() => _LocalAreaSummaryState();
}

class _LocalAreaSummaryState extends State<LocalAreaSummary> {
  List<FloodStatus>? _flood;
  List<DistrictHealth>? _health;
  String? _error;
  LocationState? _locationState;
  JpsSyncState? _jpsState;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final location = context.read<LocationState>();
    if (_locationState != location) {
      _locationState?.removeListener(_onLocationChanged);
      _locationState = location;
      location.addListener(_onLocationChanged);
    }
    final jps = context.read<JpsSyncState>();
    if (_jpsState != jps) {
      _jpsState?.removeListener(_onJpsSynced);
      _jpsState = jps;
      jps.addListener(_onJpsSynced);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) jps.ensureSynced();
      });
    }
  }

  @override
  void dispose() {
    _locationState?.removeListener(_onLocationChanged);
    _jpsState?.removeListener(_onJpsSynced);
    super.dispose();
  }

  void _onLocationChanged() {
    if (mounted) _load();
  }

  void _onJpsSynced() {
    final jps = _jpsState;
    if (mounted && jps != null && !jps.syncing) {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        ApiService.floodStatus(),
        ApiService.districtHealth(),
      ]);
      if (!mounted) return;
      setState(() {
        _flood = results[0] as List<FloodStatus>;
        _health = results[1] as List<DistrictHealth>;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = context.watch<LocationState>();
    final jps = context.watch<JpsSyncState>();
    final localFlood = _flood
        ?.where((f) => f.state == location.current.state)
        .toList();
    final district = _health
        ?.where((d) => d.district == location.current.district)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Could not load flood advisories ($_error)',
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else if (localFlood != null && localFlood.isNotEmpty)
          FloodBanner(status: localFlood.first, dataSource: jps.dataSource)
        else if (_flood != null && location.current.state.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              'No flood advisory data for ${location.current.state} yet.',
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (district != null) _districtHealthCard(context, district),
      ],
    );
  }

  Widget _districtHealthCard(BuildContext context, DistrictHealth district) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GlassCard(
        onTap: widget.onDistrictTap != null
            ? () => widget.onDistrictTap!(district)
            : null,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: kEmerald.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.cell_tower, color: kEmeraldLight),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${district.district} signal health',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${district.towerCount} towers · '
                    '${district.carriers.length} carriers',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.onDistrictTap != null)
              const Icon(Icons.chevron_right, color: kEmeraldLight),
          ],
        ),
      ),
    );
  }
}
