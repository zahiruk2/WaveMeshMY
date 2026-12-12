import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../models/models.dart';

class SignalRadar extends StatefulWidget {
  final List<CarrierSignal> results;
  final int? selectedCarrierIndex;
  final ValueChanged<int>? onCarrierTap;

  const SignalRadar({
    super.key,
    required this.results,
    this.selectedCarrierIndex,
    this.onCarrierTap,
  });

  @override
  State<SignalRadar> createState() => _SignalRadarState();
}

class _SignalRadarState extends State<SignalRadar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          return GestureDetector(
            onTapUp: (details) => _handleTap(details.localPosition, size),
            child: CustomPaint(
              size: size,
              painter: _SignalRadarPainter(
                results: widget.results,
                selected: widget.selectedCarrierIndex,
                sweep: _sweep,
                gridColor: scheme.onSurfaceVariant.withValues(alpha: 0.30),
                crossColor: scheme.onSurfaceVariant.withValues(alpha: 0.18),
                labelColor: scheme.onSurfaceVariant,
                carrierLabelColor: scheme.onSurface,
                labelBackground: scheme.surface.withValues(alpha: 0.9),
              ),
            ),
          );
        },
      ),
    );
  }

  void _handleTap(Offset position, Size size) {
    final positions = blipPositions(widget.results, size);
    double bestDistance = double.infinity;
    int? bestIndex;
    for (final entry in positions.entries) {
      final distance = (entry.value - position).distance;
      if (distance <= 28 && distance < bestDistance) {
        bestDistance = distance;
        bestIndex = entry.key;
      }
    }
    if (bestIndex != null) {
      widget.onCarrierTap?.call(bestIndex);
    }
  }
}

Map<int, Offset> blipPositions(List<CarrierSignal> results, Size size) {
  final center = Offset(size.width / 2, size.height / 2);
  final usableRadius = math.min(size.width, size.height) / 2 - 34;
  final maxDistance = results.fold<double>(
    1000,
    (max, r) => math.max(max, r.distanceM),
  );
  final positions = <int, Offset>{};
  final step = 2 * math.pi / math.max(results.length, 1);
  for (var i = 0; i < results.length; i++) {
    final angle = -math.pi / 2 + i * step;
    final radius = (results[i].distanceM / maxDistance) * (usableRadius - 20);
    positions[i] = center + Offset.fromDirection(angle, radius);
  }
  return positions;
}

class _SignalRadarPainter extends CustomPainter {
  final List<CarrierSignal> results;
  final int? selected;
  final Animation<double> sweep;
  final Color gridColor;
  final Color crossColor;
  final Color labelColor;
  final Color carrierLabelColor;
  final Color labelBackground;

  _SignalRadarPainter({
    required this.results,
    required this.selected,
    required this.sweep,
    required this.gridColor,
    required this.crossColor,
    required this.labelColor,
    required this.carrierLabelColor,
    required this.labelBackground,
  }) : super(repaint: sweep);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final usableRadius = math.min(size.width, size.height) / 2 - 34;
    final maxDistance = results.fold<double>(
      1000,
      (max, r) => math.max(max, r.distanceM),
    );

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var ring = 1; ring <= 3; ring++) {
      final radius = usableRadius * ring / 3;
      canvas.drawCircle(center, radius, gridPaint);
      _distanceLabel(
        canvas,
        _distanceLabelValue(maxDistance * ring / 3),
        Offset(center.dx, center.dy - radius + 2),
      );
    }
    final crossPaint = Paint()
      ..color = crossColor
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(center.dx - usableRadius, center.dy),
      Offset(center.dx + usableRadius, center.dy),
      crossPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - usableRadius),
      Offset(center.dx, center.dy + usableRadius),
      crossPaint,
    );

    final sweepAngle = sweep.value * 2 * math.pi;
    final wedgePath = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: usableRadius),
        sweepAngle - 0.5,
        0.5,
        false,
      )
      ..close();
    canvas.drawPath(
      wedgePath,
      Paint()
        ..shader = SweepGradient(
          startAngle: sweepAngle - 0.5,
          endAngle: sweepAngle,
          colors: [
            kEmerald.withValues(alpha: 0.0),
            kEmerald.withValues(alpha: 0.30),
          ],
          transform: const GradientRotation(0),
        ).createShader(Rect.fromCircle(center: center, radius: usableRadius)),
      );
    canvas.drawLine(
      center,
      center + Offset.fromDirection(sweepAngle, usableRadius),
      Paint()
        ..color = kEmeraldLight.withValues(alpha: 0.5)
        ..strokeWidth = 1.5,
    );

    canvas.drawCircle(
      center,
      6,
      Paint()..color = kEmeraldLight,
    );
    canvas.drawCircle(
      center,
      11,
      Paint()
        ..color = kEmeraldLight.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final positions = blipPositions(results, size);
    for (var i = 0; i < results.length; i++) {
      final result = results[i];
      final position = positions[i]!;
      final color = carrierColor(result.carrier);
      canvas.drawCircle(
        position,
        8 + (result.estimatedRxDbm + 140) / 60.0,
        Paint()..color = color,
      );
      canvas.drawCircle(
        position,
        14,
        Paint()
          ..color = color.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      if (selected == i) {
        canvas.drawCircle(
          position,
          20,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      _carrierLabel(canvas, result.carrier, position + const Offset(10, -16));
    }
  }

  String _distanceLabelValue(double distanceM) {
    if (distanceM >= 1000) {
      return '${(distanceM / 1000).toStringAsFixed(1)} km';
    }
    return '${distanceM.round()} m';
  }

  void _distanceLabel(Canvas canvas, String text, Offset offset) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 9, color: labelColor),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset - Offset(0, tp.height));
  }

  void _carrierLabel(Canvas canvas, String carrier, Offset offset) {
    final tp = TextPainter(
      text: TextSpan(
        text: carrier,
        style: TextStyle(
          fontSize: 10,
          color: carrierLabelColor,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final background = Rect.fromLTWH(
      offset.dx - 3,
      offset.dy - 2,
      tp.width + 6,
      tp.height + 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(background, const Radius.circular(4)),
      Paint()..color = labelBackground,
    );
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _SignalRadarPainter oldDelegate) =>
      oldDelegate.results != results ||
      oldDelegate.selected != selected ||
      oldDelegate.sweep.value != sweep.value;
}
