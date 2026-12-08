import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../widgets/state_flood_banner.dart';
import '../auth/login_screen.dart';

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
                      'signal health by district. Sign in for personal tools: '
                      'check signal before you move, log your live signal, and '
                      'plan a route around dead zones.',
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
            else
              for (final district in _health!) _districtCard(district),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: FilledButton.icon(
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
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${district.district}, ${district.state}'),
            const SizedBox(height: 4),
            Text(
              '${district.towerCount} towers · ${district.carriers.length} '
              'carriers: ${district.carriers.join(', ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
