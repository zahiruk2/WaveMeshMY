import math

FREQ_BY_RADIO = {
    "GSM": 900,
    "UMTS": 2100,
    "LTE": 1800,
    "NR": 3500,
}

TX_POWER_DBM = 43.0
BASE_STATION_HEIGHT_M = 30.0
MOBILE_HEIGHT_M = 1.5

STRONG_THRESHOLD_DBM = -85
FAIR_THRESHOLD_DBM = -105


def path_loss_db(
    distance_m: float,
    freq_mhz: float,
    hb_m: float = BASE_STATION_HEIGHT_M,
    hm_m: float = MOBILE_HEIGHT_M,
) -> float:
    d_km = max(distance_m, 1.0) / 1000.0
    f = float(freq_mhz)
    a_hm = (1.1 * math.log10(f) - 0.7) * hm_m - (1.56 * math.log10(f) - 0.8)
    slope = 44.9 - 6.55 * math.log10(hb_m)
    if f <= 1500:
        return (
            69.55
            + 26.16 * math.log10(f)
            - 13.82 * math.log10(hb_m)
            - a_hm
            + slope * math.log10(d_km)
        )
    return (
        46.3
        + 33.9 * math.log10(f)
        - 13.82 * math.log10(hb_m)
        - a_hm
        + slope * math.log10(d_km)
    )


def estimate_rx_dbm(distance_m: float, radio: str) -> int:
    freq = FREQ_BY_RADIO.get(radio, 1800)
    return round(TX_POWER_DBM - path_loss_db(distance_m, freq))


def tier_for_dbm(dbm: int) -> str:
    if dbm >= STRONG_THRESHOLD_DBM:
        return "Strong"
    if dbm >= FAIR_THRESHOLD_DBM:
        return "Fair"
    return "Dead Zone"
