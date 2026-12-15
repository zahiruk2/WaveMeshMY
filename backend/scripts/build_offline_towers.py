"""Export the MCC 502 tower database into the compact offline SQLite asset
bundled with the Flutter app (mobile_web_app/assets/data/mcc502_offline.db).

The offline copy keeps only the columns the phone needs for standalone
bounding-box spatial queries and drops the composite primary key, so the
asset stays small and opens read-only. Composite indexes on (lat, lon) and
(mcc, mnc) back the fast viewport and carrier lookups executed on-device by
OfflineTowerService. A meta table carries the dataset summary so the app can
render dataset statistics without any backend.
"""

import argparse
import json
import sqlite3
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_SOURCE = REPO_ROOT / "backend" / "data" / "towers_mcc502.db"
DEFAULT_OUTPUT = (
    REPO_ROOT / "mobile_web_app" / "assets" / "data" / "mcc502_offline.db"
)
SUMMARY_FILE = REPO_ROOT / "backend" / "data" / "mcc502_summary.json"
SCHEMA_VERSION = 1
BATCH_SIZE = 5_000

COLUMNS = (
    "mcc",
    "mnc",
    "carrier",
    "radio",
    "generation",
    "freq_mhz",
    "lat",
    "lon",
    "district",
    "state",
    "area",
    "cell",
    "range_m",
    "samples",
)


def build_offline_db(source: Path, output: Path) -> dict:
    if not source.exists():
        raise SystemExit(f"source database not found: {source}")
    output.parent.mkdir(parents=True, exist_ok=True)
    if output.exists():
        output.unlink()

    src = sqlite3.connect(f"file:{source.as_posix()}?mode=ro", uri=True)
    dst = sqlite3.connect(output)
    try:
        dst.execute("PRAGMA journal_mode=OFF")
        dst.execute("PRAGMA synchronous=OFF")
        dst.execute(
            """
            CREATE TABLE towers (
                mcc INTEGER NOT NULL,
                mnc INTEGER NOT NULL,
                carrier TEXT NOT NULL,
                radio TEXT NOT NULL,
                generation TEXT NOT NULL,
                freq_mhz INTEGER NOT NULL,
                lat REAL NOT NULL,
                lon REAL NOT NULL,
                district TEXT,
                state TEXT,
                area INTEGER,
                cell INTEGER,
                range_m INTEGER,
                samples INTEGER
            )
            """
        )

        column_list = ", ".join(COLUMNS)
        insert_sql = (
            f"INSERT INTO towers ({column_list}) "
            f"VALUES ({', '.join('?' for _ in COLUMNS)})"
        )
        cursor = src.execute(f"SELECT {column_list} FROM towers WHERE mcc = 502")
        total = 0
        while True:
            rows = cursor.fetchmany(BATCH_SIZE)
            if not rows:
                break
            dst.executemany(insert_sql, rows)
            total += len(rows)

        dst.execute("CREATE INDEX idx_offline_bbox ON towers (lat, lon)")
        dst.execute("CREATE INDEX idx_offline_mcc_mnc ON towers (mcc, mnc)")
        dst.execute(
            """
            CREATE TABLE meta (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL
            )
            """
        )
        carrier_counts = {}
        for carrier, count in dst.execute(
            "SELECT carrier, COUNT(*) FROM towers GROUP BY carrier"
        ):
            carrier_counts[carrier] = count
        summary = {
            "dataset": "OpenCelliD MCC 502 (Malaysia, offline)",
            "total_towers": total,
            "carrier_counts": dict(sorted(carrier_counts.items())),
            "generated_at": datetime.now(timezone.utc).isoformat(),
        }
        for key, value in (
            ("schema_version", str(SCHEMA_VERSION)),
            ("row_count", str(total)),
            ("generated_at", summary["generated_at"]),
            ("summary", json.dumps(summary, separators=(",", ":"))),
        ):
            dst.execute("INSERT INTO meta (key, value) VALUES (?, ?)", (key, value))
        dst.commit()
        dst.execute("VACUUM")
        dst.commit()
        return summary
    finally:
        dst.close()
        src.close()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--source", type=Path, default=DEFAULT_SOURCE, help="source towers_mcc502.db"
    )
    parser.add_argument(
        "--output", type=Path, default=DEFAULT_OUTPUT, help="offline asset .db path"
    )
    args = parser.parse_args()
    summary = build_offline_db(args.source, args.output)
    size_mb = args.output.stat().st_size / (1024 * 1024)
    print(f"offline db written: {args.output} ({size_mb:.1f} MB)")
    print(f"towers exported:   {summary['total_towers']}")
    print(f"carriers:          {summary['carrier_counts']}")
    if SUMMARY_FILE.exists():
        print(f"reference summary: {SUMMARY_FILE}")


if __name__ == "__main__":
    main()
