import 'package:flutter/material.dart';

class AppConfig {
  static const backendUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: 'http://localhost:8000',
  );
}

const majorCarriers = [
  'Maxis',
  'CelcomDigi',
  'U Mobile',
  'Unifi',
  'Yes',
];

const carrierByMnc = <int, String>{
  12: 'Maxis',
  17: 'Maxis',
  13: 'CelcomDigi',
  19: 'CelcomDigi',
  16: 'CelcomDigi',
  10: 'CelcomDigi',
  18: 'U Mobile',
  153: 'Unifi',
  11: 'Unifi',
  152: 'Yes',
};

/// MNCs owned by each carrier, derived from [carrierByMnc] so the mapping
/// never drifts. Used to filter SQLite tower queries by the selected
/// carrier before row limits are applied.
final Map<String, List<int>> mncsByCarrier = {
  for (final carrier in majorCarriers)
    carrier: [
      for (final entry in carrierByMnc.entries)
        if (entry.value == carrier) entry.key,
    ],
};

/// Unifi domestic MOCN roaming: a Unifi (MNC 153) SIM registers on
/// CelcomDigi RAN (502-13 / 502-19) when native Unifi towers are far away.
/// Tower queries for Unifi widen to these MNCs when the nearest native
/// 502-153 / 502-11 site is more than 10 km from the user.
const unifiMocnFallbackMncs = [13, 19];

const unifiNativeMnc = 153;
const unifiMocnDistanceThresholdM = 10000.0;

const carrierColors = <String, Color>{
  'Maxis': Color(0xFF10B981),
  'CelcomDigi': Color(0xFF2563EB),
  'U Mobile': Color(0xFFEA580C),
  'Unifi': Color(0xFF7C3AED),
  'Yes': Color(0xFFC026D3),
  'Other MY Carrier': Color(0xFF5B6B7F),
};

const carrierLegendOrder = [
  'Maxis',
  'CelcomDigi',
  'U Mobile',
  'Unifi',
  'Yes',
  'Other MY Carrier',
];

Color carrierColor(String carrier) =>
    carrierColors[carrier] ?? const Color(0xFF5B6B7F);

class AreaLocation {
  final String district;
  final String state;
  final double lat;
  final double lon;

  const AreaLocation(this.district, this.state, this.lat, this.lon);

  String get label => district == state ? district : '$district, $state';
}

const fallbackLocation = AreaLocation('Skudai', 'Johor', 1.5344, 103.6593);

const areaLocations = [
  AreaLocation('Kuala Lumpur', 'Kuala Lumpur', 3.1390, 101.6869),
  AreaLocation('Putrajaya', 'Putrajaya', 2.9184, 101.6798),
  AreaLocation('Shah Alam', 'Selangor', 3.0730, 101.5180),
  AreaLocation('Sepang', 'Selangor', 2.7450, 101.7100),
  AreaLocation('Seremban', 'Negeri Sembilan', 2.7297, 101.9384),
  AreaLocation('Nilai', 'Negeri Sembilan', 2.8000, 101.7984),
  AreaLocation('Ayer Keroh', 'Melaka', 2.2846, 102.3210),
  AreaLocation('Alor Gajah', 'Melaka', 2.3833, 102.2077),
  AreaLocation('Muar', 'Johor', 2.0500, 102.5700),
  AreaLocation('Kulai', 'Johor', 1.6634, 103.5902),
  AreaLocation('Johor Bahru', 'Johor', 1.4927, 103.7414),
  AreaLocation('Skudai', 'Johor', 1.5344, 103.6593),
  AreaLocation('Ipoh', 'Perak', 4.5975, 101.0901),
  AreaLocation('Penang', 'Pulau Pinang', 5.4140, 100.3290),
  AreaLocation('Kuantan', 'Pahang', 3.8166, 103.3260),
  AreaLocation('Kuala Terengganu', 'Terengganu', 5.3290, 103.1370),
  AreaLocation('Kota Bharu', 'Kelantan', 6.1180, 102.2380),
  AreaLocation('Kuching', 'Sarawak', 1.5600, 110.3450),
  AreaLocation('Kota Kinabalu', 'Sabah', 5.9800, 116.0720),
];

class RouteStop {
  final String name;
  final double lat;
  final double lon;

  const RouteStop(this.name, this.lat, this.lon);
}

class PresetRoute {
  final String name;
  final String shortLabel;
  final List<RouteStop> stops;

  const PresetRoute(this.name, this.shortLabel, this.stops);
}

const presetRoutes = [
  PresetRoute('KL → Skudai (North–South Expressway)', 'KL → Skudai', [
    RouteStop('KL Sentral', 3.1343, 101.6865),
    RouteStop('Putrajaya', 2.9184, 101.6798),
    RouteStop('Seremban', 2.7297, 101.9384),
    RouteStop('Ayer Keroh R&R', 2.2846, 102.3210),
    RouteStop('Pagoh R&R', 2.1467, 102.7719),
    RouteStop('Kulai', 1.6634, 103.5902),
    RouteStop('UTM Skudai', 1.5600, 103.6365),
  ]),
  PresetRoute('Putrajaya → Johor Bahru (coastal)', 'Putrajaya → JB', [
    RouteStop('Putrajaya', 2.9184, 101.6798),
    RouteStop('Alor Gajah', 2.3833, 102.2077),
    RouteStop('Johor Bahru', 1.4927, 103.7414),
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
