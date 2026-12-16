# WaveMeshMY v2.2

**WaveMeshMY v2.2** — a standalone, everyday consumer mobile app for Malaysia that answers two questions on the go:

1. *"Which telco actually works here, and where is the nearest tower?"*
2. *"Where is flooding likely to cut off connectivity along my route?"*

No login wall. No admin roles. No local server. Install the APK and it just works — the phone is the backend.

## Core features

| Tab | What it does |
|---|---|
| **Coverage Map** | Interactive OpenStreetMap view of **96,696 offline MCC 502 towers** (OpenCelliD). Tap anywhere to drop a pin and get per-carrier RSRP estimates, tiers, and distances for Maxis, CelcomDigi, U Mobile, Unifi, and Yes. A live modem reading from your active SIM supplements the offline database when its nearest tower is >10 km away (e.g. sparse Unifi MNC 153 sites). |
| **Monsoon Rain-Fade Simulator** | ITU-R P.838-3 model: switch between Clear, Moderate Rain (15 mm/h), and Heavy Monsoon (65 mm/h) to see how rain attenuates each carrier's signal and estimated throughput, per radio band from 700 MHz to 3.5 GHz. |
| **Live JPS Alerts** | Live river-gauge flood warnings pulled straight from the JPS **Public InfoBanjir** portal (`publicinfobanjir.water.gov.my`), shown for your current area only. Honest "unavailable" status when the portal is down — never fake data. |
| **Live Signal Logger** | Live Android modem telemetry: registered serving-cell RSRP (dBm), network generation (2G–5G), MCC/MNC, Cell ID, and PCI via Kotlin `TelephonyManager` — locked to the registered cell so neighbouring towers never spoof your carrier. "Log reading" persists to an on-device `telemetry_logs` SQLite table and powers the "Recent readings across Malaysia" list, fully offline. |
| **Route Risk Checker** | Check a preset (KL → Skudai NSE, Putrajaya → JB) or custom route for dead zones, weakest coverage stretches, and flood warnings along the way. |

## Architecture

Offline-first Flutter app:

```
mobile_web_app (Flutter/Dart)
  ├── Offline tower DB  ──►  sqflite, assets/data/mcc502_offline.db (96,696 OpenCelliD MCC 502 towers)
  ├── Local telemetry   ──►  sqflite, on-device telemetry_logs table
  ├── Live flood alerts ──►  direct HTTPS to publicinfobanjir.water.gov.my
  └── Live modem signal ──►  Kotlin MainActivity MethodChannel ("wavemesh/telemetry")
                              └─ TelephonyManager.requestCellInfoUpdate, registered cells only
```

- Tower lookups, signal estimates, and propagation math all run on-device against the bundled SQLite database — nothing needs `http://localhost:8000` or any backend.
- The propagation baseline is Okumura-Hata (≤1500 MHz) / COST-231 (above) with ITU-R P.838-3 rain fade layered on top.
- Signal tiers in plain English: **Strong** ≥ −85 dBm, **Fair** ≥ −105 dBm, otherwise **Dead Zone**.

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

The launcher icon is generated from code:

```powershell
python backend\scripts\generate_app_icon.py     # renders assets/icon/*.png with Pillow
cd mobile_web_app
dart run flutter_launcher_icons                 # regenerates Android mipmap + adaptive icon resources
```

## Data sources

- **OpenCelliD** — MCC 502 (Malaysia) tower extract: https://opencellid.org
- **JPS Public InfoBanjir** — live river gauge levels: https://publicinfobanjir.water.gov.my
- **ITU-R P.838-3** — specific rain attenuation model for the cellular bands (700–3500 MHz)

## Android permissions

- `READ_PHONE_STATE` + `ACCESS_FINE_LOCATION` — required by `TelephonyManager` to read live serving-cell RSRP/MCC/MNC; requested at runtime, only used by the Live Signal tab and the map's live-modem fallback.
- `INTERNET` — map tiles and the live JPS InfoBanjir portal.

## License

MIT.
