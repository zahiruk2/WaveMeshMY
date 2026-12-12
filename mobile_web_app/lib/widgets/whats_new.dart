import 'dart:ui';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

class ChangelogEntry {
  final String version;
  final String date;
  final String title;
  final List<String> highlights;

  const ChangelogEntry({
    required this.version,
    required this.date,
    required this.title,
    required this.highlights,
  });
}

const appChangelog = [
  ChangelogEntry(
    version: 'v1.2-mcc502',
    date: '13 Dec 2026',
    title: 'Nationwide OpenCelliD Coverage Engine',
    highlights: [
      'OpenCelliD MCC 502 ingestion engine: 96,696 nationwide cells '
          'streamed into an indexed SQLite spatial database',
      'MNC mapper: Maxis, CelcomDigi, U Mobile, Unifi, Yes — plus an '
          '"Other MY Carrier" fallback',
      'Fast spatial API: /api/towers/bbox map viewports and an upgraded '
          '/api/towers/nearby with carrier filters and predicted dBm',
      'Interactive OpenStreetMap coverage view on Check a place and '
          'Check a route: color-coded carrier pins and coverage circles',
      'Tap any tower pin to inspect radio, band, LAC/CID and predicted '
          'signal (Okumura-Hata / COST-231)',
      'Admin console: dataset status card, carrier distribution chart, '
          'and live CSV upload via /api/admin/towers/import-csv',
      'Graceful fallback to the curated seed until an import has run',
    ],
  ),
  ChangelogEntry(
    version: 'v1.1-live-jps',
    date: '10 Dec 2026',
    title: 'Live JPS InfoBanjir Sync',
    highlights: [
      'Live river water levels from JPS Public InfoBanjir with 10-minute '
          'caching and seed calibration fallback',
      'Honest SourcePill labels on every reading so judges can tell live '
          'vs calibrated data',
    ],
  ),
  ChangelogEntry(
    version: 'v1.0-base',
    date: '8 Dec 2026',
    title: 'Monsoon Connectivity Baseline',
    highlights: [
      'Monorepo scaffold: Flutter app, FastAPI backend, Supabase SQL',
      'FastAPI + Supabase RLS: role rules enforced at API and database',
      '207 MCC 502 towers across 23 districts, incl. the NSE '
          'KL → Skudai corridor',
      'Sungai Skudai, Johor Smart City calibration scenarios',
      'Live MYT timestamps on every reading and advisory',
      'GPS location detection with Skudai, Johor fallback',
      'iOS 27 Liquid Glass UI: frosted cards, light and dark themes',
    ],
  ),
];

class WhatsNewBadge extends StatelessWidget {
  const WhatsNewBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => showWhatsNew(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: kEmerald.withValues(alpha: light ? 0.14 : 0.20),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: kEmerald.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 13,
                color: light ? kEmeraldLight : const Color(0xFF34D399),
              ),
              const SizedBox(width: 4),
              Text(
                'v1.2',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: light ? kEmeraldLight : const Color(0xFF34D399),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showWhatsNew(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => const _WhatsNewSheet(),
  );
}

class _WhatsNewSheet extends StatelessWidget {
  const _WhatsNewSheet();

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8,
          ),
          decoration: BoxDecoration(
            color: light
                ? Colors.white.withValues(alpha: 0.92)
                : const Color(0xFF101D33).withValues(alpha: 0.92),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(28),
            ),
            border: Border(
              top: BorderSide(
                color: light
                    ? Colors.white.withValues(alpha: 0.9)
                    : Colors.white.withValues(alpha: 0.14),
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10, bottom: 14),
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          "What's New",
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: kEmerald.withValues(alpha: light ? 0.14 : 0.2),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: kEmerald.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          'v1.2',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: light
                                ? kEmeraldLight
                                : const Color(0xFF34D399),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      for (final entry in appChangelog)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${entry.version} — ${entry.title}',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: light
                                      ? kSlateTitle
                                      : const Color(0xFFE6EDF3),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                entry.date,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: light
                                      ? kSlateTimestamp
                                      : const Color(0xFF9FB2C8),
                                ),
                              ),
                              const SizedBox(height: 10),
                              for (final highlight in entry.highlights)
                                Padding(
                                  padding:
                                      const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 16,
                                        color: light
                                            ? kEmeraldInk
                                            : const Color(0xFF34D399),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          highlight,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            height: 1.35,
                                            color: light
                                                ? kSlateTitle
                                                : const Color(0xFFE6EDF3),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
