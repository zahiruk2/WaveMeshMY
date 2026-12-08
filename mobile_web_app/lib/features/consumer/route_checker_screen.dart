import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/time.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../widgets/signal_tier_badge.dart';
import '../../widgets/state_flood_banner.dart';

class RouteCheckerScreen extends StatefulWidget {
  const RouteCheckerScreen({super.key});

  @override
  State<RouteCheckerScreen> createState() => _RouteCheckerScreenState();
}

class _RouteCheckerScreenState extends State<RouteCheckerScreen> {
  PresetRoute _route = presetRoutes.first;
  late final TextEditingController _waypointsController;
  RouteCheckResult? _result;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _waypointsController = TextEditingController(
      text: _route.stops
          .map((stop) => '${stop.lat}, ${stop.lon}')
          .join('\n'),
    );
  }

  @override
  void dispose() {
    _waypointsController.dispose();
    super.dispose();
  }

  void _applyRoute(PresetRoute route) {
    setState(() => _route = route);
    _waypointsController.text = route.stops
        .map((stop) => '${stop.lat}, ${stop.lon}')
        .join('\n');
  }

  Future<void> _check() async {
    final waypoints = <List<double>>[];
    for (final line in _waypointsController.text.split('\n')) {
      final parts = line
          .split(RegExp(r'[,\s]+'))
          .where((part) => part.isNotEmpty)
          .toList();
      if (parts.length != 2) continue;
      final lat = double.tryParse(parts[0]);
      final lon = double.tryParse(parts[1]);
      if (lat != null && lon != null) waypoints.add([lat, lon]);
    }
    if (waypoints.length < 2) {
      setState(() => _error = 'Enter at least two "latitude, longitude" stops.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ApiService.routeCheck(waypoints);
      setState(() => _result = result);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Check a route',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text(
          'Planning a drive? Spot where signal may drop or flooding may cut '
          'off the road before you leave.',
        ),
        const SizedBox(height: 12),
        DropdownButton<PresetRoute>(
          isExpanded: true,
          value: _route,
          items: [
            for (final route in presetRoutes)
              DropdownMenuItem(value: route, child: Text(route.name)),
          ],
          onChanged: (route) {
            if (route != null) _applyRoute(route);
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _waypointsController,
          decoration: const InputDecoration(
            labelText: 'Route stops (latitude, longitude — one per line)',
            border: OutlineInputBorder(),
          ),
          maxLines: 4,
          keyboardType: TextInputType.multiline,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _loading ? null : _check,
          icon: const Icon(Icons.route),
          label: const Text('Check this route'),
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_result != null) ...[
          const SizedBox(height: 16),
          _summaryCard(context, _result!),
          for (final warning in _result!.floodWarnings)
            FloodBanner(status: warning),
          for (var i = 0; i < _result!.segments.length; i++)
            _segmentCard(context, i + 1, _result!.segments[i]),
        ],
      ],
    );
  }

  Widget _summaryCard(BuildContext context, RouteCheckResult result) {
    final ok = !result.hasDeadZone && result.floodWarnings.isEmpty;
    final color = ok
        ? kEmeraldLight
        : (result.hasDeadZone ? kCrimson : kAmber);
    return Card(
      color: color.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(ok ? Icons.check_circle : Icons.warning_amber_rounded,
                    color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    ok
                        ? 'Route looks clear — no dead zones or flood warnings '
                            'on the checked stretches.'
                        : (result.hasDeadZone
                            ? 'This route passes through at least one likely '
                                'dead zone. ${result.floodWarnings.isEmpty ? '' : 'There are also active flood advisories.'}'
                            : 'Flood advisories are active along this route.'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Checked ${formatMyt(result.checkedAt)}',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: const Color(0xFF9FB2C8)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _segmentCard(BuildContext context, int index, RouteSegment segment) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Stretch $index · weakest spot: '
                    '${segment.weakestTier == 'Dead Zone' ? 'no signal' : segment.weakestTier.toLowerCase()}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                TierBadge(
                  tier: segment.weakestTier,
                ),
              ],
            ),
            const SizedBox(height: 8),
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
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Passes through: '
              '${segment.samples.map((s) => s.district).toSet().join(' → ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
