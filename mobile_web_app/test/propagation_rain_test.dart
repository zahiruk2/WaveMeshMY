import 'package:flutter_test/flutter_test.dart';

import 'package:wavemesh_my/core/propagation.dart';

void main() {
  group('ITU-R P.838 specific attenuation', () {
    test('gamma_R = k R^alpha scales with rain rate at every band', () {
      for (final band in ituRP838Bands) {
        final clear =
            rainSpecificAttenuationDbPerKm(band.freqMhz.toDouble(), 0);
        final moderate =
            rainSpecificAttenuationDbPerKm(band.freqMhz.toDouble(), 15);
        final monsoon =
            rainSpecificAttenuationDbPerKm(band.freqMhz.toDouble(), 65);
        expect(clear, 0.0);
        expect(monsoon, greaterThan(moderate));
        expect(moderate, greaterThan(0.0));
      }
    });

    test('gamma_R increases with frequency across Malaysian cellular bands', () {
      final low = rainSpecificAttenuationDbPerKm(700, 65);
      final mid = rainSpecificAttenuationDbPerKm(1800, 65);
      final high = rainSpecificAttenuationDbPerKm(3500, 65);
      expect(mid, greaterThan(low));
      expect(high, greaterThan(mid));
    });

    test('sub-GHz rain fade stays negligible in heavy monsoon rain', () {
      expect(rainSpecificAttenuationDbPerKm(700, 65), lessThan(0.01));
      expect(rainSpecificAttenuationDbPerKm(900, 65), lessThan(0.01));
    });

    test('n78 5G fade at 65 mm/h is well under 1 dB/km', () {
      expect(rainSpecificAttenuationDbPerKm(3500, 65), lessThan(1.0));
    });

    test('interpolates between bands for UMTS 2100 MHz', () {
      final at1800 = rainSpecificAttenuationDbPerKm(1800, 65);
      final at2100 = rainSpecificAttenuationDbPerKm(2100, 65);
      final at2600 = rainSpecificAttenuationDbPerKm(2600, 65);
      expect(at2100, greaterThan(at1800));
      expect(at2100, lessThan(at2600));
    });
  });

  group('weatherAttenuationDb', () {
    test('clear sky produces zero fade at every band', () {
      for (final band in ituRP838Bands) {
        expect(
          weatherAttenuationDb(
            WeatherCondition.clear,
            band.freqMhz.toDouble(),
          ),
          0.0,
        );
      }
    });

    test('fade scales linearly with effective path length', () {
      final short = weatherAttenuationDb(
        WeatherCondition.heavyMonsoon,
        3500,
        pathKm: 1.0,
      );
      final long = weatherAttenuationDb(
        WeatherCondition.heavyMonsoon,
        3500,
        pathKm: 10.0,
      );
      expect(long, closeTo(short * 10, 1e-9));
    });

    test('defaults to the documented effective path length', () {
      final gamma = rainSpecificAttenuationDbPerKm(
        3500,
        WeatherCondition.heavyMonsoon.rainMmPerHour,
      );
      expect(
        weatherAttenuationDb(WeatherCondition.heavyMonsoon, 3500),
        closeTo(gamma * defaultRainPathKm, 1e-9),
      );
    });
  });

  group('WeatherCondition', () {
    test('models the documented Malaysian rain rates', () {
      expect(WeatherCondition.clear.rainMmPerHour, 0.0);
      expect(WeatherCondition.moderateRain.rainMmPerHour, 15.0);
      expect(WeatherCondition.heavyMonsoon.rainMmPerHour, 65.0);
    });
  });
}
