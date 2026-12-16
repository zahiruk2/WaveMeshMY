# WaveMeshMY v2.3

**WaveMeshMY v2.3** — a streamlined, two-tab standalone consumer app for Malaysia that answers one question on the go:

*"Which telco actually works here — and is flooding about to cut it off?"*

No login wall. No admin roles. No backend. No `localhost` server. Install the APK and it just works — the phone *is* the backend.

## The two tabs

| Tab | What it does |
|---|---|
| **Map** (Coverage Map + Live JPS InfoBanjir) | Interactive OpenStreetMap view of **96,696 offline OpenCelliD MCC 502 towers**, rendered **one carrier at a time** (no overlapping clutter). Your active SIM's carrier is auto-selected on startup from `TelelemetryManager`; switch between **Unifi, Maxis, CelcomDigi, U Mobile, and Yes** with a tap. Tap anywhere to drop a pin for RSRP/throughput estimates, distance, and rain-fade per carrier. The JPS card underneath lists **live Public InfoBanjir river stations near the map pin, sorted by distance**, with water level, Normal/Alert/Warning/Danger status, and honest *Live* vs *Unavailable* labelling — never fake data. |
| **Live Signal** (Live Android Modem Signal Monitor) | Automatic, always-on monitor of your **registered serving cell**: RSRP (dBm), bars, network generation (2G–5G), MCC/MNC, Cell ID, PCI, and estimated throughput via a Kotlin `TelephonyManager` MethodChannel. An **on-device 24-hour RSRP history sparkline** (sqflite, nothing ever uploaded) replaces all manual logging — the old "Log reading" button and cross-Malaysia reading lists are gone. |

## What's inside

- **Coverage Map** — single-carrier SQLite queries filter by the carrier's MNC set *inside the database, before* the 300-row viewport limit, so Maxis/CelcomDigi sites can never crowd out Yes, Unifi, and U Mobile towers. Newly observed registered serving cells are auto-saved to a local `discovered_towers` table, so sparse carriers get mapped wherever you actually travel. Unifi includes **domestic MOCN roaming awareness**: when the nearest native `502-153`/`502-11` site is more than 10 km away, queries widen to the CelcomDigi RAN partners `502-13`/`502-19`.
- **Live JPS InfoBanjir** — fetches the state river-station table (`aras-air/data-paras-air/?state=<CODE>&lang=en`) for the pin's state, merges the national alert feed behind `publicinfobanjir.water.gov.my` (station coordinates + rainfall), and falls back to `api.data.gov.my/flood-warning` when the portal is down. The map pin's `(lat, lon)` is mapped to its state code (`JHR`, `SEL`, `WLP`, `PTJ`, `NSN`, `MLK`, `PHG`, `TRG`, `KEL`, `PRK`, `KDH`, `PNG`, `SRK`, `SAB`…).
- **ITU-R P.838 Rain-Fade Simulator** — switch between Clear, Moderate Rain (15 mm/h), and Heavy Monsoon (65 mm/h) to see how rain attenuates each carrier's signal and estimated throughput per band (700 MHz–3.5 GHz), layered on the Okumura-Hata/COST-231 baseline.
- **Live Android Modem Signal Monitor** — strict `cellInfo.isRegistered == true` filtering in `MainActivity.kt`, so neighbouring towers never spoof your carrier; modem readings also rescue the map when your SIM's towers are >10 km away.

## Architecture

Offline-first Flutter app with zero backend or login dependencies:

```
mobile_web_app (Flutter/Dart)
  ├── Offline tower DB      ──►  sqflite, assets/data/mcc502_offline.db (96,696 OpenCelliD MCC 502 towers)
  ├── Discovered towers     ──►  sqflite, on-device discovered_towers table (auto-saved serving cells)
  ├── 24h RSRP history      ──►  sqflite, on-device telemetry_logs table (sparkline in Live Signal)
  ├── Live JPS flood data   ──►  direct HTTPS to publicinfobanjir.water.gov.my (+ data.gov.my fallback)
  └── Live modem signal     ──►  Kotlin MainActivity MethodChannel ("wavemesh/telemetry")
                                  └─ TelephonyManager.requestCellInfoUpdate, registered cells only
```

- Tower lookups, carrier MNC filtering, signal estimates, and propagation math all run on-device — no backend URL is ever contacted.
- Signal tiers in plain English: **Strong** ≥ −85 dBm, **Fair** ≥ −105 dBm, otherwise **Dead Zone**.
- Smooth `AnimationController` map camera pan/zoom when selecting area presets or centering on GPS, `AnimatedSwitcher` metric/card transitions, and staggered list entrances.

## Quickstart

```powershell
cd mobile_web_app
flutter pub get
flutter run                     # run on a connected Android device
flutter build apk --release     # release APK at build/app/outputs/flutter-apk/app-release.apk
```

The release APK installs and runs standalone — the offline tower database is bundled as an asset and the JPS portal is reached directly from the phone.

## Regenerating the offline tower database (optional)

The bundled `mobile_web_app/assets/data/mcc502_offline.db` ships in the repo. To rebuild it from a fresh OpenCelliD Malaysia extract:

```powershell
cd backend
python scripts/import_mcc502.py cells.csv --out data/towers_mcc502.db   # clean + import OpenCelliD MCC 502
python scripts/build_offline_towers.py                                  # export the compact offline asset
cd ..\mobile_web_app
flutter pub get   # re-sync the updated asset
```

Then rebuild the APK to embed the new database.

## App launcher icon

The emerald-to-teal (`#0F766E` → `#10B981`) cellular-wave + water-droplet launcher icon is generated from code:

```powershell
python backend\scripts\generate_app_icon.py     # renders 1024x1024 assets/icon/*.png with Pillow
cd mobile_web_app
dart run flutter_launcher_icons                 # regenerates Android mipmap + adaptive icon resources
```

## Data sources

- **OpenCelliD** — MCC 502 (Malaysia) tower extract: https://opencellid.org
- **JPS Public InfoBanjir** — live river gauge levels: https://publicinfobanjir.water.gov.my (national feed + per-state tables), fallback https://api.data.gov.my/flood-warning
- **ITU-R P.838-3** — specific rain attenuation model for the cellular bands (700–3500 MHz)

## Android permissions

- `READ_PHONE_STATE` + `ACCESS_FINE_LOCATION` — required by `TelephonyManager` to read live serving-cell RSRP/MCC/MNC; requested at runtime, only used by the Live Signal tab, the map's live-modem fallback, and discovered-tower mapping.
- `INTERNET` — map tiles and the live JPS InfoBanjir portal.

## License

MIT.
