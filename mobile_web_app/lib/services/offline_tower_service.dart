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
import 'telemetry_service.dart';

typedef NearestTower = ({MapTower tower, double distanceM});

/// Standalone on-device tower database.
///
/// Copies the bundled `assets/data/mcc502_offline.db` into app storage on
/// first launch and then answers bounding-box spatial queries directly from
/// SQLite. No HTTP server is involved: the phone is the backend.
///
/// Carrier-filtered queries translate the carrier to its MNC set and filter
/// rows by `mnc IN (…)` inside SQLite *before* the row limit is applied, so
/// Maxis/CelcomDigi sites can never crowd out Yes, Unifi, and U Mobile
/// towers from the map. Unifi queries additionally widen to the domestic
/// MOCN roaming MNCs (502-13/502-19) when the nearest native 502-153 site
/// is more than 10 km away.
///
/// Newly observed registered serving cells (reported by TelephonyManager
/// via the telemetry MethodChannel) are saved into a writable
/// `discovered_towers` SQLite table and merged into every query, so sparse
/// carriers like Unifi, Yes, and U Mobile get mapped wherever the user
/// actually travels.
class OfflineTowerService {
  static const _assetPath = 'assets/data/mcc502_offline.db';
  static const _source = 'OpenCelliD MCC 502 (offline)';
  static const _discoveredSource = 'Discovered serving cell (this device)';

  static const _metersPerDegLat = 111320.0;
  static const _searchStartM = 2000.0;
  static const _searchMaxM = 400000.0;
  static const _maxFetchRows = 20000;
  static const _discoveredMaxRows = 2000;

  static final OfflineTowerService instance = OfflineTowerService._();

  OfflineTowerService._();

  Database? _db;
  Database? _discoveredDb;
  bool _discoveredUnavailable = false;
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
    final discovered = _discoveredDb;
    _db = null;
    _discoveredDb = null;
    _summary = null;
    await db?.close();
    await discovered?.close();
  }

  /// MNC filter for [carrier]; Unifi widens to MOCN roaming MNCs when
  /// requested (used when native 502-153 towers are >10 km away).
  static List<int> mncsFor(String carrier, {bool includeMocn = false}) {
    final mncs = [...mncsByCarrier[carrier] ?? const <int>[]];
    if (includeMocn && carrier == 'Unifi') {
      mncs.addAll(unifiMocnFallbackMncs);
    }
    return mncs;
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
    Future<List<Map<String, Object?>>> query(List<int>? filter) async {
      final where = StringBuffer(
        'lat BETWEEN ? AND ? AND lon BETWEEN ? AND ?',
      );
      final args = <Object>[minLat, maxLat, minLon, maxLon];
      if (filter != null && filter.isEmpty) {
        return const <Map<String, Object?>>[];
      }
      if (filter != null) {
        where.write(
          ' AND mnc IN (${List.filled(filter.length, '?').join(', ')})',
        );
        args.addAll(filter);
      }
      return db.query(
        'towers',
        where: where.toString(),
        whereArgs: args,
        orderBy: 'samples DESC',
        limit: limit + 1,
      );
    }

    var mncs = carrier == null ? null : mncsFor(carrier);
    var rows = await query(mncs);
    if (carrier == 'Unifi' && rows.length <= 1) {
      mncs = mncsFor('Unifi', includeMocn: true);
      rows = await query(mncs);
    }
    if (mncs != null) {
      rows = [...rows, ...await _discoveredRows(mncs: mncs)];
    }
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
      final nearest = await _nearestTowerForCarrier(lat, lon, carrier);
      if (nearest == null) continue;
      final rx = (txPowerDbm -
              pathLossDb(
                nearest.distanceM,
                (nearest.tower.freqMhz ?? 1800).toDouble(),
              ))
          .round();
      results.add(
        CarrierSignal(
          carrier: carrier,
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
    final ranked = await _rankedByDistance(
      lat,
      lon,
      mncs: carrier == null ? null : mncsFor(carrier),
    );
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

  /// Persist a live registered serving cell into the `discovered_towers`
  /// table. Returns true when a brand-new cell was observed (so callers can
  /// refresh the map); updates to already-known cells return false.
  Future<bool> recordDiscoveredCell(
    CellSample sample, {
    String? district,
    String? state,
  }) async {
    final mnc = sample.mnc;
    final lat = sample.lat;
    final lon = sample.lon;
    if (mnc == null || lat == null || lon == null) return false;
    final db = await _discoveredDatabase();
    if (db == null) return false;
    final cellKey = _cellKeyFor(sample);
    final existing = await db.query(
      'discovered_towers',
      where: 'cell_key = ?',
      whereArgs: [cellKey],
      limit: 1,
    );
    final values = {
      'cell_key': cellKey,
      'mcc': sample.mcc ?? 502,
      'mnc': mnc,
      'cell_id': sample.cellId,
      'pci': sample.pci,
      'network_type': sample.networkType,
      'lat': lat,
      'lon': lon,
      'dbm': sample.dbm,
      'district': district,
      'state': state,
      'observed_at': nowMytIso(),
    };
    if (existing.isEmpty) {
      await db.insert('discovered_towers', values);
      return true;
    }
    await db.update(
      'discovered_towers',
      values,
      where: 'cell_key = ?',
      whereArgs: [cellKey],
    );
    return false;
  }

  int _discoveredCount = 0;

  /// Number of discovered serving cells currently tracked on this device.
  int get discoveredTowerCount => _discoveredCount;

  Future<Database?> _discoveredDatabase() async {
    if (_discoveredUnavailable) return null;
    final existing = _discoveredDb;
    if (existing != null && existing.isOpen) return existing;
    try {
      final path = await discoveredDbTargetPath();
      final db = await openDatabase(
        path,
        version: 1,
        onCreate: (db, version) => db.execute('''
          CREATE TABLE discovered_towers (
            cell_key TEXT PRIMARY KEY,
            mcc INTEGER NOT NULL,
            mnc INTEGER NOT NULL,
            cell_id INTEGER,
            pci INTEGER,
            network_type TEXT,
            lat REAL NOT NULL,
            lon REAL NOT NULL,
            dbm INTEGER,
            district TEXT,
            state TEXT,
            observed_at TEXT NOT NULL
          )
        '''),
      );
      _discoveredDb = db;
      return db;
    } on Exception {
      // sqflite/path_provider are unavailable on this platform (e.g. host
      // tests or web); discovered-tower tracking silently degrades.
      _discoveredUnavailable = true;
      return null;
    }
  }

  String _cellKeyFor(CellSample sample) {
    final identity = sample.cellId ?? sample.pci;
    final coordKey =
        '${(sample.lat ?? 0).toStringAsFixed(3)},'
        '${(sample.lon ?? 0).toStringAsFixed(3)}';
    return '502-${sample.mnc}-${identity ?? coordKey}';
  }

  Future<NearestTower?> _nearestTowerForCarrier(
    double lat,
    double lon,
    String carrier,
  ) async {
    final native = await _nearestTower(
      lat,
      lon,
      mncs: mncsFor(carrier),
    );
    if (carrier != 'Unifi') return native;
    if (native != null && native.distanceM <= unifiMocnDistanceThresholdM) {
      return native;
    }
    final combined = await _nearestTower(
      lat,
      lon,
      mncs: mncsFor(carrier, includeMocn: true),
    );
    return combined ?? native;
  }

  Future<List<NearestTower>> _rankedByDistance(
    double lat,
    double lon, {
    List<int>? mncs,
  }) async {
    final db = await database();
    final discovered = mncs == null
        ? const <Map<String, Object?>>[]
        : await _discoveredRows(mncs: mncs);
    var radius = _searchStartM;
    while (radius <= _searchMaxM) {
      final rows = [
        ...await _queryTowerRows(
          db,
          lat,
          lon,
          radius,
          mncs: mncs,
          limit: _maxFetchRows,
        ),
        ...discovered,
      ];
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
    List<int>? mncs,
  }) async {
    final db = await database();
    final discovered = mncs == null
        ? const <Map<String, Object?>>[]
        : await _discoveredRows(mncs: mncs);
    var radius = _searchStartM;
    while (radius <= _searchMaxM) {
      final rows = [
        ...await _queryTowerRows(
          db,
          lat,
          lon,
          radius,
          mncs: mncs,
          limit: _maxFetchRows,
        ),
        ...discovered,
      ];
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

  Future<List<Map<String, Object?>>> _queryTowerRows(
    Database db,
    double lat,
    double lon,
    double radiusM, {
    List<int>? mncs,
    String? orderBy,
    int? limit,
  }) async {
    if (mncs != null && mncs.isEmpty) {
      return const <Map<String, Object?>>[];
    }
    final cosLat = math.max(0.01, math.cos(lat * math.pi / 180.0));
    final dLat = radiusM / _metersPerDegLat;
    final dLon = radiusM / (_metersPerDegLat * cosLat);
    final where = StringBuffer(
      'lat BETWEEN ? AND ? AND lon BETWEEN ? AND ?',
    );
    final args = <Object>[
      lat - dLat,
      lat + dLat,
      lon - dLon,
      lon + dLon,
    ];
    if (mncs != null) {
      where.write(' AND mnc IN (${List.filled(mncs.length, '?').join(', ')})');
      args.addAll(mncs);
    }
    return db.query(
      'towers',
      where: where.toString(),
      whereArgs: args,
      orderBy: orderBy,
      limit: limit,
    );
  }

  Future<List<Map<String, Object?>>> _discoveredRows({
    required List<int> mncs,
  }) async {
    final db = await _discoveredDatabase();
    if (db == null) return const <Map<String, Object?>>[];
    try {
      final rows = await db.query(
        'discovered_towers',
        where: 'mnc IN (${List.filled(mncs.length, '?').join(', ')})',
        whereArgs: [...mncs],
        limit: _discoveredMaxRows,
      );
      _discoveredCount = rows.length;
      return [for (final row in rows) _discoveredAsTowerRow(row)];
    } on Exception {
      return const <Map<String, Object?>>[];
    }
  }

  Map<String, Object?> _discoveredAsTowerRow(Map<String, Object?> row) {
    final mnc = (row['mnc'] as num?)?.toInt() ?? 0;
    final (radio, generation) = _radioFromNetworkType(
      row['network_type'] as String?,
    );
    final freq = freqByRadio[radio]?.round() ?? 1800;
    return {
      'mcc': (row['mcc'] as num?)?.toInt() ?? 502,
      'mnc': mnc,
      'carrier': carrierByMnc[mnc] ?? 'Unknown',
      'radio': radio,
      'generation': generation,
      'freq_mhz': freq,
      'lat': (row['lat'] as num?)?.toDouble() ?? 0.0,
      'lon': (row['lon'] as num?)?.toDouble() ?? 0.0,
      'district': row['district'],
      'state': row['state'],
      'area': null,
      'cell': (row['cell_id'] as num?)?.toInt(),
      'range_m': null,
      'samples': 0,
      'source': _discoveredSource,
    };
  }

  (String, String) _radioFromNetworkType(String? networkType) {
    return switch (networkType) {
      '5G NR' => ('NR', '5G'),
      '4G LTE' => ('LTE', '4G'),
      '3G UMTS' => ('UMTS', '3G'),
      '2G GSM' => ('GSM', '2G'),
      _ => ('LTE', '4G'),
    };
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
      source: row['source'] as String? ?? _source,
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
