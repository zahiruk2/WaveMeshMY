"""Clean JPS river gauge JSON exports into the WaveMeshMY river dataset.

Expects an input JSON file shaped like::

    {
      "stations": [
        {
          "station_code": "S001",
          "station_name": "Skudai",
          "river": "Sungai Skudai",
          "district": "Skudai",
          "state": "Johor",
          "lat": 1.534,
          "lon": 103.660,
          "normal_m": 0.9, "alert_m": 1.5, "warning_m": 2.2, "danger_m": 2.8,
          "readings": [
            {"recorded_at": "2026-12-07T00:00:00Z", "level_m": 0.90}
          ]
        }
      ]
    }

Usage:
    python scripts/clean_jps_gauges.py gauges.json --out data/river_gauges.json
"""

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path

REQUIRED_STATION_FIELDS = [
    "station_code",
    "station_name",
    "river",
    "district",
    "state",
    "lat",
    "lon",
]


def _norm(value: str | None, fallback: str | None = None) -> str | None:
    if value is None:
        return fallback
    cleaned = " ".join(str(value).split()).title()
    if cleaned in ("W.P. Putrajaya", "Putrajaya"):
        return "Putrajaya"
    return cleaned or fallback


def _norm_iso(ts: str | None) -> str | None:
    if not ts:
        return None
    try:
        return datetime.fromisoformat(str(ts).replace("Z", "+00:00")).isoformat()
    except ValueError:
        return None


def _level_ok(level) -> bool:
    try:
        return float(level) >= 0
    except (TypeError, ValueError):
        return False


def clean(source: dict) -> dict:
    stations = source.get("stations") or source.get("gauges") or []
    gauges = []
    readings = []
    for st in stations:
        station = {
            "station_code": str(st.get("station_code") or st.get("kod") or "").strip(),
            "station_name": str(st.get("station_name") or st.get("nama_stesen") or "").strip(),
            "river": _norm(st.get("river") or st.get("sungai"), "Sungai"),
            "district": _norm(st.get("district") or st.get("daerah"), "Unknown"),
            "state": _norm(st.get("state") or st.get("negeri"), "Unknown"),
            "lat": float(st["lat"]),
            "lon": float(st["lon"]),
            "normal_m": st.get("normal_m"),
            "alert_m": st.get("alert_m"),
            "warning_m": st.get("warning_m"),
            "danger_m": st.get("danger_m"),
        }
        if not station["station_code"] or not station["station_name"]:
            continue
        gauges.append(station)
        for r in st.get("readings", []):
            level = r.get("level_m", r.get("paras_m"))
            recorded_at = _norm_iso(r.get("recorded_at", r.get("masa")))
            if recorded_at is None:
                recorded_at = datetime.now(timezone.utc).isoformat()
            if _level_ok(level):
                readings.append(
                    {
                        "station_code": station["station_code"],
                        "recorded_at": recorded_at,
                        "level_m": round(float(level), 2),
                    }
                )
    flood_status = source.get("flood_status", [])
    return {"gauges": gauges, "readings": readings, "flood_status": flood_status}


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Clean a JPS river gauge JSON export for WaveMeshMY."
    )
    parser.add_argument("input_json", help="Path to the JPS gauges JSON export")
    parser.add_argument(
        "--out",
        default="data/river_gauges.json",
        help="Output JSON path (backend data format)",
    )
    args = parser.parse_args()

    source = json.loads(Path(args.input_json).read_text(encoding="utf-8"))
    cleaned = clean(source)
    if not cleaned["gauges"]:
        raise SystemExit("No valid stations found; check the input format.")

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(cleaned, indent=2), encoding="utf-8")

    print(f"Wrote {len(cleaned['gauges'])} gauges and {len(cleaned['readings'])} readings to {out_path}")


if __name__ == "__main__":
    main()
