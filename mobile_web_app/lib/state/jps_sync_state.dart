import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../services/api_service.dart';

/// Shared live JPS Public InfoBanjir sync state.
class JpsSyncState extends ChangeNotifier {
  JpsSyncResult? _last;
  bool _syncing = false;
  String? _error;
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

  Future<void> ensureSynced() async {
    if (_last != null || _syncing) return;
    await refresh(force: false);
  }

  Future<void> refresh({bool force = false}) async {
    if (_syncing) return;
    _syncing = true;
    _error = null;
    _notifyListeners();
    try {
      _last = await ApiService.jpsSync(force: force);
    } on Exception catch (e) {
      _error = e.toString();
    } finally {
      _syncing = false;
      _notifyListeners();
    }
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
