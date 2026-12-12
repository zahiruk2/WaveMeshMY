"""Nationwide OpenCelliD MCC 502 ingestion engine.

Streams OpenCelliD cell exports (.csv or .csv.gz, standard columns
radio,mcc,net,area,cell,unit,lon,lat,range,samples,changeable,created,
updated,averageSignal), filters strictly for Malaysia (MCC 502), validates
the Malaysia bounding box (lat 0.8-7.5, lon 99.5-119.5), deduplicates by
(mcc, net, area, cell), classifies radio generation (NR -> 5G, LTE -> 4G,
UMTS -> 3G, GSM -> 2G) and infers realistic carrier frequency bands
(700/900/1800/2100/2600/3500 MHz) for Okumura-Hata and rain-fade
calculations.

Processed towers persist into an indexed SQLite database
(backend/data/towers_mcc502.db) plus a nationwide district summary
(backend/data/mcc502_summary.json). The spatial query layer
(app/services/tower_db.py) falls back to backend/data/towers_my.json
until an import has been run.
"""

import csv
import gzip
import io
import json
import sqlite3
import threading
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

DATA_DIR = Path(__file__).resolve().parent.parent.parent / "data"
DEFAULT_DB_PATH = DATA_DIR / "towers_mcc502.db"
DEFAULT_SUMMARY_PATH = DATA_DIR / "mcc502_summary.json"
FALLBACK_TOWERS_FILE = DATA_DIR / "towers_my.json"

MCC_MALAYSIA = 502
MY_LAT_MIN = 0.8
MY_LAT_MAX = 7.5
MY_LON_MIN = 99.5
MY_LON_MAX = 119.5

CARRIER_FOR_MNC: dict[int, str] = {
    12: "Maxis",
    17: "Maxis",
    13: "CelcomDigi",
    19: "CelcomDigi",
    16: "CelcomDigi",
    10: "CelcomDigi",
    18: "U Mobile",
    153: "Unifi",
    11: "Unifi",
    152: "Yes",
}
OTHER_CARRIER = "Other MY Carrier"

GENERATION_FOR_RADIO: dict[str, str] = {
    "NR": "5G",
    "LTE": "4G",
    "UMTS": "3G",
    "GSM": "2G",
}

BAND_OPTIONS_MHZ: dict[str, tuple[int, ...]] = {
    "GSM": (900, 1800),
    "UMTS": (2100, 900),
    "LTE": (1800, 2600, 900, 700),
    "NR": (3500, 700),
}

CSV_COLUMNS = (
    "radio",
    "mcc",
    "net",
    "area",
    "cell",
    "unit",
    "lon",
    "lat",
    "range",
    "samples",
    "changeable",
    "created",
    "updated",
    "averagesignal",
)

BATCH_ROWS = 5000
_IMPORT_LOCK = threading.Lock()

_SCHEMA = """
CREATE TABLE IF NOT EXISTS towers (
    mcc INTEGER NOT NULL,
    mnc INTEGER NOT NULL,
    area INTEGER NOT NULL,
    cell INTEGER NOT NULL,
    lon REAL NOT NULL,
    lat REAL NOT NULL,
    range_m INTEGER,
    samples INTEGER,
    radio TEXT NOT NULL,
    carrier TEXT NOT NULL,
    generation TEXT NOT NULL,
    freq_mhz INTEGER NOT NULL,
    district TEXT,
    state TEXT,
    PRIMARY KEY (mcc, mnc, area, cell)
);
CREATE INDEX IF NOT EXISTS idx_towers_bbox ON towers (lat, lon);
CREATE INDEX IF NOT EXISTS idx_towers_carrier ON towers (carrier);
CREATE INDEX IF NOT EXISTS idx_towers_radio ON towers (radio);
CREATE INDEX IF NOT EXISTS idx_towers_district ON towers (district, state);
"""


def carrier_for_mnc(mnc: int) -> str:
    """Map a Malaysia (MCC 502) MNC to its carrier label."""
    return CARRIER_FOR_MNC.get(mnc, OTHER_CARRIER)


def generation_for_radio(radio: str) -> str | None:
    return GENERATION_FOR_RADIO.get(radio)


def infer_freq_mhz(radio: str, area: int, cell: int) -> int:
    """Infer a realistic frequency band for a cell, deterministic per cell."""
    options = BAND_OPTIONS_MHZ[radio]
    return options[(area + cell) % len(options)]


def _district_centroids() -> list[tuple[str, str, float, float]]:
    """District/state reference points derived from the curated seed."""
    with open(FALLBACK_TOWERS_FILE, encoding="utf-8") as f:
        towers = json.load(f)
    buckets: dict[tuple[str, str], list[float]] = {}
    for t in towers:
        key = (t["district"], t["state"])
        bucket = buckets.setdefault(key, [])
        bucket.extend((t["lat"], t["lon"]))
    return [
        (district, state, sum(vals[::2]) / (len(vals) / 2), sum(vals[1::2]) / (len(vals) / 2))
        for (district, state), vals in buckets.items()
    ]


def assign_district(lat: float, lon: float, centroids: list[tuple[str, str, float, float]]) -> tuple[str, str]:
    """Nearest-district/state labelling for nationwide OpenCelliD cells."""
    best = centroids[0]
    best_d2 = float("inf")
    for district, state, c_lat, c_lon in centroids:
        d_lon = (lon - c_lon) * 0.996  # cos(5 deg) approx for peninsular scaling
        d2 = (lat - c_lat) ** 2 + d_lon * d_lon
        if d2 < best_d2:
            best_d2 = d2
            best = (district, state, c_lat, c_lon)
    return best[0], best[1]


def _open_text_stream(stream, filename: str | None):
    """Return a text stream, transparently handling gzip (.gz or magic bytes)."""
    magic = stream.read(2)
    stream.seek(0)
    looks_gz = magic == b"\x1f\x8b" or bool(filename and filename.lower().endswith(".gz"))
    if looks_gz:
        binary = gzip.GzipFile(fileobj=stream)
    else:
        binary = stream
    return io.TextIOWrapper(binary, encoding="utf-8", errors="replace", newline="")


def _iter_csv_rows(stream, filename: str | None):
    text = _open_text_stream(stream, filename)
    reader = csv.reader(text)
    first = True
    for row in reader:
        if not row:
            continue
        if first:
            first = False
            if row[0].strip().lower() == "radio":
                continue
        yield row


def _row_tower(row: list[str]) -> dict | None:
    """Parse one OpenCelliD row into a normalized tower dict, or None."""
    if len(row) < 8:
        return None
    radio = row[0].strip().upper()
    if radio not in GENERATION_FOR_RADIO:
        return None
    try:
        mcc = int(row[1])
        mnc = int(row[2])
        area = int(row[3])
        cell = int(row[4])
        lon = float(row[6])
        lat = float(row[7])
        range_m = int(float(row[8])) if len(row) > 8 and row[8].strip() else 0
        samples = int(float(row[9])) if len(row) > 9 and row[9].strip() else 0
    except (ValueError, IndexError):
        return None
    return {
        "mcc": mcc,
        "mnc": mnc,
        "area": area,
        "cell": cell,
        "lon": lon,
        "lat": lat,
        "range_m": max(0, min(range_m, 30_000)),
        "samples": max(0, samples),
        "radio": radio,
    }


def import_opencellid(
    source,
    db_path: Path | None = None,
    summary_path: Path | None = None,
    source_name: str | None = None,
) -> dict:
    """Stream an OpenCelliD export (.csv / .csv.gz path or binary stream)
    into the SQLite tower database and refresh the nationwide summary JSON.

    Returns live import stats: rows parsed, rows filtered (mcc / bounding
    box), duplicates skipped, towers inserted and a carrier breakdown.
    """
    db_path = Path(db_path) if db_path else DEFAULT_DB_PATH
    summary_path = Path(summary_path) if summary_path else DEFAULT_SUMMARY_PATH
    if isinstance(source, (str, Path)):
        source_name = source_name or Path(source).name
        stream = open(source, "rb")
    else:
        stream = source
        source_name = source_name or "upload.csv"

    stats = {
        "source": source_name,
        "rows_parsed": 0,
        "rows_mcc_filtered": 0,
        "rows_bbox_filtered": 0,
        "invalid_rows": 0,
        "duplicates_skipped": 0,
        "towers_inserted": 0,
        "carrier_breakdown": {},
        "db_path": str(db_path),
    }
    carrier_counts: Counter[str] = Counter()
    db_path.parent.mkdir(parents=True, exist_ok=True)
    with _IMPORT_LOCK:
        conn = sqlite3.connect(db_path)
        try:
            conn.executescript(_SCHEMA)
            before_changes = conn.total_changes
            centroids = _district_centroids()
            batch: list[tuple] = []

            def _flush():
                if not batch:
                    return
                conn.executemany(
                    """INSERT OR IGNORE INTO towers
                       (mcc, mnc, area, cell, lon, lat, range_m, samples,
                        radio, carrier, generation, freq_mhz, district, state)
                       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                    batch,
                )
                batch.clear()

            for row in _iter_csv_rows(stream, source_name):
                stats["rows_parsed"] += 1
                tower = _row_tower(row)
                if tower is None:
                    stats["invalid_rows"] += 1
                    continue
                if tower["mcc"] != MCC_MALAYSIA:
                    stats["rows_mcc_filtered"] += 1
                    continue
                if not (MY_LAT_MIN <= tower["lat"] <= MY_LAT_MAX and MY_LON_MIN <= tower["lon"] <= MY_LON_MAX):
                    stats["rows_bbox_filtered"] += 1
                    continue
                district, state = assign_district(tower["lat"], tower["lon"], centroids)
                batch.append(
                    (
                        tower["mcc"],
                        tower["mnc"],
                        tower["area"],
                        tower["cell"],
                        tower["lon"],
                        tower["lat"],
                        tower["range_m"],
                        tower["samples"],
                        tower["radio"],
                        carrier_for_mnc(tower["mnc"]),
                        GENERATION_FOR_RADIO[tower["radio"]],
                        infer_freq_mhz(tower["radio"], tower["area"], tower["cell"]),
                        district,
                        state,
                    )
                )
                carrier_counts[carrier_for_mnc(tower["mnc"])] += 1
                if len(batch) >= BATCH_ROWS:
                    _flush()
            _flush()
            conn.commit()
            inserted = conn.total_changes - before_changes
            stats["towers_inserted"] = inserted
            stats["duplicates_skipped"] = max(0, stats["rows_parsed"] - stats["invalid_rows"] - stats["rows_mcc_filtered"] - stats["rows_bbox_filtered"] - inserted)
            stats["carrier_breakdown"] = dict(sorted(carrier_counts.items()))
            summary = _build_summary(conn, stats)
        finally:
            conn.close()
            if isinstance(source, (str, Path)):
                stream.close()
    summary_path.parent.mkdir(parents=True, exist_ok=True)
    with open(summary_path, "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2, ensure_ascii=False)
    stats["summary_path"] = str(summary_path)
    stats["total_towers_in_db"] = summary["total_towers"]
    return stats


def _build_summary(conn: sqlite3.Connection, stats: dict) -> dict:
    """Nationwide district/carrier summary recomputed from the full table."""

    def _counts(column: str) -> dict:
        rows = conn.execute(f"SELECT {column}, COUNT(*) FROM towers GROUP BY {column} ORDER BY COUNT(*) DESC")
        return {key: count for key, count in rows}

    lat_min, lat_max = conn.execute("SELECT MIN(lat), MAX(lat) FROM towers").fetchone()
    lon_min, lon_max = conn.execute("SELECT MIN(lon), MAX(lon) FROM towers").fetchone()
    district_rows = conn.execute(
        "SELECT district, state, COUNT(*) FROM towers GROUP BY district, state ORDER BY COUNT(*) DESC"
    ).fetchall()
    return {
        "dataset": "OpenCelliD MCC 502 (Malaysia)",
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "source_file": stats["source"],
        "total_towers": conn.execute("SELECT COUNT(*) FROM towers").fetchone()[0],
        "carrier_counts": _counts("carrier"),
        "radio_counts": _counts("radio"),
        "generation_counts": _counts("generation"),
        "band_counts": _counts("freq_mhz"),
        "district_counts": [
            {"district": district, "state": state, "tower_count": count}
            for district, state, count in district_rows
        ],
        "bbox": {
            "min_lat": lat_min,
            "max_lat": lat_max,
            "min_lon": lon_min,
            "max_lon": lon_max,
        },
    }
