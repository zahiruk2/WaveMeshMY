import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/time.dart';
import '../models/models.dart';

class Hydrograph extends StatelessWidget {
  final GaugeDetail detail;

  const Hydrograph({super.key, required this.detail});

  @override
  Widget build(BuildContext context) {
    if (detail.readings.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('No readings available for this station yet.'),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 220,
          width: double.infinity,
          child: CustomPaint(
            painter: _HydrographPainter(
              detail: detail,
              gridColor: scheme.onSurfaceVariant.withValues(alpha: 0.25),
              dotColor: scheme.onSurface,
              labelColor: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          children: [
            _legend('River level', const Color(0xFF0284C7)),
            if (detail.alertM != null) _legend('Alert', kAmber),
            if (detail.warningM != null)
              _legend('Warning', Colors.orange.shade400),
            if (detail.dangerM != null) _legend('Danger', kCrimson),
          ],
        ),
      ],
    );
  }

  Widget _legend(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 12, height: 3, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}

class _HydrographPainter extends CustomPainter {
  final GaugeDetail detail;
  final Color gridColor;
  final Color dotColor;
  final Color labelColor;

  _HydrographPainter({
    required this.detail,
    required this.gridColor,
    required this.dotColor,
    required this.labelColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const padding = EdgeInsets.fromLTRB(8, 12, 8, 20);
    final chart = Rect.fromLTWH(
      padding.left,
      padding.top,
      size.width - padding.horizontal,
      size.height - padding.vertical,
    );

    double minY = detail.readings.first.levelM;
    double maxY = detail.readings.first.levelM;
    for (final threshold in [detail.alertM, detail.warningM, detail.dangerM]) {
      if (threshold != null) {
        minY = minY < threshold ? minY : threshold;
        maxY = maxY > threshold ? maxY : threshold;
      }
    }
    for (final r in detail.readings) {
      minY = minY < r.levelM ? minY : r.levelM;
      maxY = maxY > r.levelM ? maxY : r.levelM;
    }
    final span = (maxY - minY).clamp(0.5, double.infinity);
    minY -= span * 0.05;
    maxY += span * 0.05;

    Offset point(int index, double level) {
      final x = chart.left + (detail.readings.length == 1
              ? chart.width / 2
              : chart.width * index / (detail.readings.length - 1));
      final y = chart.bottom -
          chart.height * (level - minY) / (maxY - minY);
      return Offset(x, y);
    }

    void thresholdLine(double? level, Color color) {
      if (level == null || level < minY || level > maxY) return;
      final y = chart.bottom - chart.height * (level - minY) / (maxY - minY);
      final paint = Paint()
        ..color = color
        ..strokeWidth = 1.5;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), paint);
    }

    thresholdLine(detail.alertM, kAmber);
    thresholdLine(detail.warningM, Colors.orange.shade400);
    thresholdLine(detail.dangerM, kCrimson);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.5;
    for (var i = 0; i <= 4; i++) {
      final y = chart.top + chart.height * i / 4;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);
    }

    final linePaint = Paint()
      ..color = const Color(0xFF0284C7)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final path = Path();
    for (var i = 0; i < detail.readings.length; i++) {
      final offset = point(i, detail.readings[i].levelM);
      if (i == 0) {
        path.moveTo(offset.dx, offset.dy);
      } else {
        path.lineTo(offset.dx, offset.dy);
      }
    }
    canvas.drawPath(path, linePaint);

    final dotPaint = Paint()..color = dotColor;
    for (var i = 0; i < detail.readings.length; i++) {
      final offset = point(i, detail.readings[i].levelM);
      canvas.drawCircle(offset, 2.5, dotPaint);
    }

    final first = formatMytShort(detail.readings.first.recordedAt);
    final last = formatMytShort(detail.readings.last.recordedAt);
    _label(canvas, first, Offset(chart.left, chart.bottom + 16));
    _label(
      canvas,
      last,
      Offset(chart.right, chart.bottom + 16),
      alignRight: true,
    );
  }

  void _label(Canvas canvas, String text, Offset offset,
      {bool alignRight = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 10, color: labelColor),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = alignRight ? offset.dx - tp.width : offset.dx;
    tp.paint(canvas, Offset(dx, offset.dy));
  }

  @override
  bool shouldRepaint(covariant _HydrographPainter oldDelegate) =>
      oldDelegate.detail != detail ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.dotColor != dotColor ||
      oldDelegate.labelColor != labelColor;
}
