import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:wavemesh_my/core/constants.dart';
import 'package:wavemesh_my/models/models.dart';

void main() {
  group('carrierByMnc (MCC 502)', () {
    test('maps the v1.2 MNC set including CelcomDigi 13', () {
      expect(carrierByMnc[12], 'Maxis');
      expect(carrierByMnc[17], 'Maxis');
      expect(carrierByMnc[13], 'CelcomDigi');
      expect(carrierByMnc[19], 'CelcomDigi');
      expect(carrierByMnc[18], 'U Mobile');
      expect(carrierByMnc[153], 'Unifi');
      expect(carrierByMnc[152], 'Yes');
      expect(carrierByMnc[158], isNull);
    });

    test('carrier colors match the map legend scheme', () {
      expect(carrierColor('Maxis'), const Color(0xFF10B981));
      expect(carrierColor('CelcomDigi'), const Color(0xFF2563EB));
      expect(carrierColor('U Mobile'), const Color(0xFFEA580C));
      expect(carrierColor('Unifi'), const Color(0xFF7C3AED));
      expect(carrierColor('Yes'), const Color(0xFFC026D3));
      expect(carrierColor('Other MY Carrier'), const Color(0xFF5B6B7F));
    });
  });

  group('MapTower', () {
    test('parses an /api/towers/bbox tower payload', () {
      final tower = MapTower.fromJson({
        'mcc': 502,
        'mnc': 13,
        'carrier': 'CelcomDigi',
        'radio': 'LTE',
        'generation': '4G',
        'band': '1800 MHz',
        'lat': 2.7297,
        'lon': 101.9384,
        'district': 'Seremban',
        'state': 'Negeri Sembilan',
        'lac': 210,
        'cid': 20002,
        'freq_mhz': 1800,
        'range_m': 1200,
        'samples': 48,
        'source': 'OpenCelliD MCC 502',
      });
      expect(tower.carrier, 'CelcomDigi');
      expect(tower.generation, '4G');
      expect(tower.band, '1800 MHz');
      expect(tower.lac, 210);
      expect(tower.cid, 20002);
      expect(tower.locationLabel, 'Seremban, Negeri Sembilan');
    });

    test('falls back to Malaysia when district is missing', () {
      final tower = MapTower.fromJson({
        'mnc': 12,
        'lat': 3.1,
        'lon': 101.6,
      });
      expect(tower.locationLabel, 'Malaysia');
      expect(tower.radio, 'LTE');
      expect(tower.mcc, 502);
    });
  });

  group('TowerBboxResult', () {
    test('parses viewport response with carrier breakdown', () {
      final result = TowerBboxResult.fromJson({
        'count': 2,
        'truncated': false,
        'carrier_counts': {'Maxis': 5, 'CelcomDigi': 3},
        'source': 'OpenCelliD MCC 502',
        'towers': [
          {'mnc': 12, 'lat': 3.1, 'lon': 101.6, 'carrier': 'Maxis'},
          {'mnc': 13, 'lat': 3.2, 'lon': 101.7, 'carrier': 'CelcomDigi'},
        ],
      });
      expect(result.count, 2);
      expect(result.truncated, isFalse);
      expect(result.carrierCounts['Maxis'], 5);
      expect(result.towers, hasLength(2));
      expect(result.towers.last.carrier, 'CelcomDigi');
    });
  });

  group('DatasetSummary and ImportStats', () {
    test('parses the dataset-summary payload', () {
      final summary = DatasetSummary.fromJson({
        'data_source': 'opencellid_mcc502',
        'db_available': true,
        'dataset': 'OpenCelliD MCC 502 (Malaysia)',
        'total_towers': 96696,
        'carrier_counts': {
          'CelcomDigi': 55384,
          'Maxis': 29007,
          'Other MY Carrier': 5098,
        },
        'source_file': '502.csv',
        'generated_at': '2026-12-13T00:00:00+00:00',
        'district_count': 23,
      });
      expect(summary.dbAvailable, isTrue);
      expect(summary.totalTowers, 96696);
      expect(summary.carrierCounts['Other MY Carrier'], 5098);
      expect(summary.districtCount, 23);
    });

    test('parses import stats from the admin CSV upload endpoint', () {
      final stats = ImportStats.fromJson({
        'source': 'cells.csv',
        'rows_parsed': 100,
        'towers_inserted': 90,
        'duplicates_skipped': 10,
        'total_towers_in_db': 96786,
        'carrier_breakdown': {'Maxis': 40, 'Other MY Carrier': 5},
      });
      expect(stats.rowsParsed, 100);
      expect(stats.towersInserted, 90);
      expect(stats.duplicatesSkipped, 10);
      expect(stats.totalTowersInDb, 96786);
      expect(stats.carrierBreakdown['Maxis'], 40);
    });
  });
}
