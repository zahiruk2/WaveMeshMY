# Changelog

## v1.0-base — Monsoon Connectivity Baseline (8 Dec 2026)

- Monorepo scaffold: `mobile_web_app` (Flutter/Dart), `backend` (FastAPI), `supabase` (schema, RLS, seed SQL).
- FastAPI backend with Supabase Postgres and row-level security (RLS); guest, consumer, and admin roles enforced at both the API layer (`X-Admin-Token`) and the database layer.
- 207 MCC 502 towers across 23 districts, including the KL → Skudai North–South Expressway corridor seed (Seremban, Ayer Keroh, Pagoh, Kulai hubs plus rural sites).
- Sungai Skudai, Johor Smart City calibration: JPS gauge thresholds and monsoon test scenarios tuned for the Skudai demo area.
- Live MYT timestamps: all advisories, readings, and telemetry rendered in Malaysia Time (UTC+8).
- GPS location detection: automatic geolocation on startup (Android GPS / browser geolocation) with Skudai, Johor fallback.
- iOS 27 Liquid Glass UI: frosted translucent cards, 24px corners, hairline borders, light and dark themes.
