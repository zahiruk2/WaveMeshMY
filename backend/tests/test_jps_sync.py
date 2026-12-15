import httpx
import pytest
from fastapi.testclient import TestClient

from app.main import app
from app.services import jps_service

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


def _standard_aras_air_html() -> str:
    return """
    <table id="waterLevelTable">
      <thead>
        <tr>
          <th rowspan="2">No</th>
          <th rowspan="2">Station ID</th>
          <th rowspan="2">Station Name</th>
          <th rowspan="2">District</th>
          <th rowspan="2">Main Basin</th>
          <th rowspan="2">Sub River Basin</th>
          <th rowspan="2">Last Updated</th>
          <th rowspan="2">Water Level (m)</th>
          <th colspan="4">Threshold Value (m)</th>
        </tr>
        <tr>
          <th>Normal</th>
          <th>Alert</th>
          <th>Warning</th>
          <th>Danger</th>
        </tr>
      </thead>
      <tbody>
        <tr>
          <td>1</td>
          <td>1636401</td>
          <td>Sg. Skudai di Kg. Separa</td>
          <td>Skudai</td>
          <td>Sungai Skudai</td>
          <td>Sg. Skudai</td>
          <td>15/12/2026 14:30</td>
          <td><a href="/wl-graph/?stationid=1636401">14.25</a></td>
          <td>14.00</td>
          <td>16.00</td>
          <td>16.50</td>
          <td>17.00</td>
        </tr>
      </tbody>
    </table>"""


@pytest.fixture(autouse=True)
def _reset_cache():
    jps_service.reset_cache()
    yield
    jps_service.reset_cache()


def _install_transport(monkeypatch, handler):
    monkeypatch.setattr(
        jps_service,
        "_build_client",
        lambda verify_tls=True: httpx.AsyncClient(
            base_url=jps_service.LIVE_BASE_URL,
            headers=dict(jps_service.BROWSER_HEADERS),
            transport=httpx.MockTransport(handler),
        ),
    )


def test_sync_live_data_th_html_response(monkeypatch):
    calls = []
    seen_headers = []

    def handler(request: httpx.Request) -> httpx.Response:
        seen_headers.append(dict(request.headers))
        if request.url.path == jps_service.LIVE_PAGE_PATH:
            assert request.url.params.get("lang") == "en"
            return httpx.Response(200, text="<html><body></body></html>")
        state_code = request.url.params.get("state")
        assert request.url.params.get("lang") == "en"
        calls.append(state_code)
        return httpx.Response(
            200,
            text=_live_html(state_code),
            headers={"content-type": "text/html"},
        )

    _install_transport(monkeypatch, handler)

    response = client.get("/api/jps/sync")
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "live"
    assert body["data_source"] == "live_jps"
    assert body["cached"] is False
    assert body["station_count"] == 10
    assert body["stations_matched"] == 10
    assert body["cache_ttl_seconds"] == 600
    assert body["last_updated"] == "2026-12-08T23:00:00+08:00"
    assert body["unavailable_reason"] is None
    assert "08:00" in body["synced_at"]

    assert seen_headers
    assert "mozilla/5.0" in seen_headers[0]["user-agent"].lower()
    assert "accept-language" in seen_headers[0]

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
    assert skudai["last_updated"] == "2026-12-08T23:00:00+08:00"

    kelantan = stations["JPS-KEL-01"]
    assert kelantan["current_level_m"] == 8.20
    assert kelantan["status"] == "warning"
    assert set(calls) == set(LIVE_STATIONS_BY_CODE)


def test_sync_live_standard_table_from_aras_air_page(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path == jps_service.LIVE_PAGE_PATH:
            return httpx.Response(200, text=_standard_aras_air_html())
        return httpx.Response(200, text="<html></html>")

    _install_transport(monkeypatch, handler)

    body = client.get("/api/jps/sync").json()
    assert body["status"] == "live"
    assert body["data_source"] == "live_jps"
    assert body["station_count"] == 1
    assert body["last_updated"] == "2026-12-15T14:30:00+08:00"
    skudai = body["stations"][0]
    assert skudai["station_code"] == "JPS-SKU-01"
    assert skudai["current_level_m"] == 14.25
    assert skudai["read_time"] == "2026-12-15T14:30:00+08:00"


def test_sync_live_json_response_never_pads_with_fake_seed(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path == jps_service.LIVE_PAGE_PATH:
            return httpx.Response(200, text="<html></html>")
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
    assert body["status"] == "live"
    assert body["data_source"] == "live_jps"
    assert body["station_count"] == 1
    assert body["stations_matched"] == 1
    assert len(body["stations"]) == 1
    assert body["stations"][0]["station_code"] == "JPS-SKU-01"
    assert body["stations"][0]["current_level_m"] == 15.5


def test_sync_timeout_returns_unavailable(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ReadTimeout("simulated timeout")

    _install_transport(monkeypatch, handler)

    response = client.get("/api/jps/sync")
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "unavailable"
    assert body["data_source"] == "unavailable"
    assert body["last_updated"] is None
    assert body["station_count"] == 0
    assert body["stations"] == []
    assert "timeout" in body["unavailable_reason"].lower()


def test_sync_unreachable_returns_unavailable(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("portal unreachable")

    _install_transport(monkeypatch, handler)

    body = client.get("/api/jps/sync").json()
    assert body["status"] == "unavailable"
    assert body["data_source"] == "unavailable"
    assert body["last_updated"] is None
    assert body["station_count"] == 0
    assert body["stations"] == []


def test_sync_blocked_scrape_returns_unavailable(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(403, text="Forbidden")

    _install_transport(monkeypatch, handler)

    body = client.get("/api/jps/sync").json()
    assert body["status"] == "unavailable"
    assert body["data_source"] == "unavailable"
    assert body["stations"] == []
    assert "403" in body["unavailable_reason"] or "Forbidden" in body["unavailable_reason"]


def test_sync_cache_and_force_bypass(monkeypatch):
    calls = []

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path == jps_service.LIVE_PAGE_PATH:
            return httpx.Response(200, text="<html></html>")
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


def test_existing_flood_status_untouched_by_sync():
    statuses = {s["state"]: s for s in client.get("/api/flood/status").json()}
    assert statuses["Johor"]["status"] == "warning"
    assert len(statuses) == 11
