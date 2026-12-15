"""Live JPS Public InfoBanjir telemetry sync without fake seed fallbacks.

Pulls river water levels and alert/warning/danger thresholds from
https://publicinfobanjir.water.gov.my/aras-air/?lang=en and per-state station
feeds with realistic browser headers, resilient TLS handling, and an explicit
``?force=true`` cache bypass. Never fabricates timestamps or returns seed data
labeled as live: when the portal is unreachable or returns no usable stations,
the response reports ``status: "unavailable"`` with ``last_updated: null``.
"""

import asyncio
import json
import re
import ssl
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
UNAVAILABLE_SOURCE = "unavailable"
STATUS_LIVE = "live"
STATUS_UNAVAILABLE = "unavailable"

LIVE_BASE_URL = "https://publicinfobanjir.water.gov.my"
LIVE_PAGE_PATH = "/aras-air/"
LIVE_PAGE_URL = "https://publicinfobanjir.water.gov.my/aras-air/?lang=en"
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
UNAVAILABLE_CACHE_TTL_SECONDS = 60.0
FETCH_TIMEOUT_SECONDS = 12.0

BROWSER_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) "
        "Chrome/131.0.0.0 Safari/537.36"
    ),
    "Accept": (
        "text/html,application/xhtml+xml,application/xml;q=0.9,"
        "application/json;q=0.8,*/*;q=0.7"
    ),
    "Accept-Language": "en-US,en;q=0.9,ms;q=0.8",
    "Referer": LIVE_PAGE_URL,
    "Cache-Control": "no-cache",
    "Upgrade-Insecure-Requests": "1",
}

_cache_lock = threading.Lock()
_cache_payload: dict | None = None
_cache_at: float = 0.0


class JpsLiveError(Exception):
    """Raised when live InfoBanjir data cannot be fetched or parsed."""


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _now_myt_iso() -> str:
    return _to_myt_iso(_now())


def _to_myt_iso(dt: datetime) -> str:
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=MYT)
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


def _build_ssl_context(verify: bool = True) -> ssl.SSLContext:
    ctx = ssl.create_default_context()
    ctx.options |= getattr(ssl, "OP_LEGACY_SERVER_CONNECT", 0x4)
    if not verify:
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
    return ctx


def _build_client(verify_tls: bool = True) -> httpx.AsyncClient:
    return httpx.AsyncClient(
        base_url=LIVE_BASE_URL,
        timeout=httpx.Timeout(FETCH_TIMEOUT_SECONDS, connect=6.0),
        follow_redirects=True,
        headers=dict(BROWSER_HEADERS),
        verify=_build_ssl_context(verify=verify_tls),
    )


def _is_tls_cert_error(exc: BaseException) -> bool:
    seen: set[int] = set()
    curr: BaseException | None = exc
    while curr is not None and id(curr) not in seen:
        seen.add(id(curr))
        if isinstance(curr, ssl.SSLError):
            return True
        text = str(curr).lower()
        if "certificate verify failed" in text or "ssl" in text and "cert" in text:
            return True
        curr = curr.__cause__ or curr.__context__
    return False


def _river_key(name: str | None) -> str:
    text = (name or "").lower().replace(".", " ")
    for prefix in ("sungai ", "sg ", "s "):
        if text.startswith(prefix):
            text = text[len(prefix) :]
    return " ".join(text.split())


def _parse_float(text: str | None) -> float | None:
    if text is None:
        return None
    cleaned = re.sub(r"[^0-9.\-]", "", str(text).strip())
    if not cleaned or cleaned in {"-", "."}:
        return None
    try:
        return float(cleaned)
    except ValueError:
        return None


def _parse_live_datetime(text: str | None) -> datetime | None:
    raw = " ".join(str(text or "").strip().split())
    if not raw:
        return None
    for fmt in (
        "%d/%m/%Y %H:%M:%S",
        "%d/%m/%Y %H:%M",
        "%d-%m-%Y %H:%M:%S",
        "%d-%m-%Y %H:%M",
        "%Y-%m-%d %H:%M:%S",
        "%Y-%m-%d %H:%M",
    ):
        try:
            return datetime.strptime(raw, fmt).replace(tzinfo=MYT)
        except ValueError:
            continue
    try:
        parsed = datetime.fromisoformat(raw.replace("Z", "+00:00"))
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=MYT)
        return parsed.astimezone(MYT)
    except ValueError:
        return None


def _normalize_header(label: str) -> str:
    return " ".join(re.sub(r"[^a-z0-9]+", " ", label.lower()).split())


def _canonical_column(header: str) -> str | None:
    norm = _normalize_header(header)
    if not norm:
        return None
    if norm in {"station id", "id stesen", "station code"}:
        return "station_id"
    if norm in {"station name", "nama stesen"}:
        return "station_name"
    if norm in {"district", "daerah"}:
        return "district"
    if norm in {"state", "negeri"}:
        return "state"
    if norm.startswith("main basin") or "lembangan" in norm:
        return "basin"
    if norm.startswith("sub river basin") or norm.startswith("sub basin"):
        return "sub_basin"
    if norm in {"last update", "last updated", "kemaskini", "tarikh kemaskini"}:
        return "last_update"
    if norm == "wl" or norm.startswith("water level") or norm.startswith("aras air"):
        return "level_m"
    if norm == "normal":
        return "normal_m"
    if norm in {"alert", "waspada"}:
        return "alert_m"
    if norm in {"warning", "amaran"}:
        return "warning_m"
    if norm in {"danger", "bahaya"}:
        return "danger_m"
    return None


def _extract_table_columns(table) -> list[str | None]:
    thead = table.find("thead")
    header_rows = thead.find_all("tr") if thead else []
    if not header_rows:
        return []
    first_cells = header_rows[0].find_all(["th", "td"])
    if len(header_rows) == 1:
        return [_canonical_column(c.get_text(" ", strip=True)) for c in first_cells]

    sub_cells = header_rows[1].find_all(["th", "td"])
    sub_iter = iter(sub_cells)
    cols: list[str | None] = []
    for cell in first_cells:
        colspan = int(cell.get("colspan") or 1)
        rowspan = int(cell.get("rowspan") or 1)
        if colspan > 1:
            for _ in range(colspan):
                sub = next(sub_iter, None)
                cols.append(
                    _canonical_column(sub.get_text(" ", strip=True)) if sub else None
                )
        else:
            label = cell.get_text(" ", strip=True)
            if rowspan == 1:
                sub = next(sub_iter, None)
                if sub is not None and not label:
                    label = sub.get_text(" ", strip=True)
            cols.append(_canonical_column(label))
    return cols


def _row_from_data_th(tr) -> dict | None:
    cells: dict[str, str] = {}
    for td in tr.find_all("td"):
        key = (td.get("data-th") or "").strip()
        if key and key not in cells:
            cells[key] = td.get_text(" ", strip=True)
    if not cells:
        return None
    station_name = cells.get("Station Name") or cells.get("Nama Stesen")
    wl_raw = cells.get("wl") or cells.get("Water Level (m)") or cells.get("Aras Air")
    if not station_name or wl_raw is None:
        return None
    return {
        "station_id": cells.get("Station ID") or cells.get("ID Stesen") or None,
        "station_name": station_name,
        "district": cells.get("District") or cells.get("Daerah") or None,
        "state": cells.get("State") or cells.get("Negeri") or None,
        "basin": cells.get("Main Basin (mm)") or cells.get("Main Basin") or None,
        "sub_basin": cells.get("Sub River Basin (mm)") or cells.get("Sub River Basin") or None,
        "last_update": cells.get("Last Update") or cells.get("Last Updated") or None,
        "level_m": _parse_float(wl_raw),
        "normal_m": _parse_float(cells.get("Normal")),
        "alert_m": _parse_float(cells.get("Alert") or cells.get("Waspada")),
        "warning_m": _parse_float(cells.get("Warning") or cells.get("Amaran")),
        "danger_m": _parse_float(cells.get("Danger") or cells.get("Bahaya")),
    }


def parse_station_rows(html: str) -> list[dict]:
    """Parse InfoBanjir station tables (both data-th and standard thead formats)."""
    soup = BeautifulSoup(html, "html.parser")
    rows: list[dict] = []
    seen_trs: set[int] = set()

    for tr in soup.find_all("tr"):
        parsed = _row_from_data_th(tr)
        if parsed is not None:
            rows.append(parsed)
            seen_trs.add(id(tr))

    for table in soup.find_all("table"):
        cols = _extract_table_columns(table)
        if not cols or "station_name" not in cols or "level_m" not in cols:
            continue
        tbody = table.find("tbody") or table
        for tr in tbody.find_all("tr"):
            if id(tr) in seen_trs:
                continue
            tds = tr.find_all("td")
            if len(tds) < 2:
                continue
            mapped: dict[str, str] = {}
            for idx, td in enumerate(tds):
                if idx < len(cols) and cols[idx]:
                    mapped[cols[idx]] = td.get_text(" ", strip=True)
            station_name = mapped.get("station_name")
            level = _parse_float(mapped.get("level_m"))
            if not station_name or level is None:
                continue
            rows.append(
                {
                    "station_id": mapped.get("station_id") or None,
                    "station_name": station_name,
                    "district": mapped.get("district") or None,
                    "state": mapped.get("state") or None,
                    "basin": mapped.get("basin") or None,
                    "sub_basin": mapped.get("sub_basin") or None,
                    "last_update": mapped.get("last_update") or None,
                    "level_m": level,
                    "normal_m": _parse_float(mapped.get("normal_m")),
                    "alert_m": _parse_float(mapped.get("alert_m")),
                    "warning_m": _parse_float(mapped.get("warning_m")),
                    "danger_m": _parse_float(mapped.get("danger_m")),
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
        station_name = _item_field(item, "station_name", "name")
        if river is None and station_name is None:
            continue
        level = _item_field(item, "level_m", "current_level_m", "wl", "level")
        rows.append(
            {
                "station_id": str(_item_field(item, "station_id", "id") or "") or None,
                "station_name": str(station_name or ""),
                "district": str(_item_field(item, "district") or "") or None,
                "state": str(_item_field(item, "state") or "") or None,
                "basin": str(river or ""),
                "sub_basin": None,
                "last_update": str(_item_field(item, "read_time", "last_update", "last_updated") or ""),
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


async def _fetch_overview_rows(client: httpx.AsyncClient) -> list[dict]:
    response = await client.get(LIVE_PAGE_PATH, params={"lang": "en"})
    response.raise_for_status()
    return extract_rows(response.text, response.headers.get("content-type", ""))


async def _fetch_state_rows(client: httpx.AsyncClient, state: str, code: str) -> list[dict]:
    response = await client.get(
        LIVE_DATA_PATH,
        params={"state": code, "district": "ALL", "station": "ALL", "lang": "en"},
    )
    response.raise_for_status()
    rows = extract_rows(response.text, response.headers.get("content-type", ""))
    for row in rows:
        if not row.get("state"):
            row["state"] = state
    return rows


def _match_row(station: dict, rows: list[dict]) -> dict | None:
    river = _river_key(station["river"])
    if not river:
        return None
    best: dict | None = None
    best_score = -1
    for row in rows:
        basins = {
            _river_key(row.get("basin")),
            _river_key(row.get("sub_basin")),
        }
        station_name_key = _river_key(row.get("station_name"))
        if river not in basins and river not in station_name_key:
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


def _status_for(
    level: float | None,
    alert: float | None,
    warning: float | None,
    danger: float | None,
) -> str:
    if level is None:
        return "unknown"
    if danger is not None and level >= danger:
        return "danger"
    if warning is not None and level >= warning:
        return "warning"
    if alert is not None and level >= alert:
        return "watch"
    return "normal"


def _build_live_station(station: dict, row: dict) -> dict | None:
    level = row.get("level_m")
    if level is None:
        return None
    thresholds = {
        "normal_m": row.get("normal_m") if row.get("normal_m") is not None else station.get("normal_m"),
        "alert_m": row.get("alert_m") if row.get("alert_m") is not None else station.get("alert_m"),
        "warning_m": row.get("warning_m") if row.get("warning_m") is not None else station.get("warning_m"),
        "danger_m": row.get("danger_m") if row.get("danger_m") is not None else station.get("danger_m"),
    }
    read_at = _parse_live_datetime(row.get("last_update"))
    real_timestamp = _to_myt_iso(read_at) if read_at else None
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
        "read_time": real_timestamp,
        "last_updated": real_timestamp,
        "status": _status_for(
            level,
            thresholds["alert_m"],
            thresholds["warning_m"],
            thresholds["danger_m"],
        ),
        "thresholds": thresholds,
        "live_station_id": row.get("station_id"),
        "live_station_name": row.get("station_name"),
    }


def _build_unmatched_live_station(row: dict, idx: int) -> dict | None:
    level = row.get("level_m")
    if level is None:
        return None
    thresholds = {
        "normal_m": row.get("normal_m"),
        "alert_m": row.get("alert_m"),
        "warning_m": row.get("warning_m"),
        "danger_m": row.get("danger_m"),
    }
    read_at = _parse_live_datetime(row.get("last_update"))
    real_timestamp = _to_myt_iso(read_at) if read_at else None
    station_id = row.get("station_id") or f"JPS-LIVE-{idx}"
    return {
        "data_source": LIVE_SOURCE,
        "station_code": station_id,
        "station_name": row.get("station_name") or station_id,
        "river": row.get("sub_basin") or row.get("basin") or "River gauge",
        "district": row.get("district") or "Malaysia",
        "state": row.get("state") or "Malaysia",
        "lat": None,
        "lon": None,
        "current_level_m": level,
        "read_time": real_timestamp,
        "last_updated": real_timestamp,
        "status": _status_for(
            level,
            thresholds["alert_m"],
            thresholds["warning_m"],
            thresholds["danger_m"],
        ),
        "thresholds": thresholds,
        "live_station_id": row.get("station_id"),
        "live_station_name": row.get("station_name"),
    }


async def _collect_with_client(client: httpx.AsyncClient) -> list[dict]:
    targets = sorted(
        {
            (s["state"], s.get("state_code") or STATE_CODES[s["state"]])
            for s in _registry_stations
        }
    )
    errors: list[str] = []
    rows_by_state: dict[str, list[dict]] = {}
    all_rows: list[dict] = []

    try:
        overview_rows = await _fetch_overview_rows(client)
        all_rows.extend(overview_rows)
        for row in overview_rows:
            if row.get("state"):
                rows_by_state.setdefault(row["state"], []).append(row)
    except Exception as exc:  # noqa: BLE001
        if _is_tls_cert_error(exc):
            raise
        errors.append(f"overview: {exc}")

    results = await asyncio.gather(
        *(_fetch_state_rows(client, state, code) for state, code in targets),
        return_exceptions=True,
    )
    for (state, _code), result in zip(targets, results):
        if isinstance(result, BaseException):
            if _is_tls_cert_error(result):
                raise result
            errors.append(f"{state}: {result}")
        elif result:
            rows_by_state.setdefault(state, []).extend(result)
            all_rows.extend(result)

    stations: list[dict] = []
    used_row_ids: set[int] = set()
    for station in _registry_stations:
        candidates = rows_by_state.get(station["state"], []) or all_rows
        row = _match_row(station, candidates)
        if row is not None:
            built = _build_live_station(station, row)
            if built is not None:
                stations.append(built)
                used_row_ids.add(id(row))

    if not stations and all_rows:
        for idx, row in enumerate(all_rows[:25], start=1):
            if id(row) in used_row_ids:
                continue
            built = _build_unmatched_live_station(row, idx)
            if built is not None:
                stations.append(built)

    if not stations:
        detail = errors[0] if errors else "no live stations returned by portal"
        raise JpsLiveError(f"live InfoBanjir sync unavailable ({detail})")
    return stations


async def fetch_live_stations() -> list[dict]:
    """Fetch live station readings from Public InfoBanjir.

    Retries once with relaxed certificate verification only if the Malaysian
    government host fails chain verification due to missing intermediate CAs.
    """
    try:
        async with _build_client() as client:
            return await _collect_with_client(client)
    except Exception as exc:  # noqa: BLE001
        if not _is_tls_cert_error(exc):
            raise
        async with _build_client(verify_tls=False) as client:
            return await _collect_with_client(client)


def _latest_timestamp(stations: list[dict]) -> str | None:
    parsed: list[datetime] = []
    for station in stations:
        raw = station.get("last_updated") or station.get("read_time")
        dt = _parse_live_datetime(raw)
        if dt is not None:
            parsed.append(dt)
    if not parsed:
        return None
    return _to_myt_iso(max(parsed))


def _live_payload(stations: list[dict]) -> dict:
    return {
        "status": STATUS_LIVE,
        "data_source": LIVE_SOURCE,
        "synced_at": _now_myt_iso(),
        "last_updated": _latest_timestamp(stations),
        "cached": False,
        "cache_ttl_seconds": int(CACHE_TTL_SECONDS),
        "station_count": len(stations),
        "stations_matched": len(stations),
        "states_synced": sorted({s["state"] for s in stations if s.get("state")}),
        "source_url": LIVE_PAGE_URL,
        "unavailable_reason": None,
        "stations": stations,
    }


def _unavailable_payload(reason: str) -> dict:
    return {
        "status": STATUS_UNAVAILABLE,
        "data_source": UNAVAILABLE_SOURCE,
        "synced_at": _now_myt_iso(),
        "last_updated": None,
        "cached": False,
        "cache_ttl_seconds": int(UNAVAILABLE_CACHE_TTL_SECONDS),
        "station_count": 0,
        "stations_matched": 0,
        "states_synced": [],
        "source_url": LIVE_PAGE_URL,
        "unavailable_reason": reason,
        "fallback_reason": reason,
        "stations": [],
    }


async def sync(force: bool = False) -> dict:
    """Return live InfoBanjir stations, or an explicit unavailable status.

    Pass ``force=True`` to bypass the in-memory cache. Never returns fake seed
    data labeled as live.
    """
    global _cache_payload, _cache_at
    if not force:
        with _cache_lock:
            if _cache_payload is not None:
                ttl = (
                    CACHE_TTL_SECONDS
                    if _cache_payload.get("status") == STATUS_LIVE
                    else UNAVAILABLE_CACHE_TTL_SECONDS
                )
                if time.monotonic() - _cache_at < ttl:
                    return {**_cache_payload, "cached": True}
    try:
        stations = await fetch_live_stations()
        payload = _live_payload(stations)
    except (httpx.HTTPError, JpsLiveError, asyncio.TimeoutError, ssl.SSLError) as exc:
        payload = _unavailable_payload(str(exc))
    with _cache_lock:
        _cache_payload = payload
        _cache_at = time.monotonic()
    return payload
