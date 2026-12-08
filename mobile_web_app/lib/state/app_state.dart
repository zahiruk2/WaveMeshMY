import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/constants.dart';
import '../services/api_service.dart';

enum AppRole { guest, consumer, admin }

class AppState extends ChangeNotifier {
  bool get supabaseEnabled => AppConfig.supabaseEnabled;

  String? email;
  AppRole role = AppRole.guest;
  bool busy = false;

  Future<void> init() async {
    if (!supabaseEnabled) return;
    final client = Supabase.instance.client;
    client.auth.onAuthStateChange.listen((data) {
      _syncSession(data.session);
    });
    await _syncSession(client.auth.currentSession);
  }

  Future<void> _syncSession(Session? session) async {
    if (session == null) {
      email = null;
      role = AppRole.guest;
      ApiService.adminToken = null;
      notifyListeners();
      return;
    }
    email = session.user.email;
    role = await _fetchRole(session.user.id);
    notifyListeners();
  }

  Future<AppRole> _fetchRole(String userId) async {
    try {
      final data = await Supabase.instance.client
          .from('profiles')
          .select('role')
          .eq('id', userId);
      for (final row in data) {
        if (row['role'] == 'admin') return AppRole.admin;
      }
    } catch (_) {}
    return AppRole.consumer;
  }

  Future<String?> signIn(String email, String password) async {
    busy = true;
    notifyListeners();
    try {
      await Supabase.instance.client.auth
          .signInWithPassword(email: email, password: password);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<String?> signInLocalAdmin(String email, String token) async {
    busy = true;
    notifyListeners();
    try {
      final ok = await ApiService.validateAdminToken(token);
      if (!ok) {
        return 'Admin token rejected by the backend. Is the backend running?';
      }
      this.email = email;
      role = AppRole.admin;
      notifyListeners();
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    if (supabaseEnabled) {
      await Supabase.instance.client.auth.signOut();
    }
    ApiService.adminToken = null;
    email = null;
    role = AppRole.guest;
    notifyListeners();
  }

  void enterDemoConsumer() {
    email = null;
    role = AppRole.consumer;
    notifyListeners();
  }
}
