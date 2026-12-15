import 'package:flutter_test/flutter_test.dart';

import 'package:wavemesh_my/core/constants.dart';
import 'package:wavemesh_my/core/propagation.dart';
import 'package:wavemesh_my/core/time.dart';

void main() {
  group('SignalBars', () {
    test('maps dBm to 1-5 bars consistent with consumer tiers', () {
      expect(SignalBars.fromDbm(-70), 5);
      expect(SignalBars.fromDbm(-80), 4);
      expect(SignalBars.fromDbm(-90), 3);
      expect(SignalBars.fromDbm(-100), 2);
      expect(SignalBars.fromDbm(-110), 1);
      expect(SignalBars.fromDbm(-120), 0);
    });

    test('labels are plain language for consumers', () {
      expect(SignalBars.labelFor(5), 'Excellent');
      expect(SignalBars.labelFor(2), 'Fair');
      expect(SignalBars.labelFor(0), 'No signal');
    });
  });

  group('propagation', () {
    test('Okumura-Hata estimate decreases with distance', () {
      final near = estimateRxDbm(250, 'LTE');
      final mid = estimateRxDbm(500, 'LTE');
      final far = estimateRxDbm(1000, 'LTE');
      expect(near, greaterThan(mid));
      expect(mid, greaterThan(far));
    });

    test('taller antenna improves estimated signal', () {
      final short = estimateRxDbm(500, 'LTE', hbM: 30);
      final tall = estimateRxDbm(500, 'LTE', hbM: 45);
      expect(tall, greaterThan(short));
    });

    test('realistic macro EIRP produces -65 to -95 dBm near-tower readings',
        () {
      final near = estimateRxDbm(250, 'LTE');
      final far = estimateRxDbm(1000, 'LTE');
      expect(near, inExclusiveRange(-85, -65));
      expect(far, inExclusiveRange(-95, -85));
    });

    test('distance is converted meters to kilometers before path loss', () {
      final at250m = estimateRxDbm(250, 'LTE');
      final at1km = estimateRxDbm(1000, 'LTE');
      expect(at250m, greaterThan(-100));
      expect(at1km, greaterThan(-100));
      expect(at1km, lessThan(at250m));
    });

    test('tier thresholds match backend (-85 strong, -105 fair)', () {
      expect(tierForDbm(-85), 'Strong');
      expect(tierForDbm(-105), 'Fair');
      expect(tierForDbm(-106), 'Dead Zone');
    });

    test('ITU-R P.838 rain fade never improves signal and cuts throughput', () {
      final clearDbm = estimateRsrpDbm(
        600,
        1800,
        weather: WeatherCondition.clear,
      );
      final rainDbm = estimateRsrpDbm(
        600,
        1800,
        weather: WeatherCondition.moderateRain,
      );
      final monsoonDbm = estimateRsrpDbm(
        600,
        1800,
        weather: WeatherCondition.heavyMonsoon,
      );
      expect(clearDbm, greaterThanOrEqualTo(rainDbm));
      expect(rainDbm, greaterThanOrEqualTo(monsoonDbm));

      final clearMbps = estimateThroughputMbps(
        clearDbm,
        radio: 'LTE',
        weather: WeatherCondition.clear,
      );
      final monsoonMbps = estimateThroughputMbps(
        monsoonDbm,
        radio: 'LTE',
        weather: WeatherCondition.heavyMonsoon,
      );
      expect(clearMbps, greaterThan(monsoonMbps));
      expect(estimateThroughputMbps(-125, radio: 'LTE'), 0.0);
    });
  });

  group('formatMyt', () {
    test('formats UTC timestamp in Malaysian time', () {
      expect(
        formatMyt('2026-12-08T08:05:00+00:00'),
        '8 Dec 2026, 4:05 PM MYT',
      );
    });

    test('handles Z-suffixed timestamps', () {
      expect(
        formatMyt('2026-12-07T16:00:00Z'),
        '8 Dec 2026, 12:00 AM MYT',
      );
    });

    test('handles already-offset timestamps and bad input', () {
      expect(formatMyt('2026-12-08T20:30:00+08:00'), '8 Dec 2026, 8:30 PM MYT');
      expect(formatMyt(null), '—');
      expect(formatMyt('not-a-date'), 'not-a-date');
    });

    test('short format trims to day and clock time', () {
      expect(formatMytShort('2026-12-08T08:05:00+00:00'), '8 Dec, 4:05pm');
    });
  });
}
