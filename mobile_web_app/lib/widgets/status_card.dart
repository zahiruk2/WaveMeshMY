import 'dart:ui';
import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Bright frosted white glass surface for status cards (flood advisories,
/// route warnings). Keeps text on a near-opaque light surface instead of a
/// muddy colored fill: white at 88% opacity, a 1.5px colored hairline, and a
/// soft colored tint strip along the left edge.
class StatusGlassCard extends StatelessWidget {
  final Widget child;
  final Color accent;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blurSigma;

  const StatusGlassCard({
    super.key,
    required this.child,
    required this.accent,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.blurSigma = 18,
  });

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final radius = BorderRadius.circular(kGlassRadius);
    final surface = light
        ? Colors.white.withValues(alpha: 0.88)
        : const Color(0xFF152238).withValues(alpha: 0.88);
    Widget card = ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: radius,
            border: Border(
              left: BorderSide(
                width: 5,
                color: accent.withValues(alpha: light ? 0.38 : 0.5),
              ),
              top: BorderSide(
                width: 1.5,
                color: accent.withValues(alpha: light ? 0.45 : 0.55),
              ),
              right: BorderSide(
                width: 1.5,
                color: accent.withValues(alpha: light ? 0.45 : 0.55),
              ),
              bottom: BorderSide(
                width: 1.5,
                color: accent.withValues(alpha: light ? 0.45 : 0.55),
              ),
            ),
          ),
          child: child,
        ),
      ),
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
