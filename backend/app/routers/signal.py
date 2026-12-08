import httpx
from fastapi import APIRouter, Depends, HTTPException, Query

from app import store
from app.auth import require_admin
from app.carriers import MNC_TO_CARRIER
from app.config import settings
from app.schemas import RouteCheckIn, TelemetryIn

router = APIRouter(prefix="/api", tags=["signal"])


@router.get("/signal-check")
def signal_check(
    lat: float = Query(..., ge=-90, le=90),
    lon: float = Query(..., ge=-180, le=180),
) -> dict:
    results = store.signal_check(lat, lon)
    if not results:
        raise HTTPException(status_code=404, detail="No tower data loaded")
    return {
        "lat": lat,
        "lon": lon,
        "results": results,
        "best_carrier": results[0]["carrier"] if results else None,
        "checked_at": store._now_iso(),
    }


@router.post("/telemetry", status_code=201)
async def submit_telemetry(payload: TelemetryIn) -> dict:
    entry = store.add_telemetry(payload.model_dump())
    await _forward_to_supabase(entry)
    return {"status": "logged", "entry": entry}


async def _forward_to_supabase(entry: dict) -> None:
    if not settings.supabase_url or not settings.supabase_service_key:
        return
    body = {
        "device_label": entry.get("device_label"),
        "mcc": entry.get("mcc"),
        "mnc": entry.get("mnc"),
        "network_type": entry.get("network_type"),
        "signal_dbm": entry.get("signal_dbm"),
        "lat": entry.get("lat"),
        "lon": entry.get("lon"),
        "user_id": entry.get("user_id"),
    }
    headers = {
        "apikey": settings.supabase_service_key,
        "Authorization": f"Bearer {settings.supabase_service_key}",
        "Content-Type": "application/json",
        "Prefer": "return=minimal",
    }
    try:
        async with httpx.AsyncClient(timeout=5.0) as client:
            await client.post(
                f"{settings.supabase_url}/rest/v1/telemetry_logs",
                json=body,
                headers=headers,
            )
    except httpx.HTTPError:
        pass


@router.get("/telemetry/recent")
def recent_telemetry(limit: int = Query(default=20, ge=1, le=50)) -> dict:
    rows = store.list_telemetry(limit=limit)
    return {
        "count": len(rows),
        "entries": [
            {
                "id": r["id"],
                "carrier": r.get("carrier"),
                "mnc": r.get("mnc"),
                "network_type": r.get("network_type"),
                "signal_dbm": r.get("signal_dbm"),
                "lat": r.get("lat"),
                "lon": r.get("lon"),
                "device_label": r.get("device_label"),
                "simulated": r.get("simulated", False),
                "recorded_at": r.get("recorded_at"),
            }
            for r in rows
        ],
    }


@router.get("/admin/telemetry")
def admin_telemetry(
    limit: int = Query(default=100, ge=1, le=1000),
    mnc: int | None = Query(default=None),
    carrier: str | None = Query(default=None),
    _admin: None = Depends(require_admin),
) -> dict:
    rows = store.list_telemetry(limit=limit, mnc=mnc, carrier=carrier)
    return {
        "count": len(rows),
        "carriers": sorted({r["carrier"] for r in rows if r["carrier"]}),
        "entries": rows,
    }


@router.post("/route/check")
def route_check(payload: RouteCheckIn) -> dict:
    return store.route_check(payload.waypoints, payload.samples_per_leg)


@router.get("/carrier-lookup")
def carrier_lookup(mnc: int = Query(..., ge=0, le=999)) -> dict:
    return {"mnc": mnc, "carrier": MNC_TO_CARRIER.get(mnc)}
