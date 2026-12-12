import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../widgets/glass.dart';
import 'route_checker_screen.dart';
import 'signal_checker_screen.dart';
import 'telemetry_logger_screen.dart';

class ConsumerHomeScreen extends StatefulWidget {
  const ConsumerHomeScreen({super.key});

  @override
  State<ConsumerHomeScreen> createState() => _ConsumerHomeScreenState();
}

class _ConsumerHomeScreenState extends State<ConsumerHomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final isDemo = appState.email == null;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Flexible(
              child: Text(
                'WaveMeshMY',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(width: 8),
            if (isDemo) const DemoPill(),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: isDemo ? 'Exit demo' : 'Sign out',
            onPressed: () => context.read<AppState>().signOut(),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SegmentedTabs(
                labels: const ['Check a place', 'My signal', 'Check a route'],
                index: _tab,
                onChanged: (index) => setState(() => _tab = index),
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: const [
                  SignalCheckerScreen(),
                  TelemetryLoggerScreen(),
                  RouteCheckerScreen(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DemoPill extends StatelessWidget {
  const DemoPill({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: kEmerald.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: kEmerald.withValues(alpha: 0.4)),
      ),
      child: Text(
        'Demo',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: scheme.brightness == Brightness.light
              ? kEmeraldLight
              : const Color(0xFF34D399),
        ),
      ),
    );
  }
}
