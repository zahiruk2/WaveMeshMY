# Changelog

## v1.2-mcc502 — Nationwide OpenCelliD Coverage Engine (13 Dec 2026)

- OpenCelliD ingestion engine (`backend/app/services/opencellid_importer.py` + `backend/scripts/import_mcc502.py`): streams `.csv`/`.csv.gz` exports, filters strictly for MCC 502 and the Malaysia bounding box (lat 0.8–7.5, lon 99.5–119.5), deduplicates by (mcc, net, area, cell), classifies radio generation and infers realistic frequency bands (700/900/1800/2100/2600/3500 MHz).
- MNC mapper: Maxis (12/17), CelcomDigi (13/19/16/10), U Mobile (18), Unifi Mobile (153/11), Yes 5G (152); any other 502 MNC → "Other MY Carrier".
- 96,696 nationwide cells persisted into the indexed SQLite spatial database `backend/data/towers_mcc502.db` plus a nationwide district summary `backend/data/mcc502_summary.json`, with graceful fallback to `towers_my.json` before an import.
- Fast spatial API: `GET /api/towers/nearby` upgraded to bounding-box pre-filter + exact Haversine sort with `radius_km`, carrier and radio filters and Okumura-Hata predicted dBm/tier; new `GET /api/towers/bbox` for map viewport rendering; new `POST /api/admin/towers/import-csv` for live admin uploads with import stats.
- Interactive Flutter coverage map (`flutter_map` + OpenStreetMap tiles) on Check a place and Check a route: color-coded carrier tower pins (Maxis green, CelcomDigi blue, U Mobile orange, Unifi purple, Yes magenta), user location pin, coverage radius circles, and tap-to-inspect tower bottom sheets (LAC, CID, radio, band, predicted RSRP dBm, source).
- Admin console: OpenCelliD MCC 502 dataset status card with total towers, carrier distribution bar chart, and a file-picker import button wired to `POST /api/admin/towers/import-csv`.
- Backend test suite `backend/tests/test_opencellid_importer.py`: MNC mapping, bounding-box filtering, gzip streaming, dedupe, bbox endpoint, admin CSV upload and seed fallback.

## v1.1-live-jps — Live JPS InfoBanjir Sync (10 Dec 2026)

- Live JPS Public InfoBanjir water level sync (`/api/jps/sync`) with 10-minute in-memory caching, 5 s timeout, and graceful seed calibration fallback.
- SourcePill metadata labels across the app so live vs calibrated data is always distinguishable.

## v1.0-base — Monsoon Connectivity Baseline (8 Dec 2026)

- Monorepo scaffold: `mobile_web_app` (Flutter/Dart), `backend` (FastAPI), `supabase` (schema, RLS, seed SQL).
- FastAPI backend with Supabase Postgres and row-level security (RLS); guest, consumer, and admin roles enforced at both the API layer (`X-Admin-Token`) and the database layer.
- 207 MCC 502 towers across 23 districts, including the KL → Skudai North–South Expressway corridor seed (Seremban, Ayer Keroh, Pagoh, Kulai hubs plus rural sites).
- Sungai Skudai, Johor Smart City calibration: JPS gauge thresholds and monsoon test scenarios tuned for the Skudai demo area.
- Live MYT timestamps: all advisories, readings, and telemetry rendered in Malaysia Time (UTC+8).
- GPS location detection: automatic geolocation on startup (Android GPS / browser geolocation) with Skudai, Johor fallback.
- iOS 27 Liquid Glass UI: frosted translucent cards, 24px corners, hairline borders, light and dark themes.
