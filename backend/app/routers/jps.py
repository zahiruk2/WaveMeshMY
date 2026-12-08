from fastapi import APIRouter, Depends, HTTPException, Query

from app import store
from app.auth import require_admin
from app.schemas import ReadingIn
from app.services import jps_live

router = APIRouter(prefix="/api", tags=["jps"])


@router.get("/jps/sync")
async def jps_sync(force: bool = Query(False)) -> dict:
    """Sync live JPS Public InfoBanjir water levels with seed fallback."""
    return await jps_live.sync(force=force)


@router.get("/flood/status")
def flood_status() -> list[dict]:
    return store.flood_status()


@router.get("/admin/gauges")
def admin_gauges(_admin: None = Depends(require_admin)) -> list[dict]:
    return store.list_gauges()


@router.get("/admin/gauges/{station_code}/readings")
def admin_gauge_readings(
    station_code: str, _admin: None = Depends(require_admin)
) -> dict:
    readings = store.readings_for(station_code)
    if readings is None:
        raise HTTPException(status_code=404, detail="Unknown station code")
    gauge = next(g for g in store.list_gauges() if g["station_code"] == station_code)
    levels = [r["level_m"] for r in readings]
    return {
        "station_code": station_code,
        "station_name": gauge["station_name"],
        "river": gauge["river"],
        "district": gauge["district"],
        "state": gauge["state"],
        "thresholds": {
            "normal_m": gauge.get("normal_m"),
            "alert_m": gauge.get("alert_m"),
            "warning_m": gauge.get("warning_m"),
            "danger_m": gauge.get("danger_m"),
        },
        "reading_count": len(readings),
        "latest_level_m": levels[-1] if levels else None,
        "readings": readings,
    }


@router.post("/jps/ingest", status_code=201)
def ingest_reading(
    payload: ReadingIn, _admin: None = Depends(require_admin)
) -> dict:
    reading = store.add_reading(
        payload.station_code, payload.level_m, payload.recorded_at
    )
    if reading is None:
        raise HTTPException(status_code=404, detail="Unknown station code")
    return {"status": "ingested", "reading": reading}
