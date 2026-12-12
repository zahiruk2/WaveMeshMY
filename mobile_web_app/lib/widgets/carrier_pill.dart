import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';

class CarrierPill extends StatelessWidget {
  final String carrier;

  const CarrierPill({super.key, required this.carrier});

  @override
  Widget build(BuildContext context) {
    final color = carrierColor(carrier);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Text(
        carrier,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
