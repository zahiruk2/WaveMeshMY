import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../models/models.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, [this.statusCode]);

  @override
  String toString() => 'ApiError: $message';
}

class ApiService {
  static String? adminToken;

  static Map<String, String> _headers({bool admin = false}) {
    final headers = <String, String>{'Accept': 'application/json'};
    if (admin) {
      headers['X-Admin-Token'] = adminToken ?? '';
    }
    return headers;
  }

  static Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('${AppConfig.backendUrl}$path').replace(
        queryParameters: query,
      );

  static dynamic _decode(http.Response response) {
    if (response.statusCode >= 400) {
      throw ApiException(
        'HTTP ${response.statusCode}: ${response.body}',
        response.statusCode,
      );
    }
    final body = utf8.decode(response.bodyBytes);
    if (body.isEmpty) return null;
    return jsonDecode(body);
  }

  static Future<dynamic> _get(
    String path, {
    bool admin = false,
    Map<String, String>? query,
  }) async {
    try {
      final response = await http.get(
        _uri(path, query),
        headers: _headers(admin: admin),
      );
      return _decode(response);
    } on http.ClientException catch (e) {
      throw ApiException(
        'Backend unreachable at ${AppConfig.backendUrl} (${e.message})',
      );
    }
  }

  static Future<dynamic> _post(
    String path,
    Map<String, dynamic> body, {
    bool admin = false,
  }) async {
    try {
      final response = await http.post(
        _uri(path),
        headers: {
          ..._headers(admin: admin),
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );
      return _decode(response);
    } on http.ClientException catch (e) {
      throw ApiException(
        'Backend unreachable at ${AppConfig.backendUrl} (${e.message})',
      );
    }
  }

  static Future<Map<String, dynamic>> health() async =>
      _get('/health') as Map<String, dynamic>;

  static Future<JpsSyncResult> jpsSync({bool force = false}) async {
    final data = await _get(
      '/api/jps/sync',
      query: force ? const {'force': 'true'} : null,
    );
    return JpsSyncResult.fromJson(data as Map<String, dynamic>);
  }

  static Future<List<FloodStatus>> floodStatus() async {
    final data = await _get('/api/flood/status');
    return [
      for (final item in data as List)
        FloodStatus.fromJson(item as Map<String, dynamic>),
    ];
  }

  static Future<List<DistrictHealth>> districtHealth() async {
    final data = await _get('/api/signal-health');
    return [
      for (final item in data as List)
        DistrictHealth.fromJson(item as Map<String, dynamic>),
    ];
  }

  static Future<List<CarrierSignal>> signalCheck(double lat, double lon) async {
    final data = await _get(
      '/api/signal-check',
      query: {
        'lat': lat.toString(),
        'lon': lon.toString(),
      },
    );
    final results = (data as Map<String, dynamic>)['results'] as List;
    return [
      for (final item in results)
        CarrierSignal.fromJson(item as Map<String, dynamic>),
    ];
  }

  static Future<List<NearbyTower>> nearbyTowers(
    double lat,
    double lon, {
    int limit = 3,
  }) async {
    final data = await _get(
      '/api/towers/nearby',
      query: {
        'lat': lat.toString(),
        'lon': lon.toString(),
        'limit': limit.toString(),
      },
    );
    return [
      for (final item in data as List)
        NearbyTower.fromJson(item as Map<String, dynamic>),
    ];
  }

  static Future<TowerBboxResult> towersBBox(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon, {
    int limit = 300,
  }) async {
    final data = await _get(
      '/api/towers/bbox',
      query: {
        'min_lat': minLat.toString(),
        'min_lon': minLon.toString(),
        'max_lat': maxLat.toString(),
        'max_lon': maxLon.toString(),
        'limit': limit.toString(),
      },
    );
    return TowerBboxResult.fromJson(data as Map<String, dynamic>);
  }

  static Future<DatasetSummary> towersDatasetSummary() async {
    final data = await _get('/api/towers/dataset-summary');
    return DatasetSummary.fromJson(data as Map<String, dynamic>);
  }

  static Future<ImportStats> adminImportTowersCsv(
    Uint8List bytes,
    String filename,
  ) async {
    try {
      final request = http.MultipartRequest('POST', _uri('/api/admin/towers/import-csv'))
        ..headers.addAll(_headers(admin: true))
        ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
      final response = await request.send();
      final body = await _readBody(response);
      if (response.statusCode >= 400) {
        throw ApiException('HTTP ${response.statusCode}: $body', response.statusCode);
      }
      final data = jsonDecode(body) as Map<String, dynamic>;
      return ImportStats.fromJson((data['stats'] as Map<String, dynamic>? ?? {}));
    } on http.ClientException catch (e) {
      throw ApiException(
        'Backend unreachable at ${AppConfig.backendUrl} (${e.message})',
      );
    }
  }

  static Future<String> _readBody(http.StreamedResponse response) async {
    final bytes = await response.stream.toBytes();
    return utf8.decode(bytes);
  }

  static Future<RouteCheckResult> routeCheck(
    List<List<double>> waypoints, {
    int samplesPerLeg = 5,
  }) async {
    final data = await _post('/api/route/check', {
      'waypoints': [
        for (final wp in waypoints) [wp[0], wp[1]],
      ],
      'samples_per_leg': samplesPerLeg,
    });
    return RouteCheckResult.fromJson(data as Map<String, dynamic>);
  }

  static Future<bool> submitTelemetry(Map<String, dynamic> payload) async {
    final data = await _post('/api/telemetry', payload);
    return (data as Map<String, dynamic>)['status'] == 'logged';
  }

  static Future<List<TelemetryEntry>> adminTelemetry({int limit = 100}) async {
    final data = await _get(
      '/api/admin/telemetry',
      admin: true,
      query: {'limit': limit.toString()},
    );
    final entries = (data as Map<String, dynamic>)['entries'] as List;
    return [
      for (final item in entries)
        TelemetryEntry.fromJson(item as Map<String, dynamic>),
    ];
  }

  static Future<List<TelemetryEntry>> recentTelemetry({int limit = 20}) async {
    final data = await _get(
      '/api/telemetry/recent',
      query: {'limit': limit.toString()},
    );
    final entries = (data as Map<String, dynamic>)['entries'] as List;
    return [
      for (final item in entries)
        TelemetryEntry.fromJson(item as Map<String, dynamic>),
    ];
  }

  static Future<List<TowerRecord>> adminTowers() async {
    final data = await _get('/api/admin/towers', admin: true);
    return [
      for (final item in data as List)
        TowerRecord.fromJson(item as Map<String, dynamic>),
    ];
  }

  static Future<List<Gauge>> adminGauges() async {
    final data = await _get('/api/admin/gauges', admin: true);
    return [
      for (final item in data as List)
        Gauge.fromJson(item as Map<String, dynamic>),
    ];
  }

  static Future<GaugeDetail> adminGaugeReadings(String stationCode) async {
    final data = await _get(
      '/api/admin/gauges/$stationCode/readings',
      admin: true,
    );
    return GaugeDetail.fromJson(data as Map<String, dynamic>);
  }

  static Future<bool> validateAdminToken(String token) async {
    final previous = adminToken;
    adminToken = token;
    try {
      await _get('/api/admin/telemetry', admin: true, query: {'limit': '1'});
      return true;
    } on ApiException {
      adminToken = previous;
      return false;
    }
  }
}
