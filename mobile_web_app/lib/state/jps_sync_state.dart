import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../services/direct_jps_service.dart';

/// Shared live JPS Public InfoBanjir sync state.
///
/// The map pin's (lat, lon) is forwarded to the sync so DirectJpsService can
/// target the correct state page and sort nearby stations by distance; a new
/// sync is triggered whenever the pin moves into a different state.
class JpsSyncState extends ChangeNotifier {
  JpsSyncResult? _last;
  bool _syncing = false;
  String? _error;
  String? _areaKey;
  bool _disposed = false;

  JpsSyncResult? get last => _last;

  bool get syncing => _syncing;

  String? get error => _error;

  String get status => _last?.status ?? 'unavailable';

  String get dataSource => _last?.dataSource ?? 'unavailable';

  String? get lastUpdated => _last?.lastUpdated;

  String? get unavailableReason => _last?.unavailableReason ?? _error;

  bool get isLive => _last?.isLive ?? false;

  bool get isUnavailable => !isLive;

  Future<void> ensureSynced({double? lat, double? lon}) async {
    final areaKey = _areaKeyFor(lat, lon);
    if (_last != null && areaKey == _areaKey) return;
    if (_syncing && areaKey == _areaKey) return;
    await refresh(force: false, lat: lat, lon: lon);
  }

  Future<void> refresh({
    bool force = false,
    double? lat,
    double? lon,
  }) async {
    if (_syncing) return;
    _syncing = true;
    _error = null;
    _areaKey = _areaKeyFor(lat, lon);
    _notifyListeners();
    try {
      _last = await ApiService.jpsSync(force: force, lat: lat, lon: lon);
    } on Exception catch (e) {
      _error = e.toString();
    } finally {
      _syncing = false;
      _notifyListeners();
    }
  }

  String? _areaKeyFor(double? lat, double? lon) {
    if (lat == null || lon == null) return null;
    return stateCodeForPoint(lat, lon);
  }

  void _notifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
