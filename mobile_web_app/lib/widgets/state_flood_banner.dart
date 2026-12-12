import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/time.dart';
import '../models/models.dart';
import 'source_pill.dart';
import 'status_card.dart';

class FloodBanner extends StatelessWidget {
  final FloodStatus status;
  final String? dataSource;

  const FloodBanner({super.key, required this.status, this.dataSource});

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

  String get _badgeLabel => switch (status.status) {
        'danger' => 'Danger',
        'warning' => 'Flood Warning',
        'watch' => 'Flood Watch',
        _ => 'All Clear',
      };

  @override
  Widget build(BuildContext context) {
    return StatusGlassCard(
      accent: _ink,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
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
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        '${status.state} — $_badgeLabel',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: _badgeLabel,
                      ink: _ink,
                      background: _pillBg,
                    ),
                  ],
                ),
                if (status.message != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    status.message!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ],
                if (status.updatedAt != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Updated ${formatMyt(status.updatedAt)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF475569),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                SourcePill.jps(dataSource: dataSource),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
