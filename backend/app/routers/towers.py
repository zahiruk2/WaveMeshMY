import io

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile

from app import store
from app.auth import require_admin
from app.carriers import CARRIERS, MNC_TO_CARRIER
from app.propagation import tier_for_dbm
from app.services import opencellid_importer, tower_db

router = APIRouter(prefix="/api", tags=["towers"])


def _consumer_view(tower: dict) -> dict:
    """Consumer-safe projection: distances and tiers only, never coordinates."""
    est_dbm = tower_db.predicted_rx_dbm(tower["distance_m"], tower["freq_mhz"])
    return {
        "mcc": tower.get("mcc", 502),
        "carrier": tower["carrier"],
        "mnc": tower["mnc"],
        "radio": tower["radio"],
        "generation": tower.get("generation"),
        "band": tower.get("band"),
        "site_name": tower.get("site_name"),
        "district": tower.get("district"),
        "state": tower.get("state"),
        "distance_m": tower["distance_m"],
        "estimated_rx_dbm": est_dbm,
        "tier": tier_for_dbm(est_dbm),
    }


@router.get("/carriers")
def get_carriers() -> list[dict]:
    return CARRIERS


@router.get("/signal-health")
def get_signal_health() -> list[dict]:
    return store.district_health()


@router.get("/towers/nearby")
def public_nearby_towers(
    lat: float = Query(..., ge=-90, le=90),
    lon: float = Query(..., ge=-180, le=180),
    radius_km: float = Query(default=10.0, gt=0, le=500),
    limit: int = Query(default=3, ge=1, le=20),
    carrier: str | None = Query(default=None),
    radio: str | None = Query(default=None),
) -> list[dict]:
    """Consumer-safe nearest towers: distance, predicted dBm and tier only,
    never exact coordinates. Backed by towers_mcc502.db when imported,
    falling back to the curated towers_my.json seed."""
    towers = tower_db.nearest(
        lat,
        lon,
        radius_m=radius_km * 1000,
        carrier=carrier,
        radio=radio,
        limit=limit,
        major_carriers_only=True,
    )
    return [_consumer_view(t) for t in towers]


@router.get("/towers/bbox")
def towers_bbox(
    min_lat: float = Query(..., ge=-90, le=90),
    min_lon: float = Query(..., ge=-180, le=180),
    max_lat: float = Query(..., ge=-90, le=90),
    max_lon: float = Query(..., ge=-180, le=180),
    limit: int = Query(default=300, ge=1, le=1000),
    carrier: str | None = Query(default=None),
    radio: str | None = Query(default=None),
) -> dict:
    """Towers inside a map viewport for interactive map rendering, with
    carrier breakdown counts. Cell geometry comes from the public
    OpenCelliD MCC 502 dataset; curated exact site records stay admin-only."""
    if min_lat > max_lat or min_lon > max_lon:
        raise HTTPException(status_code=422, detail="Invalid bounding box")
    return tower_db.bbox(
        min_lat,
        min_lon,
        max_lat,
        max_lon,
        limit=limit,
        carrier=carrier,
        radio=radio,
    )


@router.get("/towers/dataset-summary")
def towers_dataset_summary() -> dict:
    """Aggregate dataset status (totals + carrier distribution, no coordinates)."""
    return tower_db.summary()


@router.post("/admin/towers/import-csv")
async def admin_import_csv(
    file: UploadFile = File(...), _admin: None = Depends(require_admin)
) -> dict:
    """Upload an OpenCelliD .csv / .csv.gz export and import it live."""
    name = (file.filename or "").lower()
    if not (name.endswith(".csv") or name.endswith(".csv.gz") or name.endswith(".gz")):
        raise HTTPException(
            status_code=422, detail="Upload an OpenCelliD .csv or .csv.gz export"
        )
    payload = await file.read()
    if not payload:
        raise HTTPException(status_code=422, detail="Uploaded file is empty")
    stats = opencellid_importer.import_opencellid(
        io.BytesIO(payload), source_name=file.filename
    )
    tower_db.reset()
    return {"status": "imported", "filename": file.filename, "stats": stats}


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
