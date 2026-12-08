import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../widgets/signal_tier_badge.dart';

class SignalCheckerScreen extends StatefulWidget {
  const SignalCheckerScreen({super.key});

  @override
  State<SignalCheckerScreen> createState() => _SignalCheckerScreenState();
}

class _SignalCheckerScreenState extends State<SignalCheckerScreen> {
  final _latController = TextEditingController();
  final _lonController = TextEditingController();
  String? _presetName;
  List<CarrierSignal>? _results;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _applyPreset(presetLocations.first);
  }

  @override
  void dispose() {
    _latController.dispose();
    _lonController.dispose();
    super.dispose();
  }

  void _applyPreset(PresetLocation preset) {
    setState(() => _presetName = preset.name);
    _latController.text = preset.lat.toString();
    _lonController.text = preset.lon.toString();
  }

  Future<void> _check() async {
    final lat = double.tryParse(_latController.text.trim());
    final lon = double.tryParse(_lonController.text.trim());
    if (lat == null || lon == null) {
      setState(() => _error = 'Enter a valid latitude and longitude.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await ApiService.signalCheck(lat, lon);
      setState(() => _results = results);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Check signal at a location',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text(
          'Moving house or travelling? See which telco is likely to work '
          'best at a spot, and roughly how far you would be from its tower.',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final preset in presetLocations)
              ChoiceChip(
                label: Text(preset.name),
                selected: _presetName == preset.name,
                onSelected: (_) => _applyPreset(preset),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _latController,
                decoration: const InputDecoration(
                  labelText: 'Latitude',
                  border: OutlineInputBorder(),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _lonController,
                decoration: const InputDecoration(
                  labelText: 'Longitude',
                  border: OutlineInputBorder(),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _loading ? null : _check,
          icon: const Icon(Icons.pin_drop),
          label: const Text('Check signal here'),
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_results != null && _results!.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Best in this area: ${_results!.first.carrier}',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Colors.green.shade700,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _results!.length; i++)
            _resultTile(context, i + 1, _results![i]),
          const SizedBox(height: 8),
          Text(
            'Strong = calls and video should work well. Fair = usable, but '
            'expect slower data indoors or in heavy rain. Dead Zone = little '
            'to no usable signal at this spot.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _resultTile(BuildContext context, int rank, CarrierSignal result) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Text('$rank')),
        title: Text(result.carrier),
        subtitle: Text(
          'About ${result.distanceLabel} from the nearest ${result.carrier} '
          'tower (${result.servingDistrict ?? 'unknown area'})',
        ),
        trailing: TierBadge(tier: result.tier),
      ),
    );
  }
}
