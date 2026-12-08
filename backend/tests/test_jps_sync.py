import httpx
import pytest
from fastapi.testclient import TestClient

from app.main import app
from app.services import jps_live

client = TestClient(app)

LIVE_STATIONS_BY_CODE = {
    "JHR": [
        ("1636401", "Sg. Skudai di Kg. Separa", "Kulai", "Sungai Skudai", "Sg. Skudai", "14.12", "14.00", "16.00", "16.50", "17.00"),
        ("2328401", "Sg. Muar di Bukit Kepong", "Muar", "Sungai Muar", "Sg. Muar", "0.64", "1.00", "2.00", "2.74", "3.30"),
    ],
    "SEL": [("3016401", "Sg. Klang di Jambatan Petaling", "Shah Alam", "Sungai Klang", "Sg. Klang", "3.10", "2.00", "3.00", "3.80", "4.50")],
    "WLH": [("3816402", "Sg. Gombak di Jalan Raja", "Kuala Lumpur", "Sungai Gombak", "Sg. Gombak", "2.20", "1.60", "2.20", "2.60", "3.00")],
    "KEL": [("5224401", "Sg. Kelantan di Jambatan Guillemard", "Kota Bharu", "Sungai Kelantan", "Sg. Kelantan", "8.20", "5.00", "7.00", "8.00", "9.00")],
    "PHG": [("3445401", "Sg. Kuantan di Jambatan Tanjung Lumpur", "Kuantan", "Sungai Kuantan", "Sg. Kuantan", "3.40", "2.00", "3.00", "3.50", "4.00")],
    "TRG": [("4843401", "Sg. Terengganu di Jambatan Sultan Mahmud", "Kuala Terengganu", "Sungai Terengganu", "Sg. Terengganu", "2.90", "1.50", "2.50", "3.00", "3.50")],
    "PNG": [("5042401", "Sg. Pinang di Jalan Datuk Keramat", "Penang", "Sungai Pinang", "Sg. Pinang", "2.10", "1.20", "2.00", "2.40", "2.80")],
    "SRK": [("5942401", "Sg. Sarawak di Kuching", "Kuching", "Sungai Sarawak", "Sg. Sarawak", "3.60", "2.50", "3.50", "4.00", "4.50")],
    "SAB": [("6461401", "Sg. Moyog di Penampang", "Kota Kinabalu", "Sungai Moyog", "Sg. Moyog", "4.30", "3.00", "4.00", "4.50", "5.00")],
}


def _row_html(station):
    (
        station_id,
        name,
        district,
        basin,
        sub_basin,
        level,
        normal,
        alert,
        warning,
        danger,
    ) = station
    return f"""
    <tr class='item'>
      <td data-th='No'>1</td>
      <td data-th='Station ID'>{station_id}</td>
      <td data-th='Station Name'>{name}</td>
      <td data-th='District'>{district}</td>
      <td data-th='Main Basin (mm)'>{basin}</td>
      <td data-th='Sub River Basin (mm)'>{sub_basin}</td>
      <td data-th='Last Update'>08/12/2026 23:00</td>
      <td data-th='wl'><a href='/wl-graph/?stationid={station_id}'>{level}</a></td>
      <td data-th='Normal'>{normal}</td>
      <td data-th='Alert'>{alert}</td>
      <td data-th='Warning'>{warning}</td>
      <td data-th='Danger'>{danger}</td>
    </tr>"""


def _live_html(state_code: str) -> str:
    rows = "".join(_row_html(s) for s in LIVE_STATIONS_BY_CODE[state_code])
    return f"""
    <div class='custyle'>
      <table class='normaltable-fluid' id='normaltable1'>
        <thead><tr><th>Bilangan</th><th>ID Stesen</th></tr></thead>
        <tbody>{rows}</tbody>
      </table>
    </div>"""


@pytest.fixture(autouse=True)
def _reset_cache():
    jps_live.reset_cache()
    yield
    jps_live.reset_cache()


def _install_transport(monkeypatch, handler):
    monkeypatch.setattr(
        jps_live,
        "_build_client",
        lambda: httpx.AsyncClient(
            base_url=jps_live.LIVE_BASE_URL,
            transport=httpx.MockTransport(handler),
        ),
    )


def test_sync_live_html_response(monkeypatch):
    calls = []

    def handler(request: httpx.Request) -> httpx.Response:
        state_code = request.url.params.get("state")
        calls.append(state_code)
        return httpx.Response(200, text=_live_html(state_code), headers={"content-type": "text/html"})

    _install_transport(monkeypatch, handler)

    response = client.get("/api/jps/sync")
    assert response.status_code == 200
    body = response.json()
    assert body["data_source"] == "live_jps"
    assert body["cached"] is False
    assert body["station_count"] == 10
    assert body["stations_matched"] == 10
    assert body["cache_ttl_seconds"] == 600
    assert "08:00" in body["synced_at"]

    stations = {s["station_code"]: s for s in body["stations"]}
    skudai = stations["JPS-SKU-01"]
    assert skudai["current_level_m"] == 14.12
    assert skudai["live_station_id"] == "1636401"
    assert skudai["live_station_name"] == "Sg. Skudai di Kg. Separa"
    assert skudai["thresholds"] == {
        "normal_m": 14.0,
        "alert_m": 16.0,
        "warning_m": 16.5,
        "danger_m": 17.0,
    }
    assert skudai["status"] == "normal"
    assert "08:00" in skudai["read_time"]

    kelantan = stations["JPS-KEL-01"]
    assert kelantan["current_level_m"] == 8.20
    assert kelantan["status"] == "warning"
    assert set(calls) == set(LIVE_STATIONS_BY_CODE)


def test_sync_live_json_response(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        payload = {
            "data": [
                {
                    "station_id": "1636401",
                    "station_name": "Sg. Skudai di Kg. Separa",
                    "river": "Sg. Skudai",
                    "district": "Kulai",
                    "level_m": 15.5,
                    "read_time": "08/12/2026 23:00",
                    "normal_m": 14.0,
                    "alert_m": 16.0,
                    "warning_m": 16.5,
                    "danger_m": 17.0,
                }
            ]
        }
        return httpx.Response(200, json=payload)

    _install_transport(monkeypatch, handler)

    body = client.get("/api/jps/sync").json()
    assert body["data_source"] == "live_jps"
    assert body["station_count"] == 10
    assert body["stations_matched"] == 1
    stations = {s["station_code"]: s for s in body["stations"]}
    skudai = stations["JPS-SKU-01"]
    assert skudai["data_source"] == "live_jps"
    assert skudai["current_level_m"] == 15.5
    assert stations["JPS-MYG-01"]["data_source"] == "seed_calibration"


def test_sync_timeout_falls_back_to_seed(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ReadTimeout("simulated 5s timeout")

    _install_transport(monkeypatch, handler)

    response = client.get("/api/jps/sync")
    assert response.status_code == 200
    body = response.json()
    assert body["data_source"] == "seed_calibration"
    assert "timeout" in body["fallback_reason"].lower()
    assert body["station_count"] == 10

    stations = {s["station_code"]: s for s in body["stations"]}
    skudai = stations["JPS-SKU-01"]
    assert skudai["current_level_m"] == 2.65
    assert skudai["thresholds"]["alert_m"] == 2.30
    assert skudai["thresholds"]["warning_m"] == 2.60
    assert skudai["thresholds"]["danger_m"] == 3.00
    assert skudai["status"] == "warning"
    assert skudai["live_station_id"] is None


def test_sync_unreachable_site_falls_back(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("portal unreachable")

    _install_transport(monkeypatch, handler)

    body = client.get("/api/jps/sync").json()
    assert body["data_source"] == "seed_calibration"
    assert body["station_count"] == 10


def test_sync_cache_serves_within_ttl(monkeypatch):
    calls = []

    def handler(request: httpx.Request) -> httpx.Response:
        state_code = request.url.params.get("state")
        calls.append(state_code)
        return httpx.Response(200, text=_live_html(state_code))

    _install_transport(monkeypatch, handler)

    first = client.get("/api/jps/sync").json()
    assert first["cached"] is False
    fetch_count = len(calls)
    assert fetch_count == 9

    second = client.get("/api/jps/sync").json()
    assert second["cached"] is True
    assert second["synced_at"] == first["synced_at"]
    assert len(calls) == fetch_count

    forced = client.get("/api/jps/sync", params={"force": "true"}).json()
    assert forced["cached"] is False
    assert len(calls) == fetch_count + 9


def test_sync_blocked_scrape_falls_back(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(403, text="Forbidden")

    _install_transport(monkeypatch, handler)

    body = client.get("/api/jps/sync").json()
    assert body["data_source"] == "seed_calibration"
    assert "403" in body["fallback_reason"] or "Forbidden" in body["fallback_reason"]


def test_existing_flood_status_untouched_by_sync():
    statuses = {s["state"]: s for s in client.get("/api/flood/status").json()}
    assert statuses["Johor"]["status"] == "warning"
    assert len(statuses) == 11
