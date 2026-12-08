"""Live JPS Public InfoBanjir telemetry sync with graceful seed fallback.

Pulls river water levels and alert/warning/danger thresholds from
publicinfobanjir.water.gov.my (per-state "Aras Air" station tables) and
matches them against the calibrated station registry in
``backend/data/jps_stations.json``. Live responses are cached in memory for
10 minutes. When the portal is unreachable, slow (5s timeout), or blocks
scraping, callers receive the seed registry instead, tagged
``"data_source": "seed_calibration"`` so the app never breaks during a demo.
"""

import asyncio
import json
import threading
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

import httpx
from bs4 import BeautifulSoup

DATA_DIR = Path(__file__).resolve().parent.parent.parent / "data"
SEED_FILE = DATA_DIR / "jps_stations.json"

MYT = timezone(timedelta(hours=8), name="MYT")

LIVE_SOURCE = "live_jps"
SEED_SOURCE = "seed_calibration"

LIVE_BASE_URL = "https://publicinfobanjir.water.gov.my"
LIVE_DATA_PATH = "/index.php/aras-air/data-paras-air/aras-air-data/"

STATE_CODES = {
    "Johor": "JHR",
    "Kelantan": "KEL",
    "Pahang": "PHG",
    "Terengganu": "TRG",
    "Selangor": "SEL",
    "Kuala Lumpur": "WLH",
    "Pulau Pinang": "PNG",
    "Sarawak": "SRK",
    "Sabah": "SAB",
}

CACHE_TTL_SECONDS = 600.0
FETCH_TIMEOUT_SECONDS = 5.0

_USER_AGENT = "WaveMeshMY/1.0 (JPS InfoBanjir telemetry sync)"

_cache_lock = threading.Lock()
_cache_payload: dict | None = None
_cache_at: float = 0.0


class JpsLiveError(Exception):
    """Raised when live InfoBanjir data cannot be fetched or matched."""


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _now_myt_iso() -> str:
    return _to_myt_iso(_now())


def _to_myt_iso(dt: datetime) -> str:
    return dt.astimezone(MYT).isoformat()


def _load_registry() -> list[dict]:
    with open(SEED_FILE, encoding="utf-8") as f:
        return json.load(f)["stations"]


_registry_stations: list[dict] = _load_registry()


def reset_cache() -> None:
    global _cache_payload, _cache_at
    with _cache_lock:
        _cache_payload = None
        _cache_at = 0.0


def _build_client() -> httpx.AsyncClient:
    return httpx.AsyncClient(
        base_url=LIVE_BASE_URL,
        timeout=httpx.Timeout(FETCH_TIMEOUT_SECONDS),
        follow_redirects=True,
        headers={
            "User-Agent": _USER_AGENT,
            "Accept": "text/html,application/json",
        },
    )


def _river_key(name: str | None) -> str:
    text = (name or "").lower().replace(".", " ")
    for prefix in ("sungai ", "sg ", "s "):
        if text.startswith(prefix):
            text = text[len(prefix) :]
    return " ".join(text.split())


def _parse_float(text: str | None) -> float | None:
    try:
        return float(str(text).strip())
    except (TypeError, ValueError):
        return None


def _parse_live_datetime(text: str | None) -> datetime | None:
    raw = str(text or "").strip()
    for fmt in ("%d/%m/%Y %H:%M:%S", "%d/%m/%Y %H:%M"):
        try:
            return datetime.strptime(raw, fmt).replace(tzinfo=MYT)
        except ValueError:
            continue
    return None


def parse_station_rows(html: str) -> list[dict]:
    """Parse the InfoBanjir per-state station table into row dicts."""
    soup = BeautifulSoup(html, "html.parser")
    rows: list[dict] = []
    for tr in soup.find_all("tr"):
        cells: dict[str, str] = {}
        for td in tr.find_all("td"):
            key = (td.get("data-th") or "").strip()
            if key and key not in cells:
                cells[key] = td.get_text(" ", strip=True)
        if "Station Name" not in cells or "wl" not in cells:
            continue
        rows.append(
            {
                "station_id": cells.get("Station ID") or None,
                "station_name": cells.get("Station Name"),
                "district": cells.get("District"),
                "basin": cells.get("Main Basin (mm)"),
                "sub_basin": cells.get("Sub River Basin (mm)"),
                "last_update": cells.get("Last Update"),
                "level_m": _parse_float(cells.get("wl")),
                "normal_m": _parse_float(cells.get("Normal")),
                "alert_m": _parse_float(cells.get("Alert")),
                "warning_m": _parse_float(cells.get("Warning")),
                "danger_m": _parse_float(cells.get("Danger")),
            }
        )
    return rows


def _parse_json_payload(text: str) -> list[dict] | None:
    """Parse a JSON station feed into the same row shape as the HTML table."""
    try:
        payload = json.loads(text)
    except ValueError:
        return None
    if isinstance(payload, dict):
        payload = payload.get("data") or payload.get("stations") or []
    if not isinstance(payload, list):
        return None

    def _item_field(item: dict, *names: str) -> object:
        lowered = {k.lower(): v for k, v in item.items()}
        for name in names:
            if name in lowered:
                return lowered[name]
        return None

    rows: list[dict] = []
    for item in payload:
        if not isinstance(item, dict):
            continue
        river = _item_field(item, "river", "basin", "sub_basin")
        if river is None:
            continue
        level = _item_field(item, "level_m", "current_level_m", "wl", "level")
        rows.append(
            {
                "station_id": str(_item_field(item, "station_id", "id") or "") or None,
                "station_name": str(_item_field(item, "station_name", "name") or ""),
                "district": str(_item_field(item, "district") or "") or None,
                "basin": str(river),
                "sub_basin": None,
                "last_update": str(_item_field(item, "read_time", "last_update") or ""),
                "level_m": _parse_float(str(level)) if level is not None else None,
                "normal_m": _parse_float(str(_item_field(item, "normal_m", "normal") or "")),
                "alert_m": _parse_float(str(_item_field(item, "alert_m", "alert") or "")),
                "warning_m": _parse_float(str(_item_field(item, "warning_m", "warning") or "")),
                "danger_m": _parse_float(str(_item_field(item, "danger_m", "danger") or "")),
            }
        )
    return rows


def extract_rows(text: str, content_type: str = "") -> list[dict]:
    stripped = text.lstrip()
    looks_json = "json" in content_type.lower() or stripped[:1] in ("{", "[")
    if looks_json:
        rows = _parse_json_payload(text)
        if rows is not None:
            return rows
    return parse_station_rows(text)


async def _fetch_state_rows(client: httpx.AsyncClient, state: str, code: str) -> list[dict]:
    response = await client.get(
        LIVE_DATA_PATH,
        params={"state": code, "district": "ALL", "station": "ALL"},
    )
    response.raise_for_status()
    return extract_rows(response.text, response.headers.get("content-type", ""))


def _match_row(station: dict, rows: list[dict]) -> dict | None:
    river = _river_key(station["river"])
    if not river:
        return None
    best: dict | None = None
    best_score = -1
    for row in rows:
        basins = {_river_key(row.get("basin")), _river_key(row.get("sub_basin"))}
        if river not in basins:
            continue
        score = 0
        if row.get("level_m") is not None:
            score += 4
        if all(row.get(k) is not None for k in ("alert_m", "warning_m", "danger_m")):
            score += 2
        if (row.get("district") or "").lower() == (station.get("district") or "").lower():
            score += 2
        if score > best_score:
            best = row
            best_score = score
    return best


def _status_for(level: float | None, alert: float | None, warning: float | None, danger: float | None) -> str:
    if level is None:
        return "unknown"
    if danger is not None and level >= danger:
        return "danger"
    if warning is not None and level >= warning:
        return "warning"
    if alert is not None and level >= alert:
        return "watch"
    return "normal"


def _station_payload(station: dict, row: dict | None) -> dict:
    synced_at = _now_myt_iso()
    if row is None:
        level = station.get("seed_level_m")
        thresholds = {
            "normal_m": station.get("normal_m"),
            "alert_m": station.get("alert_m"),
            "warning_m": station.get("warning_m"),
            "danger_m": station.get("danger_m"),
        }
        return {
            "data_source": SEED_SOURCE,
            "station_code": station["station_code"],
            "station_name": station["station_name"],
            "river": station["river"],
            "district": station["district"],
            "state": station["state"],
            "lat": station["lat"],
            "lon": station["lon"],
            "current_level_m": level,
            "read_time": synced_at,
            "status": _status_for(level, station.get("alert_m"), station.get("warning_m"), station.get("danger_m")),
            "thresholds": thresholds,
            "live_station_id": None,
            "live_station_name": None,
        }
    level = row.get("level_m")
    thresholds = {
        "normal_m": row.get("normal_m") or station.get("normal_m"),
        "alert_m": row.get("alert_m") or station.get("alert_m"),
        "warning_m": row.get("warning_m") or station.get("warning_m"),
        "danger_m": row.get("danger_m") or station.get("danger_m"),
    }
    read_at = _parse_live_datetime(row.get("last_update"))
    return {
        "data_source": LIVE_SOURCE,
        "station_code": station["station_code"],
        "station_name": station["station_name"],
        "river": station["river"],
        "district": station["district"],
        "state": station["state"],
        "lat": station["lat"],
        "lon": station["lon"],
        "current_level_m": level,
        "read_time": _to_myt_iso(read_at) if read_at else synced_at,
        "status": _status_for(
            level, thresholds["alert_m"], thresholds["warning_m"], thresholds["danger_m"]
        ),
        "thresholds": thresholds,
        "live_station_id": row.get("station_id"),
        "live_station_name": row.get("station_name"),
    }


async def fetch_live_stations() -> list[dict]:
    """Fetch all target states concurrently and match registry stations.

    Stations without a live portal counterpart keep their seed calibration
    values but stay in the response, so the registry is always fully
    covered. Raises JpsLiveError when no station matches at all.
    """
    targets = sorted({(s["state"], s.get("state_code") or STATE_CODES[s["state"]]) for s in _registry_stations})
    errors: list[str] = []
    rows_by_state: dict[str, list[dict]] = {}
    async with _build_client() as client:
        results = await asyncio.gather(
            *(_fetch_state_rows(client, state, code) for state, code in targets),
            return_exceptions=True,
        )
    for (state, _code), result in zip(targets, results):
        if isinstance(result, BaseException):
            errors.append(f"{state}: {result}")
        elif result:
            rows_by_state.setdefault(state, []).extend(result)
    stations: list[dict] = []
    matched = 0
    for station in _registry_stations:
        row = _match_row(station, rows_by_state.get(station["state"], []))
        stations.append(_station_payload(station, row))
        if row is not None:
            matched += 1
    if matched == 0:
        detail = errors[0] if errors else "no matching stations in portal response"
        raise JpsLiveError(f"live InfoBanjir sync failed ({detail})")
    return stations


def _base_payload(source: str, stations: list[dict]) -> dict:
    return {
        "data_source": source,
        "synced_at": _now_myt_iso(),
        "cached": False,
        "cache_ttl_seconds": int(CACHE_TTL_SECONDS),
        "station_count": len(stations),
        "stations_matched": sum(1 for s in stations if s.get("data_source") == LIVE_SOURCE),
        "states_synced": sorted({s["state"] for s in stations}),
        "source_url": LIVE_BASE_URL + LIVE_DATA_PATH,
        "stations": stations,
    }


def _seed_payload(reason: str) -> dict:
    payload = _base_payload(SEED_SOURCE, [_station_payload(s, None) for s in _registry_stations])
    payload["fallback_reason"] = reason
    return payload


async def sync(force: bool = False) -> dict:
    """Return live InfoBanjir stations, or the seed registry on failure.

    Successful (and failed) responses are cached in memory for
    ``CACHE_TTL_SECONDS``; pass ``force=True`` to bypass the cache.
    """
    global _cache_payload, _cache_at
    if not force:
        with _cache_lock:
            if (
                _cache_payload is not None
                and time.monotonic() - _cache_at < CACHE_TTL_SECONDS
            ):
                return {**_cache_payload, "cached": True}
    try:
        stations = await fetch_live_stations()
        payload = _base_payload(LIVE_SOURCE, stations)
    except (httpx.HTTPError, JpsLiveError, asyncio.TimeoutError) as exc:
        payload = _seed_payload(str(exc))
    with _cache_lock:
        _cache_payload = payload
        _cache_at = time.monotonic()
    return payload
