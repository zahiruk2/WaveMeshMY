import 'dart:math' as math;

double _log10(num x) => math.log(x) / math.ln10;

const freqByRadio = <String, double>{
  'GSM': 900,
  'UMTS': 2100,
  'LTE': 1800,
  'NR': 3500,
};

const txPowerDbm = 43.0;
const baseStationHeightM = 30.0;
const mobileHeightM = 1.5;

const strongThresholdDbm = -85;
const fairThresholdDbm = -105;

enum WeatherCondition {
  clear('Clear', '0 dB fade'),
  moderateRain('Moderate Rain', '-1.5 to -4.5 dB'),
  heavyMonsoon('Heavy Monsoon', '-4 to -11 dB');

  final String label;
  final String fadeHint;

  const WeatherCondition(this.label, this.fadeHint);
}

double haversineMeters(
  double lat1,
  double lon1,
  double lat2,
  double lon2,
) {
  const r = 6371000.0;
  final dLat = _rad(lat2 - lat1);
  final dLon = _rad(lon2 - lon1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_rad(lat1)) *
          math.cos(_rad(lat2)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  return 2 * r * math.asin(math.sqrt(a));
}

double _rad(double deg) => deg * math.pi / 180.0;

double pathLossDb(
  double distanceM,
  double freqMhz, {
  double hbM = baseStationHeightM,
  double hmM = mobileHeightM,
}) {
  final dKm = math.max(distanceM, 1.0) / 1000.0;
  final f = freqMhz;
  final aHm = (1.1 * _log10(f) - 0.7) * hmM - (1.56 * _log10(f) - 0.8);
  final slope = 44.9 - 6.55 * _log10(hbM);
  if (f <= 1500) {
    return 69.55 +
        26.16 * _log10(f) -
        13.82 * _log10(hbM) -
        aHm +
        slope * _log10(dKm);
  }
  return 46.3 +
      33.9 * _log10(f) -
      13.82 * _log10(hbM) -
      aHm +
      slope * _log10(dKm);
}

double weatherAttenuationDb(WeatherCondition weather, double freqMhz) {
  switch (weather) {
    case WeatherCondition.clear:
      return 0.0;
    case WeatherCondition.moderateRain:
      if (freqMhz >= 3000) return 4.5;
      if (freqMhz >= 1500) return 3.0;
      return 1.5;
    case WeatherCondition.heavyMonsoon:
      if (freqMhz >= 3000) return 11.0;
      if (freqMhz >= 1500) return 7.5;
      return 4.0;
  }
}

int estimateRxDbm(
  double distanceM,
  String radio, {
  double hbM = baseStationHeightM,
}) {
  final freq = freqByRadio[radio] ?? 1800;
  return (txPowerDbm - pathLossDb(distanceM, freq, hbM: hbM)).round();
}

int estimateRsrpDbm(
  double distanceM,
  double freqMhz, {
  WeatherCondition weather = WeatherCondition.clear,
  double hbM = baseStationHeightM,
}) {
  return (txPowerDbm -
          pathLossDb(distanceM, freqMhz, hbM: hbM) -
          weatherAttenuationDb(weather, freqMhz))
      .round();
}

double estimateThroughputMbps(
  int rsrpDbm, {
  String radio = 'LTE',
  WeatherCondition weather = WeatherCondition.clear,
}) {
  if (rsrpDbm <= -120) return 0.0;
  final peak = switch (radio.toUpperCase()) {
    'NR' || '5G' || '5G NR' => 240.0,
    'LTE' || '4G' || '4G LTE' => 65.0,
    'UMTS' || 'HSPA' || '3G' || '3G UMTS' => 12.0,
    'GSM' || '2G' || '2G GSM' => 0.2,
    _ => 65.0,
  };
  final double quality;
  if (rsrpDbm >= -65) {
    quality = 1.0;
  } else if (rsrpDbm >= -85) {
    quality = 0.65 + (rsrpDbm + 85) / 20.0 * 0.35;
  } else if (rsrpDbm >= -105) {
    quality = 0.15 + (rsrpDbm + 105) / 20.0 * 0.50;
  } else {
    quality = (rsrpDbm + 120) / 15.0 * 0.15;
  }
  final weatherFactor = switch (weather) {
    WeatherCondition.clear => 1.0,
    WeatherCondition.moderateRain => 0.90,
    WeatherCondition.heavyMonsoon => 0.78,
  };
  final raw = peak * quality.clamp(0.0, 1.0) * weatherFactor;
  return (raw * 10).round() / 10.0;
}

String tierForDbm(int dbm) {
  if (dbm >= strongThresholdDbm) return 'Strong';
  if (dbm >= fairThresholdDbm) return 'Fair';
  return 'Dead Zone';
}
