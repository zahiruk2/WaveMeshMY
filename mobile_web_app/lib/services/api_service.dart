import 'dart:convert';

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
  static Map<String, String> _headers() => const {'Accept': 'application/json'};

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
    Map<String, String>? query,
  }) async {
    try {
      final response = await http.get(
        _uri(path, query),
        headers: _headers(),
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
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await http.post(
        _uri(path),
        headers: {
          ..._headers(),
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
    String? carrier,
  }) async {
    final data = await _get(
      '/api/towers/nearby',
      query: {
        'lat': lat.toString(),
        'lon': lon.toString(),
        'limit': limit.toString(),
        if (carrier != null) 'carrier': carrier,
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
    String? carrier,
  }) async {
    final data = await _get(
      '/api/towers/bbox',
      query: {
        'min_lat': minLat.toString(),
        'min_lon': minLon.toString(),
        'max_lat': maxLat.toString(),
        'max_lon': maxLon.toString(),
        'limit': limit.toString(),
        if (carrier != null) 'carrier': carrier,
      },
    );
    return TowerBboxResult.fromJson(data as Map<String, dynamic>);
  }

  static Future<DatasetSummary> towersDatasetSummary() async {
    final data = await _get('/api/towers/dataset-summary');
    return DatasetSummary.fromJson(data as Map<String, dynamic>);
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
}
