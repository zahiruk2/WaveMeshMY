from datetime import datetime, timedelta

from fastapi.testclient import TestClient

from app.main import app
from app.store import MYT

client = TestClient(app)
ADMIN_HEADERS = {"X-Admin-Token": "dev-admin-token"}


def _parse(timestamp: str) -> datetime:
    return datetime.fromisoformat(timestamp)


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"


def test_signal_check_putrajaya_returns_all_carriers_ranked():
    response = client.get("/api/signal-check", params={"lat": 2.9184, "lon": 101.6798})
    assert response.status_code == 200
    body = response.json()
    results = body["results"]
    assert len(results) == 5
    assert {r["carrier"] for r in results} == {
        "Maxis",
        "CelcomDigi",
        "U Mobile",
        "Unifi",
        "Yes",
    }
    dbm_values = [r["estimated_rx_dbm"] for r in results]
    assert dbm_values == sorted(dbm_values, reverse=True)
    assert all(r["tier"] in ("Strong", "Fair", "Dead Zone") for r in results)
    assert body["best_carrier"] == results[0]["carrier"]


def test_signal_check_across_all_seeded_districts():
    districts = client.get("/api/signal-health").json()
    assert len(districts) == 23
    for district in districts:
        response = client.get(
            "/api/signal-check",
            params={"lat": district["lat"], "lon": district["lon"]},
        )
        assert response.status_code == 200
        results = response.json()["results"]
        assert len(results) == 5, district["district"]
        assert all(r["estimated_rx_dbm"] > -140 for r in results)


def test_signal_check_dynamic_timestamp():
    response = client.get("/api/signal-check", params={"lat": 2.9184, "lon": 101.6798})
    checked_at = _parse(response.json()["checked_at"])
    assert checked_at.utcoffset() == timedelta(hours=8)
    assert abs((datetime.now(MYT) - checked_at).total_seconds()) < 60


def test_district_health_includes_coordinates_and_carriers():
    districts = client.get("/api/signal-health").json()
    by_district = {d["district"]: d for d in districts}
    expected = {
        "Putrajaya",
        "Skudai",
        "Johor Bahru",
        "Kuala Lumpur",
        "Kota Bharu",
        "Kuantan",
        "Kuala Terengganu",
        "Penang",
        "Kuching",
        "Kota Kinabalu",
        "Sepang",
        "Nilai",
        "Seremban",
        "Rembau",
        "Tampin",
        "Alor Gajah",
        "Ayer Keroh",
        "Jasin",
        "Muar",
        "Yong Peng",
        "Kluang",
        "Kulai",
        "Pagoh",
    }
    assert set(by_district) == expected
    for district in districts:
        assert -8 < district["lat"] < 8
        assert 99 < district["lon"] < 118
        assert district["tower_count"] >= 3
        assert "Maxis" in district["carriers"]
        assert "Yes" in district["carriers"]


def test_admin_towers_requires_token():
    response = client.get("/api/admin/towers")
    assert response.status_code == 403
    response = client.get("/api/admin/towers", headers=ADMIN_HEADERS)
    assert response.status_code == 200
    towers = response.json()
    assert len(towers) >= 200
    assert all(t["mcc"] == 502 for t in towers)
    assert all("height_m" in t and "range_m" in t for t in towers)


def test_admin_towers_nearest_radius():
    response = client.get(
        "/api/admin/towers/nearest",
        params={"lat": 1.5344, "lon": 103.6593, "radius_km": 5},
        headers=ADMIN_HEADERS,
    )
    assert response.status_code == 200
    towers = response.json()
    assert towers
    assert all(t["distance_m"] <= 5000 for t in towers)


def test_skudai_thresholds_match_johor_smart_city_portal():
    response = client.get("/api/admin/gauges", headers=ADMIN_HEADERS)
    gauges = {g["station_code"]: g for g in response.json()}
    skudai = gauges["JPS-SKU-01"]
    assert skudai["alert_m"] == 2.30
    assert skudai["warning_m"] == 2.60
    assert skudai["danger_m"] == 3.00


def test_all_jps_stations_seeded():
    response = client.get("/api/admin/gauges", headers=ADMIN_HEADERS)
    codes = {g["station_code"] for g in response.json()}
    assert codes == {
        "JPS-SKU-01",
        "JPS-KLG-01",
        "JPS-MUR-01",
        "JPS-GOM-01",
        "JPS-KEL-01",
        "JPS-KUA-01",
        "JPS-TRG-01",
        "JPS-PIN-01",
        "JPS-SWK-01",
        "JPS-MYG-01",
    }


def test_gauge_readings_reanchored_to_now():
    response = client.get(
        "/api/admin/gauges/JPS-SKU-01/readings", headers=ADMIN_HEADERS
    )
    assert response.status_code == 200
    detail = response.json()
    assert detail["reading_count"] == 12
    latest = _parse(detail["readings"][-1]["recorded_at"])
    assert abs((datetime.now(MYT) - latest).total_seconds()) < 7200
    for reading in detail["readings"]:
        parsed = _parse(reading["recorded_at"])
        assert parsed.utcoffset() == timedelta(hours=8)
        assert parsed < datetime.now(MYT)


def test_flood_status_states_and_fresh_timestamps():
    response = client.get("/api/flood/status")
    statuses = {s["state"]: s for s in response.json()}
    assert statuses["Johor"]["status"] == "warning"
    assert statuses["Kelantan"]["status"] == "warning"
    assert len(statuses) == 11
    for status in statuses.values():
        updated = _parse(status["updated_at"])
        assert abs((datetime.now(MYT) - updated).total_seconds()) < 3600


def test_admin_telemetry_requires_token():
    response = client.get("/api/admin/telemetry")
    assert response.status_code == 403
    response = client.get("/api/admin/telemetry", headers=ADMIN_HEADERS)
    assert response.status_code == 200


def test_admin_telemetry_prepopulated_with_field_logs():
    response = client.get("/api/admin/telemetry", headers=ADMIN_HEADERS)
    body = response.json()
    entries = body["entries"]
    assert body["count"] >= 6
    assert {e["carrier"] for e in entries} >= {"Maxis", "CelcomDigi", "U Mobile"}
    for entry in entries[:6]:
        assert -110 <= entry["signal_dbm"] <= -75
        assert entry["network_type"] in ("5G NR", "4G LTE")
        assert entry["mcc"] == 502
        recorded = _parse(entry["recorded_at"])
        assert abs((datetime.now(MYT) - recorded).total_seconds()) < 21600
    labels = {e["device_label"] for e in entries}
    assert "UTM-KTC-FieldKit" in labels
    assert "UTM-FKE-FieldKit" in labels
    assert "PJ6-DriveTest-01" in labels


def test_recent_telemetry_public_and_strips_user_identity():
    response = client.get("/api/telemetry/recent", params={"limit": 10})
    assert response.status_code == 200
    body = response.json()
    assert body["count"] >= 6
    assert all("user_email" not in e and "user_id" not in e for e in body["entries"])


def test_post_telemetry_appends():
    payload = {
        "device_label": "pytest-device",
        "mnc": 12,
        "network_type": "4G LTE",
        "signal_dbm": -88,
        "lat": 3.1390,
        "lon": 101.6869,
    }
    response = client.post("/api/telemetry", json=payload)
    assert response.status_code == 201
    entry = response.json()["entry"]
    assert entry["carrier"] == "Maxis"
    recorded = _parse(entry["recorded_at"])
    assert abs((datetime.now(MYT) - recorded).total_seconds()) < 60
    listing = client.get(
        "/api/admin/telemetry", params={"carrier": "maxis"}, headers=ADMIN_HEADERS
    )
    assert listing.status_code == 200
    assert any(e["device_label"] == "pytest-device" for e in listing.json()["entries"])


def test_route_check_returns_segments_and_fresh_check_time():
    payload = {
        "waypoints": [[3.1390, 101.6869], [1.5344, 103.6593]],
        "samples_per_leg": 3,
    }
    response = client.post("/api/route/check", json=payload)
    assert response.status_code == 200
    body = response.json()
    assert len(body["segments"]) == 1
    assert len(body["segments"][0]["samples"]) == 4
    assert "has_dead_zone" in body
    checked = _parse(body["checked_at"])
    assert abs((datetime.now(MYT) - checked).total_seconds()) < 60


def test_route_check_nse_corridor_has_realistic_coverage():
    waypoints = [
        [3.1343, 101.6865],
        [2.9184, 101.6798],
        [2.7297, 101.9384],
        [2.2846, 102.3210],
        [2.1467, 102.7719],
        [1.6634, 103.5902],
        [1.5600, 103.6365],
    ]
    response = client.post(
        "/api/route/check", json={"waypoints": waypoints, "samples_per_leg": 5}
    )
    assert response.status_code == 200
    body = response.json()
    assert body["has_dead_zone"] is False
    hub_districts = {"Seremban", "Ayer Keroh", "Pagoh", "Kulai", "Putrajaya"}
    tiers = [s["tier"] for seg in body["segments"] for s in seg["samples"]]
    assert all(tier in ("Strong", "Fair") for tier in tiers)
    hub_samples = [
        s
        for seg in body["segments"]
        for s in seg["samples"]
        if s["district"] in hub_districts
    ]
    assert hub_samples
    assert any(s["tier"] == "Strong" for s in hub_samples)


def test_public_nearby_towers_hide_exact_coordinates():
    response = client.get(
        "/api/towers/nearby",
        params={"lat": 2.7297, "lon": 101.9384, "limit": 5},
    )
    assert response.status_code == 200
    towers = response.json()
    assert 1 <= len(towers) <= 5
    for tower in towers:
        assert "lat" not in tower and "lon" not in tower
        assert tower["mcc"] == 502
        assert tower["carrier"] in {"Maxis", "CelcomDigi", "U Mobile", "Unifi", "Yes"}
        assert "distance_m" in tower and "district" in tower


def test_jps_ingest_updates_status():
    response = client.post(
        "/api/jps/ingest",
        json={"station_code": "JPS-KLG-01", "level_m": 4.0},
        headers=ADMIN_HEADERS,
    )
    assert response.status_code == 201
    statuses = {s["state"]: s for s in client.get("/api/flood/status").json()}
    assert statuses["Selangor"]["status"] in ("warning", "danger")
