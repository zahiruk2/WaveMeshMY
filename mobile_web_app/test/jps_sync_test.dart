import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:wavemesh_my/models/models.dart';
import 'package:wavemesh_my/widgets/source_pill.dart';

void main() {
  group('JpsSyncResult', () {
    test('parses a live JPS payload', () {
      final result = JpsSyncResult.fromJson({
        'data_source': 'live_jps',
        'synced_at': '2026-12-08T23:10:00+08:00',
        'cached': false,
        'stations': [
          {
            'station_code': 'JPS-SKU-01',
            'station_name': 'Skudai River Station',
            'river': 'Sungai Skudai',
            'district': 'Skudai',
            'state': 'Johor',
            'current_level_m': 14.12,
            'read_time': '2026-12-08T23:00:00+08:00',
            'status': 'normal',
          },
        ],
      });
      expect(result.isLive, isTrue);
      expect(result.dataSource, 'live_jps');
      expect(result.stations, hasLength(1));
      expect(result.stations.single.stationCode, 'JPS-SKU-01');
      expect(result.stations.single.currentLevelM, 14.12);
    });

    test('parses a seed calibration fallback payload', () {
      final result = JpsSyncResult.fromJson({
        'data_source': 'seed_calibration',
        'synced_at': '2026-12-08T23:10:00+08:00',
        'fallback_reason': 'live InfoBanjir sync failed (timeout)',
        'stations': [
          {'station_code': 'JPS-SKU-01', 'current_level_m': 2.65},
        ],
      });
      expect(result.isLive, isFalse);
      expect(result.fallbackReason, contains('timeout'));
      expect(result.stations.single.currentLevelM, 2.65);
    });

    test('defaults to calibration seed when fields are missing', () {
      final result = JpsSyncResult.fromJson({});
      expect(result.dataSource, 'seed_calibration');
      expect(result.isLive, isFalse);
      expect(result.stations, isEmpty);
      expect(result.cached, isFalse);
    });
  });

  group('SourcePill', () {
    Future<void> pumpPill(WidgetTester tester, String? dataSource) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: SourcePill.jps(dataSource: dataSource)),
          ),
        ),
      );
    }

    testWidgets('live JPS data source shows live label and green dot',
        (tester) async {
      await pumpPill(tester, 'live_jps');
      expect(find.text('Source: Live JPS InfoBanjir'), findsOneWidget);
      expect(find.text('Source: JPS Calibration Seed'), findsNothing);
      expect(find.byIcon(Icons.dataset_outlined), findsNothing);
    });

    testWidgets('fallback data source shows calibration seed label',
        (tester) async {
      await pumpPill(tester, 'seed_calibration');
      expect(find.text('Source: JPS Calibration Seed'), findsOneWidget);
      expect(find.text('Source: Live JPS InfoBanjir'), findsNothing);
      expect(find.byIcon(Icons.dataset_outlined), findsOneWidget);
    });

    testWidgets('unknown data source defaults to calibration seed',
        (tester) async {
      await pumpPill(tester, null);
      expect(find.text('Source: JPS Calibration Seed'), findsOneWidget);
    });
  });
}
