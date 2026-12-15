import 'dart:async';

import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../core/time.dart';
import '../models/models.dart';

/// Syncs live JPS Public InfoBanjir water levels directly from the phone.
///
/// Fetches https://publicinfobanjir.water.gov.my/aras-air/?lang=en with
/// realistic browser headers, parses the station tables, and reports an
/// honest `unavailable` status (never seed data) when the portal is
/// unreachable, times out, or returns no usable stations.
class DirectJpsService {
  static const livePageUrl = 'https://publicinfobanjir.water.gov.my/aras-air/?lang=en';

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
  DateTime? _cachedAt;

  Future<JpsSyncResult> sync({bool force = false}) async {
    final cached = _cached;
    final cachedAt = _cachedAt;
    if (!force && cached != null && cachedAt != null) {
      final ttl = cached.isLive ? _liveCacheTtl : _unavailableCacheTtl;
      if (DateTime.now().difference(cachedAt) < ttl) return cached;
    }
    final result = await _fetch();
    _cached = result;
    _cachedAt = DateTime.now();
    return result;
  }

  void clearCache() {
    _cached = null;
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

  Future<JpsSyncResult> _fetch() async {
    if (!liveFetchEnabled) {
      return _unavailable('live JPS fetch disabled on this device');
    }
    try {
      final response = await http
          .get(Uri.parse(livePageUrl), headers: _browserHeaders)
          .timeout(_fetchTimeout);
      if (response.statusCode >= 400) {
        return _unavailable('HTTP ${response.statusCode} from InfoBanjir portal');
      }
      final rows = parseStationRows(response.body);
      if (rows.isEmpty) {
        return _unavailable('no live stations returned by portal');
      }
      return _live(rows);
    } on TimeoutException {
      return _unavailable('InfoBanjir portal timed out after '
          '${_fetchTimeout.inSeconds}s (device offline?)');
    } on Exception catch (e) {
      return _unavailable('InfoBanjir portal unreachable ($e)');
    }
  }

  JpsSyncResult _live(List<Map<String, String?>> rows) {
    final stations = <JpsStation>[];
    for (final row in rows) {
      final level = _parseFloat(row['level_m']);
      final stationName = row['station_name'];
      if (level == null || stationName == null) continue;
      final readAt = _parseLiveDateTime(row['last_update']);
      final readIso = readAt == null ? null : toMytIso(readAt);      stations.add(
        JpsStation(
          stationCode:
              row['station_id'] ?? stationName.trim().replaceAll(' ', '-'),
          stationName: stationName,
          river: _nonEmpty(row['sub_basin']) ?? _nonEmpty(row['basin']) ??
              'River gauge',
          district: _nonEmpty(row['district']),
          state: _nonEmpty(row['state']),
          currentLevelM: level,
          readTime: readIso,
          lastUpdated: readIso,
          status: _statusFor(
            level,
            _parseFloat(row['alert_m']),
            _parseFloat(row['warning_m']),
            _parseFloat(row['danger_m']),
          ),
        ),
      );
    }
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
    return 'basin';
  }
  if (norm.startsWith('sub river basin') || norm.startsWith('sub basin')) {
    return 'sub_basin';
  }
  if ([
    'last update',
    'last updated',
    'kemaskini',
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

/// Parse InfoBanjir station tables (data-th cells and standard thead layouts).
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
