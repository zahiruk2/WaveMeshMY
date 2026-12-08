import 'package:flutter/material.dart';

class AppConfig {
  static const backendUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: 'http://localhost:8000',
  );
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );
  static const bool supabaseEnabled =
      supabaseUrl != '' && supabaseAnonKey != '';
}

const carrierByMnc = <int, String>{
  12: 'Maxis',
  17: 'Maxis',
  19: 'CelcomDigi',
  16: 'CelcomDigi',
  10: 'CelcomDigi',
  18: 'U Mobile',
  153: 'Unifi',
  11: 'Unifi',
  152: 'Yes',
};

const carrierColors = <String, Color>{
  'Maxis': Color(0xFF10B981),
  'CelcomDigi': Color(0xFF3B82F6),
  'U Mobile': Color(0xFFF97316),
  'Unifi': Color(0xFFEF4444),
  'Yes': Color(0xFF06B6D4),
};

Color carrierColor(String carrier) =>
    carrierColors[carrier] ?? const Color(0xFF9FB2C8);

class PresetLocation {
  final String name;
  final double lat;
  final double lon;

  const PresetLocation(this.name, this.lat, this.lon);
}

const presetLocations = [
  PresetLocation('Putrajaya', 2.9184, 101.6798),
  PresetLocation('Skudai, JB', 1.5344, 103.6593),
  PresetLocation('Johor Bahru', 1.4927, 103.7414),
  PresetLocation('Kuala Lumpur', 3.1390, 101.6869),
  PresetLocation('Kota Bharu', 6.1180, 102.2380),
  PresetLocation('Kuantan', 3.8166, 103.3260),
  PresetLocation('Kuala Terengganu', 5.3290, 103.1370),
  PresetLocation('Penang', 5.4140, 100.3290),
  PresetLocation('Kuching', 1.5600, 110.3450),
  PresetLocation('Kota Kinabalu', 5.9800, 116.0720),
];

class PresetRoute {
  final String name;
  final List<PresetLocation> stops;

  const PresetRoute(this.name, this.stops);
}

const presetRoutes = [
  PresetRoute('KL → Skudai (North-South Expressway)', [
    PresetLocation('Kuala Lumpur', 3.1390, 101.6869),
    PresetLocation('Melaka (Ayer Keroh)', 2.2846, 102.3210),
    PresetLocation('Skudai, JB', 1.5344, 103.6593),
  ]),
  PresetRoute('Putrajaya → Johor Bahru (coastal)', [
    PresetLocation('Putrajaya', 2.9184, 101.6798),
    PresetLocation('Melaka (Alor Gajah)', 2.3800, 102.2000),
    PresetLocation('Johor Bahru', 1.4927, 103.7414),
  ]),
];

class SignalBars {
  static int fromDbm(int dbm) {
    if (dbm >= -75) return 5;
    if (dbm >= -85) return 4;
    if (dbm >= -95) return 3;
    if (dbm >= -105) return 2;
    if (dbm >= -115) return 1;
    return 0;
  }

  static String labelFor(int bars) => switch (bars) {
        5 => 'Excellent',
        4 => 'Very good',
        3 => 'Good',
        2 => 'Fair',
        1 => 'Weak',
        _ => 'No signal',
      };
}
