import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../services/location_service.dart';

enum LocationSource { detected, district, pinned }

class LocationState extends ChangeNotifier {
  AreaLocation _current = fallbackLocation;
  LocationSource _source = LocationSource.district;
  bool _locating = false;
  String? _notice;

  AreaLocation get current => _current;

  LocationSource get source => _source;

  bool get isDetected => _source == LocationSource.detected;

  bool get isPinned => _source == LocationSource.pinned;

  bool get locating => _locating;

  String? get notice => _notice;

  Future<void> detect() async {
    if (_locating) return;
    _locating = true;
    _notice = null;
    notifyListeners();
    try {
      final position = await LocationService.currentPosition();
      _current = _snapToArea(position.latitude, position.longitude);
      _source = LocationSource.detected;
    } on LocationUnavailableException catch (e) {
      _notice = '${e.message} Showing Skudai, Johor instead.';
    } finally {
      _locating = false;
      notifyListeners();
    }
  }

  void selectDistrict(AreaLocation location) {
    _current = location;
    _source = LocationSource.district;
    _notice = null;
    notifyListeners();
  }

  void selectCoordinates(double lat, double lon) {
    _current = _snapToArea(
      lat,
      lon,
      fallbackLabel:
          'Pinned (${lat.toStringAsFixed(4)}, ${lon.toStringAsFixed(4)})',
    );
    _source = LocationSource.pinned;
    _notice = null;
    notifyListeners();
  }

  AreaLocation _snapToArea(
    double lat,
    double lon, {
    String fallbackLabel = 'Current location',
  }) {
    AreaLocation? nearest;
    var nearestKm = double.infinity;
    for (final area in areaLocations) {
      final km = _distanceKm(lat, lon, area.lat, area.lon);
      if (km < nearestKm) {
        nearestKm = km;
        nearest = area;
      }
    }
    if (nearest != null && nearestKm <= 30) {
      return AreaLocation(nearest.district, nearest.state, lat, lon);
    }
    return AreaLocation(fallbackLabel, '', lat, lon);
  }

  static double _distanceKm(double lat1, double lon1, double lat2, double lon2) {
    const kmPerDeg = 111.32;
    final dLat = (lat2 - lat1) * kmPerDeg;
    final midLat = (lat1 + lat2) / 2 * math.pi / 180;
    final dLon = (lon2 - lon1) * kmPerDeg * math.cos(midLat);
    return math.sqrt(dLat * dLat + dLon * dLon);
  }
}
