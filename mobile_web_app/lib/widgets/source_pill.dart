import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Honest metadata pill showing whether a reading comes from live telemetry
/// or if the live upstream feed is currently unavailable.
class SourcePill extends StatelessWidget {
  final String source;
  final bool live;

  const SourcePill({super.key, required this.source, this.live = false});

  const SourcePill.jps({super.key, String? dataSource})
      : source = dataSource == 'live_jps'
            ? 'Live JPS InfoBanjir'
            : 'JPS InfoBanjir Unavailable',
        live = dataSource == 'live_jps';

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final Color foreground;
    final Color fill;
    final Color border;
    if (live) {
      foreground = light ? kEmeraldInk : const Color(0xFF34D399);
      fill = kEmerald.withValues(alpha: light ? 0.12 : 0.20);
      border = kEmerald.withValues(alpha: 0.45);
    } else {
      foreground = light ? kSlateTimestamp : const Color(0xFF9FB2C8);
      fill = light
          ? Colors.white.withValues(alpha: 0.85)
          : Colors.white.withValues(alpha: 0.10);
      border = light
          ? kSlateTimestamp.withValues(alpha: 0.35)
          : Colors.white.withValues(alpha: 0.16);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (live)
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: kEmerald,
                shape: BoxShape.circle,
              ),
            )
          else
            Icon(Icons.cloud_off_rounded, size: 11, color: foreground),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Source: $source',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
