import 'dart:async';
import 'dart:convert';

import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../core/time.dart';
import '../models/models.dart';

/// Malaysian state codes used by the JPS Public InfoBanjir portal.
const stateCodeNames = <String, String>{
  'JHR': 'Johor',
  'KDH': 'Kedah',
  'KEL': 'Kelantan',
  'MLK': 'Melaka',
  'NSN': 'Negeri Sembilan',
  'PHG': 'Pahang',
  'PRK': 'Perak',
  'PLS': 'Perlis',
  'PNG': 'Pulau Pinang',
  'SAB': 'Sabah',
  'SEL': 'Selangor',
  'SRK': 'Sarawak',
  'TRG': 'Terengganu',
  'WLP': 'Kuala Lumpur',
  'PTJ': 'Putrajaya',
};

/// Map a map pin to the JPS state code covering that point.
///
/// The boxes are coarse (state granularity is all the portal needs) and are
/// checked most-specific first so federal territories win over their
/// surrounding states. Points outside every box (e.g. across the border)
/// resolve to the nearest state by box centre.
String stateCodeForPoint(double lat, double lon) {
  const boxes = <({String code, double minLat, double maxLat, double minLon,
      double maxLon})>[
    (code: 'WLP', minLat: 3.0, maxLat: 3.5, minLon: 101.55, maxLon: 101.95),
    (code: 'PTJ', minLat: 2.85, maxLat: 3.0, minLon: 101.6, maxLon: 101.75),
    (code: 'MLK', minLat: 1.9, maxLat: 2.6, minLon: 101.5, maxLon: 102.6),
    (code: 'JHR', minLat: 0.7, maxLat: 2.4, minLon: 101.2, maxLon: 104.7),
    (code: 'KEL', minLat: 4.3, maxLat: 6.8, minLon: 101.55, maxLon: 102.9),
    (code: 'TRG', minLat: 3.6, maxLat: 6.3, minLon: 102.2, maxLon: 103.8),
    (code: 'SEL', minLat: 2.55, maxLat: 3.8, minLon: 100.0, maxLon: 101.95),
    (code: 'NSN', minLat: 1.95, maxLat: 2.86, minLon: 101.4, maxLon: 102.5),
    (code: 'PHG', minLat: 2.4, maxLat: 4.2, minLon: 101.2, maxLon: 104.0),
    (code: 'PNG', minLat: 5.1, maxLat: 5.6, minLon: 100.0, maxLon: 100.6),
    (code: 'KDH', minLat: 4.8, maxLat: 6.5, minLon: 99.6, maxLon: 101.1),
    (code: 'PRK', minLat: 3.5, maxLat: 6.2, minLon: 99.7, maxLon: 101.55),
    (code: 'PLS', minLat: 6.2, maxLat: 6.8, minLon: 99.8, maxLon: 100.3),
    (code: 'SRK', minLat: 0.7, maxLat: 5.1, minLon: 109.5, maxLon: 115.8),
    (code: 'SAB', minLat: 3.9, maxLat: 7.4, minLon: 115.5, maxLon: 119.6),
  ];
  // Negeri Sembilan pokes north above Selangor's southern border around
  // Nilai/Seremban, so that corridor is resolved by longitude first, and
  // the northern Selangor/Pahang border is resolved by latitude.
  if (lat >= 2.55 && lat <= 2.86 && lon >= 101.79 && lon <= 102.2) {
    return 'NSN';
  }
  if (lat > 3.4 && lat <= 4.2 && lon > 101.75) {
    return 'PHG';
  }
  for (final box in boxes) {
    if (lat >= box.minLat &&
        lat <= box.maxLat &&
        lon >= box.minLon &&
        lon <= box.maxLon) {
      return box.code;
    }
  }
  String nearest = 'JHR';
  var best = double.infinity;
  for (final box in boxes) {
    final cLat = (box.minLat + box.maxLat) / 2;
    final cLon = (box.minLon + box.maxLon) / 2;
    final d = (lat - cLat) * (lat - cLat) + (lon - cLon) * (lon - cLon);
    if (d < best) {
      best = d;
      nearest = box.code;
    }
  }
  return nearest;
}

/// Syncs live JPS Public InfoBanjir water levels directly from the phone.
///
/// Three data paths, in priority order, so the JPS card can honestly report
/// `live` vs `unavailable`:
///
/// 1. The per-state river station table the portal's
///    `aras-air/data-paras-air/?state=<CODE>&lang=en` page renders from its
///    `aras-air-data` fragment (full Normal/Alert/Warning/Danger thresholds).
/// 2. The national alert feed behind `publicinfobanjir.water.gov.my/?lang=en`
///    (the "STATE: JOHOR …" station listing with water level, thresholds and
///    rainfall), which the homepage builds from the portal's station JSON.
///    That feed also carries station coordinates, which are merged into the
///    state-page rows so nearby stations can be sorted by distance.
/// 3. The data.gov.my flood-warning API as an explicit fallback when the
///    portal itself is unreachable.
class DirectJpsService {
  static const statePageUrl =
      'https://publicinfobanjir.water.gov.my/aras-air/data-paras-air/';
  static const livePageUrl = 'https://publicinfobanjir.water.gov.my/?lang=en';
  static const nationalFeedUrl =
      'https://publicinfobanjir.water.gov.my/wp-content/themes/enlighten/'
      'data/latestreadingstrendabc.json';
  static const dataGovFallbackUrl =
      'https://api.data.gov.my/flood-warning';

  static const _fetchTimeout = Duration(seconds: 12);
  static const _liveCacheTtl = Duration(minutes: 10);
  static const _unavailableCacheTtl = Duration(minutes: 1);

  static const _browserHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,'
        'application/json;q=0.8,*/*;q=0.7',
    'Accept-Language': 'en-US,en;q=0.9,ms;q=0.8',
    'Referer': livePageUrl,
    'Cache-Control': 'no-cache',
    'Upgrade-Insecure-Requests': '1',
  };

  /// Set to false in widget tests to keep them hermetic (no live network).
  static bool liveFetchEnabled = true;

  static final DirectJpsService instance = DirectJpsService._();

  DirectJpsService._();

  JpsSyncResult? _cached;
  String? _cachedStateKey;
  DateTime? _cachedAt;

  Future<JpsSyncResult> sync({
    bool force = false,
    double? lat,
    double? lon,
  }) async {
    final stateKey = lat == null || lon == null
        ? null
        : stateCodeForPoint(lat, lon);
    final cached = _cached;
    final cachedAt = _cachedAt;
    if (!force && cached != null && cachedAt != null) {
      final ttl = cached.isLive ? _liveCacheTtl : _unavailableCacheTtl;
      final sameArea = _cachedStateKey == stateKey;
      if (sameArea && DateTime.now().difference(cachedAt) < ttl) return cached;
    }
    final result = await _fetch(stateKey);
    _cached = result;
    _cachedStateKey = stateKey;
    _cachedAt = DateTime.now();
    return result;
  }

  void clearCache() {
    _cached = null;
    _cachedStateKey = null;
    _cachedAt = null;
  }

  List<FloodStatus> liveFloodWarnings() {
    return floodWarningsFor(_cached?.stations ?? const <JpsStation>[]);
  }

  static List<FloodStatus> floodWarningsFor(List<JpsStation> stations) {
    final byState = <String, FloodStatus>{};
    const severity = {'normal': 0, 'watch': 1, 'warning': 2, 'danger': 3};
    for (final station in stations) {
      final status = station.status;
      final state = station.state;
      if (status == null || state == null) continue;
      final level = severity[status] ?? 0;
      if (level < 1) continue;
      final current = byState[state];
      if (current != null && (severity[current.status] ?? 0) >= level) continue;
      byState[state] = FloodStatus(
        state: state,
        status: status,
        message:
            '${station.river ?? 'River gauge'} at '
            '${station.stationName ?? station.stationCode} reached '
            '${station.currentLevelM?.toStringAsFixed(2) ?? '?'} m '
            '($status level).',
        updatedAt: station.lastUpdated,
      );
    }
    return byState.values.toList(growable: false);
  }

  Future<JpsSyncResult> _fetch(String? stateCode) async {
    if (!liveFetchEnabled) {
      return _unavailable('live JPS fetch disabled on this device');
    }
    final stateRows = <Map<String, String?>>[];
    final national = <Map<String, Object?>>[];
    var statePageFailed = false;
    var nationalFailed = false;

    if (stateCode != null) {
      try {
        final html = await _getStatePageHtml(stateCode);
        stateRows.addAll(parseStationRows(html));
      } on Exception {
        statePageFailed = true;
      }
    }
    try {
      national.addAll(await _fetchNationalFeed());
    } on Exception {
      nationalFailed = true;
    }

    if (stateRows.isEmpty && national.isEmpty) {
      final fallback = await _fetchDataGovFallback();
      if (fallback != null) return fallback;
      final reason = statePageFailed || nationalFailed
          ? 'InfoBanjir portal unreachable'
          : 'no live stations returned by portal';
      return _unavailable(reason);
    }

    final stations = _mergeToStations(stateCode, stateRows, national);
    if (stations.isEmpty) {
      final fallback = await _fetchDataGovFallback();
      if (fallback != null) return fallback;
      return _unavailable('no usable water-level stations in portal feed');
    }
    return _live(stations);
  }

  Future<String> _getStatePageHtml(String stateCode) async {
    final response = await http
        .get(
          Uri.parse(
            'https://publicinfobanjir.water.gov.my/index.php'
            '/aras-air/data-paras-air/aras-air-data/'
            '?state=$stateCode&district=ALL&station=ALL',
          ),
          headers: _browserHeaders,
        )
        .timeout(_fetchTimeout);
    if (response.statusCode >= 400) {
      throw Exception('HTTP ${response.statusCode} from state page');
    }
    return response.body;
  }

  /// Fetch the national alert feed backing the InfoBanjir homepage table
  /// (stations grouped by "STATE: <name>" with water level, thresholds and
  /// rainfall). Returns raw station maps with obfuscated portal keys.
  Future<List<Map<String, Object?>>> _fetchNationalFeed() async {
    final response = await http
        .get(Uri.parse(nationalFeedUrl), headers: _browserHeaders)
        .timeout(_fetchTimeout);
    if (response.statusCode >= 400) {
      throw Exception('HTTP ${response.statusCode} from national feed');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! List) throw Exception('national feed is not a station list');
    return [for (final item in body) if (item is Map) Map<String, Object?>.from(item)];
  }

  /// Parse the data.gov.my flood-warning API (bare JSON array with fully
  /// spelled-out field names, station coordinates, and all four thresholds).
  Future<JpsSyncResult?> _fetchDataGovFallback() async {
    try {
      final response = await http
          .get(Uri.parse(dataGovFallbackUrl), headers: _browserHeaders)
          .timeout(_fetchTimeout);
      if (response.statusCode >= 400) return null;
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is! List) return null;
      final stations = <JpsStation>[];
      for (final item in body) {
        if (item is! Map) continue;
        final station = _stationFromDataGov(Map<String, Object?>.from(item));
        if (station != null) stations.add(station);
      }
      if (stations.isEmpty) return null;
      return _live(stations);
    } on Exception {
      return null;
    }
  }

  JpsStation? _stationFromDataGov(Map<String, Object?> item) {
    final name = _nonEmpty(item['station_name']?.toString());
    final level = _parseNum(item['water_level_current']);
    if (name == null || level == null) return null;
    final state = _canonicalStateName(item['state']?.toString());
    final readIso = _parseIsoLike(item['water_level_update_datetime']?.toString());
    return JpsStation(
      stationCode: _nonEmpty(item['station_id']?.toString()) ??
          _nonEmpty(item['station_code']?.toString()) ??
          name,
      stationName: name,
      river: _nonEmpty(item['sub_basin']?.toString()) ??
          _nonEmpty(item['main_basin']?.toString()),
      district: _nonEmpty(item['district']?.toString()),
      state: state,
      currentLevelM: level,
      lat: _parseNum(item['latitude']),
      lon: _parseNum(item['longitude']),
      readTime: readIso,
      lastUpdated: readIso,
      status: _statusFromIndicator(item['water_level_indicator']?.toString()),
    );
  }

  List<JpsStation> _mergeToStations(
    String? stateCode,
    List<Map<String, String?>> stateRows,
    List<Map<String, Object?>> national,
  ) {
    final stateName =
        stateCode == null ? null : stateCodeNames[stateCode] ?? stateCode;
    final byId = <String, Map<String, Object?>>{};
    final byName = <String, Map<String, Object?>>{};
    for (final raw in national) {
      final type = raw['i']?.toString() ?? '';
      if (!type.toUpperCase().contains('WL')) continue;
      final id = _normalizeId(raw['a']?.toString());
      final name = _normalizeId(raw['b']?.toString());
      if (id != null) byId[id] = raw;
      if (name != null) byName[name] = raw;
    }

    final stations = <JpsStation>[];
    final seen = <String>{};
    for (final row in stateRows) {
      final name = _nonEmpty(row['station_name']);
      final level = _parseFloat(row['level_m']);
      if (name == null || level == null) continue;
      final id = _normalizeId(row['station_id']);
      if (id != null && !seen.add(id)) continue;
      if (id == null && !seen.add('n:${_normalizeId(name) ?? ''}')) continue;
      final match = _lookupNational(byId, byName, id, name);
      final readIso = _parseLiveDateTime(row['last_update']);
      final readMytIso = readIso == null ? null : toMytIso(readIso);
      stations.add(
        JpsStation(
          stationCode: row['station_id'] ?? name,
          stationName: name,
          river: _nonEmpty(row['sub_basin']) ?? _nonEmpty(row['basin']) ??
              _nonEmpty(match?['h']?.toString()) ??
              'River gauge',
          district: _nonEmpty(row['district']),
          state: _nonEmpty(row['state']) ?? stateName,
          currentLevelM: level,
          lat: _parseNum(match?['c']),
          lon: _parseNum(match?['d']),
          readTime: readMytIso,
          lastUpdated: readMytIso,
          status: _statusFor(
            level,
            _parseFloat(row['alert_m']),
            _parseFloat(row['warning_m']),
            _parseFloat(row['danger_m']),
          ),
        ),
      );
    }

    for (final raw in national) {
      final type = raw['i']?.toString() ?? '';
      if (!type.toUpperCase().contains('WL')) continue;
      final name = _nonEmpty(raw['b']?.toString());
      final level = _parseNum(raw['m']);
      if (name == null || level == null || level <= -8000) continue;
      final id = _normalizeId(raw['a']?.toString());
      final key = id ?? 'n:${_normalizeId(name) ?? ''}';
      if (!seen.add(key)) continue;
      final readIso = _parseIsoLike(raw['q']?.toString());
      stations.add(
        JpsStation(
          stationCode: raw['a']?.toString() ?? name,
          stationName: name,
          river: _nonEmpty(raw['g']?.toString()) ??
              _nonEmpty(raw['h']?.toString()),
          district: _nonEmpty(raw['e']?.toString()),
          state: _canonicalStateName(raw['f']?.toString()),
          currentLevelM: level,
          lat: _parseNum(raw['c']),
          lon: _parseNum(raw['d']),
          readTime: readIso,
          lastUpdated: readIso,
          status: _statusFromIndicator(raw['n']?.toString()),
        ),
      );
    }
    return stations;
  }

  Map<String, Object?>? _lookupNational(
    Map<String, Map<String, Object?>> byId,
    Map<String, Map<String, Object?>> byName,
    String? id,
    String? name,
  ) {
    if (id != null) {
      final hit = byId[id];
      if (hit != null) return hit;
    }
    final normalizedName = _normalizeId(name);
    if (normalizedName != null) return byName[normalizedName];
    return null;
  }

  JpsSyncResult _live(List<JpsStation> stations) {
    DateTime? latest;
    for (final station in stations) {
      final raw = station.lastUpdated ?? station.readTime;
      if (raw == null) continue;
      final parsed = DateTime.tryParse(raw);
      if (parsed != null && (latest == null || parsed.isAfter(latest))) {
        latest = parsed;
      }
    }
    return JpsSyncResult(
      status: 'live',
      dataSource: 'live_jps',
      syncedAt: nowMytIso(),
      lastUpdated: latest == null ? null : toMytIso(latest),
      cached: false,
      stations: stations,
    );
  }

  JpsSyncResult _unavailable(String reason) {
    return JpsSyncResult(
      status: 'unavailable',
      dataSource: 'unavailable',
      syncedAt: nowMytIso(),
      lastUpdated: null,
      cached: false,
      unavailableReason: reason,
    );
  }
}

String? _normalizeId(String? text) {
  if (text == null) return null;
  final cleaned = text.replaceAll(RegExp(r'[^a-z0-9]'), '').toLowerCase();
  if (cleaned.isEmpty || cleaned == 'nodata') return null;
  return cleaned;
}

double? _parseNum(Object? value) {
  if (value is num) return value.toDouble();
  return _parseFloat(value?.toString());
}

String? _canonicalStateName(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final lower = trimmed.toLowerCase();
  for (final name in stateCodeNames.values) {
    if (name.toLowerCase() == lower) return name;
  }
  for (final name in stateCodeNames.values) {
    if (name.toLowerCase().startsWith(lower) ||
        lower.startsWith(name.toLowerCase())) {
      return name;
    }
  }
  return trimmed;
}

String? _parseIsoLike(String? text) {
  final raw = text?.trim() ?? '';
  if (raw.isEmpty) return null;
  // "2024-02-23 14:45:00" style wall-clock times are Malaysia Time.
  final match = RegExp(
    r'^(\d{4})-(\d{1,2})-(\d{1,2})[ T](\d{1,2}):(\d{2})(?::(\d{2}))?$',
  ).firstMatch(raw);
  if (match != null) {
    final utc = DateTime.utc(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      (int.tryParse(match.group(4) ?? '0') ?? 0) - 8,
      int.tryParse(match.group(5) ?? '0') ?? 0,
      int.tryParse(match.group(6) ?? '0') ?? 0,
    );
    return toMytIso(utc);
  }
  final parsed = _parseLiveDateTime(raw);
  return parsed == null ? null : toMytIso(parsed);
}

String _statusFromIndicator(String? indicator) {
  switch (indicator?.trim().toLowerCase()) {
    case 'normal':
      return 'normal';
    case 'alert':
      return 'watch';
    case 'warning':
      return 'warning';
    case 'danger':
      return 'danger';
    default:
      return 'unknown';
  }
}

double? _parseFloat(String? text) {
  if (text == null) return null;
  final cleaned = text.replaceAll(RegExp(r'[^0-9.\-]'), '').trim();
  if (cleaned.isEmpty || cleaned == '-' || cleaned == '.') return null;
  return double.tryParse(cleaned);
}

String? _nonEmpty(String? text) {
  final trimmed = text?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

DateTime? _parseLiveDateTime(String? text) {
  final raw = text?.trim() ?? '';
  if (raw.isEmpty) return null;
  final match = RegExp(
    r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})(?:[ T](\d{1,2}):(\d{2})'
    r'(?::(\d{2}))?)?$',
  ).firstMatch(raw);
  if (match != null) {
    final year = int.parse(match.group(3)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(1)!);
    final hour = int.tryParse(match.group(4) ?? '0') ?? 0;
    final minute = int.tryParse(match.group(5) ?? '0') ?? 0;
    final second = int.tryParse(match.group(6) ?? '0') ?? 0;
    // Portal wall-clock times are Malaysia Time (+08:00): represent the
    // instant 8 hours earlier in UTC so MYT formatting reproduces them.
    return DateTime.utc(year, month, day, hour - 8, minute, second);
  }
  final iso = DateTime.tryParse(raw);
  if (iso == null) return null;
  return iso.toUtc();
}

String _statusFor(
  double? level,
  double? alert,
  double? warning,
  double? danger,
) {
  if (level == null) return 'unknown';
  if (danger != null && level >= danger) return 'danger';
  if (warning != null && level >= warning) return 'warning';
  if (alert != null && level >= alert) return 'watch';
  return 'normal';
}

String? _canonicalColumn(String header) {
  final norm = header
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
  if (norm.isEmpty) return null;
  if (['station id', 'id stesen', 'station code'].contains(norm)) {
    return 'station_id';
  }
  if (['station name', 'nama stesen'].contains(norm)) return 'station_name';
  if (['district', 'daerah'].contains(norm)) return 'district';
  if (['state', 'negeri'].contains(norm)) return 'state';
  if (norm.startsWith('main basin') || norm.contains('lembangan')) {
    if (!norm.startsWith('sub')) return 'basin';
  }
  if (norm.startsWith('sub river basin') || norm.startsWith('sub basin')) {
    return 'sub_basin';
  }
  if (norm == 'lembangan') return 'basin';
  if (norm == 'sub lembangan') return 'sub_basin';
  if ([
    'last update',
    'last updated',
    'kemaskini',
    'kemaskini terakhir',
    'tarikh kemaskini',
  ].contains(norm)) {
    return 'last_update';
  }
  if (norm == 'wl' ||
      norm.startsWith('water level') ||
      norm.startsWith('aras air')) {
    return 'level_m';
  }
  if (norm == 'normal') return 'normal_m';
  if (['alert', 'waspada'].contains(norm)) return 'alert_m';
  if (['warning', 'amaran'].contains(norm)) return 'warning_m';
  if (['danger', 'bahaya'].contains(norm)) return 'danger_m';
  return null;
}

Map<String, String?> _rowFromDataThRows(dynamic tr) {
  final cells = <String, String?>{};
  for (final td
      in tr.querySelectorAll('td[data-th], td[data-title], td[data-col]')) {
    final key = (td.attributes['data-th'] ??
            td.attributes['data-title'] ??
            td.attributes['data-col'] ??
            '')
        .trim();
    if (key.isNotEmpty && !cells.containsKey(key)) {
      cells[key] = td.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    }
  }
  return cells;
}

Map<String, String?>? _rowFromDataTh(dynamic tr) {
  final cells = _rowFromDataThRows(tr);
  if (cells.isEmpty) return null;
  final stationName = _nonEmpty(cells['Station Name'] ?? cells['Nama Stesen']);
  final wlRaw = cells['wl'] ??
      cells['Water Level (m)'] ??
      cells['Aras Air'] ??
      cells['Water Level'];
  if (stationName == null || wlRaw == null) return null;
  return {
    'station_id': _nonEmpty(cells['Station ID'] ?? cells['ID Stesen']),
    'station_name': stationName,
    'district': _nonEmpty(cells['District'] ?? cells['Daerah']),
    'state': _nonEmpty(cells['State'] ?? cells['Negeri']),
    'basin': _nonEmpty(cells['Main Basin (mm)'] ?? cells['Main Basin']),
    'sub_basin':
        _nonEmpty(cells['Sub River Basin (mm)'] ?? cells['Sub River Basin']),
    'last_update': _nonEmpty(
      cells['Last Update'] ?? cells['Last Updated'] ?? cells['Kemaskini'],
    ),
    'level_m': wlRaw,
    'normal_m': cells['Normal'],
    'alert_m': cells['Alert'] ?? cells['Waspada'],
    'warning_m': cells['Warning'] ?? cells['Amaran'],
    'danger_m': cells['Danger'] ?? cells['Bahaya'],
  };
}

List<String?> _tableColumns(dynamic table) {
  final thead = table.querySelector('thead');
  final headerRows = thead == null
      ? const <dynamic>[]
      : thead.querySelectorAll('tr');
  if (headerRows.isEmpty) return const [];
  final firstCells = headerRows.first.querySelectorAll('th, td');
  if (headerRows.length == 1) {
    return [
      for (final cell in firstCells)
        _canonicalColumn(cell.text.trim().replaceAll(RegExp(r'\s+'), ' ')),
    ];
  }
  final subCells = headerRows[1].querySelectorAll('th, td');
  var subIndex = 0;
  final cols = <String?>[];
  for (final cell in firstCells) {
    final colspan = int.tryParse(cell.attributes['colspan'] ?? '1') ?? 1;
    final rowspan = int.tryParse(cell.attributes['rowspan'] ?? '1') ?? 1;
    if (colspan > 1) {
      for (var i = 0; i < colspan; i++) {
        final sub = subIndex < subCells.length ? subCells[subIndex] : null;
        subIndex += 1;
        cols.add(sub == null
            ? null
            : _canonicalColumn(
                sub.text.trim().replaceAll(RegExp(r'\s+'), ' '),
              ));
      }
    } else {
      var label = cell.text.trim();
      if (rowspan == 1 && subIndex < subCells.length) {
        final sub = subCells[subIndex];
        if (label.isEmpty) {
          label = sub.text.trim();
        }
      }
      cols.add(
        _canonicalColumn(label.replaceAll(RegExp(r'\s+'), ' ')),
      );
    }
  }
  return cols;
}

/// Parse InfoBanjir station tables (data-th cells and standard thead layouts)
/// as emitted by the portal's per-state `aras-air-data` fragment.
List<Map<String, String?>> parseStationRows(String html) {
  final doc = html_parser.parse(html);
  final rows = <Map<String, String?>>[];
  final seen = <dynamic>{};

  for (final tr in doc.querySelectorAll('tr')) {
    final parsed = _rowFromDataTh(tr);
    if (parsed != null) {
      rows.add(parsed);
      seen.add(tr);
    }
  }

  for (final table in doc.querySelectorAll('table')) {
    final cols = _tableColumns(table);
    if (!cols.contains('station_name') || !cols.contains('level_m')) continue;
    final tbody = table.querySelector('tbody') ?? table;
    for (final tr in tbody.querySelectorAll('tr')) {
      if (seen.contains(tr)) continue;
      final tds = tr.querySelectorAll('td');
      if (tds.length < 2) continue;
      final mapped = <String, String?>{};
      for (var i = 0; i < tds.length && i < cols.length; i++) {
        final col = cols[i];
        if (col != null) {
          mapped[col] = tds[i].text.trim().replaceAll(RegExp(r'\s+'), ' ');
        }
      }
      final stationName = _nonEmpty(mapped['station_name']);
      if (stationName == null || mapped['level_m'] == null) continue;
      rows.add({
        'station_id': _nonEmpty(mapped['station_id']),
        'station_name': stationName,
        'district': _nonEmpty(mapped['district']),
        'state': _nonEmpty(mapped['state']),
        'basin': _nonEmpty(mapped['basin']),
        'sub_basin': _nonEmpty(mapped['sub_basin']),
        'last_update': _nonEmpty(mapped['last_update']),
        'level_m': mapped['level_m'],
        'normal_m': mapped['normal_m'],
        'alert_m': mapped['alert_m'],
        'warning_m': mapped['warning_m'],
        'danger_m': mapped['danger_m'],
      });
    }
  }
  return rows;
}
