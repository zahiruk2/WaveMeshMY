from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.config import settings
from app.routers import jps, signal, towers

app = FastAPI(
    title="WaveMeshMY API",
    description="Tower lookup, signal estimation, telemetry, and JPS river data for WaveMeshMY v1.0.",
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.allow_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(towers.router)
app.include_router(signal.router)
app.include_router(jps.router)


@app.get("/health")
def health() -> dict:
    return {
        "status": "ok",
        "service": "wavemeshmy-backend",
        "version": "1.0.0",
        "supabase_persistence": bool(settings.supabase_url and settings.supabase_service_key),
    }
