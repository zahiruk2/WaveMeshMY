import 'dart:async' show Timer;
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/propagation.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/offline_tower_service.dart';
import '../../services/telemetry_service.dart';
import '../../state/location_state.dart';
import '../../widgets/carrier_pill.dart';
import '../../widgets/glass.dart';
import '../../widgets/jps_refresh_button.dart';
import '../../widgets/local_area_summary.dart';
import '../../widgets/location_pill.dart';
import '../../widgets/signal_tier_badge.dart';
import '../../widgets/tower_map.dart';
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
    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: IndexedStack(
              index: _tab,
              children: const [
                _MapExplorerTab(),
                TelemetryLoggerScreen(),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: _FloatingBottomNav(
                index: _tab,
                onChanged: (index) => setState(() => _tab = index),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingBottomNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;

  const _FloatingBottomNav({
    required this.index,
    required this.onChanged,
  });

  static const _items = [
    (label: 'Map', icon: Icons.map_rounded),
    (label: 'Live Signal', icon: Icons.sensors_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      borderRadius: BorderRadius.circular(999),
      padding: const EdgeInsets.all(5),
      blurSigma: 22,
      child: Row(
        children: [
          for (var i = 0; i < _items.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: i == index
                        ? (light
                            ? kEmerald.withValues(alpha: 0.16)
                            : Colors.white.withValues(alpha: 0.16))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                    border: i == index
                        ? Border.all(color: kEmerald.withValues(alpha: 0.45))
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _items[i].icon,
                        size: 18,
                        color: i == index
                            ? kEmeraldLight
                            : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                i == index ? FontWeight.w800 : FontWeight.w600,
                            color: i == index
                                ? kEmeraldLight
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CarrierMetric {
  final String carrier;
  final int rsrpDbm;
  final double throughputMbps;
  final double distanceM;
  final String tier;
  final String radioLabel;
  final bool isLive;

  const _CarrierMetric({
    required this.carrier,
    required this.rsrpDbm,
    required this.throughputMbps,
    required this.distanceM,
    required this.tier,
    required this.radioLabel,
    this.isLive = false,
  });

  String get distanceLabel => isLive
      ? 'live serving cell'
      : distanceM >= 1000
          ? '${(distanceM / 1000).toStringAsFixed(1)} km'
          : '${distanceM.round()} m';
}

/// Staggered entrance: fade + rise driven by one immediately-started
/// AnimationController, with the item's delay folded into an Interval so no
/// pending timers are left behind.
class _StaggeredEntrance extends StatefulWidget {
  final Widget child;
  final int index;

  const _StaggeredEntrance({super.key, required this.child, required this.index});

  @override
  State<_StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<_StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    final start = (widget.index * 0.09).clamp(0.0, 0.55);
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1.0, curve: Curves.easeOutCubic),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.08),
          end: Offset.zero,
        ).animate(_animation),
        child: widget.child,
      ),
    );
  }
}

class _MapExplorerTab extends StatefulWidget {
  const _MapExplorerTab();

  @override
  State<_MapExplorerTab> createState() => _MapExplorerTabState();
}

class _MapExplorerTabState extends State<_MapExplorerTab>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  late final AnimationController _cameraAnim;
  LocationState? _locationState;

  LatLng _pinnedPoint = LatLng(fallbackLocation.lat, fallbackLocation.lon);
  bool _suppressNextLocationSync = false;

  /// Carrier shown on the map. [null] means "follow the active SIM carrier";
  /// the user's chip taps override it until the app restarts.
  String? _selectedCarrier;
  String? _simCarrier;

  String get _effectiveCarrier => _selectedCarrier ?? _simCarrier ?? 'Maxis';

  WeatherCondition _weather = WeatherCondition.clear;

  List<MapTower> _towers = const [];
  List<CarrierSignal>? _signalResults;
  bool _loading = false;
  String? _error;
  CellSample? _liveCell;
  Timer? _liveCellTimer;
  DateTime _lastDiscoveredReload = DateTime.fromMillisecondsSinceEpoch(0);

  LatLng _animStart = LatLng(fallbackLocation.lat, fallbackLocation.lon);
  LatLng _animEnd = LatLng(fallbackLocation.lat, fallbackLocation.lon);
  double _zoomStart = 13.5;
  double _zoomEnd = 13.5;

  @override
  void initState() {
    super.initState();
    _cameraAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    )..addListener(_onCameraTick);
    if (TelemetryService.isSupportedPlatform) {
      _pollServingCell();
      _liveCellTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => _pollServingCell(),
      );
    }
  }

  @override
  void dispose() {
    _liveCellTimer?.cancel();
    _locationState?.removeListener(_onLocationStateChanged);
    _cameraAnim.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _pollServingCell() async {
    final result = await TelemetryService.readCellInfo();
    if (!mounted) return;
    final sample = result.sample;
    if (sample == null) return;
    final previousSimCarrier = _simCarrier;
    final simCarrier = _carrierForLiveCell(
      sample.mnc,
      sample.operatorName,
      selectedCarrier: _selectedCarrier,
    );
    setState(() => _liveCell = sample);
    if (simCarrier != null && _simCarrier == null) {
      _simCarrier = simCarrier;
    } else if (simCarrier != null && previousSimCarrier != simCarrier) {
      _simCarrier = simCarrier;
    }
    if (_selectedCarrier == null && _simCarrier != previousSimCarrier) {
      _loadForPoint(_pinnedPoint);
    }
    await _recordDiscoveredCell(sample);
  }

  /// Resolve the carrier for a live modem reading. Unifi SIMs report their
  /// domestic MOCN roaming partners (502-13/502-19) when native 502-153
  /// towers are out of reach, so an Unifi selection claims those cells.
  String? _carrierForLiveCell(
    int? mnc,
    String? operatorName, {
    String? selectedCarrier,
  }) {
    if (mnc == null) return null;
    final name = operatorName?.toLowerCase() ?? '';
    if (name.contains('unifi')) return 'Unifi';
    if (selectedCarrier == 'Unifi' &&
        unifiMocnFallbackMncs.contains(mnc)) {
      return 'Unifi';
    }
    return carrierByMnc[mnc];
  }

  Future<void> _recordDiscoveredCell(CellSample sample) async {
    if (sample.mnc == null || sample.lat == null || sample.lon == null) {
      return;
    }
    final location = _locationState?.current;
    try {
      final isNew = await OfflineTowerService.instance.recordDiscoveredCell(
        sample,
        district: location?.district,
        state: location?.state,
      );
      final belongsToSelectedCarrier =
          OfflineTowerService.mncsFor(_effectiveCarrier)
              .contains(sample.mnc) ||
          (_effectiveCarrier == 'Unifi' &&
              unifiMocnFallbackMncs.contains(sample.mnc));
      if (isNew &&
          belongsToSelectedCarrier &&
          mounted &&
          DateTime.now().difference(_lastDiscoveredReload) >
              const Duration(seconds: 10)) {
        _lastDiscoveredReload = DateTime.now();
        _loadForPoint(_pinnedPoint);
      }
    } on Exception {
      // Discovered-tower tracking silently degrades on platforms without
      // on-device storage (web, host tests).
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final location = context.read<LocationState>();
    if (_locationState != location) {
      _locationState?.removeListener(_onLocationStateChanged);
      _locationState = location;
      location.addListener(_onLocationStateChanged);
      _pinnedPoint = LatLng(location.current.lat, location.current.lon);
      _loadForPoint(_pinnedPoint);
    }
  }

  void _onCameraTick() {
    final t = Curves.easeOutCubic.transform(_cameraAnim.value);
    final lat = _animStart.latitude +
        (_animEnd.latitude - _animStart.latitude) * t;
    final lon = _animStart.longitude +
        (_animEnd.longitude - _animStart.longitude) * t;
    final zoom = _zoomStart + (_zoomEnd - _zoomStart) * t;
    try {
      _mapController.move(LatLng(lat, lon), zoom);
    } catch (_) {
      // MapController may not be attached yet during widget tests.
    }
  }

  void _animateCameraTo(LatLng dest, {double? targetZoom}) {
    LatLng currentCenter = _pinnedPoint;
    double currentZoom = 13.5;
    try {
      currentCenter = _mapController.camera.center;
      currentZoom = _mapController.camera.zoom;
    } catch (_) {}
    _animStart = currentCenter;
    _animEnd = dest;
    _zoomStart = currentZoom;
    _zoomEnd = targetZoom ?? math.max(currentZoom, 13.5);
    _cameraAnim.forward(from: 0);
  }

  void _onLocationStateChanged() {
    if (!mounted) return;
    if (_suppressNextLocationSync) {
      _suppressNextLocationSync = false;
      return;
    }
    final loc = _locationState?.current;
    if (loc == null) return;
    final next = LatLng(loc.lat, loc.lon);
    setState(() => _pinnedPoint = next);
    _animateCameraTo(next, targetZoom: 13.5);
    _loadForPoint(next);
  }

  void _onMapTap(LatLng point) {
    setState(() => _pinnedPoint = point);
    _suppressNextLocationSync = true;
    context
        .read<LocationState>()
        .selectCoordinates(point.latitude, point.longitude);
    _animateCameraTo(point);
    _loadForPoint(point);
  }

  void _selectCarrier(String carrier) {
    if (carrier == _effectiveCarrier) return;
    setState(() => _selectedCarrier = carrier);
    _loadForPoint(_pinnedPoint);
  }

  Future<void> _loadForPoint(LatLng point) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final carrier = _effectiveCarrier;
      final bboxFuture = ApiService.towersBBox(
        point.latitude - 0.045,
        point.longitude - 0.045,
        point.latitude + 0.045,
        point.longitude + 0.045,
        limit: 300,
        carrier: carrier,
      );
      final signalFuture =
          ApiService.signalCheck(point.latitude, point.longitude);
      final results = await Future.wait([bboxFuture, signalFuture]);
      if (!mounted) return;
      final bbox = results[0] as TowerBboxResult;
      final signals = results[1] as List<CarrierSignal>;
      setState(() {
        // The SQLite query already filtered rows to the selected carrier's
        // MNC set (plus Unifi MOCN widening and discovered serving cells).
        _towers = bbox.towers;
        _signalResults = signals;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<MapTower> get _visibleTowers {
    return [
      for (final t in _towers)
        if (t.carrier == _effectiveCarrier ||
            (_effectiveCarrier == 'Unifi' &&
                unifiMocnFallbackMncs.contains(t.mnc)))
          t,
    ];
  }

  List<_CarrierMetric> _computeMetrics(LocationState location) {
    final byCarrier = <String, _CarrierMetric>{};
    for (final tower in _towers) {
      if (!majorCarriers.contains(tower.carrier)) continue;
      final dist = haversineMeters(
        _pinnedPoint.latitude,
        _pinnedPoint.longitude,
        tower.lat,
        tower.lon,
      );
      final freq = (tower.freqMhz ?? 1800).toDouble();
      final rsrp = estimateRsrpDbm(dist, freq, weather: _weather);
      final existing = byCarrier[tower.carrier];
      if (existing == null || rsrp > existing.rsrpDbm) {
        byCarrier[tower.carrier] = _CarrierMetric(
          carrier: tower.carrier,
          rsrpDbm: rsrp,
          throughputMbps: estimateThroughputMbps(
            rsrp,
            radio: tower.radio,
            weather: _weather,
          ),
          distanceM: dist,
          tier: tierForDbm(rsrp),
          radioLabel: tower.generation.isNotEmpty
              ? '${tower.generation} ${tower.radio}'
              : tower.radio,
        );
      }
    }

    for (final signal in (_signalResults ?? const <CarrierSignal>[])) {
      if (byCarrier.containsKey(signal.carrier)) continue;
      final radio = signal.radio ?? 'LTE';
      final freq = freqByRadio[radio] ?? 1800;
      final rsrp = (signal.estimatedRxDbm -
              weatherAttenuationDb(
                _weather,
                freq,
                pathKm: signal.distanceM / 1000.0,
              ))
          .round();
      byCarrier[signal.carrier] = _CarrierMetric(
        carrier: signal.carrier,
        rsrpDbm: rsrp,
        throughputMbps: estimateThroughputMbps(
          rsrp,
          radio: radio,
          weather: _weather,
        ),
        distanceM: signal.distanceM,
        tier: tierForDbm(rsrp),
        radioLabel: radio,
      );
    }

    _applyLiveServingCellFallback(byCarrier, location);

    final list = byCarrier.values.toList()
      ..sort((a, b) => b.rsrpDbm.compareTo(a.rsrpDbm));
    return list;
  }

  /// When the offline tower database has no nearby site for the active SIM
  /// carrier (e.g. Unifi MNC 153 towers are sparse and the nearest is >10 km
  /// away), trust the modem's live registered serving-cell RSRP instead of
  /// labelling the user's actual location a dead zone. Unifi MOCN roaming
  /// (502-13/502-19 serving cells) is claimed by the Unifi selection. Only
  /// applies while the map pin sits within 1 km of the detected GPS position.
  void _applyLiveServingCellFallback(
    Map<String, _CarrierMetric> byCarrier,
    LocationState location,
  ) {
    final live = _liveCell;
    if (live == null || live.dbm == null || live.mnc == null) return;
    if (!location.isDetected) return;
    final gps = location.current;
    final pinToGpsM = haversineMeters(
      _pinnedPoint.latitude,
      _pinnedPoint.longitude,
      gps.lat,
      gps.lon,
    );
    if (pinToGpsM > 1000) return;
    final carrier = _carrierForLiveCell(
      live.mnc,
      live.operatorName,
      selectedCarrier: _selectedCarrier,
    );
    if (carrier == null) return;
    final existing = byCarrier[carrier];
    if (existing != null && !existing.isLive && existing.distanceM <= 10000) {
      return;
    }
    final radio = live.networkType ?? 'LTE';
    byCarrier[carrier] = _CarrierMetric(
      carrier: carrier,
      rsrpDbm: live.dbm!,
      throughputMbps: estimateThroughputMbps(live.dbm!, radio: radio),
      distanceM: 0,
      tier: tierForDbm(live.dbm!),
      radioLabel: radio,
      isLive: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final location = context.watch<LocationState>();
    final scheme = Theme.of(context).colorScheme;
    final light = Theme.of(context).brightness == Brightness.light;
    final metrics = _computeMetrics(location);
    final hero = _heroMetric(metrics);
    final visibleTowers = _visibleTowers;

    return Stack(
      children: [
        Positioned.fill(
          child: InteractiveTowerMap(
            fullScreen: true,
            mapController: _mapController,
            centerLat: _pinnedPoint.latitude,
            centerLon: _pinnedPoint.longitude,
            initialZoom: 13.5,
            towers: visibleTowers,
            droppedPin: _pinnedPoint,
            referencePoint: location.isDetected
                ? LatLng(location.current.lat, location.current.lon)
                : null,
            weather: _weather,
            onMapTap: _onMapTap,
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: LocationPill(expand: true)),
                      const SizedBox(width: 8),
                      const JpsRefreshButton(),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Detect GPS location',
                        child: GlassCard(
                          borderRadius: BorderRadius.circular(999),
                          padding: const EdgeInsets.all(10),
                          onTap: location.locating
                              ? null
                              : () => context.read<LocationState>().detect(),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: location.locating
                                ? const CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: kEmeraldLight,
                                  )
                                : const Icon(
                                    Icons.my_location_rounded,
                                    size: 18,
                                    color: kEmeraldLight,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _carrierFilterRow(context),
                  if (_loading)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: const LinearProgressIndicator(minHeight: 3),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        DraggableScrollableSheet(
          initialChildSize: 0.30,
          minChildSize: 0.17,
          maxChildSize: 0.80,
          snap: true,
          snapSizes: const [0.17, 0.34, 0.80],
          builder: (context, scrollController) {
            return ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Container(
                  decoration: BoxDecoration(
                    color: light
                        ? Colors.white.withValues(alpha: 0.88)
                        : const Color(0xFF101D33).withValues(alpha: 0.90),
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(28)),
                    border: Border(
                      top: BorderSide(
                        color: light
                            ? Colors.white.withValues(alpha: 0.95)
                            : Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 18,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 112),
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: scheme.onSurfaceVariant
                                .withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      if (hero != null)
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 320),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeIn,
                          child: _heroVerdict(
                            context,
                            hero,
                            visibleTowers.length,
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            _loading
                                ? 'Loading nearby MCC 502 towers…'
                                : 'Tap anywhere on the map to drop a pin and estimate RSRP & throughput.',
                            style: TextStyle(
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      _weatherSelector(context),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        _errorBanner(context),
                      ],
                      if (metrics.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          'CARRIER ESTIMATES AT PIN',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (var i = 0; i < metrics.length; i++)
                          _StaggeredEntrance(
                            key: ValueKey('metric-${metrics[i].carrier}'),
                            index: i,
                            child: _carrierMetricTile(
                              context,
                              metrics[i],
                            ),
                          ),
                      ],
                      const SizedBox(height: 12),
                      const LocalAreaSummary(),
                      const SizedBox(height: 10),
                      Text(
                        'Pin: ${_pinnedPoint.latitude.toStringAsFixed(4)}, '
                        '${_pinnedPoint.longitude.toStringAsFixed(4)} · '
                        '${visibleTowers.length} '
                        '$_effectiveCarrier towers in view · © OpenStreetMap',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  _CarrierMetric? _heroMetric(List<_CarrierMetric> metrics) {
    if (metrics.isEmpty) return null;
    for (final metric in metrics) {
      if (metric.carrier == _effectiveCarrier) return metric;
    }
    return metrics.first;
  }

  Widget _carrierFilterRow(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = Theme.of(context).brightness == Brightness.light;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final carrier in majorCarriers)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onTap: () => _selectCarrier(carrier),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: _effectiveCarrier == carrier
                        ? carrierColor(carrier)
                        : (light
                            ? Colors.white.withValues(alpha: 0.85)
                            : const Color(0xFF152238)
                                .withValues(alpha: 0.85)),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _effectiveCarrier == carrier
                          ? Colors.transparent
                          : scheme.outline.withValues(alpha: 0.5),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _effectiveCarrier == carrier
                              ? Colors.white
                              : carrierColor(carrier),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        carrier,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _effectiveCarrier == carrier
                              ? Colors.white
                              : scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _heroVerdict(
    BuildContext context,
    _CarrierMetric hero,
    int towerCount,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final light = Theme.of(context).brightness == Brightness.light;
    return Row(
      key: ValueKey('hero-${hero.carrier}'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    hero.carrier,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: light
                              ? AppColors.textPrimary
                              : carrierColor(hero.carrier),
                        ),
                  ),
                  const SizedBox(width: 8),
                  if (hero.isLive) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: kEmerald.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: kEmerald.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Text(
                        'LIVE MODEM',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: light ? AppColors.textPrimary : kEmeraldLight,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  TierBadge(tier: hero.tier),
                ],
              ),
              const SizedBox(height: 4),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                child: Text(
                  key: ValueKey(
                    'hero-value-${hero.rsrpDbm}-${hero.throughputMbps}',
                  ),
                  hero.isLive
                      ? '${hero.rsrpDbm} dBm · ~${hero.throughputMbps.toStringAsFixed(1)} Mbps · live serving cell'
                      : '${hero.rsrpDbm} dBm · ~${hero.throughputMbps.toStringAsFixed(1)} Mbps · ${hero.distanceLabel} away',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$towerCount towers visible · ${_weather.label} (${_weather.fadeHint})',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _weatherSelector(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WEATHER PROPAGATION MODEL',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < WeatherCondition.values.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _weatherChip(context, WeatherCondition.values[i]),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _weatherChip(BuildContext context, WeatherCondition condition) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _weather == condition;
    final icon = switch (condition) {
      WeatherCondition.clear => Icons.wb_sunny_outlined,
      WeatherCondition.moderateRain => Icons.grain_rounded,
      WeatherCondition.heavyMonsoon => Icons.thunderstorm_rounded,
    };
    return GestureDetector(
      onTap: () => setState(() => _weather = condition),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? kEmerald.withValues(alpha: 0.16)
              : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? kEmerald.withValues(alpha: 0.55)
                : scheme.outline.withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? kEmeraldLight : scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 3),
            Text(
              condition.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? kEmeraldLight : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _carrierMetricTile(BuildContext context, _CarrierMetric metric) {
    final scheme = Theme.of(context).colorScheme;
    final light = Theme.of(context).brightness == Brightness.light;
    final selected = metric.carrier == _effectiveCarrier;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        onTap: () => _selectCarrier(metric.carrier),
        fill: selected
            ? carrierColor(metric.carrier).withValues(alpha: 0.10)
            : null,
        child: Row(
          children: [
            CarrierPill(carrier: metric.carrier),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOutCubic,
                    child: Text(
                      key: ValueKey(
                        'tile-${metric.carrier}-${metric.rsrpDbm}-'
                        '${metric.throughputMbps}',
                      ),
                      '${metric.rsrpDbm} dBm · ~${metric.throughputMbps.toStringAsFixed(1)} Mbps',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  Text(
                    metric.isLive
                        ? 'Live serving cell · ${metric.radioLabel}'
                        : '${metric.radioLabel} · ${metric.distanceLabel}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight:
                          metric.isLive ? FontWeight.w700 : FontWeight.w400,
                      color: metric.isLive
                          ? (light ? AppColors.textPrimary : kEmeraldLight)
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TierBadge(tier: metric.tier),
          ],
        ),
      ),
    );
  }

  Widget _errorBanner(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      padding: const EdgeInsets.all(12),
      fill: scheme.error.withValues(alpha: 0.10),
      border: scheme.error.withValues(alpha: 0.35),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: kCrimson, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text('$_error', style: const TextStyle(fontSize: 12.5)),
          ),
          TextButton(
            onPressed: _loading ? null : () => _loadForPoint(_pinnedPoint),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
