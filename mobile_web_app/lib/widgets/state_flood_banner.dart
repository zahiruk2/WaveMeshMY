import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/time.dart';
import '../models/models.dart';
import 'glass.dart';

class FloodBanner extends StatelessWidget {
  final FloodStatus status;

  const FloodBanner({super.key, required this.status});

  Color get _color => switch (status.status) {
        'danger' => kCrimson,
        'warning' => const Color(0xFFD97706),
        'watch' => kAmber,
        _ => kEmeraldLight,
      };

  IconData get _icon => switch (status.status) {
        'danger' => Icons.flood,
        'warning' => Icons.warning_amber_rounded,
        'watch' => Icons.visibility,
        _ => Icons.check_circle_outline,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      padding: const EdgeInsets.all(14),
      fill: _color.withValues(alpha: 0.10),
      border: _color.withValues(alpha: 0.35),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_icon, color: _color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${status.state} — ${status.statusLabel}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _color,
                  ),
                ),
                if (status.message != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    status.message!,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
                if (status.updatedAt != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Updated ${formatMyt(status.updatedAt)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
