import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:wavemesh_my/app.dart';
import 'package:wavemesh_my/state/app_state.dart';

void main() {
  testWidgets('Guest overview renders without authentication', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: const WaveMeshApp(),
      ),
    );
    await tester.pump();
    expect(find.text('WaveMeshMY'), findsWidgets);
    expect(find.text('State flood advisories'), findsOneWidget);
    expect(find.text('District signal health'), findsOneWidget);
    expect(find.text('Check Signal Strength (Consumer Demo)'), findsOneWidget);
    expect(find.text('Sign in for consumer tools or admin console'),
        findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('Consumer demo button unlocks consumer shell without auth', (
    WidgetTester tester,
  ) async {
    final appState = AppState();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: appState,
        child: const WaveMeshApp(),
      ),
    );
    await tester.pump();
    appState.enterDemoConsumer();
    await tester.pumpAndSettle();
    expect(find.text('WaveMeshMY — Consumer demo'), findsOneWidget);
    expect(find.text('Check a place'), findsOneWidget);
    expect(find.text('My signal'), findsOneWidget);
    expect(find.text('Check a route'), findsOneWidget);
  });
}
