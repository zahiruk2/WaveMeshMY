import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/constants.dart';
import '../core/propagation.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'carrier_pill.dart';
import 'glass.dart';
import 'source_pill.dart';

const _osmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

double _haversineM(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0;
  final dLat = _rad(lat2 - lat1);
  final dLon = _rad(lon2 - lon1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_rad(lat1)) * math.cos(_rad(lat2)) * math.sin(dLon / 2) * math.sin(dLon / 2);
  return 2 * r * math.asin(math.sqrt(a));
}

double _rad(double deg) => deg * math.pi / 180.0;

int _predictedDbm(MapTower tower, LatLng? reference) {
  if (reference == null) return -999;
  final distance =
      _haversineM(reference.latitude, reference.longitude, tower.lat, tower.lon);
  final freq = (tower.freqMhz ?? 1800).toDouble();
  return (txPowerDbm - pathLossDb(distance, freq)).round();
}

class InteractiveTowerMap extends StatelessWidget {
  final double centerLat;
  final double centerLon;
  final double initialZoom;
  final List<MapTower> towers;
  final LatLng? referencePoint;
  final List<List<double>>? routePoints;
  final double height;

  const InteractiveTowerMap({
    super.key,
    required this.centerLat,
    required this.centerLon,
    required this.towers,
    this.initialZoom = 13,
    this.referencePoint,
    this.routePoints,
    this.height = 420,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final circles = [
      for (final tower in towers)
        CircleMarker(
          point: LatLng(tower.lat, tower.lon),
          radius: _coverageRadiusM(tower),
          useRadiusInMeter: true,
          color: carrierColor(tower.carrier).withValues(alpha: 0.10),
          borderColor: carrierColor(tower.carrier).withValues(alpha: 0.35),
          borderStrokeWidth: 1,
        ),
    ];
    final route = routePoints;
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kGlassRadius),
        child: Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: LatLng(centerLat, centerLon),
                initialZoom: initialZoom,
                minZoom: 5,
                maxZoom: 18,
              ),
              children: [
                TileLayer(
                  urlTemplate: _osmTileUrl,
                  userAgentPackageName: 'my.wavemesh.wavemesh_my',
                ),
                if (route != null && route.length > 1)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [
                          for (final p in route) LatLng(p[0], p[1]),
                        ],
                        strokeWidth: 4,
                        color: kEmerald.withValues(alpha: 0.85),
                      ),
                    ],
                  ),
                CircleLayer(circles: circles),
                MarkerLayer(
                  markers: [
                    for (final tower in towers) _towerPin(context, tower),
                    if (route != null && route.isNotEmpty) ...[
                      _routePin(route.first, Icons.flag_rounded),
                      _routePin(route.last, Icons.sports_score_rounded),
                    ],
                    if (referencePoint != null) _userPin(referencePoint!),
                  ],
                ),
                Positioned(
                  left: 8,
                  bottom: 22,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '© OpenStreetMap contributors',
                        style: TextStyle(fontSize: 9, color: Color(0xFF475569)),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: scheme.outline.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        '${towers.length} towers',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  double _coverageRadiusM(MapTower tower) {
    final range = tower.rangeM;
    if (range != null && range > 100) return range.toDouble();
    return 800.0;
  }

  Marker _towerPin(BuildContext context, MapTower tower) {
    final color = carrierColor(tower.carrier);
    return Marker(
      point: LatLng(tower.lat, tower.lon),
      width: 26,
      height: 26,
      child: GestureDetector(
        onTap: () => _showTowerSheet(context, tower),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(
            Icons.cell_tower_rounded,
            size: 13,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Marker _routePin(List<double> point, IconData icon) {
    return Marker(
      point: LatLng(point[0], point[1]),
      width: 26,
      height: 26,
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: kEmerald,
        ),
        child: Icon(icon, size: 14, color: Colors.white),
      ),
    );
  }

  Marker _userPin(LatLng point) {
    return Marker(
      point: point,
      width: 26,
      height: 26,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF2563EB).withValues(alpha: 0.25),
          border: Border.all(color: const Color(0xFF2563EB), width: 2),
        ),
        child: Center(
          child: Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF2563EB),
            ),
          ),
        ),
      ),
    );
  }

  void _showTowerSheet(BuildContext context, MapTower tower) {
    final scheme = Theme.of(context).colorScheme;
    final dbm = _predictedDbm(tower, referencePoint);
    final tier = tierForDbm(dbm);
    final tierColor = switch (tier) {
      'Strong' => kEmeraldLight,
      'Fair' => kAmber,
      _ => kCrimson,
    };
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${tower.carrier} cell',
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                ),
                CarrierPill(carrier: tower.carrier),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              tower.locationLabel,
              style: Theme.of(sheetContext).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            const SourcePill(source: 'OpenCelliD MCC 502'),
            const SizedBox(height: 16),
            _sheetRow(sheetContext, 'Radio', '${tower.generation} ${tower.radio}'),
            _sheetRow(sheetContext, 'Band', tower.band.isEmpty ? '—' : tower.band),
            _sheetRow(
              sheetContext,
              'LAC / CID',
              '${tower.lac ?? '—'} / ${tower.cid ?? '—'}',
            ),
            _sheetRow(sheetContext, 'MCC / MNC', '${tower.mcc} / ${tower.mnc}'),
            _sheetRow(
              sheetContext,
              'Coverage radius',
              '${_coverageRadiusM(tower).round()} m',
            ),
            const SizedBox(height: 16),
            Text(
              'PREDICTED SIGNAL AT ${referencePoint == null ? 'VIEWPORT' : 'YOUR LOCATION'}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: tierColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tierColor.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  Icon(Icons.network_check_rounded, size: 20, color: tierColor),
                  const SizedBox(width: 10),
                  Text(
                    dbm <= -999 ? 'Tap a location first' : '$dbm dBm',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: tierColor,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    dbm <= -999 ? '' : tier,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: tierColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Okumura-Hata / COST-231 estimate at ${tower.freqMhz ?? 1800} MHz. '
              'Cell geometry from OpenCelliD MCC 502 crowd data.',
              style: Theme.of(sheetContext).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetRow(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class MapLegend extends StatelessWidget {
  const MapLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        children: [
          for (final carrier in const [
            'Maxis',
            'CelcomDigi',
            'U Mobile',
            'Unifi',
            'Yes',
          ])
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: carrierColor(carrier),
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  carrier,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
