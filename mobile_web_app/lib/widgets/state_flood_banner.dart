import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/time.dart';
import '../models/models.dart';

class FloodBanner extends StatelessWidget {
  final FloodStatus status;

  const FloodBanner({super.key, required this.status});

  Color get _color => switch (status.status) {
        'danger' => kCrimson,
        'warning' => Colors.orange.shade400,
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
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
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(color: _color, fontWeight: FontWeight.w700),
                  ),
                  if (status.message != null) ...[
                    const SizedBox(height: 4),
                    Text(status.message!),
                  ],
                  if (status.updatedAt != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Updated ${formatMyt(status.updatedAt)}',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: const Color(0xFF9FB2C8)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
