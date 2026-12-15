import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../core/time.dart';
import '../models/models.dart';
import '../state/jps_sync_state.dart';
import '../state/location_state.dart';
import 'glass.dart';
import 'source_pill.dart';
import 'status_card.dart';

/// Local-only live JPS Public InfoBanjir summary for the current area.
/// Never displays fake seed data as live; explicitly shows unavailable status
/// when the JPS portal cannot be reached.
class LocalAreaSummary extends StatefulWidget {
  const LocalAreaSummary({super.key});

  @override
  State<LocalAreaSummary> createState() => _LocalAreaSummaryState();
}

class _LocalAreaSummaryState extends State<LocalAreaSummary> {
  JpsSyncState? _jpsState;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final jps = context.read<JpsSyncState>();
    if (_jpsState != jps) {
      _jpsState = jps;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) jps.ensureSynced();
      });
    }
  }

  JpsStation? _matchingStation(JpsSyncState jps, AreaLocation current) {
    final stations = jps.last?.stations ?? const <JpsStation>[];
    if (stations.isEmpty) return null;
    for (final s in stations) {
      if ((s.district ?? '').toLowerCase() == current.district.toLowerCase()) {
        return s;
      }
    }
    for (final s in stations) {
      if ((s.state ?? '').toLowerCase() == current.state.toLowerCase()) {
        return s;
      }
    }
    return stations.first;
  }

  @override
  Widget build(BuildContext context) {
    final location = context.watch<LocationState>();
    final jps = context.watch<JpsSyncState>();
    final scheme = Theme.of(context).colorScheme;

    if (jps.syncing && jps.last == null) {
      return GlassCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: kEmeraldLight,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Syncing live JPS InfoBanjir river gauges…',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    if (jps.isLive) {
      final station = _matchingStation(jps, location.current);
      final status = station?.status ?? 'normal';
      final ink = switch (status) {
        'danger' => kCrimsonInk,
        'warning' || 'watch' => kAmberInk,
        _ => kEmeraldInk,
      };
      final bg = switch (status) {
        'danger' => kPillCrimson,
        'warning' || 'watch' => kPillAmber,
        _ => kPillEmerald,
      };
      final label = switch (status) {
        'danger' => 'Danger',
        'warning' => 'Flood Warning',
        'watch' => 'Flood Watch',
        _ => 'Normal',
      };
      final updated = station?.lastUpdated ?? station?.readTime ?? jps.lastUpdated;
      return StatusGlassCard(
        accent: ink,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    station != null
                        ? '${station.stationName ?? station.stationCode} · ${station.river ?? ''}'
                        : 'JPS InfoBanjir Live',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: kSlateTitle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(label: label, ink: ink, background: bg),
              ],
            ),
            if (station?.currentLevelM != null) ...[
              const SizedBox(height: 6),
              Text(
                'Water level: ${station!.currentLevelM!.toStringAsFixed(2)} m'
                '${station.state != null ? ' (${station.state})' : ''}',
                style: const TextStyle(fontSize: 12.5, color: kSlateTitle),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              updated != null
                  ? 'Last updated ${formatMyt(updated)}'
                  : 'Last updated timestamp not provided by JPS',
              style: const TextStyle(fontSize: 11.5, color: kSlateTimestamp),
            ),
            const SizedBox(height: 8),
            const SourcePill.jps(dataSource: 'live_jps'),
          ],
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.water_drop_outlined, size: 18, color: kAmber),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Live JPS InfoBanjir Unavailable',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              TextButton(
                onPressed: jps.syncing
                    ? null
                    : () => context.read<JpsSyncState>().refresh(force: true),
                child: const Text('Retry'),
              ),
            ],
          ),
          Text(
            jps.unavailableReason ??
                'Could not reach publicinfobanjir.water.gov.my right now.',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          const SourcePill.jps(dataSource: 'unavailable'),
        ],
      ),
    );
  }
}
