import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:wavemesh_my/app.dart';
import 'package:wavemesh_my/state/app_state.dart';

void main() {
  testWidgets('Guest overview renders without authentication', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: const WaveMeshApp(),
      ),
    );
    await tester.pump();
    expect(find.text('WaveMeshMY'), findsWidgets);
    expect(find.text('State flood advisories'), findsOneWidget);
    expect(find.text('Sign in for consumer tools or admin console'),
        findsOneWidget);
  });
}
