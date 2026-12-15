import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:wavemesh_my/models/models.dart';
import 'package:wavemesh_my/widgets/source_pill.dart';

void main() {
  group('JpsSyncResult', () {
    test('parses a live JPS payload with real last_updated', () {
      final result = JpsSyncResult.fromJson({
        'status': 'live',
        'data_source': 'live_jps',
        'synced_at': '2026-12-08T23:10:00+08:00',
        'last_updated': '2026-12-08T23:00:00+08:00',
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
            'last_updated': '2026-12-08T23:00:00+08:00',
            'status': 'normal',
          },
        ],
      });
      expect(result.isLive, isTrue);
      expect(result.isUnavailable, isFalse);
      expect(result.dataSource, 'live_jps');
      expect(result.lastUpdated, '2026-12-08T23:00:00+08:00');
      expect(result.stations, hasLength(1));
      expect(result.stations.single.stationCode, 'JPS-SKU-01');
      expect(result.stations.single.currentLevelM, 14.12);
    });

    test('parses an explicit unavailable payload without fake stations', () {
      final result = JpsSyncResult.fromJson({
        'status': 'unavailable',
        'data_source': 'unavailable',
        'synced_at': '2026-12-08T23:10:00+08:00',
        'last_updated': null,
        'unavailable_reason': 'live InfoBanjir sync unavailable (timeout)',
        'stations': [],
      });
      expect(result.isLive, isFalse);
      expect(result.isUnavailable, isTrue);
      expect(result.lastUpdated, isNull);
      expect(result.unavailableReason, contains('timeout'));
      expect(result.stations, isEmpty);
    });

    test('defaults to unavailable when fields are missing', () {
      final result = JpsSyncResult.fromJson({});
      expect(result.dataSource, 'unavailable');
      expect(result.isLive, isFalse);
      expect(result.isUnavailable, isTrue);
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
      expect(find.text('Source: JPS InfoBanjir Unavailable'), findsNothing);
      expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);
    });

    testWidgets('unavailable data source shows explicit unavailable label',
        (tester) async {
      await pumpPill(tester, 'unavailable');
      expect(find.text('Source: JPS InfoBanjir Unavailable'), findsOneWidget);
      expect(find.text('Source: Live JPS InfoBanjir'), findsNothing);
      expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
    });

    testWidgets('unknown data source defaults to unavailable', (tester) async {
      await pumpPill(tester, null);
      expect(find.text('Source: JPS InfoBanjir Unavailable'), findsOneWidget);
    });
  });
}
