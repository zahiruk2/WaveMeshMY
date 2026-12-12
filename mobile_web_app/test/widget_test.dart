import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:wavemesh_my/app.dart';
import 'package:wavemesh_my/state/app_state.dart';
import 'package:wavemesh_my/widgets/whats_new.dart';

void main() {
  testWidgets('Guest overview renders local area without authentication', (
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
    expect(find.text('Skudai, Johor'), findsOneWidget);
    expect(find.text('Check Signal Strength (Consumer Demo)'), findsOneWidget);
    expect(find.text('Sign in for consumer tools or admin console'),
        findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('v1.2 badge opens the What\'s New changelog sheet', (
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
    expect(find.text('v1.2'), findsOneWidget);
    await tester.tap(find.byType(WhatsNewBadge));
    await tester.pumpAndSettle();
    expect(find.text("What's New"), findsOneWidget);
    expect(find.textContaining('Nationwide OpenCelliD Coverage Engine'), findsOneWidget);
    expect(find.textContaining('96,696 nationwide cells'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Monsoon Connectivity Baseline'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.textContaining('207 MCC 502 towers'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text("What's New"), findsNothing);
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
    expect(find.text('Demo'), findsOneWidget);
    expect(find.text('Check a place'), findsOneWidget);
    expect(find.text('My signal'), findsOneWidget);
    expect(find.text('Check a route'), findsOneWidget);
  });
}
