import 'package:flutter/material.dart';

import '../models/models.dart';

class FloodBanner extends StatelessWidget {
  final FloodStatus status;

  const FloodBanner({super.key, required this.status});

  Color get _color => switch (status.status) {
        'danger' => Colors.red.shade700,
        'warning' => Colors.orange.shade800,
        'watch' => Colors.amber.shade600,
        _ => Colors.green.shade700,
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
                      'Updated ${status.updatedAt}',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: Colors.grey.shade600),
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
