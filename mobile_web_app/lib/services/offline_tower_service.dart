import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart'
    show MissingPluginException, rootBundle;
import 'package:sqflite/sqflite.dart';

import '../core/constants.dart';
import '../core/propagation.dart';
import '../core/time.dart';
import '../models/models.dart';
import 'api_exception.dart';
import 'direct_jps_service.dart';
import 'offline_db_file.dart';

typedef NearestTower = ({MapTower tower, double distanceM});

/// Standalone on-device tower database.
///
/// Copies the bundled `assets/data/mcc502_offline.db` into app storage on
/// first launch and then answers bounding-box spatial queries directly from
/// SQLite. No HTTP server is involved: the phone is the backend.
class OfflineTowerService {
  static const _assetPath = 'assets/data/mcc502_offline.db';
  static const _source = 'OpenCelliD MCC 502 (offline)';

  static const _metersPerDegLat = 111320.0;
  static const _searchStartM = 2000.0;
  static const _searchMaxM = 400000.0;
  static const _maxFetchRows = 20000;

  static final OfflineTowerService instance = OfflineTowerService._();

  OfflineTowerService._();

  Database? _db;
  DatasetSummary? _summary;

  Future<Database> database() async {
    final existing = _db;
    if (existing != null && existing.isOpen) return existing;
    try {
      final bytes = await rootBundle.load(_assetPath);
      await ensureOfflineDbCopied(bytes);
      final path = await offlineDbTargetPath();
      _db = await openDatabase(path, readOnly: true, singleInstance: true);
      return _db!;
    } on MissingPluginException {
      throw const ApiException(
        'offline tower database is unavailable on this platform',
      );
    } on UnsupportedError catch (e) {
      throw ApiException('offline tower database unavailable: $e');
    } on Exception catch (e) {
      throw ApiException('offline tower database failed to open: $e');
    }
  }

  Future<void> reset() async {
    final db = _db;
    _db = null;
    _summary = null;
    await db?.close();
  }

  Future<TowerBboxResult> towersBBox(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon, {
    int limit = 300,
    String? carrier,
  }) async {
    final db = await database();
    final rows = await db.query(
      'towers',
      where: _bboxWhere(carrier),
      whereArgs: [
        minLat,
        maxLat,
        minLon,
        maxLon,
        if (carrier != null) carrier,
      ],
      orderBy: 'samples DESC',
      limit: limit + 1,
    );
    final truncated = rows.length > limit;
    final towers = [for (final row in rows.take(limit)) _mapTower(row)];
    return TowerBboxResult(
      count: towers.length,
      truncated: truncated,
      carrierCounts: _carrierCounts(towers),
      source: _source,
      towers: towers,
    );
  }

  Future<List<CarrierSignal>> signalCheck(double lat, double lon) async {
    final results = <CarrierSignal>[];
    for (final carrier in majorCarriers) {
      final nearest = await _nearestTower(lat, lon, carrier: carrier);
      if (nearest == null) continue;
      final rx = (txPowerDbm -
              pathLossDb(
                nearest.distanceM,
                (nearest.tower.freqMhz ?? 1800).toDouble(),
              ))
          .round();
      results.add(
        CarrierSignal(
          carrier: nearest.tower.carrier,
          mnc: nearest.tower.mnc,
          distanceM: nearest.distanceM,
          estimatedRxDbm: rx,
          tier: tierForDbm(rx),
          servingDistrict: nearest.tower.district,
          state: nearest.tower.state,
          radio: nearest.tower.radio,
        ),
      );
    }
    results.sort((a, b) => b.estimatedRxDbm.compareTo(a.estimatedRxDbm));
    return results;
  }

  Future<List<NearbyTower>> nearbyTowers(
    double lat,
    double lon, {
    int limit = 3,
    String? carrier,
  }) async {
    final ranked = await _rankedByDistance(lat, lon, carrier: carrier);
    return [
      for (final entry in ranked.take(limit))
        NearbyTower(
          carrier: entry.tower.carrier,
          mnc: entry.tower.mnc,
          radio: entry.tower.radio,
          siteName: null,
          district: entry.tower.district,
          state: entry.tower.state,
          distanceM: entry.distanceM,
        ),
    ];
  }

  Future<RouteCheckResult> routeCheck(
    List<List<double>> waypoints, {
    int samplesPerLeg = 5,
  }) async {
    final segments = <RouteSegment>[];
    for (var i = 0; i + 1 < waypoints.length; i++) {
      final a = waypoints[i];
      final b = waypoints[i + 1];
      final samples = <RouteSample>[];
      for (var s = 0; s <= samplesPerLeg; s++) {
        final frac = s / samplesPerLeg;
        final lat = a[0] + (b[0] - a[0]) * frac;
        final lon = a[1] + (b[1] - a[1]) * frac;
        final ranked = await signalCheck(lat, lon);
        final best = ranked.isNotEmpty ? ranked.first : null;
        final nearest = await _nearestTower(lat, lon);
        samples.add(
          RouteSample(
            lat: _round5(lat),
            lon: _round5(lon),
            state: nearest?.tower.state ?? 'Unknown',
            district: nearest?.tower.district ?? 'Unknown',
            bestCarrier: best?.carrier,
            estimatedRxDbm: best?.estimatedRxDbm,
            tier: best?.tier ?? 'Dead Zone',
            distanceM: best?.distanceM,
          ),
        );
      }
      segments.add(
        RouteSegment(
          start: [a[0], a[1]],
          end: [b[0], b[1]],
          samples: samples,
          hasDeadZone: samples.any((s) => s.tier == 'Dead Zone'),
          weakestTier: _weakestTier(samples),
        ),
      );
    }
    return RouteCheckResult(
      segments: segments,
      floodWarnings: DirectJpsService.instance.liveFloodWarnings(),
      hasDeadZone: segments.any((s) => s.hasDeadZone),
      checkedAt: nowMytIso(),
    );
  }

  Future<DatasetSummary> datasetSummary() async {
    final cached = _summary;
    if (cached != null) return cached;
    final db = await database();
    final rows = await db.query(
      'meta',
      where: 'key = ?',
      whereArgs: const ['summary'],
    );
    if (rows.isEmpty) {
      throw const ApiException('offline dataset summary missing');
    }
    final payload =
        jsonDecode(rows.first['value'] as String) as Map<String, dynamic>;
    final summary = DatasetSummary(
      dataSource: 'opencellid_mcc502_offline',
      dbAvailable: true,
      dataset: payload['dataset'] as String? ?? '',
      totalTowers: payload['total_towers'] as int? ?? 0,
      carrierCounts: {
        for (final e in (payload['carrier_counts'] as Map? ?? {}).entries)
          e.key.toString(): (e.value as num).toInt(),
      },
      generatedAt: payload['generated_at'] as String?,
    );
    _summary = summary;
    return summary;
  }

  Future<List<NearestTower>> _rankedByDistance(
    double lat,
    double lon, {
    String? carrier,
  }) async {
    final db = await database();
    var radius = _searchStartM;
    while (radius <= _searchMaxM) {
      final rows = await db.query(
        'towers',
        where: _bboxWhere(carrier),
        whereArgs: _bboxFor(lat, lon, radius, carrier),
        limit: _maxFetchRows,
      );
      if (rows.isEmpty) {
        radius *= 4;
        continue;
      }
      final ranked = <NearestTower>[
        for (final row in rows)
          (
            tower: _mapTower(row),
            distanceM: _distanceTo(lat, lon, row),
          ),
      ]..sort((x, y) => x.distanceM.compareTo(y.distanceM));
      return ranked;
    }
    return const <NearestTower>[];
  }

  Future<NearestTower?> _nearestTower(
    double lat,
    double lon, {
    String? carrier,
  }) async {
    final db = await database();
    var radius = _searchStartM;
    while (radius <= _searchMaxM) {
      final rows = await db.query(
        'towers',
        where: _bboxWhere(carrier),
        whereArgs: _bboxFor(lat, lon, radius, carrier),
        limit: _maxFetchRows,
      );
      if (rows.isEmpty) {
        radius *= 4;
        continue;
      }
      Map<String, Object?>? bestRow;
      var bestDistance = double.infinity;
      for (final row in rows) {
        final d = _distanceTo(lat, lon, row);
        if (d < bestDistance) {
          bestDistance = d;
          bestRow = row;
        }
      }
      if (bestRow == null) return null;
      if (bestDistance <= radius) {
        return (tower: _mapTower(bestRow), distanceM: bestDistance);
      }
      radius = bestDistance;
    }
    return null;
  }

  String _bboxWhere([String? carrier]) {
    final where =
        'lat BETWEEN ? AND ? AND lon BETWEEN ? AND ?'
        '${carrier == null ? '' : ' AND carrier = ?'}';
    return where;
  }

  List<Object> _bboxFor(double lat, double lon, double radiusM,
      [String? carrier]) {
    final cosLat = math.max(0.01, math.cos(lat * math.pi / 180.0));
    final dLat = radiusM / _metersPerDegLat;
    final dLon = radiusM / (_metersPerDegLat * cosLat);
    return [
      lat - dLat,
      lat + dLat,
      lon - dLon,
      lon + dLon,
      if (carrier != null) carrier,
    ];
  }

  double _distanceTo(double lat, double lon, Map<String, Object?> row) {
    return haversineMeters(
      lat,
      lon,
      (row['lat'] as num).toDouble(),
      (row['lon'] as num).toDouble(),
    );
  }

  MapTower _mapTower(Map<String, Object?> row) {
    final freq = (row['freq_mhz'] as num?)?.toInt() ?? 1800;
    return MapTower(
      mcc: (row['mcc'] as num?)?.toInt() ?? 502,
      mnc: (row['mnc'] as num).toInt(),
      carrier: row['carrier'] as String? ?? 'Unknown',
      radio: row['radio'] as String? ?? 'LTE',
      generation: row['generation'] as String? ?? '4G',
      band: '$freq MHz',
      lat: (row['lat'] as num).toDouble(),
      lon: (row['lon'] as num).toDouble(),
      district: row['district'] as String?,
      state: row['state'] as String?,
      lac: (row['area'] as num?)?.toInt(),
      cid: (row['cell'] as num?)?.toInt(),
      freqMhz: freq,
      rangeM: (row['range_m'] as num?)?.toInt(),
      source: _source,
    );
  }
}

Map<String, int> _carrierCounts(List<MapTower> towers) {
  final counts = <String, int>{};
  for (final t in towers) {
    counts[t.carrier] = (counts[t.carrier] ?? 0) + 1;
  }
  return counts;
}

String _weakestTier(List<RouteSample> samples) {
  const order = {'Strong': 2, 'Fair': 1, 'Dead Zone': 0};
  var weakest = 'Dead Zone';
  var weakestScore = -1;
  for (final s in samples) {
    final score = order[s.tier] ?? 0;
    if (score > weakestScore) {
      weakestScore = score;
      weakest = s.tier;
    }
  }
  return weakest;
}

double _round5(double value) => (value * 100000).roundToDouble() / 100000;
