import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

enum TelemetryAvailability {
  ready,
  permissionRequired,
  permissionPermanentlyDenied,
  unsupportedPlatform,
  unavailable,
}

class CellSample {
  final int? mcc;
  final int? mnc;
  final int? dbm;
  final String? networkType;
  final String? operatorName;
  final int? cellId;
  final int? pci;
  final double? lat;
  final double? lon;
  final bool simulated;
  final DateTime recordedAt;

  const CellSample({
    this.mcc,
    this.mnc,
    this.dbm,
    this.networkType,
    this.operatorName,
    this.cellId,
    this.pci,
    this.lat,
    this.lon,
    this.simulated = false,
    required this.recordedAt,
  });

  Map<String, dynamic> toPayload() => {
        'mcc': mcc ?? 502,
        'mnc': mnc,
        'signal_dbm': dbm,
        'network_type': networkType,
        if (lat != null) 'lat': lat,
        if (lon != null) 'lon': lon,
        'simulated': false,
      };
}

class TelemetryReadResult {
  final TelemetryAvailability availability;
  final CellSample? sample;
  final String? message;

  const TelemetryReadResult({
    required this.availability,
    this.sample,
    this.message,
  });

  bool get hasSample => sample != null;
}

class TelemetryService {
  static const MethodChannel _channel = MethodChannel('wavemesh/telemetry');

  static bool get isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const String unsupportedMessage =
      'Live cellular radio telemetry (RSRP dBm, 4G/5G network type, MCC/MNC) '
      'uses Android TelephonyManager and requires an Android device. On web and '
      'desktop browsers, use the Map tab to inspect MCC 502 towers and '
      'monsoon coverage.';

  static Future<TelemetryAvailability> checkPermissions() async {
    if (!isSupportedPlatform) return TelemetryAvailability.unsupportedPlatform;
    try {
      final statuses = await Future.wait([
        Permission.locationWhenInUse.status,
        Permission.phone.status,
      ]);
      if (statuses.every((s) => s.isGranted)) {
        return TelemetryAvailability.ready;
      }
      if (statuses.any((s) => s.isPermanentlyDenied)) {
        return TelemetryAvailability.permissionPermanentlyDenied;
      }
      return TelemetryAvailability.permissionRequired;
    } on MissingPluginException {
      return TelemetryAvailability.unsupportedPlatform;
    } on PlatformException {
      return TelemetryAvailability.unavailable;
    }
  }

  static Future<TelemetryAvailability> requestPermissions() async {
    if (!isSupportedPlatform) return TelemetryAvailability.unsupportedPlatform;
    try {
      final results = await [
        Permission.locationWhenInUse,
        Permission.phone,
      ].request();
      final loc = results[Permission.locationWhenInUse];
      final phone = results[Permission.phone];
      if ((loc?.isGranted ?? false) && (phone?.isGranted ?? false)) {
        return TelemetryAvailability.ready;
      }
      if ((loc?.isPermanentlyDenied ?? false) ||
          (phone?.isPermanentlyDenied ?? false)) {
        return TelemetryAvailability.permissionPermanentlyDenied;
      }
      return TelemetryAvailability.permissionRequired;
    } on MissingPluginException {
      return TelemetryAvailability.unsupportedPlatform;
    } on PlatformException {
      return TelemetryAvailability.unavailable;
    }
  }

  static Future<TelemetryReadResult> readCellInfo() async {
    if (!isSupportedPlatform) {
      return const TelemetryReadResult(
        availability: TelemetryAvailability.unsupportedPlatform,
        message: unsupportedMessage,
      );
    }

    final perm = await checkPermissions();
    if (perm != TelemetryAvailability.ready) {
      return TelemetryReadResult(
        availability: perm,
        message: perm == TelemetryAvailability.permissionPermanentlyDenied
            ? 'Location and Phone State permissions are permanently denied. Open App Settings to allow live radio readings.'
            : 'Location and Phone State permissions are required to read live RSRP and cell tower info.',
      );
    }

    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getCellInfo',
      );
      if (raw == null) {
        return const TelemetryReadResult(
          availability: TelemetryAvailability.unavailable,
          message: 'No cellular radio data returned by the modem.',
        );
      }
      final map = Map<String, dynamic>.from(raw);
      final coords = await _bestEffortPosition();
      return TelemetryReadResult(
        availability: TelemetryAvailability.ready,
        sample: CellSample(
          mcc: (map['mcc'] as num?)?.toInt(),
          mnc: (map['mnc'] as num?)?.toInt(),
          dbm: (map['dbm'] as num?)?.toInt(),
          networkType: map['network_type'] as String?,
          operatorName: map['operator_name'] as String?,
          cellId: (map['cell_id'] as num?)?.toInt(),
          pci: (map['pci'] as num?)?.toInt(),
          lat: coords?.latitude,
          lon: coords?.longitude,
          simulated: false,
          recordedAt: DateTime.now(),
        ),
      );
    } on MissingPluginException {
      return const TelemetryReadResult(
        availability: TelemetryAvailability.unsupportedPlatform,
        message: unsupportedMessage,
      );
    } on PlatformException catch (e) {
      if (e.code == 'PERMISSION_DENIED') {
        return TelemetryReadResult(
          availability: TelemetryAvailability.permissionRequired,
          message: e.message ??
              'Location and Phone State permissions are required.',
        );
      }
      return TelemetryReadResult(
        availability: TelemetryAvailability.unavailable,
        message: e.message ?? 'Cellular telemetry unavailable on this device.',
      );
    }
  }

  static Future<Position?> _bestEffortPosition() async {
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return last;
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 4),
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
