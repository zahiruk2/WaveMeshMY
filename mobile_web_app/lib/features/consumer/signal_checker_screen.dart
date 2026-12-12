import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../state/location_state.dart';
import '../../widgets/carrier_pill.dart';
import '../../widgets/glass.dart';
import '../../widgets/jps_refresh_button.dart';
import '../../widgets/local_area_summary.dart';
import '../../widgets/location_pill.dart';
import '../../widgets/signal_radar.dart';
import '../../widgets/signal_tier_badge.dart';
import '../../widgets/source_pill.dart';
import '../../widgets/tower_map.dart';

class SignalCheckerScreen extends StatefulWidget {
  final double? initialLat;
  final double? initialLon;
  final String? initialLabel;
  final bool standalone;

  const SignalCheckerScreen({
    super.key,
    this.initialLat,
    this.initialLon,
    this.initialLabel,
    this.standalone = false,
  });

  @override
  State<SignalCheckerScreen> createState() => _SignalCheckerScreenState();
}

class _SignalCheckerScreenState extends State<SignalCheckerScreen> {
  List<CarrierSignal>? _results;
  List<NearbyTower>? _towers;
  bool _loading = false;
  String? _error;
  int? _selectedCarrier;
  bool _radarOpen = false;
  AreaLocation? _override;
  String? _manualLabel;
  LocationState? _locationState;
  int _viewMode = 0;
  List<MapTower>? _mapTowers;
  String? _mapLoadedKey;

  final _latController = TextEditingController();
  final _lonController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final lat = widget.initialLat;
    final lon = widget.initialLon;
    if (lat != null && lon != null) {
      _override = AreaLocation(
        widget.initialLabel ?? 'Selected point',
        '',
        lat,
        lon,
      );
      _latController.text = lat.toString();
      _lonController.text = lon.toString();
      _check();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final location = context.read<LocationState>();
    if (_locationState != location) {
      _locationState?.removeListener(_onLocationChanged);
      _locationState = location;
      location.addListener(_onLocationChanged);
      if (_override == null && _results == null) {
        _check();
      }
    }
  }

  @override
  void dispose() {
    _locationState?.removeListener(_onLocationChanged);
    _latController.dispose();
    _lonController.dispose();
    super.dispose();
  }

  void _onLocationChanged() {
    if (!mounted) return;
    setState(() {
      _override = null;
      _manualLabel = null;
    });
    _check();
  }

  AreaLocation get _location =>
      _override ?? _locationState?.current ?? fallbackLocation;

  Future<void> _check() async {
    final location = _location;
    setState(() {
      _loading = true;
      _error = null;
      _mapTowers = null;
      _mapLoadedKey = null;
    });
    try {
      final results = await ApiService.signalCheck(location.lat, location.lon);
      final towers = await ApiService.nearbyTowers(location.lat, location.lon);
      if (!mounted) return;
      setState(() {
        _results = results;
        _towers = towers;
        _selectedCarrier = 0;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _ensureMapTowers() async {
    final location = _location;
    final key =
        '${location.lat.toStringAsFixed(5)},${location.lon.toStringAsFixed(5)}';
    if (_mapLoadedKey == key && _mapTowers != null) return;
    if (_mapLoadedKey == key) return;
    setState(() => _mapLoadedKey = key);
    try {
      final result = await ApiService.towersBBox(
        location.lat - 0.06,
        location.lon - 0.06,
        location.lat + 0.06,
        location.lon + 0.06,
        limit: 300,
      );
      if (!mounted) return;
      setState(() => _mapTowers = result.towers);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _mapLoadedKey = null;
        });
      }
    }
  }

  Future<void> _checkManual() async {
    final lat = double.tryParse(_latController.text.trim());
    final lon = double.tryParse(_lonController.text.trim());
    if (lat == null || lon == null) {
      setState(() => _error = 'Enter a valid latitude and longitude.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _manualLabel = 'Custom coordinates';
    });
    try {
      final results = await ApiService.signalCheck(lat, lon);
      if (!mounted) return;
      setState(() {
        _results = results;
        _selectedCarrier = 0;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _buildBody(context);
    if (!widget.standalone) {
      return body;
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initialLabel ?? 'Check a place',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: body,
    );
  }

  Widget _buildBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        const Row(
          children: [
            Flexible(child: LocationPill()),
            SizedBox(width: 8),
            JpsRefreshButton(),
          ],
        ),
        if (context.watch<LocationState>().notice case final notice?)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              notice,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: 12),
        const LocalAreaSummary(),
        const SizedBox(height: 16),
        if (_loading)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Checking coverage…',
                style: TextStyle(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              const LinearProgressIndicator(minHeight: 3),
              const SizedBox(height: 16),
            ],
          ),
        if (_error != null) _errorCard(context),
        if (_results != null && _results!.isNotEmpty) ...[
          _verdictCard(context, _results!.first),
          const SizedBox(height: 12),
          SegmentedTabs(
            labels: const ['Radar / List', 'Interactive Map'],
            index: _viewMode,
            onChanged: (index) {
              setState(() => _viewMode = index);
              if (index == 1) _ensureMapTowers();
            },
          ),
          const SizedBox(height: 12),
          if (_viewMode == 1)
            _mapSection(context)
          else ...[
            _nearestTowersCard(context),
            const SizedBox(height: 12),
            _carrierRanking(context),
            const SizedBox(height: 12),
            _radarDrawer(context),
          ],
        ],
      ],
    );
  }

  Widget _mapSection(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final towers = _mapTowers;
    final location = _location;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassCard(
          padding: const EdgeInsets.all(6),
          child: towers == null
              ? const SizedBox(
                  height: 420,
                  child: Center(child: CircularProgressIndicator()),
                )
              : InteractiveTowerMap(
                  centerLat: location.lat,
                  centerLon: location.lon,
                  initialZoom: 13,
                  towers: towers,
                  referencePoint: LatLng(location.lat, location.lon),
                ),
        ),
        const SizedBox(height: 10),
        const MapLegend(),
        const SizedBox(height: 8),
        Text(
          'Carrier towers around ${location.district.isEmpty ? 'this point' : location.district}. '
          'Tap a pin to inspect the cell (radio, band, LAC/CID, predicted '
          'signal). Circles are OpenCelliD coverage estimates.',
          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        const SourcePill(source: 'OpenCelliD MCC 502'),
      ],
    );
  }

  Widget _errorCard(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      fill: Theme.of(context).colorScheme.error.withValues(alpha: 0.10),
      border: Theme.of(context).colorScheme.error.withValues(alpha: 0.35),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: kCrimson),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$_error',
              style: const TextStyle(fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: _loading ? null : _check,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _verdictCard(BuildContext context, CarrierSignal best) {
    final scheme = Theme.of(context).colorScheme;
    final bars = SignalBars.fromDbm(best.estimatedRxDbm);
    final label = SignalBars.labelFor(bars);
    final hint = switch (best.tier) {
      'Strong' => 'Calls and video should work well here.',
      'Fair' => 'Usable, but expect slower data indoors or in heavy rain.',
      _ => 'Little to no usable signal at this spot.',
    };
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TOP CARRIER VERDICT',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                best.carrier,
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(color: carrierColor(best.carrier)),
              ),
              const Spacer(),
              TierBadge(tier: best.tier),
            ],
          ),
          const SizedBox(height: 12),
          _barsRow(bars, 20),
          const SizedBox(height: 10),
          Text(
            '$label · ${best.distanceLabel} to its nearest tower'
            '${_location.district.isNotEmpty ? ' in ${_location.district}' : ''}',
            style: TextStyle(fontSize: 13.5, color: scheme.onSurface),
          ),
          const SizedBox(height: 4),
          Text(
            hint,
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _barsRow(int bars, double baseSize) {
    final active = switch (bars) {
      >= 4 => kEmeraldLight,
      3 => const Color(0xFF65A30D),
      2 => kAmber,
      1 => const Color(0xFFEA580C),
      _ => kCrimson,
    };
    return Row(
      children: [
        for (var i = 1; i <= 5; i++)
          Padding(
            padding: const EdgeInsets.only(right: 5),
            child: Icon(
              Icons.signal_cellular_alt_rounded,
              size: baseSize * 0.55 + i * (baseSize * 0.11),
              color: i <= bars
                  ? active
                  : Theme.of(context).colorScheme.onSurfaceVariant
                      .withValues(alpha: 0.35),
            ),
          ),
      ],
    );
  }

  Widget _nearestTowersCard(BuildContext context) {
    final towers = _towers;
    if (towers == null || towers.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TOP ${towers.length} TOWERS NEAR YOU',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < towers.length; i++) ...[
            if (i > 0)
              Divider(height: 14, color: scheme.outlineVariant),
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: carrierColor(towers[i].carrier)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      color: carrierColor(towers[i].carrier),
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              towers[i].carrier,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            towers[i].networkLabel,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        towers[i].district == null
                            ? 'Nearby tower'
                            : '${towers[i].district}, ${towers[i].state}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: kEmerald.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    towers[i].distanceLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: kEmeraldLight,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Approximate distances only — exact tower locations are visible '
            'to authorized personnel.',
            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          const SourcePill(source: 'Field Kit / OpenCelliD MCC 502'),
        ],
      ),
    );
  }

  Widget _carrierRanking(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ALL CARRIERS, RANKED',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < _results!.length; i++)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _selectedCarrier = i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: carrierColor(_results![i].carrier)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: carrierColor(_results![i].carrier),
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    CarrierPill(carrier: _results![i].carrier),
                    const Spacer(),
                    Text(
                      SignalBars.labelFor(
                        SignalBars.fromDbm(_results![i].estimatedRxDbm),
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 8),
                    TierBadge(tier: _results![i].tier),
                  ],
                ),
              ),
            ),
          Text(
            'Strong = calls and video should work well. Fair = usable, but '
            'slower data indoors or in heavy rain. Dead Zone = little to no '
            'usable signal.',
            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _radarDrawer(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(kGlassRadius),
            ),
            onTap: () => setState(() => _radarOpen = !_radarOpen),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  const Icon(
                    Icons.radar_rounded,
                    size: 20,
                    color: kEmeraldLight,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Radar & coordinates',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _radarOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: _radarOpen
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox(width: double.infinity, height: 0),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                children: [
                  if (_results != null && _results!.isNotEmpty) ...[
                    SignalRadar(
                      results: _results!,
                      selectedCarrierIndex: _selectedCarrier,
                      onCarrierTap: (index) =>
                          setState(() => _selectedCarrier = index),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Radar shows each carrier\'s distance to its nearest '
                      'tower. Tap a blip to highlight that carrier.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _latController,
                          decoration: const InputDecoration(
                            labelText: 'Latitude',
                          ),
                          keyboardType:
                              const TextInputType.numberWithOptions(
                            signed: true,
                            decimal: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _lonController,
                          decoration: const InputDecoration(
                            labelText: 'Longitude',
                          ),
                          keyboardType:
                              const TextInputType.numberWithOptions(
                            signed: true,
                            decimal: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _loading ? null : _checkManual,
                      icon: const Icon(Icons.pin_drop),
                      label: const Text('Check these coordinates'),
                    ),
                  ),
                  if (_manualLabel != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Showing results for $_manualLabel — tap the location '
                        'pill to return to your area.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
