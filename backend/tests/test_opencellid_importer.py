import gzip
import io
import sqlite3
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.main import app
from app.services import opencellid_importer, tower_db

client = TestClient(app)
ADMIN_HEADERS = {"X-Admin-Token": "dev-admin-token"}

CSV_HEADER = "radio,mcc,net,area,cell,unit,lon,lat,range,samples,changeable,created,updated,averageSignal"


def _row(radio, mcc, net, area, cell, lon, lat, rng=1000, samples=10):
    return f"{radio},{mcc},{net},{area},{cell},0,{lon},{lat},{rng},{samples},1,1600000000,1700000000,0"


def _csv(rows, header=True):
    lines = ([CSV_HEADER] if header else []) + rows
    return "\n".join(lines) + "\n"


VALID_ROWS = [
    _row("LTE", 502, 12, 100, 20001, 101.6869, 3.1390),   # Maxis KL
    _row("NR", 502, 13, 210, 20002, 101.9384, 2.7297),     # CelcomDigi Seremban
    _row("UMTS", 502, 18, 310, 20003, 103.6593, 1.5344),   # U Mobile Skudai
    _row("GSM", 502, 153, 410, 20004, 101.6798, 2.9184),   # Unifi Putrajaya
    _row("LTE", 502, 152, 510, 20005, 103.7414, 1.4927),   # Yes JB
    _row("LTE", 502, 199, 610, 20006, 102.3210, 2.2846),   # unknown MNC -> Other MY Carrier
]


@pytest.fixture()
def temp_db(tmp_path, monkeypatch):
    db_path = tmp_path / "towers_mcc502.db"
    summary_path = tmp_path / "mcc502_summary.json"
    monkeypatch.setattr(opencellid_importer, "DEFAULT_DB_PATH", db_path)
    monkeypatch.setattr(opencellid_importer, "DEFAULT_SUMMARY_PATH", summary_path)
    monkeypatch.setattr(tower_db, "DEFAULT_DB_PATH", db_path)
    monkeypatch.setattr(tower_db, "DEFAULT_SUMMARY_PATH", summary_path)
    tower_db.use_database(None)
    tower_db.reset()
    yield db_path, summary_path
    tower_db.use_database(None)
    tower_db.reset()


def test_mnc_mapping_malaysia_502():
    assert opencellid_importer.carrier_for_mnc(12) == "Maxis"
    assert opencellid_importer.carrier_for_mnc(17) == "Maxis"
    assert opencellid_importer.carrier_for_mnc(13) == "CelcomDigi"
    assert opencellid_importer.carrier_for_mnc(19) == "CelcomDigi"
    assert opencellid_importer.carrier_for_mnc(18) == "U Mobile"
    assert opencellid_importer.carrier_for_mnc(153) == "Unifi"
    assert opencellid_importer.carrier_for_mnc(152) == "Yes"
    assert opencellid_importer.carrier_for_mnc(999) == "Other MY Carrier"
    assert opencellid_importer.carrier_for_mnc(199) == "Other MY Carrier"


def test_radio_generation_classification_and_bands(temp_db):
    stats = opencellid_importer.import_opencellid(io.BytesIO(_csv(VALID_ROWS).encode("utf-8")))
    assert stats["towers_inserted"] == 6
    conn = sqlite3.connect(stats["db_path"])
    rows = {r[0]: r for r in conn.execute("SELECT radio, generation, freq_mhz FROM towers")}
    conn.close()
    assert rows["NR"][1] == "5G"
    assert rows["LTE"][1] == "4G"
    assert rows["UMTS"][1] == "3G"
    assert rows["GSM"][1] == "2G"
    allowed = {700, 900, 1800, 2100, 2600, 3500}
    for radio, (_r, _gen, freq) in rows.items():
        assert freq in allowed, radio


def test_bounding_box_and_mcc_filtering(temp_db):
    rows = [
        _row("LTE", 502, 12, 100, 30001, 101.6869, 3.1390),   # inside
        _row("LTE", 502, 12, 100, 30002, 50.0, 3.0),          # lon outside 99.5-119.5
        _row("LTE", 502, 12, 100, 30003, 101.6869, 20.0),     # lat outside 0.8-7.5
        _row("LTE", 502, 12, 100, 30004, 0.5, 3.0),           # lon below range
        _row("LTE", 460, 12, 100, 30005, 101.6869, 3.1390),   # not MCC 502
        _row("LTE", 502, 12, 100, 30006, 119.5, 7.5),         # exactly on bbox edge
    ]
    stats = opencellid_importer.import_opencellid(io.BytesIO(_csv(rows).encode("utf-8")))
    assert stats["rows_parsed"] == 6
    assert stats["rows_mcc_filtered"] == 1
    assert stats["rows_bbox_filtered"] == 3
    assert stats["towers_inserted"] == 2
    conn = sqlite3.connect(stats["db_path"])
    assert conn.execute("SELECT COUNT(*) FROM towers").fetchone()[0] == 2
    conn.close()


def test_deduplication_by_mnc_area_cell(temp_db):
    rows = [
        _row("LTE", 502, 12, 100, 40001, 101.6869, 3.1390),
        _row("LTE", 502, 12, 100, 40001, 101.6870, 3.1391),   # same (mcc,net,area,cell)
        _row("LTE", 502, 12, 100, 40002, 101.6869, 3.1390),   # different cell
    ]
    stats = opencellid_importer.import_opencellid(io.BytesIO(_csv(rows).encode("utf-8")))
    assert stats["towers_inserted"] == 2
    assert stats["duplicates_skipped"] == 1


def test_gz_streaming_import_and_summary(temp_db, tmp_path):
    payload = _csv(VALID_ROWS).encode("utf-8")
    gz_path = tmp_path / "502.csv.gz"
    with gzip.open(gz_path, "wb") as f:
        f.write(payload)

    stats = opencellid_importer.import_opencellid(gz_path)
    assert stats["towers_inserted"] == 6
    assert stats["source"] == "502.csv.gz"

    summary_path = Path(stats["summary_path"])
    import json

    summary = json.loads(summary_path.read_text(encoding="utf-8"))
    assert summary["total_towers"] == 6
    assert summary["carrier_counts"]["Maxis"] == 1
    assert summary["carrier_counts"]["CelcomDigi"] == 1
    assert summary["carrier_counts"]["Other MY Carrier"] == 1
    assert summary["bbox"]["min_lat"] == pytest.approx(1.4927)
    assert summary["bbox"]["max_lat"] == pytest.approx(3.1390)


def test_towers_bbox_endpoint(temp_db):
    opencellid_importer.import_opencellid(io.BytesIO(_csv(VALID_ROWS).encode("utf-8")))
    response = client.get(
        "/api/towers/bbox",
        params={"min_lat": 2.5, "min_lon": 101.5, "max_lat": 3.5, "max_lon": 102.0},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["count"] == 3
    assert body["source"] == "OpenCelliD MCC 502"
    carriers = {t["carrier"] for t in body["towers"]}
    assert carriers == {"Maxis", "CelcomDigi", "Unifi"}
    for tower in body["towers"]:
        assert "lat" in tower and "lon" in tower
        assert tower["mcc"] == 502
        assert tower["band"]
        assert tower["generation"] in ("2G", "3G", "4G", "5G")


def test_towers_bbox_validation(temp_db):
    response = client.get(
        "/api/towers/bbox",
        params={"min_lat": 3.5, "min_lon": 101.5, "max_lat": 2.5, "max_lon": 102.0},
    )
    assert response.status_code == 422


def test_towers_nearby_enriched_with_db(temp_db):
    opencellid_importer.import_opencellid(io.BytesIO(_csv(VALID_ROWS).encode("utf-8")))
    response = client.get(
        "/api/towers/nearby",
        params={"lat": 3.1390, "lon": 101.6869, "radius_km": 5, "limit": 5},
    )
    assert response.status_code == 200
    towers = response.json()
    assert towers
    for tower in towers:
        assert "lat" not in tower and "lon" not in tower
        assert tower["mcc"] == 502
        assert tower["carrier"] in {"Maxis", "CelcomDigi", "U Mobile", "Unifi", "Yes"}
        assert "distance_m" in tower and "district" in tower
        assert "estimated_rx_dbm" in tower
        assert tower["tier"] in ("Strong", "Fair", "Dead Zone")


def test_admin_import_csv_endpoint(temp_db):
    response = client.post("/api/admin/towers/import-csv")
    assert response.status_code == 403

    files = {"file": ("cells.csv", _csv(VALID_ROWS), "text/csv")}
    response = client.post(
        "/api/admin/towers/import-csv", files=files, headers=ADMIN_HEADERS
    )
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "imported"
    stats = body["stats"]
    assert stats["rows_parsed"] == 6
    assert stats["towers_inserted"] == 6
    assert stats["carrier_breakdown"]["Maxis"] == 1
    assert stats["carrier_breakdown"]["Other MY Carrier"] == 1

    files = {"file": ("cells.csv.gz", gzip.compress(_csv(VALID_ROWS).encode("utf-8")), "application/gzip")}
    response = client.post(
        "/api/admin/towers/import-csv", files=files, headers=ADMIN_HEADERS
    )
    assert response.status_code == 200
    assert response.json()["stats"]["towers_inserted"] == 0  # deduplicated

    bad = {"file": ("cells.txt", "hello", "text/plain")}
    response = client.post("/api/admin/towers/import-csv", files=bad, headers=ADMIN_HEADERS)
    assert response.status_code == 422


def test_dataset_summary_endpoint(temp_db):
    opencellid_importer.import_opencellid(io.BytesIO(_csv(VALID_ROWS).encode("utf-8")))
    response = client.get("/api/towers/dataset-summary")
    assert response.status_code == 200
    body = response.json()
    assert body["data_source"] == "opencellid_mcc502"
    assert body["total_towers"] == 6
    assert body["carrier_counts"]["Other MY Carrier"] == 1


def test_fallback_to_seed_when_db_missing(temp_db, monkeypatch):
    db_path, _summary = temp_db
    monkeypatch.setattr(tower_db, "DEFAULT_DB_PATH", db_path.parent / "does_not_exist.db")
    tower_db.use_database(None)
    tower_db.reset()
    response = client.get(
        "/api/towers/bbox",
        params={"min_lat": 2.8, "min_lon": 101.6, "max_lat": 3.0, "max_lon": 101.8},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["count"] > 0
    assert body["source"] != "OpenCelliD MCC 502"
    response = client.get("/api/towers/dataset-summary")
    assert response.status_code == 200
    assert response.json()["data_source"] == "seed_towers_my"
