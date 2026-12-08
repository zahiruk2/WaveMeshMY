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
    final isDemo = appState.email == null;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'WaveMeshMY — ${appState.email ?? 'Consumer demo'}',
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: isDemo ? 'Exit demo' : 'Sign out',
              onPressed: () => context.read<AppState>().signOut(),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: EdgeInsets.symmetric(horizontal: 12),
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
