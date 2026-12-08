import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../widgets/carrier_pill.dart';
import '../../widgets/signal_radar.dart';
import '../../widgets/signal_tier_badge.dart';

class SignalCheckerScreen extends StatefulWidget {
  final double? initialLat;
  final double? initialLon;
  final String? initialLabel;

  const SignalCheckerScreen({
    super.key,
    this.initialLat,
    this.initialLon,
    this.initialLabel,
  });

  @override
  State<SignalCheckerScreen> createState() => _SignalCheckerScreenState();
}

class _SignalCheckerScreenState extends State<SignalCheckerScreen> {
  final _latController = TextEditingController();
  final _lonController = TextEditingController();
  String? _presetName;
  List<CarrierSignal>? _results;
  int? _selectedCarrier;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initialLat = widget.initialLat;
    final initialLon = widget.initialLon;
    if (initialLat != null && initialLon != null) {
      _presetName = widget.initialLabel;
      _latController.text = initialLat.toString();
      _lonController.text = initialLon.toString();
      _check();
    } else {
      _applyPreset(presetLocations.first);
    }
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
      setState(() {
        _results = results;
        _selectedCarrier = 0;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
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
          runSpacing: 4,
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
                decoration: const InputDecoration(labelText: 'Latitude'),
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
                decoration: const InputDecoration(labelText: 'Longitude'),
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
        if (_loading) const Padding(
          padding: EdgeInsets.only(top: 8),
          child: LinearProgressIndicator(),
        ),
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
          _resultsSummary(context),
          const SizedBox(height: 16),
          SignalRadar(
            results: _results!,
            selectedCarrierIndex: _selectedCarrier,
            onCarrierTap: (index) => setState(() => _selectedCarrier = index),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Radar shows each carrier\'s distance to its nearest tower. '
              'Tap a blip to highlight that carrier.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 12),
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

  Widget _resultsSummary(BuildContext context) {
    final best = _results!.first;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kEmerald.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kEmerald.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.emoji_events, color: kEmeraldLight),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Best in this area: ${best.carrier} '
              '(${best.estimatedRxDbm} dBm estimated)',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: kEmeraldLight,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultTile(BuildContext context, int rank, CarrierSignal result) {
    final selected = _selectedCarrier == rank - 1;
    final bars = SignalBars.fromDbm(result.estimatedRxDbm);
    return Card(
      color: selected ? kSlateLight : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: selected
            ? BorderSide(color: carrierColor(result.carrier))
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: carrierColor(result.carrier).withValues(alpha: 0.2),
                  child: Text(
                    '$rank',
                    style: TextStyle(
                      color: carrierColor(result.carrier),
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CarrierPill(carrier: result.carrier),
                const Spacer(),
                Text(
                  '${result.estimatedRxDbm} dBm',
                  style: const TextStyle(
                    color: kOnSurface,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 8),
                TierBadge(tier: result.tier),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 1; i <= 5; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Icon(
                      Icons.signal_cellular_alt,
                      size: 16 + i * 3.0,
                      color: i <= bars
                          ? _barsColor(result.tier)
                          : const Color(0xFF334765),
                    ),
                  ),
                const SizedBox(width: 10),
                Text(
                  '${SignalBars.labelFor(bars)} · '
                  '${result.distanceLabel} to nearest tower'
                  '${result.radio != null ? ' (${result.radio})' : ''}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _barsColor(String tier) {
    return switch (tier) {
      'Strong' => kEmeraldLight,
      'Fair' => kAmber,
      _ => kCrimson,
    };
  }
}
