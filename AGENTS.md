# AGENTS.md — WaveMeshMY v1.0

Working guide for coding agents and contributors. Read this before changing anything.

## Product summary

WaveMeshMY v1.0 answers two questions for Malaysians during monsoon season:

1. *"If I'm at this location (or moving to it), which telco actually works here, and where's the nearest tower?"*
2. *"Where is flooding likely to cut off connectivity along my route?"*

Three audiences, one codebase: **Guest** (public banners + district health), **Consumer** (Android APK, plain-English tools), **Admin** (web console with raw telemetry, exact coordinates, JPS hydrographs).

## Architecture

```
mobile_web_app (Flutter/Dart)
  ├── Consumer APK  ──►  backend (FastAPI)  ──►  Supabase Postgres (RLS)
  └── Admin web     ──►  backend (FastAPI, X-Admin-Token)
                           ▲
OpenCelliD CSV ──scripts/clean_opencellid.py──┘
JPS gauge JSON ──scripts/clean_jps_gauges.py─┘
NSE corridor   ──scripts/seed_nse_corridor.py─┘ (regenerates highway tower seed)
```

- `backend` is the only component that talks to towers/JPS data. It falls back to bundled JSON in `backend/data/` when Supabase is not configured, so the stack runs with zero external services.
- `supabase` SQL enforces the same role rules at the database layer (RLS). The backend `X-Admin-Token` and Supabase RLS are two layers, not a replacement for each other.
- The Flutter app targets Android (consumer) and web (admin console) from one `lib/` tree. Role decides the shell: guest → `PublicOverviewScreen`, consumer → `ConsumerHomeScreen`, admin → `AdminConsoleScreen`.
- Consumer location: `geolocator` (Android GPS + web browser geolocation) with automatic detection at startup; permission denial or failure falls back to Skudai, Johor (1.5344, 103.6593). Shared location lives in `lib/state/location_state.dart`.

## Setup commands

### Backend

```powershell
cd backend
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env
uvicorn app.main:app --reload --port 8000
```

`ADMIN_TOKEN` (default `dev-admin-token`) protects `/api/admin/*` and `/api/jps/ingest` via the `X-Admin-Token` header. Set `SUPABASE_URL` + `SUPABASE_SERVICE_ROLE_KEY` to persist telemetry into the `telemetry_logs` table.

### Supabase

Run, in order, in the SQL editor: `supabase/schema.sql` → `supabase/rls.sql` → `supabase/seed.sql`. Seed covers city towers (Putrajaya, Skudai, KL, JB and 7 more), PLUS North–South Expressway corridor towers (Seremban, Ayer Keroh, Pagoh, Kulai hubs plus rural sites — regenerate with `python scripts/seed_nse_corridor.py`), ten JPS gauges, and eleven state flood banners. Promote an admin with:

```sql
update public.profiles set role = 'admin' where email = 'you@example.com';
```

### Flutter

```powershell
cd mobile_web_app
flutter create . --org my.wavemesh --project-name wavemesh_my
flutter pub get
flutter run -d chrome
```

Dart defines (all optional): `BACKEND_URL` (default `http://localhost:8000`; Android emulator needs `http://10.0.2.2:8000`), `SUPABASE_URL`, `SUPABASE_ANON_KEY`. Without Supabase keys the app runs in offline/demo mode and the login screen offers a local admin-token login validated by the backend.

**Android telemetry (MethodChannel):** after `flutter create .`, copy `native/android/MainActivity.kt` over `android/app/src/main/kotlin/my/wavemesh/wavemesh_my/MainActivity.kt` and add to `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.READ_PHONE_STATE" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
```

On web (or if the channel is missing) the telemetry logger degrades to a clearly-labelled simulated feed.

## Domain rules (do not silently change)

- **Carrier MNC mapping (MCC 502):** Maxis 12/17 · CelcomDigi 19/16/10 · U Mobile 18 · Unifi 153/11 · Yes 152. Defined in three places that must stay in sync: `backend/app/carriers.py`, `supabase/seed.sql` (`carrier_mnc`), `mobile_web_app/lib/core/constants.dart` (`carrierByMnc`).
- **Consumer tiers:** `estimate_rx_dbm = 43 dBm − path_loss`; Strong ≥ −85 dBm, Fair ≥ −105 dBm, otherwise Dead Zone. Implemented in `backend/app/propagation.py`; mirrored for display in `mobile_web_app/lib/core/constants.dart` (`SignalBars`).
- **Propagation model:** baseline Okumura-Hata for ≤1500 MHz, COST-231 above. Frequencies per radio: GSM 900, UMTS 2100, LTE 1800, NR 3500 MHz. It is a *baseline*; v2.0 recalibrates from drive-test data.
- **Guest privacy:** guests/consumers never see exact tower coordinates — only carrier ranking, tier, and distance. Coordinates appear only behind admin auth (backend `X-Admin-Token` or Supabase RLS `is_admin()`). The public `/api/towers/nearby` endpoint exists for this: it returns carrier/radio/district/distance only, never lat/lon.
- **Consumer copy:** no RF jargon on consumer screens. dBm values are translated to bars/labels ("Good", "Weak"); raw numbers are for the admin console only.
- **Route pushes:** every screen pushed via `Navigator.push` must own a `Scaffold` (see `SignalCheckerScreen.standalone`) so ChoiceChip/ink widgets always have a Material ancestor.
- **Highway corridor seed:** the KL → Skudai PLUS corridor (Seremban, Ayer Keroh, Pagoh, Kulai + rural sites) must stay dense enough that route checks show Strong near hubs and Fair in rural stretches — no false total dead zones.

## Conventions

- Backend: Python 3.10+ (PEP 604 unions), FastAPI routers under `app/routers/`, in-memory store in `app/store.py` loaded from `backend/data/*.json`, Pydantic models in `app/schemas.py`. Data-prep scripts are standalone CLIs in `backend/scripts/` (pandas allowed there, keep it out of the API runtime).
- Flutter: Material 3, `provider` for state, one `AppState` (role + auth) plus `LocationState` (shared detected/selected location), services in `lib/services/`, screens in `lib/features/<role>/`. Keep feature files self-contained.
- Flutter visual language: iOS "Liquid Glass" — `lib/core/theme.dart` (light default + dark), `GlassCard`/`LiquidBackground`/`SegmentedTabs` in `lib/widgets/glass.dart`, 24px corners, frosted translucent cards with 1px hairline borders. Local-first screens: `LocationPill` + `LocalAreaSummary` show only the current area's flood banner and district health — never a full state/district list.
- SQL: three ordered files (schema → rls → seed); every new table gets RLS enabled in `rls.sql`.
- No comments in code beyond docstrings that serve as API documentation; this file is the architecture source of truth.

## Verification checklist (run before handing back work)

1. `python -m compileall app scripts` in `backend/` (or `uvicorn app.main:app` and hit `/health`).
2. `GET /api/signal-check?lat=2.9184&lon=101.6798` returns all five carriers ranked with tiers.
3. `GET /api/admin/telemetry` returns 403 without `X-Admin-Token` and 200 with it.
4. `pytest` in `backend/` and `flutter analyze` + `flutter test` in `mobile_web_app/` (after `flutter create .`).
5. If Supabase is configured: `select * from public.check_area_signal(2.9184, 101.6798);` returns rows; anon select on `public.towers` returns zero rows.

## v2.0 roadmap (live hackathon validation & mesh routing)

- **Live feeds:** scheduled OpenCelliD + JPS polling replaces bundled seed; ingestion endpoint already exists (`/api/jps/ingest`).
- **Monsoon Failover (admin module):** the "Failover" tab in the admin console is a placeholder wired for this — when a gauge crosses danger level and local towers degrade, list failover candidates.
- **Mesh routing:** Wi-Fi Direct/BLE relay for consumer devices in dead zones; routing table surfaced in the admin console.
- **Ground truth:** drive-test the Putrajaya→Skudai corridor, compare dBm against the Okumura-Hata baseline, recalibrate tiers.
- **Map SDK:** interactive Malaysia map replacing preset pins (guest: state banners; admin: tower/gauge layers).
