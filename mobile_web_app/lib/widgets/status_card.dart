import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// Crisp white status surface for status cards (flood advisories, route
/// warnings). Renders as an opaque white card (never a translucent blur that
/// blends into the background) with a 1.5px colored hairline border and a
/// solid 5px accent bar along the left edge. Callers must lay content out
/// with MainAxisSize.min so the card hugs its content.
class StatusGlassCard extends StatelessWidget {
  final Widget child;
  final Color accent;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  const StatusGlassCard({
    super.key,
    required this.child,
    required this.accent,
    this.padding = const EdgeInsets.all(14),
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(kGlassRadius);
    Widget card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xF5FFFFFF),
        borderRadius: radius,
        border: Border(
          left: BorderSide(width: 5, color: accent),
          top: BorderSide(width: 1.5, color: accent),
          right: BorderSide(width: 1.5, color: accent),
          bottom: BorderSide(width: 1.5, color: accent),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
    if (margin == null) return card;
    return Container(margin: margin, child: card);
  }
}

/// High-contrast status pill: dark status ink on a light tinted pill.
class StatusPill extends StatelessWidget {
  final String label;
  final Color ink;
  final Color background;

  const StatusPill({
    super.key,
    required this.label,
    required this.ink,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label.toUpperCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: ink,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
