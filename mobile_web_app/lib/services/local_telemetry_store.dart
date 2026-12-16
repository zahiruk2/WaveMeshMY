import 'package:sqflite/sqflite.dart';

import '../core/constants.dart';
import '../core/time.dart';
import '../models/models.dart';
import 'telemetry_service.dart';

/// On-device telemetry log backed by `sqflite`.
///
/// Mobile builds persist modem readings into a local `telemetry_logs` table
/// so "Log reading" works fully offline: no backend URL is contacted and the
/// "Recent readings across Malaysia" list is served from this device's own
/// history.
class LocalTelemetryStore {
  static const _databaseName = 'wavemesh_telemetry.db';
  static const _tableName = 'telemetry_logs';

  static final LocalTelemetryStore instance = LocalTelemetryStore._();

  LocalTelemetryStore._();

  Database? _db;

  Future<Database> _database() async {
    final existing = _db;
    if (existing != null && existing.isOpen) return existing;
    try {
      final db = await openDatabase(
        _databaseName,
        version: 1,
        onCreate: (db, version) => db.execute('''
          CREATE TABLE $_tableName (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            mcc INTEGER,
            mnc INTEGER,
            carrier TEXT,
            network_type TEXT,
            signal_dbm INTEGER,
            lat REAL,
            lon REAL,
            simulated INTEGER NOT NULL DEFAULT 0,
            device_label TEXT,
            recorded_at TEXT NOT NULL
          )
        '''),
      );
      _db = db;
      return db;
    } on StateError {
      // sqflite's platform factory is not registered outside real devices
      // (e.g. `flutter test` on the host VM); degrade instead of crashing.
      throw const LocalTelemetryUnavailableException(
        'local telemetry storage is unavailable on this platform',
      );
    } on Exception catch (e) {
      throw LocalTelemetryUnavailableException('local telemetry store: $e');
    }
  }

  Future<void> log(CellSample sample, {String? deviceLabel}) async {
    final db = await _database();
    await db.insert(
      _tableName,
      {
        'mcc': sample.mcc ?? 502,
        'mnc': sample.mnc,
        'carrier': _carrierLabel(sample),
        'network_type': sample.networkType,
        'signal_dbm': sample.dbm,
        'lat': sample.lat,
        'lon': sample.lon,
        'simulated': sample.simulated ? 1 : 0,
        'device_label': deviceLabel,
        'recorded_at': nowMytIso(),
      },
    );
  }

  Future<List<TelemetryEntry>> recent({int limit = 20}) async {
    final db = await _database();
    final rows = await db.query(
      _tableName,
      orderBy: 'id DESC',
      limit: limit,
    );
    return [for (final row in rows) _mapEntry(row)];
  }

  /// On-device RSRP history for the trailing 24 hours, oldest first.
  Future<List<TelemetryEntry>> last24h() async {
    final db = await _database();
    final cutoff = toMytIso(
      DateTime.now().toUtc().subtract(const Duration(hours: 24)),
    );
    final rows = await db.query(
      _tableName,
      where: 'recorded_at >= ?',
      whereArgs: [cutoff],
      orderBy: 'recorded_at ASC',
    );
    return [for (final row in rows) _mapEntry(row)];
  }

  /// Delete on-device history older than 24 hours; safe to call regularly.
  Future<void> pruneOlderThan24h() async {
    try {
      final db = await _database();
      final cutoff = toMytIso(
        DateTime.now().toUtc().subtract(const Duration(hours: 24)),
      );
      await db.delete(
        _tableName,
        where: 'recorded_at < ?',
        whereArgs: [cutoff],
      );
    } on Exception {
      // Pruning is best-effort; never surface storage errors to the UI.
    }
  }

  TelemetryEntry _mapEntry(Map<String, Object?> row) {
    return TelemetryEntry(
      id: row['id'] as int?,
      mcc: row['mcc'] as int?,
      mnc: row['mnc'] as int?,
      carrier: row['carrier'] as String?,
      networkType: row['network_type'] as String?,
      signalDbm: row['signal_dbm'] as int?,
      lat: (row['lat'] as num?)?.toDouble(),
      lon: (row['lon'] as num?)?.toDouble(),
      simulated: (row['simulated'] as int? ?? 0) == 1,
      deviceLabel: row['device_label'] as String?,
      recordedAt: row['recorded_at'] as String?,
    );
  }

  String? _carrierLabel(CellSample sample) {
    final mnc = sample.mnc;
    if (mnc == null) return sample.operatorName;
    return carrierByMnc[mnc] ?? sample.operatorName;
  }
}

class LocalTelemetryUnavailableException implements Exception {
  final String message;

  const LocalTelemetryUnavailableException(this.message);

  @override
  String toString() => message;
}
