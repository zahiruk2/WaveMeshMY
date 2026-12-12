"""Import a nationwide OpenCelliD MCC 502 export into the spatial database.

Usage:
    python scripts/import_mcc502.py                 # default data/502.csv
    python scripts/import_mcc502.py cells.csv.gz    # any .csv or .csv.gz export
"""

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from app.services import opencellid_importer, tower_db


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "source",
        nargs="?",
        default=str(opencellid_importer.DEFAULT_DB_PATH.parent / "502.csv"),
        help="OpenCelliD export path (.csv or .csv.gz)",
    )
    args = parser.parse_args()

    source = Path(args.source)
    if not source.exists():
        print(f"Source file not found: {source}")
        return 1

    print(f"Importing OpenCelliD MCC 502 export: {source}")
    stats = opencellid_importer.import_opencellid(source)
    tower_db.reset()

    print(f"  rows parsed          : {stats['rows_parsed']:,}")
    print(f"  filtered (mcc)       : {stats['rows_mcc_filtered']:,}")
    print(f"  filtered (bbox)      : {stats['rows_bbox_filtered']:,}")
    print(f"  invalid rows         : {stats['invalid_rows']:,}")
    print(f"  duplicates skipped   : {stats['duplicates_skipped']:,}")
    print(f"  towers inserted      : {stats['towers_inserted']:,}")
    print(f"  towers in db         : {stats['total_towers_in_db']:,}")
    print("  carrier breakdown:")
    for carrier, count in stats["carrier_breakdown"].items():
        print(f"    {carrier:<16} {count:>8,}")
    print(f"  database             : {stats['db_path']}")
    print(f"  summary              : {stats['summary_path']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
