import 'package:flutter/material.dart';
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

int _predictedDbm(
  MapTower tower,
  LatLng? reference,
  WeatherCondition weather,
) {
  if (reference == null) return -999;
  final distance = haversineMeters(
    reference.latitude,
    reference.longitude,
    tower.lat,
    tower.lon,
  );
  final freq = (tower.freqMhz ?? 1800).toDouble();
  return estimateRsrpDbm(distance, freq, weather: weather);
}

class InteractiveTowerMap extends StatelessWidget {
  final double centerLat;
  final double centerLon;
  final double initialZoom;
  final List<MapTower> towers;
  final LatLng? referencePoint;
  final LatLng? droppedPin;
  final List<List<double>>? routePoints;
  final double height;
  final bool fullScreen;
  final MapController? mapController;
  final void Function(LatLng point)? onMapTap;
  final WeatherCondition weather;

  const InteractiveTowerMap({
    super.key,
    required this.centerLat,
    required this.centerLon,
    required this.towers,
    this.initialZoom = 13,
    this.referencePoint,
    this.droppedPin,
    this.routePoints,
    this.height = 420,
    this.fullScreen = false,
    this.mapController,
    this.onMapTap,
    this.weather = WeatherCondition.clear,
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
          color: carrierColor(tower.carrier).withValues(alpha: 0.11),
          borderColor: carrierColor(tower.carrier).withValues(alpha: 0.42),
          borderStrokeWidth: 1.2,
        ),
    ];
    final route = routePoints;
    final map = FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: LatLng(centerLat, centerLon),
        initialZoom: initialZoom,
        minZoom: 5,
        maxZoom: 18,
        onTap: onMapTap == null ? null : (_, point) => onMapTap!(point),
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
            if (droppedPin != null) _droppedPinMarker(droppedPin!),
          ],
        ),
        if (!fullScreen)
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
        if (!fullScreen)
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
    );

    if (fullScreen) return map;

    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kGlassRadius),
        child: map,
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
      width: 28,
      height: 28,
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
            size: 14,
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
      width: 24,
      height: 24,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF2563EB).withValues(alpha: 0.25),
          border: Border.all(color: const Color(0xFF2563EB), width: 2),
        ),
        child: Center(
          child: Container(
            width: 9,
            height: 9,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF2563EB),
            ),
          ),
        ),
      ),
    );
  }

  Marker _droppedPinMarker(LatLng point) {
    return Marker(
      point: point,
      width: 44,
      height: 48,
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: kEmerald,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: kEmerald.withValues(alpha: 0.45),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.location_on_rounded,
              size: 18,
              color: Colors.white,
            ),
          ),
          Container(
            width: 3,
            height: 8,
            decoration: BoxDecoration(
              color: kEmeraldLight,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }

  void _showTowerSheet(BuildContext context, MapTower tower) {
    final scheme = Theme.of(context).colorScheme;
    final target = droppedPin ?? referencePoint;
    final dbm = _predictedDbm(tower, target, weather);
    final tier = tierForDbm(dbm);
    final mbps = dbm <= -999
        ? 0.0
        : estimateThroughputMbps(dbm, radio: tower.radio, weather: weather);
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
              'PREDICTED SIGNAL AT PIN (${weather.label.toUpperCase()})',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: tierColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tierColor.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  Icon(Icons.network_check_rounded, size: 22, color: tierColor),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dbm <= -999 ? 'Drop a pin first' : '$dbm dBm RSRP',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: tierColor,
                        ),
                      ),
                      if (dbm > -999)
                        Text(
                          '~${mbps.toStringAsFixed(1)} Mbps est. throughput',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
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
              'Okumura-Hata / COST-231 estimate at ${tower.freqMhz ?? 1800} MHz '
              'with ${weather.label.toLowerCase()} attenuation.',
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
          for (final carrier in majorCarriers)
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
