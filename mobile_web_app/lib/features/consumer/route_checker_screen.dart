import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/time.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../widgets/glass.dart';
import '../../widgets/signal_tier_badge.dart';
import '../../widgets/source_pill.dart';
import '../../widgets/state_flood_banner.dart';
import '../../widgets/status_card.dart';
import '../../widgets/tower_map.dart';

class RouteCheckerScreen extends StatefulWidget {
  const RouteCheckerScreen({super.key});

  @override
  State<RouteCheckerScreen> createState() => _RouteCheckerScreenState();
}

class _RouteCheckerScreenState extends State<RouteCheckerScreen> {
  PresetRoute _route = presetRoutes.first;
  RouteCheckResult? _result;
  bool _loading = false;
  String? _error;
  int _viewMode = 0;
  List<MapTower>? _mapTowers;

  Future<void> _check() async {
    setState(() {
      _loading = true;
      _error = null;
      _mapTowers = null;
    });
    try {
      final waypoints = [
        for (final stop in _route.stops) [stop.lat, stop.lon],
      ];
      final result = await ApiService.routeCheck(waypoints);
      if (!mounted) return;
      setState(() => _result = result);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _ensureMapTowers() async {
    if (_mapTowers != null || _result == null) return;
    final stops = _route.stops;
    var minLat = stops.first.lat;
    var maxLat = stops.first.lat;
    var minLon = stops.first.lon;
    var maxLon = stops.first.lon;
    for (final stop in stops) {
      minLat = math.min(minLat, stop.lat);
      maxLat = math.max(maxLat, stop.lat);
      minLon = math.min(minLon, stop.lon);
      maxLon = math.max(maxLon, stop.lon);
    }
    try {
      final result = await ApiService.towersBBox(
        minLat - 0.2,
        minLon - 0.2,
        maxLat + 0.2,
        maxLon + 0.2,
        limit: 300,
      );
      if (!mounted) return;
      setState(() => _mapTowers = result.towers);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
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
        Text('Check a route', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Planning a drive? Spot where signal may drop or flooding may cut '
          'off the road before you leave.',
          style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        _routeSelector(context),
        const SizedBox(height: 12),
        _checkpointsCard(context),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: _loading ? null : _check,
            icon: const Icon(Icons.route_rounded),
            label: const Text('Check this route'),
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(minHeight: 3),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: GlassCard(
              padding: const EdgeInsets.all(14),
              fill: scheme.error.withValues(alpha: 0.10),
              border: scheme.error.withValues(alpha: 0.35),
              child: Text(_error!),
            ),
          ),
        if (_result != null) ...[
          const SizedBox(height: 20),
          _summaryCard(context, _result!),
          for (final warning in _result!.floodWarnings)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: FloodBanner(status: warning),
            ),
          const SizedBox(height: 12),
          SegmentedTabs(
            labels: const ['Radar / List', 'Interactive Map'],
            index: _viewMode,
            onChanged: (index) {
              setState(() => _viewMode = index);
              if (index == 1) _ensureMapTowers();
            },
          ),
          const SizedBox(height: 12),
          if (_viewMode == 1)
            _mapSection(context)
          else
            for (var i = 0; i < _result!.segments.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _segmentCard(context, i + 1, _result!.segments[i]),
              ),
        ],
      ],
      ),
    );
  }

  Widget _mapSection(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final towers = _mapTowers;
    final stops = _route.stops;
    final centerLat = (stops.first.lat + stops.last.lat) / 2;
    final centerLon = (stops.first.lon + stops.last.lon) / 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassCard(
          padding: const EdgeInsets.all(6),
          child: towers == null
              ? const SizedBox(
                  height: 420,
                  child: Center(child: CircularProgressIndicator()),
                )
              : InteractiveTowerMap(
                  centerLat: centerLat,
                  centerLon: centerLon,
                  initialZoom: 8,
                  towers: towers,
                  routePoints: [
                    for (final stop in stops) [stop.lat, stop.lon],
                  ],
                  referencePoint: LatLng(centerLat, centerLon),
                ),
        ),
        const SizedBox(height: 10),
        const MapLegend(),
        const SizedBox(height: 8),
        Text(
          'Towers along ${_route.name} with estimated coverage circles. Tap '
          'a pin to inspect the cell; the emerald line is your route.',
          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        const SourcePill(source: 'OpenCelliD MCC 502'),
      ],
    );
  }

  Widget _routeSelector(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final route in presetRoutes)
          GestureDetector(
            onTap: () => setState(() {
              _route = route;
              _mapTowers = null;
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: _route == route
                    ? kEmerald.withValues(alpha: 0.16)
                    : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: _route == route
                      ? kEmerald.withValues(alpha: 0.55)
                      : scheme.outline,
                ),
              ),
              child: Text(
                route.shortLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _route == route ? kEmeraldLight : scheme.onSurface,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _checkpointsCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CHECKPOINTS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 0; i < _route.stops.length; i++) ...[
                if (i > 0)
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: i == 0 || i == _route.stops.length - 1
                        ? kEmerald.withValues(alpha: 0.13)
                        : scheme.surfaceContainerHighest
                            .withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: i == 0 || i == _route.stops.length - 1
                          ? kEmerald.withValues(alpha: 0.4)
                          : scheme.outline,
                    ),
                  ),
                  child: Text(
                    _route.stops[i].name,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: i == 0 || i == _route.stops.length - 1
                          ? kEmeraldLight
                          : scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _route.name,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(BuildContext context, RouteCheckResult result) {
    final ok = !result.hasDeadZone && result.floodWarnings.isEmpty;
    final ink = ok
        ? kEmeraldInk
        : (result.hasDeadZone ? kCrimsonInk : kAmberInk);
    final pillBg = ok
        ? kPillEmerald
        : (result.hasDeadZone ? kPillCrimson : kPillAmber);
    return StatusGlassCard(
      accent: ink,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  ok ? Icons.check_circle : Icons.warning_amber_rounded,
                  size: 19,
                  color: ink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  ok
                      ? 'Route looks clear — no dead zones or flood warnings '
                          'on the checked stretches.'
                      : (result.hasDeadZone
                          ? 'This route passes through at least one likely '
                              'dead zone. '
                              '${result.floodWarnings.isEmpty ? '' : 'There are also active flood advisories.'}'
                          : 'Flood advisories are active along this route.'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(
                label: ok
                    ? 'Clear'
                    : (result.hasDeadZone ? 'Dead zone' : 'Flood risk'),
                ink: ink,
                background: pillBg,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Checked ${formatMyt(result.checkedAt)}',
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF475569),
            ),
          ),
        ],
      ),
    );
  }

  Widget _segmentCard(BuildContext context, int index, RouteSegment segment) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Stretch $index · weakest spot: '
                  '${segment.weakestTier == 'Dead Zone' ? 'no signal' : segment.weakestTier.toLowerCase()}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TierBadge(tier: segment.weakestTier),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 10,
            child: Row(
              children: [
                for (final sample in segment.samples)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: switch (sample.tier) {
                          'Strong' => kEmeraldLight,
                          'Fair' => kAmber,
                          _ => kCrimson,
                        },
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Passes through: '
            '${segment.samples.map((s) => s.district).toSet().join(' → ')}',
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
