"""Clean OpenCelliD MCC 502 CSV exports into a WaveMeshMY tower dataset.

Usage:
    python scripts/clean_opencellid.py cells.csv --out data/towers_my.json
"""

import argparse
import json
from pathlib import Path

import pandas as pd

MCC_MALAYSIA = 502
MY_LAT_RANGE = (0.8, 7.2)
MY_LON_RANGE = (99.0, 120.0)
VALID_RADIOS = {"GSM", "UMTS", "LTE", "NR"}

CARRIER_MNC = {
    12: "Maxis",
    17: "Maxis",
    19: "CelcomDigi",
    16: "CelcomDigi",
    10: "CelcomDigi",
    18: "U Mobile",
    153: "Unifi",
    11: "Unifi",
    152: "Yes",
}


def clean(input_csv: str) -> pd.DataFrame:
    df = pd.read_csv(
        input_csv,
        dtype={"radio": str, "mcc": "Int64", "mnc": "Int64", "range": "Int64"},
    )
    df = df[df["mcc"] == MCC_MALAYSIA]
    df = df[df["mnc"].isin(CARRIER_MNC)]
    df = df[
        df["lat"].between(*MY_LAT_RANGE) & df["lon"].between(*MY_LON_RANGE)
    ]
    df = df.dropna(subset=["radio", "mnc", "lat", "lon"])
    df["radio"] = df["radio"].str.upper().str.strip()
    df = df[df["radio"].isin(VALID_RADIOS)]
    df = df.drop_duplicates(subset=["mnc", "radio", "lat", "lon"])
    df["range"] = df["range"].fillna(0).clip(upper=30000).astype(int)
    df["district"] = "Unknown"
    df["state"] = "Unknown"
    df["site_name"] = df.index.map(lambda i: f"OCD-{i:06d}")
    return df


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Clean an OpenCelliD MCC 502 CSV export for WaveMeshMY."
    )
    parser.add_argument("input_csv", help="Path to the OpenCelliD cells.csv export")
    parser.add_argument(
        "--out",
        default="data/towers_my.json",
        help="Output JSON path (backend data format)",
    )
    args = parser.parse_args()

    df = clean(args.input_csv)
    if df.empty:
        raise SystemExit("No MCC 502 rows survived cleaning; check the input file.")

    records = [
        {
            "mcc": MCC_MALAYSIA,
            "mnc": int(row.mnc),
            "radio": row.radio,
            "lat": round(float(row.lat), 6),
            "lon": round(float(row.lon), 6),
            "district": row.district,
            "state": row.state,
            "site_name": row.site_name,
            "range_m": int(row.range),
        }
        for row in df.itertuples()
    ]

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(records, indent=2), encoding="utf-8")

    per_carrier = df["mnc"].map(CARRIER_MNC).value_counts()
    print(f"Wrote {len(records)} towers to {out_path}")
    for carrier, count in per_carrier.items():
        print(f"  {carrier}: {count}")
    print("Note: district/state are 'Unknown'; enrich via reverse geocoding (v2.0).")


if __name__ == "__main__":
    main()
