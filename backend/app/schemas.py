from datetime import datetime

from pydantic import BaseModel, Field, field_validator


class TelemetryIn(BaseModel):
    device_label: str | None = None
    mcc: int = 502
    mnc: int
    network_type: str | None = None
    signal_dbm: int = Field(..., ge=-140, le=-20)
    lat: float | None = Field(None, ge=-90, le=90)
    lon: float | None = Field(None, ge=-180, le=180)
    user_email: str | None = None
    user_id: str | None = None
    simulated: bool = False

    @field_validator("mnc")
    @classmethod
    def valid_mnc(cls, v: int) -> int:
        if not 0 <= v <= 999:
            raise ValueError("mnc must be within 0..999")
        return v


class RouteCheckIn(BaseModel):
    waypoints: list[list[float]] = Field(..., min_length=2)
    samples_per_leg: int = Field(5, ge=2, le=20)

    @field_validator("waypoints")
    @classmethod
    def valid_waypoints(cls, v: list[list[float]]) -> list[list[float]]:
        out = []
        for wp in v:
            if len(wp) != 2:
                raise ValueError("each waypoint must be [lat, lon]")
            lat, lon = wp
            if not -90 <= lat <= 90 or not -180 <= lon <= 180:
                raise ValueError("waypoint out of range")
            out.append([lat, lon])
        return out


class ReadingIn(BaseModel):
    station_code: str
    level_m: float = Field(..., ge=0, le=100)
    recorded_at: datetime | None = None
