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

int estimateRxDbm(
  double distanceM,
  String radio, {
  double hbM = baseStationHeightM,
}) {
  final freq = freqByRadio[radio] ?? 1800;
  return (txPowerDbm - pathLossDb(distanceM, freq, hbM: hbM)).round();
}

String tierForDbm(int dbm) {
  if (dbm >= strongThresholdDbm) return 'Strong';
  if (dbm >= fairThresholdDbm) return 'Fair';
  return 'Dead Zone';
}
