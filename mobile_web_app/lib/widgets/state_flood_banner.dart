import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/time.dart';
import '../models/models.dart';
import 'source_pill.dart';
import 'status_card.dart';

class FloodBanner extends StatelessWidget {
  final FloodStatus status;

  const FloodBanner({super.key, required this.status});

  Color get _ink => switch (status.status) {
        'danger' => kCrimsonInk,
        'warning' => kAmberInk,
        'watch' => kAmberInk,
        _ => kEmeraldInk,
      };

  Color get _pillBg => switch (status.status) {
        'danger' => kPillCrimson,
        'warning' => kPillAmber,
        'watch' => kPillAmber,
        _ => kPillEmerald,
      };

  IconData get _icon => switch (status.status) {
        'danger' => Icons.flood,
        'warning' => Icons.warning_amber_rounded,
        'watch' => Icons.visibility,
        _ => Icons.check_circle_outline,
      };

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final titleColor = light ? kSlateTitle : Colors.white;
    final bodyColor = light ? kSlateTitle : const Color(0xFFE6EDF3);
    final timestampColor = light ? kSlateTimestamp : const Color(0xFF9FB2C8);
    return StatusGlassCard(
      accent: _ink,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _pillBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_icon, size: 19, color: _ink),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        '${status.state} — ${status.statusLabel}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: titleColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: status.statusLabel,
                      ink: _ink,
                      background: _pillBg,
                    ),
                  ],
                ),
                if (status.message != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    status.message!,
                    style: TextStyle(fontSize: 12.5, color: bodyColor),
                  ),
                ],
                if (status.updatedAt != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Updated ${formatMyt(status.updatedAt)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: timestampColor,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                const SourcePill(source: 'JPS Calibration Seed'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
