# WaveMeshMY

**WaveMeshMY v1.0** — a consumer-first mobile signal and monsoon flood awareness platform for Malaysia.

One Flutter codebase ships two products: a plain-English Android APK for consumers, and an authorized-personnel web console. A Python FastAPI backend serves tower lookups, signal estimates, and JPS river telemetry, with Supabase (Postgres + Auth + Row-Level Security) enforcing Guest / Consumer / Admin permissions.

## Roles & surfaces

| Role | Surface | What they get |
|---|---|---|
| **Guest (public)** | Mobile / web, no login | High-level Malaysia state flood banners and general district signal health. No exact tower coordinates. |
| **Consumer** | Android APK (`flutter build apk`) | Plain-English tools: Area Signal Checker (rank carriers at any pin, distance to nearest serving tower), live Android Telemetry Logger (carrier + dBm translated to bars/labels), Route Dead-Zone & Flood Risk Checker. |
| **Authorized personnel** | Desktop/laptop web (`flutter build web`) | Login-protected console: raw RSRP/dBm telemetry, exact MCC 502 tower coordinates, JPS river gauge hydrographs, and a placeholder module for v2.0 Monsoon Failover & Mesh Routing. |

## Repository layout

```
WaveMeshMY/
├── README.md
├── AGENTS.md
├── supabase/                # Postgres schema, RLS policies, seed data
│   ├── schema.sql
│   ├── rls.sql
│   └── seed.sql
├── backend/                 # Python FastAPI service
│   ├── app/                 # API, carriers, geo, propagation, store, routers
│   ├── data/                # Seed datasets (towers, river gauges) for out-of-box run
│   └── scripts/             # OpenCelliD + JPS data cleaning
└── mobile_web_app/          # Flutter (Dart) — consumer APK + admin web console
    ├── lib/
    │   ├── core/            # config, theme
    │   ├── models/          # API models
    │   ├── services/        # API, auth, telemetry (MethodChannel)
    │   ├── state/           # role/app state
    │   ├── features/        # guest / consumer / admin / auth screens
    │   ├── widgets/         # tier badges, flood banners, hydrograph
    │   └── main.dart, app.dart
    ├── native/              # Android MainActivity reference (telemetry channel)
    └── web/
```

## Quickstart (runs out of the box)

### 1. Backend

```powershell
cd backend
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env
uvicorn app.main:app --reload --port 8000
```

Smoke test: open http://localhost:8000/docs (interactive Swagger UI) or http://localhost:8000/health.

### 2. Supabase (optional — enables auth and the admin role)

1. Create a project at https://supabase.com.
2. In the SQL editor, run `supabase/schema.sql`, then `supabase/rls.sql`, then `supabase/seed.sql`.
3. Create a user in **Authentication → Users** (a `profiles` row is auto-created as `consumer`).
4. Promote to admin:

```sql
update public.profiles set role = 'admin' where email = 'you@example.com';
```

Without Supabase the app still runs: the login screen falls back to a local **demo admin token** validated against the backend (`ADMIN_TOKEN`, default `dev-admin-token`).

### 3. Flutter app

```powershell
cd mobile_web_app
flutter create . --org my.wavemesh --project-name wavemesh_my
flutter pub get
flutter run -d chrome
```

`flutter create .` generates the `android/`, `ios/`, and `web/` platform folders (this repo ships `lib/` and a `web/` template only). To enable live telemetry on Android, copy `native/android/MainActivity.kt` over the generated `android/app/src/main/kotlin/my/wavemesh/wavemesh_my/MainActivity.kt` and add the `READ_PHONE_STATE` permission to `AndroidManifest.xml` (see AGENTS.md).

Run with backend + Supabase:

```powershell
flutter run -d chrome --dart-define=BACKEND_URL=http://localhost:8000 --dart-define=SUPABASE_URL=https://<ref>.supabase.co --dart-define=SUPABASE_ANON_KEY=<anon-key>
```

Android emulator: use `http://10.0.2.2:8000` as `BACKEND_URL`. Release builds:

```powershell
flutter build apk --release
flutter build web --release
```

## API summary

| Endpoint | Method | Access | Purpose |
|---|---|---|---|
| `/health` | GET | public | Service liveness |
| `/api/carriers` | GET | public | Carrier registry (MCC 502 MNC → brand) |
| `/api/signal-health` | GET | public | District-level signal health (guest view) |
| `/api/signal-check?lat&lon` | GET | public | Carriers ranked Strongest→Weakest, distance to nearest serving tower, quality tier |
| `/api/telemetry` | POST | public | Android telemetry ingest (MCC/MNC, dBm, location) |
| `/api/route/check` | POST | public | Dead-zone and flood risk along a route |
| `/api/flood/status` | GET | public | State flood banners |
| `/api/admin/towers` | GET | admin | Exact MCC 502 tower coordinates (+ optional nearest filter) |
| `/api/admin/telemetry` | GET | admin | Raw RSRP/dBm telemetry log |
| `/api/admin/gauges` | GET | admin | JPS river gauge stations |
| `/api/admin/gauges/{code}/readings` | GET | admin | Hydrograph time series per station |
| `/api/jps/ingest` | POST | admin | JPS river gauge telemetry ingestion |

Admin endpoints require header `X-Admin-Token` matching `ADMIN_TOKEN` in `backend/.env` (default `dev-admin-token`).

## Carrier registry (MCC 502)

| Brand | MNC |
|---|---|
| Maxis | 12, 17 |
| CelcomDigi | 19, 16, 10 |
| U Mobile | 18 |
| Unifi | 153, 11 |
| Yes | 152 |

## Consumer signal tiers

Baseline estimate only: Okumura-Hata (≤1500 MHz) / COST-231 (above 1500 MHz) path loss with a 30 m base station, 1.5 m mobile, 43 dBm transmit power, translated to plain English. Not a coverage guarantee.

| Tier | Estimated RX power | Meaning |
|---|---|---|
| **Strong** | ≥ −85 dBm | Calls, video and hotspot should work comfortably |
| **Fair** | −105 to −85 dBm | Usable, but expect slower data indoors or in rain |
| **Dead Zone** | < −105 dBm | Little to no usable signal at this spot |

## Data sources & preparation

- **OpenCelliD towers** — register at https://opencellid.org, download the Malaysia extract, then:

  ```powershell
  cd backend
  python scripts/clean_opencellid.py cells.csv --out data/towers_my.json
  ```

- **JPS river gauges** — export station metadata plus level series as JSON, then:

  ```powershell
  python scripts/clean_jps_gauges.py gauges.json --out data/river_gauges.json
  ```

The bundled `backend/data/` seed mirrors `supabase/seed.sql` (Putrajaya and Skudai, Johor Bahru) so the whole stack runs with zero external data.

## Security model (Supabase RLS)

- `towers`: exact coordinates readable by **admin** only. Guests get `district_signal_health` (aggregates, no coordinates) and may call `check_area_signal(lat, lon)` which returns only carrier ranking, tier, and distance.
- `telemetry_logs`: consumers insert and read their own rows; admins read everything.
- `river_gauges` / `river_readings`: admin-only (exact station coordinates and hydrographs).
- `state_flood_status`: public read (guest banners).
- Role resolution via `public.current_role()` backed by the `profiles` table; new signups default to `consumer`.

## v2.0 roadmap — live hackathon validation & mesh routing

1. **Live data feeds** — scheduled OpenCelliD refresh and a live JPS gauges poller replacing the bundled seed.
2. **Monsoon Failover module** — activate the admin placeholder: when a gauge crosses danger level and towers in the district degrade, compute failover candidates.
3. **Mesh routing** — peer-to-peer Android relay (Wi-Fi Direct/BLE) so consumer devices in dead zones can piggyback on nearby live connections; routing table surfaced in the admin console.
4. **Ground-truth validation** — hackathon field kit: collect real drive-test dBm along the Putrajaya→Skudai corridor and compare against the Okumura-Hata baseline; recalibrate tier thresholds.
5. **Map SDK integration** — replace preset pins with an interactive Malaysia map (guest overlay: state banners; admin overlay: tower + gauge layers).

## License

MIT.
