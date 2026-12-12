import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../state/location_state.dart';
import '../../widgets/glass.dart';
import '../../widgets/jps_refresh_button.dart';
import '../../widgets/local_area_summary.dart';
import '../../widgets/location_pill.dart';
import '../../widgets/whats_new.dart';
import '../auth/login_screen.dart';
import '../consumer/signal_checker_screen.dart';

class PublicOverviewScreen extends StatefulWidget {
  const PublicOverviewScreen({super.key});

  @override
  State<PublicOverviewScreen> createState() => _PublicOverviewScreenState();
}

class _PublicOverviewScreenState extends State<PublicOverviewScreen> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('WaveMeshMY', style: Theme.of(context).textTheme.titleLarge),
        actions: const [WhatsNewBadge()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Monsoon connectivity, at a glance',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Your area\'s flood status and signal health — no scrolling '
                  'through every state. Check any spot in Malaysia without an '
                  'account, or sign in for personal tools.',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Row(
            children: [
              Flexible(child: LocationPill()),
              SizedBox(width: 8),
              JpsRefreshButton(),
            ],
          ),
          const SizedBox(height: 12),
          LocalAreaSummary(
            onDistrictTap: _openDistrictChecker,
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 54,
            child: FilledButton.icon(
              icon: const Icon(Icons.network_check_rounded),
              label: const Text('Check Signal Strength (Consumer Demo)'),
              onPressed: () => context.read<AppState>().enterDemoConsumer(),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 54,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.login_rounded),
              label: const Text('Sign in for consumer tools or admin console'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const LoginScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Tower locations are approximate and shown aggregated for '
            'privacy. Exact coordinates are available to authorized '
            'personnel only.',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _openDistrictChecker(DistrictHealth district) {
    final lat = district.lat;
    final lon = district.lon;
    if (lat == null || lon == null) return;
    context.read<LocationState>().selectDistrict(
          AreaLocation(district.district, district.state, lat, lon),
        );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SignalCheckerScreen(standalone: true),
      ),
    );
  }
}
