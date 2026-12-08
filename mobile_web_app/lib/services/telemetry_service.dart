import 'dart:math';

import 'package:flutter/services.dart';

class CellSample {
  final int? mcc;
  final int? mnc;
  final int? dbm;
  final String? networkType;
  final bool simulated;
  final DateTime recordedAt;

  const CellSample({
    this.mcc,
    this.mnc,
    this.dbm,
    this.networkType,
    required this.simulated,
    required this.recordedAt,
  });

  Map<String, dynamic> toPayload() => {
        'mcc': mcc ?? 502,
        'mnc': mnc,
        'signal_dbm': dbm,
        'network_type': networkType,
        'simulated': simulated,
      };
}

class TelemetryService {
  static const MethodChannel _channel = MethodChannel('wavemesh/telemetry');

  static Future<CellSample?> readCellInfo() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getCellInfo',
      );
      if (raw == null) return null;
      final map = Map<String, dynamic>.from(raw);
      return CellSample(
        mcc: map['mcc'] as int?,
        mnc: map['mnc'] as int?,
        dbm: map['dbm'] as int?,
        networkType: map['network_type'] as String?,
        simulated: map['simulated'] as bool? ?? false,
        recordedAt: DateTime.now(),
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static CellSample simulate() {
    final random = Random();
    const mncs = [12, 17, 19, 16, 10, 18, 153, 11, 152];
    return CellSample(
      mcc: 502,
      mnc: mncs[random.nextInt(mncs.length)],
      dbm: -70 - random.nextInt(45),
      networkType: const ['LTE', 'LTE', 'NR', 'UMTS'][random.nextInt(4)],
      simulated: true,
      recordedAt: DateTime.now(),
    );
  }
}
