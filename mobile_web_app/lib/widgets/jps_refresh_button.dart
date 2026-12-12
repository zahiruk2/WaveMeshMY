import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/jps_sync_state.dart';
import 'glass.dart';

/// Small refresh affordance next to the location pill: triggers a live JPS
/// Public InfoBanjir sync on tap and spins while the sync is in flight.
class JpsRefreshButton extends StatelessWidget {
  const JpsRefreshButton({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<JpsSyncState>();
    return Tooltip(
      message: sync.isLive
          ? 'Sync live JPS InfoBanjir data'
          : 'Retry live JPS InfoBanjir sync',
      child: GlassCard(
        borderRadius: BorderRadius.circular(999),
        padding: const EdgeInsets.all(9),
        onTap: sync.syncing ? null : () => context.read<JpsSyncState>().refresh(),
        child: SizedBox(
          width: 16,
          height: 16,
          child: sync.syncing
              ? const CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: kEmeraldLight,
                )
              : const Icon(Icons.sync_rounded, size: 16, color: kEmeraldLight),
        ),
      ),
    );
  }
}
