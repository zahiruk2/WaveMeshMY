import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Honest metadata pill so users and judges can tell whether a reading is
/// live telemetry or a calibrated monsoon test scenario.
class SourcePill extends StatelessWidget {
  final String source;

  const SourcePill({super.key, required this.source});

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: light
            ? Colors.white.withValues(alpha: 0.85)
            : Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: light
              ? kSlateTimestamp.withValues(alpha: 0.35)
              : Colors.white.withValues(alpha: 0.16),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.dataset_outlined,
            size: 11,
            color: light ? kSlateTimestamp : const Color(0xFF9FB2C8),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Source: $source',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: light ? kSlateTimestamp : const Color(0xFF9FB2C8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
