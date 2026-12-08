"""Generate MCC 502 tower seeds along the PLUS North-South Expressway (E1/E2)
KL -> Skudai corridor so route checks show realistic highway coverage:
strong near hub towns, weaker (Fair) along rural stretches, no false dead zones.

Usage:
    python scripts/seed_nse_corridor.py            # rewrite data/towers_my.json + print SQL
    python scripts/seed_nse_corridor.py --sql      # print SQL values only
"""

import argparse
import json
import math
from pathlib import Path

DATA_FILE = Path(__file__).resolve().parent.parent / "data" / "towers_my.json"

KM_PER_DEG_LAT = 111.32

WAYPOINTS = [
    ("KL Sentral", 3.1343, 101.6865),
    ("Putrajaya", 2.9184, 101.6798),
    ("Seremban", 2.7297, 101.9384),
    ("Ayer Keroh", 2.2846, 102.3210),
    ("Pagoh", 2.1467, 102.7719),
    ("Kulai", 1.6634, 103.5902),
    ("UTM Skudai", 1.5600, 103.6365),
]

RURAL_FRACS = [0.2, 0.4, 0.6, 0.8]

LEG_DISTRICTS = {
    ("KL Sentral", "Putrajaya"): [("Sepang", "Selangor")] * 4,
    ("Putrajaya", "Seremban"): [
        ("Sepang", "Selangor"),
        ("Sepang", "Selangor"),
        ("Nilai", "Negeri Sembilan"),
        ("Seremban", "Negeri Sembilan"),
    ],
    ("Seremban", "Ayer Keroh"): [
        ("Seremban", "Negeri Sembilan"),
        ("Rembau", "Negeri Sembilan"),
        ("Tampin", "Negeri Sembilan"),
        ("Alor Gajah", "Melaka"),
    ],
    ("Ayer Keroh", "Pagoh"): [
        ("Jasin", "Melaka"),
        ("Jasin", "Melaka"),
        ("Muar", "Johor"),
        ("Muar", "Johor"),
    ],
    ("Pagoh", "Kulai"): [
        ("Muar", "Johor"),
        ("Yong Peng", "Johor"),
        ("Kluang", "Johor"),
        ("Kulai", "Johor"),
    ],
    ("Kulai", "UTM Skudai"): [
        ("Kulai", "Johor"),
        ("Skudai", "Johor"),
        ("Skudai", "Johor"),
        ("Skudai", "Johor"),
    ],
}

DISTRICT_CODE = {
    "Sepang": "SPG",
    "Nilai": "NLA",
    "Seremban": "SRB",
    "Rembau": "RBW",
    "Tampin": "TPN",
    "Alor Gajah": "ALG",
    "Ayer Keroh": "AKR",
    "Jasin": "JSN",
    "Muar": "MUA",
    "Yong Peng": "YPG",
    "Kluang": "KLG",
    "Kulai": "KLI",
    "Pagoh": "PGH",
    "Skudai": "SDK",
    "UTM": "UTM",
}

HUB_SITES = [
    ("Seremban", "Negeri Sembilan", 2.7297, 101.9384, "SRB"),
    ("Ayer Keroh", "Melaka", 2.2846, 102.3210, "AKR"),
    ("Pagoh", "Johor", 2.1467, 102.7719, "PGH"),
    ("Kulai", "Johor", 1.6634, 103.5902, "KLI"),
]

UTM_SITE = ("Skudai", "Johor", 1.5600, 103.6365, "UTM")

RURAL_TOWERS = [
    (12, "GSM", 1.8, 35, 40, "MAX"),
    (19, "LTE", 1.5, 150, 40, "CDG"),
    (18, "LTE", 2.0, 250, 40, "UMB"),
    (153, "GSM", 2.5, 315, 40, "UNI"),
    (152, "NR", 0.9, 90, 40, "YES"),
]

HUB_TOWERS = [
    (12, "GSM", 0.3, 20, 45, "MAX"),
    (17, "LTE", 0.5, 160, 45, "MAX"),
    (19, "LTE", 0.6, 80, 45, "CDG"),
    (18, "LTE", 0.6, 200, 45, "UMB"),
    (153, "GSM", 0.4, 300, 45, "UNI"),
    (152, "NR", 0.5, 120, 45, "YES"),
]

UTM_TOWERS = [
    (12, "GSM", 0.3, 15, 45, "MAX"),
    (19, "LTE", 0.5, 170, 45, "CDG"),
    (152, "NR", 0.4, 90, 45, "YES"),
]


def _offset(lat: float, lon: float, dist_km: float, bearing_deg: float) -> tuple[float, float]:
    bearing = math.radians(bearing_deg)
    d_lat = dist_km * math.cos(bearing) / KM_PER_DEG_LAT
    d_lon = dist_km * math.sin(bearing) / (KM_PER_DEG_LAT * math.cos(math.radians(lat)))
    return round(lat + d_lat, 4), round(lon + d_lon, 4)


def _tower(mnc: int, radio: str, lat: float, lon: float, district: str, state: str,
           site_name: str, range_m: int, height_m: int) -> dict:
    return {
        "mcc": 502,
        "mnc": mnc,
        "radio": radio,
        "lat": lat,
        "lon": lon,
        "district": district,
        "state": state,
        "site_name": site_name,
        "range_m": range_m,
        "height_m": height_m,
    }


def corridor_towers() -> list[dict]:
    towers: list[dict] = []
    counters: dict[str, int] = {}

    def _next_id(code: str) -> int:
        counters[code] = counters.get(code, 0) + 1
        return counters[code]

    for district, state, lat, lon, code in HUB_SITES:
        for mnc, radio, dist, bearing, height, tag in HUB_TOWERS:
            t_lat, t_lon = _offset(lat, lon, dist, bearing)
            towers.append(
                _tower(mnc, radio, t_lat, t_lon, district, state,
                       f"{code}-{tag}-{_next_id(code):02d}", 1200, height)
            )

    district, state, lat, lon, code = UTM_SITE
    for mnc, radio, dist, bearing, height, tag in UTM_TOWERS:
        t_lat, t_lon = _offset(lat, lon, dist, bearing)
        towers.append(
            _tower(mnc, radio, t_lat, t_lon, district, state,
                   f"{code}-{tag}-{_next_id(code):02d}", 900, height)
        )

    for (a_name, a_lat, a_lon), (b_name, b_lat, b_lon) in zip(WAYPOINTS, WAYPOINTS[1:]):
        districts = LEG_DISTRICTS[(a_name, b_name)]
        for i, frac in enumerate(RURAL_FRACS):
            district, state = districts[i]
            code = DISTRICT_CODE[district]
            lat = a_lat + (b_lat - a_lat) * frac
            lon = a_lon + (b_lon - a_lon) * frac
            for mnc, radio, dist, bearing, height, tag in RURAL_TOWERS:
                t_lat, t_lon = _offset(lat, lon, dist, bearing)
                towers.append(
                    _tower(mnc, radio, t_lat, t_lon, district, state,
                           f"{code}-{tag}-{_next_id(code):02d}", 1000, height)
                )
    return towers


CORRIDOR_PREFIXES = tuple(f"{code}-" for code in set(DISTRICT_CODE.values()))


def is_corridor_tower(tower: dict) -> bool:
    site = tower.get("site_name") or ""
    return site.startswith(CORRIDOR_PREFIXES)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sql", action="store_true", help="print SQL values only")
    args = parser.parse_args()

    towers = corridor_towers()
    if args.sql:
        for t in towers:
            print(
                f"  ({t['mnc']}, '{t['radio']}', {t['lat']}, {t['lon']}, "
                f"'{t['district']}', '{t['state']}', '{t['site_name']}', "
                f"{t['range_m']}, {t['height_m']}),"
            )
        return

    existing = json.loads(DATA_FILE.read_text(encoding="utf-8"))
    base = [t for t in existing if not is_corridor_tower(t)]
    merged = base + towers
    DATA_FILE.write_text(json.dumps(merged, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {len(merged)} towers ({len(towers)} corridor) to {DATA_FILE}")


if __name__ == "__main__":
    main()
