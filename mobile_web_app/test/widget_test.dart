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

    // Single-carrier filter: no "All" chip, exactly the five carriers.
    expect(find.text('All'), findsNothing);
    expect(find.text('Maxis'), findsOneWidget);
    expect(find.text('CelcomDigi'), findsOneWidget);
    expect(find.text('U Mobile'), findsOneWidget);
    expect(find.text('Unifi'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);

    // Two focused tabs: Map and Live Signal (no Route).
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Live Signal'), findsWidgets);
    expect(find.text('Route'), findsNothing);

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

    await tester.dragUntilVisible(
      find.textContaining('Maxis towers in view'),
      find.byType(ListView).first,
      const Offset(0, -120),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Maxis towers in view'), findsOneWidget);

    await tester.tap(find.text('U Mobile'));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.dragUntilVisible(
      find.textContaining('U Mobile towers in view'),
      find.byType(ListView).first,
      const Offset(0, -120),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('U Mobile towers in view'), findsOneWidget);
    expect(find.textContaining('Maxis towers in view'), findsNothing);

    await tester.tap(find.text('Live Signal').last);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Android'), findsWidgets);

    await tester.binding.setSurfaceSize(null);
  });
}
