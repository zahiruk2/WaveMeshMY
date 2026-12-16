import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/jps_sync_state.dart';
import '../state/location_state.dart';
import 'glass.dart';

/// Small refresh affordance: forces a live JPS Public InfoBanjir sync (for
/// the current map pin's state) on tap and spins while the sync is in flight.
class JpsRefreshButton extends StatelessWidget {
  const JpsRefreshButton({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<JpsSyncState>();
    return Tooltip(
      message: sync.isLive
          ? 'Force refresh live JPS InfoBanjir data'
          : 'Retry live JPS InfoBanjir sync',
      child: GlassCard(
        borderRadius: BorderRadius.circular(999),
        padding: const EdgeInsets.all(10),
        onTap: sync.syncing
            ? null
            : () {
                final location = context.read<LocationState>();
                context.read<JpsSyncState>().refresh(
                      force: true,
                      lat: location.current.lat,
                      lon: location.current.lon,
                    );
              },
        child: SizedBox(
          width: 18,
          height: 18,
          child: sync.syncing
              ? const CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: kEmeraldLight,
                )
              : const Icon(Icons.sync_rounded, size: 18, color: kEmeraldLight),
        ),
      ),
    );
  }
}
