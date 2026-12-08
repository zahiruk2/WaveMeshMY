class CarrierSignal {
  final String carrier;
  final int mnc;
  final double distanceM;
  final int estimatedRxDbm;
  final String tier;
  final String? nearestSite;
  final String? servingDistrict;
  final String? state;
  final String? radio;

  const CarrierSignal({
    required this.carrier,
    required this.mnc,
    required this.distanceM,
    required this.estimatedRxDbm,
    required this.tier,
    this.nearestSite,
    this.servingDistrict,
    this.state,
    this.radio,
  });

  factory CarrierSignal.fromJson(Map<String, dynamic> json) => CarrierSignal(
        carrier: json['carrier'] as String,
        mnc: json['mnc'] as int,
        distanceM: (json['distance_m'] as num?)?.toDouble() ?? 0,
        estimatedRxDbm: (json['estimated_rx_dbm'] as num?)?.toInt() ?? -999,
        tier: json['tier'] as String? ?? 'Dead Zone',
        nearestSite: json['nearest_site'] as String?,
        servingDistrict: json['serving_district'] as String?,
        state: json['state'] as String?,
        radio: json['radio'] as String?,
      );

  String get distanceLabel {
    if (distanceM >= 1000) {
      return '${(distanceM / 1000).toStringAsFixed(1)} km';
    }
    return '${distanceM.round()} m';
  }
}

class FloodStatus {
  final String state;
  final String status;
  final String? message;
  final String? updatedAt;

  const FloodStatus({
    required this.state,
    required this.status,
    this.message,
    this.updatedAt,
  });

  factory FloodStatus.fromJson(Map<String, dynamic> json) => FloodStatus(
        state: json['state'] as String,
        status: json['status'] as String? ?? 'normal',
        message: json['message'] as String?,
        updatedAt: json['updated_at'] as String?,
      );

  String get statusLabel => switch (status) {
        'danger' => 'Flood danger',
        'warning' => 'Flood warning',
        'watch' => 'Flood watch',
        _ => 'All clear',
      };
}

class DistrictHealth {
  final String district;
  final String state;
  final int towerCount;
  final List<String> carriers;
  final double? lat;
  final double? lon;

  const DistrictHealth({
    required this.district,
    required this.state,
    required this.towerCount,
    required this.carriers,
    this.lat,
    this.lon,
  });

  factory DistrictHealth.fromJson(Map<String, dynamic> json) => DistrictHealth(
        district: json['district'] as String,
        state: json['state'] as String,
        towerCount: (json['tower_count'] as num?)?.toInt() ?? 0,
        carriers: [
          for (final c in (json['carriers'] as List? ?? [])) c.toString(),
        ],
        lat: (json['lat'] as num?)?.toDouble(),
        lon: (json['lon'] as num?)?.toDouble(),
      );
}

class NearbyTower {
  final String carrier;
  final int? mnc;
  final String? radio;
  final String? siteName;
  final String? district;
  final String? state;
  final double? distanceM;

  const NearbyTower({
    required this.carrier,
    this.mnc,
    this.radio,
    this.siteName,
    this.district,
    this.state,
    this.distanceM,
  });

  factory NearbyTower.fromJson(Map<String, dynamic> json) => NearbyTower(
        carrier: json['carrier'] as String,
        mnc: json['mnc'] as int?,
        radio: json['radio'] as String?,
        siteName: json['site_name'] as String?,
        district: json['district'] as String?,
        state: json['state'] as String?,
        distanceM: (json['distance_m'] as num?)?.toDouble(),
      );

  String get distanceLabel {
    final distance = distanceM;
    if (distance == null) return '—';
    if (distance >= 1000) {
      return '${(distance / 1000).toStringAsFixed(1)} km';
    }
    return '${distance.round()} m';
  }

  String get networkLabel => switch (radio) {
        'NR' => '5G',
        'LTE' => '4G',
        'UMTS' => '3G',
        'GSM' => '2G',
        _ => 'Cellular',
      };
}

class TelemetryEntry {
  final int? id;
  final int? mcc;
  final int? mnc;
  final String? carrier;
  final String? networkType;
  final int? signalDbm;
  final double? lat;
  final double? lon;
  final bool simulated;
  final String? deviceLabel;
  final String? recordedAt;

  const TelemetryEntry({
    this.id,
    this.mcc,
    this.mnc,
    this.carrier,
    this.networkType,
    this.signalDbm,
    this.lat,
    this.lon,
    this.simulated = false,
    this.deviceLabel,
    this.recordedAt,
  });

  factory TelemetryEntry.fromJson(Map<String, dynamic> json) => TelemetryEntry(
        id: json['id'] as int?,
        mcc: json['mcc'] as int?,
        mnc: json['mnc'] as int?,
        carrier: json['carrier'] as String?,
        networkType: json['network_type'] as String?,
        signalDbm: json['signal_dbm'] as int?,
        lat: (json['lat'] as num?)?.toDouble(),
        lon: (json['lon'] as num?)?.toDouble(),
        simulated: json['simulated'] as bool? ?? false,
        deviceLabel: json['device_label'] as String?,
        recordedAt: json['recorded_at'] as String?,
      );

  String get carrierLabel =>
      carrier ?? (mnc == null ? 'Unknown' : 'MNC $mnc');
}

class TowerRecord {
  final int mcc;
  final int mnc;
  final String radio;
  final double lat;
  final double lon;
  final String district;
  final String state;
  final String? siteName;
  final int? rangeM;
  final int? heightM;
  final double? distanceM;

  const TowerRecord({
    required this.mcc,
    required this.mnc,
    required this.radio,
    required this.lat,
    required this.lon,
    required this.district,
    required this.state,
    this.siteName,
    this.rangeM,
    this.heightM,
    this.distanceM,
  });

  factory TowerRecord.fromJson(Map<String, dynamic> json) => TowerRecord(
        mcc: json['mcc'] as int? ?? 502,
        mnc: json['mnc'] as int,
        radio: json['radio'] as String? ?? 'LTE',
        lat: (json['lat'] as num).toDouble(),
        lon: (json['lon'] as num).toDouble(),
        district: json['district'] as String? ?? 'Unknown',
        state: json['state'] as String? ?? 'Unknown',
        siteName: json['site_name'] as String?,
        rangeM: json['range_m'] as int?,
        heightM: (json['height_m'] as num?)?.toInt(),
        distanceM: (json['distance_m'] as num?)?.toDouble(),
      );

  String get carrierLabel => carrierByMncLookup(mnc);

  static String carrierByMncLookup(int mnc) => switch (mnc) {
        12 || 17 => 'Maxis',
        19 || 16 || 10 => 'CelcomDigi',
        18 => 'U Mobile',
        153 || 11 => 'Unifi',
        152 => 'Yes',
        _ => 'MNC $mnc',
      };
}

class Gauge {
  final String stationCode;
  final String stationName;
  final String river;
  final String district;
  final String state;
  final double lat;
  final double lon;
  final double? normalM;
  final double? alertM;
  final double? warningM;
  final double? dangerM;

  const Gauge({
    required this.stationCode,
    required this.stationName,
    required this.river,
    required this.district,
    required this.state,
    required this.lat,
    required this.lon,
    this.normalM,
    this.alertM,
    this.warningM,
    this.dangerM,
  });

  factory Gauge.fromJson(Map<String, dynamic> json) => Gauge(
        stationCode: json['station_code'] as String,
        stationName: json['station_name'] as String,
        river: json['river'] as String,
        district: json['district'] as String,
        state: json['state'] as String,
        lat: (json['lat'] as num).toDouble(),
        lon: (json['lon'] as num).toDouble(),
        normalM: (json['normal_m'] as num?)?.toDouble(),
        alertM: (json['alert_m'] as num?)?.toDouble(),
        warningM: (json['warning_m'] as num?)?.toDouble(),
        dangerM: (json['danger_m'] as num?)?.toDouble(),
      );

  String get label => '$stationName ($river)';
}

class GaugeReading {
  final String recordedAt;
  final double levelM;

  const GaugeReading({required this.recordedAt, required this.levelM});

  factory GaugeReading.fromJson(Map<String, dynamic> json) => GaugeReading(
        recordedAt: json['recorded_at'] as String,
        levelM: (json['level_m'] as num).toDouble(),
      );
}

class JpsStation {
  final String stationCode;
  final String? stationName;
  final String? river;
  final String? district;
  final String? state;
  final double? currentLevelM;
  final String? readTime;
  final String? status;

  const JpsStation({
    required this.stationCode,
    this.stationName,
    this.river,
    this.district,
    this.state,
    this.currentLevelM,
    this.readTime,
    this.status,
  });

  factory JpsStation.fromJson(Map<String, dynamic> json) => JpsStation(
        stationCode: json['station_code'] as String,
        stationName: json['station_name'] as String?,
        river: json['river'] as String?,
        district: json['district'] as String?,
        state: json['state'] as String?,
        currentLevelM: (json['current_level_m'] as num?)?.toDouble(),
        readTime: json['read_time'] as String?,
        status: json['status'] as String?,
      );
}

class JpsSyncResult {
  final String dataSource;
  final String syncedAt;
  final bool cached;
  final String? fallbackReason;
  final List<JpsStation> stations;

  const JpsSyncResult({
    required this.dataSource,
    required this.syncedAt,
    this.cached = false,
    this.fallbackReason,
    this.stations = const [],
  });

  factory JpsSyncResult.fromJson(Map<String, dynamic> json) => JpsSyncResult(
        dataSource: json['data_source'] as String? ?? 'seed_calibration',
        syncedAt: json['synced_at'] as String? ?? '',
        cached: json['cached'] as bool? ?? false,
        fallbackReason: json['fallback_reason'] as String?,
        stations: [
          for (final s in (json['stations'] as List? ?? []))
            JpsStation.fromJson(s as Map<String, dynamic>),
        ],
      );

  bool get isLive => dataSource == 'live_jps';
}

class GaugeDetail {
  final String stationCode;
  final String stationName;
  final String river;
  final String district;
  final String state;
  final double? alertM;
  final double? warningM;
  final double? dangerM;
  final double? latestLevelM;
  final List<GaugeReading> readings;

  const GaugeDetail({
    required this.stationCode,
    required this.stationName,
    required this.river,
    required this.district,
    required this.state,
    this.alertM,
    this.warningM,
    this.dangerM,
    this.latestLevelM,
    required this.readings,
  });

  factory GaugeDetail.fromJson(Map<String, dynamic> json) => GaugeDetail(
        stationCode: json['station_code'] as String,
        stationName: json['station_name'] as String,
        river: json['river'] as String,
        district: json['district'] as String,
        state: json['state'] as String,
        alertM: (json['thresholds']?['alert_m'] as num?)?.toDouble(),
        warningM: (json['thresholds']?['warning_m'] as num?)?.toDouble(),
        dangerM: (json['thresholds']?['danger_m'] as num?)?.toDouble(),
        latestLevelM: (json['latest_level_m'] as num?)?.toDouble(),
        readings: [
          for (final r in (json['readings'] as List? ?? []))
            GaugeReading.fromJson(r as Map<String, dynamic>),
        ],
      );
}

class RouteSample {
  final double lat;
  final double lon;
  final String state;
  final String district;
  final String? bestCarrier;
  final int? estimatedRxDbm;
  final String tier;
  final double? distanceM;

  const RouteSample({
    required this.lat,
    required this.lon,
    required this.state,
    required this.district,
    this.bestCarrier,
    this.estimatedRxDbm,
    required this.tier,
    this.distanceM,
  });

  factory RouteSample.fromJson(Map<String, dynamic> json) => RouteSample(
        lat: (json['lat'] as num).toDouble(),
        lon: (json['lon'] as num).toDouble(),
        state: json['state'] as String? ?? 'Unknown',
        district: json['district'] as String? ?? 'Unknown',
        bestCarrier: json['best_carrier'] as String?,
        estimatedRxDbm: json['estimated_rx_dbm'] as int?,
        tier: json['tier'] as String? ?? 'Dead Zone',
        distanceM: (json['distance_m'] as num?)?.toDouble(),
      );
}

class RouteSegment {
  final List<double> start;
  final List<double> end;
  final List<RouteSample> samples;
  final bool hasDeadZone;
  final String weakestTier;

  const RouteSegment({
    required this.start,
    required this.end,
    required this.samples,
    required this.hasDeadZone,
    required this.weakestTier,
  });

  factory RouteSegment.fromJson(Map<String, dynamic> json) => RouteSegment(
        start: [
          (json['start'][0] as num).toDouble(),
          (json['start'][1] as num).toDouble(),
        ],
        end: [
          (json['end'][0] as num).toDouble(),
          (json['end'][1] as num).toDouble(),
        ],
        samples: [
          for (final s in (json['samples'] as List? ?? []))
            RouteSample.fromJson(s as Map<String, dynamic>),
        ],
        hasDeadZone: json['has_dead_zone'] as bool? ?? false,
        weakestTier: json['weakest_tier'] as String? ?? 'Dead Zone',
      );
}

class RouteCheckResult {
  final List<RouteSegment> segments;
  final List<FloodStatus> floodWarnings;
  final bool hasDeadZone;
  final String checkedAt;

  const RouteCheckResult({
    required this.segments,
    required this.floodWarnings,
    required this.hasDeadZone,
    required this.checkedAt,
  });

  factory RouteCheckResult.fromJson(Map<String, dynamic> json) =>
      RouteCheckResult(
        segments: [
          for (final s in (json['segments'] as List? ?? []))
            RouteSegment.fromJson(s as Map<String, dynamic>),
        ],
        floodWarnings: [
          for (final w in (json['flood_warnings'] as List? ?? []))
            FloodStatus.fromJson(w as Map<String, dynamic>),
        ],
        hasDeadZone: json['has_dead_zone'] as bool? ?? false,
        checkedAt: json['checked_at'] as String? ?? '',
      );
}
