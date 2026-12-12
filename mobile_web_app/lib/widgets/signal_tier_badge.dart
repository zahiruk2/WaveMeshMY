import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

class TierBadge extends StatelessWidget {
  final String tier;

  const TierBadge({super.key, required this.tier});

  Color get _ink => switch (tier) {
        'Strong' => kEmeraldInk,
        'Fair' => kAmberInk,
        _ => kCrimsonInk,
      };

  Color get _background => switch (tier) {
        'Strong' => kPillEmerald,
        'Fair' => kPillAmber,
        _ => kPillCrimson,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        tier.toUpperCase(),
        style: TextStyle(
          color: _ink,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
