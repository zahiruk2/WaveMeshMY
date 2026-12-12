"""Spatial query layer over the MCC 502 SQLite database.

Queries use a fast lat/lon bounding-box pre-filter (backed by the idx_towers_bbox
index) followed by exact Haversine distance filtering and sorting. When
towers_mcc502.db has not been imported yet, every query falls back to the
curated seed in backend/data/towers_my.json so the API never breaks.
"""

import json
import math
import sqlite3
import threading
from pathlib import Path

from app.carriers import MNC_TO_CARRIER
from app.geo import haversine_m
from app.propagation import FREQ_BY_RADIO, TX_POWER_DBM, path_loss_db, tier_for_dbm

DATA_DIR = Path(__file__).resolve().parent.parent.parent / "data"
DEFAULT_DB_PATH = DATA_DIR / "towers_mcc502.db"
DEFAULT_SUMMARY_PATH = DATA_DIR / "mcc502_summary.json"
FALLBACK_TOWERS_FILE = DATA_DIR / "towers_my.json"

MAJOR_CARRIERS = {"Maxis", "CelcomDigi", "U Mobile", "Unifi", "Yes"}
OPENCELLID_SOURCE = "OpenCelliD MCC 502"
SEED_SOURCE = "Field Kit / OpenCelliD MCC 502"

M_PER_DEG_LAT = 111_320.0
_MAX_FETCH_ROWS = 20_000
_SEARCH_START_M = 2_000.0
_SEARCH_MAX_M = 400_000.0

_lock = threading.Lock()
_conn: sqlite3.Connection | None = None
_conn_path: Path | None = None
_db_override: Path | None = None


def database_path() -> Path:
    return _db_override if _db_override is not None else DEFAULT_DB_PATH


def summary_path() -> Path:
    return DEFAULT_SUMMARY_PATH


def use_database(path) -> None:
    """Point the query layer at a specific db file (tests); None restores default."""
    global _db_override
    _db_override = Path(path) if path is not None else None
    reset()


def reset() -> None:
    """Drop any cached connection (e.g. after a fresh import)."""
    global _conn, _conn_path
    with _lock:
        if _conn is not None:
            _conn.close()
        _conn = None
        _conn_path = None


def available() -> bool:
    return database_path().exists()


def _connection() -> sqlite3.Connection | None:
    global _conn, _conn_path
    path = database_path()
    if not path.exists():
        return None
    with _lock:
        if _conn is None or _conn_path != path:
            if _conn is not None:
                _conn.close()
            _conn = sqlite3.connect(
                f"file:{path.as_posix()}?mode=ro", uri=True, check_same_thread=False
            )
            _conn.row_factory = sqlite3.Row
            _conn_path = path
    return _conn


def _db_row_to_tower(row: sqlite3.Row) -> dict:
    return {
        "mcc": row["mcc"],
        "mnc": row["mnc"],
        "carrier": row["carrier"],
        "radio": row["radio"],
        "generation": row["generation"],
        "freq_mhz": row["freq_mhz"],
        "band": f'{row["freq_mhz"]} MHz',
        "lat": row["lat"],
        "lon": row["lon"],
        "district": row["district"],
        "state": row["state"],
        "lac": row["area"],
        "cid": row["cell"],
        "range_m": row["range_m"],
        "samples": row["samples"],
        "site_name": None,
        "source": OPENCELLID_SOURCE,
    }


def _seed_towers() -> list[dict]:
    with open(FALLBACK_TOWERS_FILE, encoding="utf-8") as f:
        towers = json.load(f)
    out = []
    for t in towers:
        radio = t["radio"]
        freq = FREQ_BY_RADIO.get(radio, 1800)
        out.append(
            {
                "mcc": t.get("mcc", 502),
                "mnc": t["mnc"],
                "carrier": MNC_TO_CARRIER.get(t["mnc"], str(t["mnc"])),
                "radio": radio,
                "generation": {"NR": "5G", "LTE": "4G", "UMTS": "3G", "GSM": "2G"}.get(radio, "4G"),
                "freq_mhz": freq,
                "band": f"{freq} MHz",
                "lat": t["lat"],
                "lon": t["lon"],
                "district": t["district"],
                "state": t["state"],
                "lac": None,
                "cid": None,
                "range_m": t.get("range_m"),
                "samples": None,
                "site_name": t.get("site_name"),
                "height_m": t.get("height_m"),
                "source": SEED_SOURCE,
            }
        )
    return out


def _matches_filters(tower: dict, carrier: str | None, radio: str | None) -> bool:
    if carrier is not None and tower["carrier"].lower() != carrier.lower():
        return False
    if radio is not None and tower["radio"].lower() != radio.lower():
        return False
    return True


def _with_distance(tower: dict, lat: float, lon: float) -> dict:
    d = haversine_m(lat, lon, tower["lat"], tower["lon"])
    result = {**tower, "distance_m": round(d, 1)}
    return result


def predicted_rx_dbm(distance_m: float, freq_mhz: float) -> int:
    """Okumura-Hata / COST-231 estimated received power for a band."""
    return round(TX_POWER_DBM - path_loss_db(distance_m, freq_mhz))


def nearest(
    lat: float,
    lon: float,
    radius_m: float | None = None,
    carrier: str | None = None,
    radio: str | None = None,
    limit: int = 50,
    major_carriers_only: bool = False,
) -> list[dict]:
    """Nearest towers via bbox pre-filter + exact Haversine sort."""
    conn = _connection()
    if conn is None:
        towers = [
            _with_distance(t, lat, lon)
            for t in _seed_towers()
            if _matches_filters(t, carrier, radio)
            and (not major_carriers_only or t["carrier"] in MAJOR_CARRIERS)
        ]
        if radius_m is not None:
            towers = [t for t in towers if t["distance_m"] <= radius_m]
        towers.sort(key=lambda t: t["distance_m"])
        return towers[:limit]

    conditions = ["lat BETWEEN ? AND ?", "lon BETWEEN ? AND ?"]
    params: list = []
    if carrier is not None:
        conditions.append("carrier = ?")
        params.append(carrier)
    if radio is not None:
        conditions.append("radio = ?")
        params.append(radio.upper())
    if major_carriers_only:
        placeholders = ", ".join("?" for _ in MAJOR_CARRIERS)
        conditions.append(f"carrier IN ({placeholders})")
        params.extend(sorted(MAJOR_CARRIERS))
    where = " AND ".join(conditions)

    cos_lat = max(0.01, abs(math.cos(math.radians(lat))))
    radius = radius_m if radius_m is not None else _SEARCH_START_M
    while True:
        d_lat = radius / M_PER_DEG_LAT
        d_lon = radius / (M_PER_DEG_LAT * cos_lat)
        bbox_params = [lat - d_lat, lat + d_lat, lon - d_lon, lon + d_lon]
        rows = conn.execute(
            f"SELECT * FROM towers WHERE {where} LIMIT {_MAX_FETCH_ROWS}",
            bbox_params + params,
        ).fetchall()
        towers = [_with_distance(_db_row_to_tower(r), lat, lon) for r in rows]
        if radius_m is not None:
            towers = [t for t in towers if t["distance_m"] <= radius_m]
        towers.sort(key=lambda t: t["distance_m"])
        if (
            len(towers) >= limit
            or radius_m is not None
            or len(rows) < _MAX_FETCH_ROWS
            or radius >= _SEARCH_MAX_M
        ):
            return towers[:limit]
        radius *= 4


def bbox(
    min_lat: float,
    min_lon: float,
    max_lat: float,
    max_lon: float,
    limit: int = 300,
    carrier: str | None = None,
    radio: str | None = None,
) -> dict:
    """Towers inside a map viewport, for interactive map rendering."""
    conn = _connection()
    if conn is None:
        towers = [
            t
            for t in _seed_towers()
            if min_lat <= t["lat"] <= max_lat
            and min_lon <= t["lon"] <= max_lon
            and _matches_filters(t, carrier, radio)
        ]
        towers.sort(key=lambda t: t.get("samples") or 0, reverse=True)
        truncated = len(towers) > limit
        towers = towers[:limit]
    else:
        conditions = ["lat BETWEEN ? AND ?", "lon BETWEEN ? AND ?"]
        params: list = [min_lat, max_lat, min_lon, max_lon]
        if carrier is not None:
            conditions.append("carrier = ?")
            params.append(carrier)
        if radio is not None:
            conditions.append("radio = ?")
            params.append(radio.upper())
        where = " AND ".join(conditions)
        rows = conn.execute(
            f"SELECT * FROM towers WHERE {where} ORDER BY samples DESC LIMIT ?",
            params + [limit + 1],
        ).fetchall()
        truncated = len(rows) > limit
        towers = [_db_row_to_tower(r) for r in rows[:limit]]

    carrier_counts: dict[str, int] = {}
    for t in towers:
        carrier_counts[t["carrier"]] = carrier_counts.get(t["carrier"], 0) + 1
    return {
        "count": len(towers),
        "truncated": truncated,
        "carrier_counts": dict(sorted(carrier_counts.items())),
        "source": OPENCELLID_SOURCE if conn is not None else SEED_SOURCE,
        "towers": towers,
    }


def summary() -> dict:
    """Dataset status: totals and carrier distribution across the dataset."""
    path = summary_path()
    if available() and path.exists():
        with open(path, encoding="utf-8") as f:
            payload = json.load(f)
        return {"data_source": "opencellid_mcc502", "db_available": True, **payload}
    towers = _seed_towers()
    carrier_counts: dict[str, int] = {}
    for t in towers:
        carrier_counts[t["carrier"]] = carrier_counts.get(t["carrier"], 0) + 1
    return {
        "data_source": "seed_towers_my",
        "db_available": False,
        "dataset": "Curated MCC 502 seed (towers_my.json)",
        "total_towers": len(towers),
        "carrier_counts": dict(sorted(carrier_counts.items())),
        "district_count": len({(t["district"], t["state"]) for t in towers}),
        "note": "Run scripts/import_mcc502.py (or POST /api/admin/towers/import-csv) "
        "to load the nationwide OpenCelliD MCC 502 dataset.",
    }
