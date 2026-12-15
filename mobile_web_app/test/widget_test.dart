import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:wavemesh_my/app.dart';
import 'package:wavemesh_my/services/direct_jps_service.dart';

void main() {
  setUp(() {
    DirectJpsService.liveFetchEnabled = false;
  });

  testWidgets('Boots directly into map-first consumer UX without demo/admin UI',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    await tester.pumpWidget(const WaveMeshApp());
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Demo'), findsNothing);
    expect(find.textContaining('Consumer Demo'), findsNothing);
    expect(find.textContaining('Sign in'), findsNothing);

    expect(find.text('Skudai, Johor'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Maxis'), findsOneWidget);
    expect(find.text('CelcomDigi'), findsOneWidget);
    expect(find.text('U Mobile'), findsOneWidget);
    expect(find.text('Unifi'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);

    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Live Signal'), findsWidgets);
    expect(find.text('Route'), findsOneWidget);

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('Weather selector and bottom nav tabs respond to taps', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    await tester.pumpWidget(const WaveMeshApp());
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Clear'), findsOneWidget);
    expect(find.text('Moderate Rain'), findsOneWidget);
    expect(find.text('Heavy Monsoon'), findsOneWidget);

    await tester.tap(find.text('Heavy Monsoon'));
    await tester.pump(const Duration(milliseconds: 150));

    await tester.tap(find.text('Live Signal').last);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Android'), findsWidgets);

    await tester.tap(find.text('Route'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Check a route'), findsOneWidget);

    await tester.binding.setSurfaceSize(null);
  });
}
