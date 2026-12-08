from fastapi import APIRouter, Depends, HTTPException, Query

from app import store
from app.auth import require_admin
from app.carriers import CARRIERS

router = APIRouter(prefix="/api", tags=["towers"])


@router.get("/carriers")
def get_carriers() -> list[dict]:
    return CARRIERS


@router.get("/signal-health")
def get_signal_health() -> list[dict]:
    return store.district_health()


@router.get("/admin/towers")
def admin_towers(
    lat: float | None = Query(default=None, ge=-90, le=90),
    lon: float | None = Query(default=None, ge=-180, le=180),
    radius_km: float = Query(default=10.0, gt=0, le=500),
    mnc: int | None = Query(default=None),
    _admin: None = Depends(require_admin),
) -> list[dict]:
    if lat is not None and lon is not None:
        return store.nearest_towers(lat, lon, radius_m=radius_km * 1000, mnc=mnc)
    if mnc is not None:
        return [t for t in store.all_towers() if t["mnc"] == mnc]
    return store.all_towers()


@router.get("/admin/towers/nearest")
def admin_nearest_towers(
    lat: float = Query(..., ge=-90, le=90),
    lon: float = Query(..., ge=-180, le=180),
    radius_km: float = Query(default=10.0, gt=0, le=500),
    _admin: None = Depends(require_admin),
) -> list[dict]:
    if not (-90 <= lat <= 90 and -180 <= lon <= 180):
        raise HTTPException(status_code=422, detail="Invalid coordinates")
    return store.nearest_towers(lat, lon, radius_m=radius_km * 1000)
