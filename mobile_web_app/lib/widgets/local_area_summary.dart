import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants.dart';
import '../core/propagation.dart';
import '../core/theme.dart';
import '../core/time.dart';
import '../models/models.dart';
import '../state/jps_sync_state.dart';
import '../state/location_state.dart';
import 'glass.dart';
import 'source_pill.dart';
import 'status_card.dart';

/// Local-only live JPS Public InfoBanjir summary for the current area.
///
/// Lists the live river stations nearest to the active map pin (sorted by
/// distance) and never displays fake seed data as live: when the JPS portal
/// cannot be reached the card explicitly shows an unavailable status.
class LocalAreaSummary extends StatefulWidget {
  const LocalAreaSummary({super.key});

  @override
  State<LocalAreaSummary> createState() => _LocalAreaSummaryState();
}

class _LocalAreaSummaryState extends State<LocalAreaSummary> {
  JpsSyncState? _jpsState;
  double? _syncedLat;
  double? _syncedLon;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final jps = context.read<JpsSyncState>();
    if (_jpsState != jps) {
      _jpsState = jps;
    }
  }

  void _syncIfNeeded(JpsSyncState jps, AreaLocation current) {
    final lat = current.lat;
    final lon = current.lon;
    if (_syncedLat == lat && _syncedLon == lon) return;
    _syncedLat = lat;
    _syncedLon = lon;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      jps.ensureSynced(lat: lat, lon: lon);
    });
  }

  /// Distance from the map pin to a station: exact when the portal feed
  /// carries coordinates, otherwise approximated by district centroid.
  double? _distanceToPin(JpsStation station, AreaLocation pin) {
    if (station.lat != null && station.lon != null) {
      return haversineMeters(
        pin.lat,
        pin.lon,
        station.lat!,
        station.lon!,
      );
    }
    final district = station.district?.toLowerCase();
    if (district != null) {
      for (final area in areaLocations) {
        if (area.district.toLowerCase() == district) {
          return haversineMeters(pin.lat, pin.lon, area.lat, area.lon);
        }
      }
    }
    final state = station.state?.toLowerCase();
    if (state != null && state.isNotEmpty) {
      final matches = [
        for (final area in areaLocations)
          if (area.state.toLowerCase() == state) area,
      ];
      if (matches.isNotEmpty) {
        var lat = 0.0;
        var lon = 0.0;
        for (final area in matches) {
          lat += area.lat;
          lon += area.lon;
        }
        return haversineMeters(
          pin.lat,
          pin.lon,
          lat / matches.length,
          lon / matches.length,
        );
      }
    }
    return null;
  }

  List<JpsStation> _nearbyStations(JpsSyncState jps, AreaLocation pin) {
    final stations = [...jps.last?.stations ?? const <JpsStation>[]];
    stations.sort((a, b) {
      final da = _distanceToPin(a, pin) ?? double.infinity;
      final db = _distanceToPin(b, pin) ?? double.infinity;
      return da.compareTo(db);
    });
    return stations;
  }

  String _distanceLabel(double? distanceM) {
    if (distanceM == null) return '';
    if (distanceM >= 1000) {
      return '${(distanceM / 1000).toStringAsFixed(1)} km away';
    }
    return '${distanceM.round()} m away';
  }

  @override
  Widget build(BuildContext context) {
    final location = context.watch<LocationState>();
    final jps = context.watch<JpsSyncState>();
    final scheme = Theme.of(context).colorScheme;
    _syncIfNeeded(jps, location.current);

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
      final pin = location.current;
      final nearby = _nearbyStations(jps, pin).take(3).toList();
      final worst = _worstStatus(nearby);
      final ink = switch (worst) {
        'danger' => kCrimsonInk,
        'warning' || 'watch' => kAmberInk,
        _ => kEmeraldInk,
      };
      final bg = switch (worst) {
        'danger' => kPillCrimson,
        'warning' || 'watch' => kPillAmber,
        _ => kPillEmerald,
      };
      final label = switch (worst) {
        'danger' => 'Danger',
        'warning' => 'Warning',
        'watch' => 'Alert',
        'unknown' => 'Live',
        _ => 'Normal',
      };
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
                    'Live JPS river stations near ${pin.district.isEmpty ? pin.label : pin.district}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
            if (nearby.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'No water-level stations reported for this area right now.',
                  style: TextStyle(fontSize: 12.5, color: kSlateTimestamp),
                ),
              )
            else
              for (final station in nearby)
                _stationRow(context, station, pin),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    jps.lastUpdated != null
                        ? 'Last updated ${formatMyt(jps.lastUpdated)}'
                        : 'Last updated timestamp not provided by JPS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: kSlateTimestamp,
                    ),
                  ),
                ),
                const SourcePill.jps(dataSource: 'live_jps'),
              ],
            ),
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
                    : () => context.read<JpsSyncState>().refresh(
                          force: true,
                          lat: location.current.lat,
                          lon: location.current.lon,
                        ),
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

  String _worstStatus(List<JpsStation> stations) {
    const severity = {'normal': 0, 'watch': 1, 'warning': 2, 'danger': 3};
    var worst = 'normal';
    var worstScore = -1;
    for (final station in stations) {
      final score = severity[station.status] ?? 0;
      if (score > worstScore) {
        worstScore = score;
        worst = station.status ?? 'normal';
      }
    }
    return worst;
  }

  Widget _stationRow(BuildContext context, JpsStation station, AreaLocation pin) {
    final status = station.status ?? 'normal';
    final ink = switch (status) {
      'danger' => kCrimsonInk,
      'warning' || 'watch' => kAmberInk,
      _ => kEmeraldInk,
    };
    final distance = _distanceToPin(station, pin);
    final distanceLabel = _distanceLabel(distance);
    final level = station.currentLevelM;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(top: 4, right: 8),
            decoration: BoxDecoration(shape: BoxShape.circle, color: ink),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${station.stationName ?? station.stationCode}'
                  '${station.river != null ? ' · ${station.river}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: kSlateTitle,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (level != null) 'Water level ${level.toStringAsFixed(2)} m',
                    if (distanceLabel.isNotEmpty) distanceLabel,
                    if (station.state != null && station.state!.isNotEmpty)
                      station.state!,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: kSlateTimestamp,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
