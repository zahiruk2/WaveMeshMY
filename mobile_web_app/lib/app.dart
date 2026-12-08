import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'features/admin/admin_console_screen.dart';
import 'features/consumer/consumer_home_screen.dart';
import 'features/guest/public_overview_screen.dart';
import 'state/app_state.dart';

class WaveMeshApp extends StatelessWidget {
  const WaveMeshApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WaveMeshMY',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const RootShell(),
    );
  }
}

class RootShell extends StatelessWidget {
  const RootShell({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return switch (appState.role) {
      AppRole.guest => const PublicOverviewScreen(),
      AppRole.consumer => const ConsumerHomeScreen(),
      AppRole.admin => const AdminConsoleScreen(),
    };
  }
}
