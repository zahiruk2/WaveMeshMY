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

/// Effective rain-path length used when the caller has no distance context.
const defaultRainPathKm = 5.0;

/// ITU-R P.838 specific-attenuation coefficients for the Malaysian cellular
/// bands (k in dB/km per (mm/h)^alpha), log-log interpolated from the
/// P.838 horizontal/vertical polarization coefficient curves at each band
/// centre: 700 MHz LTE Band 28, 900 MHz Band 8, 1800 MHz Band 3,
/// 2600 MHz Band 7, and 3500 MHz 5G NR n78.
class ItuRP838Band {
  final int freqMhz;
  final double kH;
  final double aH;
  final double kV;
  final double aV;

  const ItuRP838Band(this.freqMhz, this.kH, this.aH, this.kV, this.aV);
}

const ituRP838Bands = <ItuRP838Band>[
  ItuRP838Band(700, 1.41e-5, 0.919, 1.68e-5, 0.813),
  ItuRP838Band(900, 2.16e-5, 0.954, 2.57e-5, 0.846),
  ItuRP838Band(1800, 7.05e-5, 1.051, 8.33e-5, 0.935),
  ItuRP838Band(2600, 1.33e-4, 1.103, 1.56e-4, 0.983),
  ItuRP838Band(3500, 2.20e-4, 1.144, 2.57e-4, 1.022),
];

enum WeatherCondition {
  clear('Clear', '0 mm/h · no rain fade', 0.0),
  moderateRain('Moderate Rain', '15 mm/h · ITU-R P.838', 15.0),
  heavyMonsoon('Heavy Monsoon', '65 mm/h · ITU-R P.838', 65.0);

  final String label;
  final String fadeHint;
  final double rainMmPerHour;

  const WeatherCondition(this.label, this.fadeHint, this.rainMmPerHour);
}

/// ITU-R P.838 specific attenuation gamma_R = k * R^alpha in dB/km for the
/// rain rate [mm/h] at the given frequency, using the slant-45 average of
/// the horizontal and vertical polarization coefficients.
double rainSpecificAttenuationDbPerKm(double freqMhz, double rainMmPerHour) {
  if (rainMmPerHour <= 0) return 0.0;
  final k = _bandCoefficient(freqMhz, (b) => (b.kH + b.kV) / 2);
  final alpha = _bandCoefficient(freqMhz, (b) => (b.aH + b.aV) / 2);
  return k * math.pow(rainMmPerHour, alpha).toDouble();
}

double _bandCoefficient(double freqMhz, double Function(ItuRP838Band) pick) {
  if (freqMhz <= ituRP838Bands.first.freqMhz) return pick(ituRP838Bands.first);
  if (freqMhz >= ituRP838Bands.last.freqMhz) return pick(ituRP838Bands.last);
  for (var i = 0; i + 1 < ituRP838Bands.length; i++) {
    final lo = ituRP838Bands[i];
    final hi = ituRP838Bands[i + 1];
    if (freqMhz >= lo.freqMhz && freqMhz <= hi.freqMhz) {
      final weight = _log10(freqMhz / lo.freqMhz) /
          _log10(hi.freqMhz / lo.freqMhz);
      final loValue = pick(lo);
      final hiValue = pick(hi);
      return loValue + (hiValue - loValue) * weight;
    }
  }
  return pick(ituRP838Bands.last);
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

/// Total rain fade in dB: ITU-R P.838 specific attenuation (dB/km) times the
/// effective path length. Defaults to [defaultRainPathKm] when the caller
/// has no distance context; pass `pathKm` for per-link estimates.
double weatherAttenuationDb(
  WeatherCondition weather,
  double freqMhz, {
  double? pathKm,
}) {
  final gamma =
      rainSpecificAttenuationDbPerKm(freqMhz, weather.rainMmPerHour);
  return gamma * (pathKm ?? defaultRainPathKm);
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
          weatherAttenuationDb(
            weather,
            freqMhz,
            pathKm: math.max(distanceM, 1.0) / 1000.0,
          ))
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
