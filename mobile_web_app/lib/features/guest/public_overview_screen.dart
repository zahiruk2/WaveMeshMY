import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../state/app_state.dart';
import '../../widgets/state_flood_banner.dart';
import '../auth/login_screen.dart';
import '../consumer/signal_checker_screen.dart';

class PublicOverviewScreen extends StatefulWidget {
  const PublicOverviewScreen({super.key});

  @override
  State<PublicOverviewScreen> createState() => _PublicOverviewScreenState();
}

class _PublicOverviewScreenState extends State<PublicOverviewScreen> {
  List<FloodStatus>? _banners;
  List<DistrictHealth>? _health;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final results = await Future.wait([
        ApiService.floodStatus(),
        ApiService.districtHealth(),
      ]);
      setState(() {
        _banners = results[0] as List<FloodStatus>;
        _health = results[1] as List<DistrictHealth>;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  void _openDistrictChecker(DistrictHealth district) {
    final lat = district.lat;
    final lon = district.lon;
    if (lat == null || lon == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SignalCheckerScreen(
          initialLat: lat,
          initialLon: lon,
          initialLabel: '${district.district}, ${district.state}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WaveMeshMY'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _load,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Monsoon connectivity, at a glance',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Public overview of state flood advisories and general '
                      'signal health by district. Check signal strength '
                      'anywhere in Malaysia — no account needed — or sign in '
                      'for personal tools and the admin console.',
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Could not reach the WaveMeshMY backend.\n$_error',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
            _sectionTitle('State flood advisories'),
            if (_banners == null)
              const Center(child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ))
            else
              for (final banner in _banners!) FloodBanner(status: banner),
            _sectionTitle('District signal health'),
            if (_health == null)
              const Center(child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ))
            else ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Tap a district to check its signal strength right now.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              for (final district in _health!) _districtCard(district),
            ],
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                height: 54,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: kEmerald,
                    foregroundColor: const Color(0xFF04231A),
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  icon: const Icon(Icons.network_check),
                  label: const Text('Check Signal Strength (Consumer Demo)'),
                  onPressed: () =>
                      context.read<AppState>().enterDemoConsumer(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.login),
                label: const Text('Sign in for consumer tools or admin console'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const LoginScreen(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Tower locations are approximate and shown aggregated for '
                'privacy. Exact coordinates are available to authorized '
                'personnel only.',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(title, style: Theme.of(context).textTheme.titleSmall),
      );

  Widget _districtCard(DistrictHealth district) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openDistrictChecker(district),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: kEmerald.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.cell_tower, color: kEmeraldLight),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${district.district}, ${district.state}',
                      style: const TextStyle(
                        color: kOnSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${district.towerCount} towers · '
                      '${district.carriers.length} carriers: '
                      '${district.carriers.join(', ')}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: kEmeraldLight),
            ],
          ),
        ),
      ),
    );
  }
}
