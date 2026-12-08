import json
import threading
from datetime import datetime, timedelta, timezone
from pathlib import Path

from app.carriers import CARRIERS, MNC_TO_CARRIER
from app.geo import haversine_m
from app.propagation import estimate_rx_dbm, tier_for_dbm

DATA_DIR = Path(__file__).resolve().parent.parent / "data"

MYT = timezone(timedelta(hours=8), name="MYT")


def _load(name: str):
    with open(DATA_DIR / name, encoding="utf-8") as f:
        return json.load(f)


def _parse_iso(value: str) -> datetime:
    return datetime.fromisoformat(str(value).replace("Z", "+00:00"))


def _to_myt_iso(dt: datetime) -> str:
    return dt.astimezone(MYT).isoformat()


def _now() -> datetime:
    return datetime.now(timezone.utc)


_towers: list[dict] = _load("towers_my.json")
_river: dict = _load("river_gauges.json")
_gauges: dict[str, dict] = {g["station_code"]: g for g in _river["gauges"]}
_readings: list[dict] = list(_river["readings"])
_flood_status: dict[str, dict] = {r["state"]: r for r in _river["flood_status"]}

_latest_seed_time = max(_parse_iso(r["recorded_at"]) for r in _readings)
_read_delta = _now() - timedelta(minutes=30) - _latest_seed_time
for _r in _readings:
    _r["recorded_at"] = _to_myt_iso(_parse_iso(_r["recorded_at"]) + _read_delta)
for _s in _flood_status.values():
    _s["updated_at"] = _to_myt_iso(_now())

_telemetry_seed: list[dict] = _load("telemetry_seed.json").get("telemetry", [])
_telemetry: list[dict] = []
_next_id = 1
for _item in _telemetry_seed:
    _telemetry.append(
        {
            "id": _next_id,
            "device_label": _item.get("device_label"),
            "mcc": _item.get("mcc", 502),
            "mnc": _item["mnc"],
            "carrier": MNC_TO_CARRIER.get(_item["mnc"]),
            "network_type": _item.get("network_type"),
            "signal_dbm": _item["signal_dbm"],
            "lat": _item.get("lat"),
            "lon": _item.get("lon"),
            "simulated": _item.get("simulated", False),
            "user_email": None,
            "user_id": None,
            "recorded_at": _to_myt_iso(
                _now() - timedelta(hours=float(_item.get("hours_ago", 1.0)))
            ),
        }
    )
    _next_id += 1
_lock = threading.Lock()


def _now_iso() -> str:
    return _to_myt_iso(_now())


def all_towers() -> list[dict]:
    return list(_towers)


def nearest_towers(
    lat: float,
    lon: float,
    radius_m: float | None = None,
    mnc: int | None = None,
    limit: int = 50,
) -> list[dict]:
    out = []
    for t in _towers:
        if mnc is not None and t["mnc"] != mnc:
            continue
        d = haversine_m(lat, lon, t["lat"], t["lon"])
        if radius_m is None or d <= radius_m:
            out.append({**t, "distance_m": round(d, 1)})
    out.sort(key=lambda x: x["distance_m"])
    return out[:limit]


def signal_check(lat: float, lon: float) -> list[dict]:
    results = []
    for carrier in CARRIERS:
        mncs = set(carrier["mncs"])
        candidates = [t for t in _towers if t["mnc"] in mncs]
        if not candidates:
            continue
        best = min(
            candidates, key=lambda t: haversine_m(lat, lon, t["lat"], t["lon"])
        )
        distance_m = haversine_m(lat, lon, best["lat"], best["lon"])
        est_dbm = estimate_rx_dbm(distance_m, best["radio"])
        results.append(
            {
                "carrier": carrier["carrier"],
                "mnc": best["mnc"],
                "distance_m": round(distance_m, 1),
                "estimated_rx_dbm": est_dbm,
                "tier": tier_for_dbm(est_dbm),
                "nearest_site": best.get("site_name"),
                "serving_district": best.get("district"),
                "state": best.get("state"),
                "radio": best.get("radio"),
            }
        )
    results.sort(key=lambda x: x["estimated_rx_dbm"], reverse=True)
    return results


def district_health() -> list[dict]:
    districts: dict[tuple[str, str], dict] = {}
    for t in _towers:
        key = (t["district"], t["state"])
        entry = districts.setdefault(
            key,
            {
                "district": t["district"],
                "state": t["state"],
                "tower_count": 0,
                "carriers": set(),
                "lats": [],
                "lons": [],
            },
        )
        entry["tower_count"] += 1
        entry["carriers"].add(MNC_TO_CARRIER.get(t["mnc"], str(t["mnc"])))
        entry["lats"].append(t["lat"])
        entry["lons"].append(t["lon"])
    return [
        {
            "district": e["district"],
            "state": e["state"],
            "tower_count": e["tower_count"],
            "carriers": sorted(e["carriers"]),
            "lat": round(sum(e["lats"]) / len(e["lats"]), 4),
            "lon": round(sum(e["lons"]) / len(e["lons"]), 4),
        }
        for _, e in sorted(districts.items())
    ]


def add_telemetry(payload: dict) -> dict:
    global _next_id
    with _lock:
        entry = {
            "id": _next_id,
            "device_label": payload.get("device_label"),
            "mcc": payload.get("mcc", 502),
            "mnc": payload["mnc"],
            "carrier": MNC_TO_CARRIER.get(payload["mnc"]),
            "network_type": payload.get("network_type"),
            "signal_dbm": payload["signal_dbm"],
            "lat": payload.get("lat"),
            "lon": payload.get("lon"),
            "simulated": payload.get("simulated", False),
            "user_email": payload.get("user_email"),
            "user_id": payload.get("user_id"),
            "recorded_at": _now_iso(),
        }
        _next_id += 1
        _telemetry.append(entry)
        return entry


def list_telemetry(
    limit: int = 100, mnc: int | None = None, carrier: str | None = None
) -> list[dict]:
    with _lock:
        rows = list(_telemetry)
    if mnc is not None:
        rows = [r for r in rows if r["mnc"] == mnc]
    if carrier is not None:
        rows = [r for r in rows if (r.get("carrier") or "").lower() == carrier.lower()]
    rows.sort(key=lambda r: r["recorded_at"], reverse=True)
    return rows[:limit]


def flood_status() -> list[dict]:
    return sorted(_flood_status.values(), key=lambda r: r["state"])


def list_gauges() -> list[dict]:
    return list(_gauges.values())


def readings_for(station_code: str) -> list[dict] | None:
    if station_code not in _gauges:
        return None
    rows = [r for r in _readings if r["station_code"] == station_code]
    rows.sort(key=lambda r: r["recorded_at"])
    return rows


def _recompute_flood_status(station_code: str, level_m: float) -> None:
    gauge = _gauges[station_code]
    state = gauge["state"]
    current = _flood_status.get(state)
    if level_m >= (gauge.get("danger_m") or float("inf")):
        status = "danger"
    elif level_m >= (gauge.get("warning_m") or float("inf")):
        status = "warning"
    elif level_m >= (gauge.get("alert_m") or float("inf")):
        status = "watch"
    else:
        return
    if current and status != "normal":
        order = ["normal", "watch", "warning", "danger"]
        if order.index(status) <= order.index(current.get("status", "normal")):
            return
    _flood_status[state] = {
        "state": state,
        "status": status,
        "message": f"{gauge['river']} at {gauge['station_name']} reached {level_m:.2f} m ({status} level).",
        "updated_at": _now_iso(),
    }


def add_reading(station_code: str, level_m: float, recorded_at: datetime | None) -> dict | None:
    if station_code not in _gauges:
        return None
    with _lock:
        reading = {
            "station_code": station_code,
            "recorded_at": _to_myt_iso(recorded_at or _now()),
            "level_m": level_m,
        }
        _readings.append(reading)
        _recompute_flood_status(station_code, level_m)
        return reading


def route_check(waypoints: list[list[float]], samples_per_leg: int) -> dict:
    segments = []
    warnings: dict[str, dict] = {}
    for a, b in zip(waypoints, waypoints[1:]):
        samples = []
        for i in range(samples_per_leg + 1):
            frac = i / samples_per_leg
            lat = a[0] + (b[0] - a[0]) * frac
            lon = a[1] + (b[1] - a[1]) * frac
            ranked = signal_check(lat, lon)
            best = ranked[0] if ranked else None
            nearest = min(
                _towers, key=lambda t: haversine_m(lat, lon, t["lat"], t["lon"])
            )
            state = nearest["state"]
            sample = {
                "lat": round(lat, 5),
                "lon": round(lon, 5),
                "state": state,
                "district": nearest["district"],
                "best_carrier": best["carrier"] if best else None,
                "estimated_rx_dbm": best["estimated_rx_dbm"] if best else None,
                "tier": best["tier"] if best else "Dead Zone",
                "distance_m": best["distance_m"] if best else None,
            }
            samples.append(sample)
            flood = _flood_status.get(state)
            if flood and flood.get("status") in ("watch", "warning", "danger"):
                warnings.setdefault(state, flood)
        segments.append(
            {
                "start": a,
                "end": b,
                "samples": samples,
                "has_dead_zone": any(s["tier"] == "Dead Zone" for s in samples),
                "weakest_tier": min(
                    samples,
                    key=lambda s: {"Strong": 2, "Fair": 1, "Dead Zone": 0}[s["tier"]],
                )["tier"],
            }
        )
    return {
        "segments": segments,
        "flood_warnings": list(warnings.values()),
        "has_dead_zone": any(s["has_dead_zone"] for s in segments),
        "checked_at": _now_iso(),
    }
