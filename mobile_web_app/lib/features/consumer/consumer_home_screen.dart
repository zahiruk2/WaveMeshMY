import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import 'route_checker_screen.dart';
import 'signal_checker_screen.dart';
import 'telemetry_logger_screen.dart';

class ConsumerHomeScreen extends StatelessWidget {
  const ConsumerHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('WaveMeshMY — ${appState.email ?? 'Consumer'}'),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Sign out',
              onPressed: () => context.read<AppState>().signOut(),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Check a place'),
              Tab(text: 'My signal'),
              Tab(text: 'Check a route'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            SignalCheckerScreen(),
            TelemetryLoggerScreen(),
            RouteCheckerScreen(),
          ],
        ),
      ),
    );
  }
}
