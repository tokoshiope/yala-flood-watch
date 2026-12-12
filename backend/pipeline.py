#!/usr/bin/env python3
"""Yala Flood Watch — Multi-Source Early Warning Pipeline (formula_version = 5)

Connects 5 live public zero-key hydrological & meteorological databases for Yala Province (95):
  1. ThaiWater Waterlevel   (14 telemetric water-level stations — Primary, Fail-Closed)
  2. ThaiWater Rain 24h     (87 real-time rain gauges across all 8 amphoes incl. Kabang)
  3. ThaiWater Analyst Dam  (Bang Lang Dam EGAT hourly + RID daily storage/inflow/release/spillway)
  4. Open-Meteo Weather     (72-hour hourly rainfall forecast & 7-day API_7d for all 8 amphoes, CC BY 4.0)
  5. Open-Meteo GloFAS v4   (7-day river discharge forecast for Pattani & Sai Buri rivers, CC BY 4.0)

Fail-closed guarantee:
  - If Primary ThaiWater Waterlevel fails, returns empty/non-OK, has out-of-bbox coordinates,
    or ALL stations are stale (> MAX_STALE_MINUTES), exits with code 1 and NEVER overwrites
    existing latest.json / manifest.json.
  - Secondary sources degrade gracefully with explicit `degraded_sources` flags so citizens
    never lose live water-level alerts during upstream secondary API outages.
"""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from decimal import Decimal, ROUND_HALF_UP
import hashlib
import json
import math
import os
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any
from zoneinfo import ZoneInfo

import requests
import yaml

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent
REGISTRY_DIR = BASE_DIR / "registry"
OUT_DIR = BASE_DIR / "output"
MOBILE_ASSET_DIR = REPO_ROOT / "mobile" / "app" / "assets" / "snapshots"

PROVINCE_CODE = "95"
WATERLEVEL_URL = (
    f"https://api-v3.thaiwater.net/api/v1/thaiwater30/public/waterlevel?province_code={PROVINCE_CODE}"
)
WATERLEVEL_GRAPH_URL = (
    "https://api-v3.thaiwater.net/api/v1/thaiwater30/public/waterlevel_graph"
)
RAIN_URL = (
    f"https://api-v3.thaiwater.net/api/v1/thaiwater30/public/rain_24h?province_code={PROVINCE_CODE}"
)
DAM_URL = "https://api-v3.thaiwater.net/api/v1/thaiwater30/analyst/dam"
OPEN_METEO_WEATHER_URL = "https://api.open-meteo.com/v1/forecast"
OPEN_METEO_FLOOD_URL = "https://flood-api.open-meteo.com/v1/flood"

# Keep backward-compatible alias for older tests/scripts
API_URL = WATERLEVEL_URL

SCHEMA_VERSION = 2
FORMULA_VERSION = 5
STEADY_BAND_M = 0.05
HTTP_TIMEOUT = 15
HTTP_RETRIES = 2
HTTP_RETRY_BACKOFF = 0.9
# RID stations report hourly; HII/EGAT report every 10-30 min -> 60 min station freshness threshold
MAX_STALE_MINUTES = 60
RAIN_STALE_MINUTES = 90
DAM_HOURLY_STALE_HOURS = 12
DAM_DAILY_STALE_HOURS = 48
WEATHER_REUSE_CACHE_MINUTES = 30
WEATHER_FALLBACK_MAX_AGE_MINUTES = 360
RAIN_FALLBACK_MAX_AGE_MINUTES = 180
DAM_FALLBACK_MAX_AGE_MINUTES = 180
YALA_BBOX = (5.5, 7.2, 100.5, 101.9)  # lat_min, lat_max, lon_min, lon_max
ICT = ZoneInfo("Asia/Bangkok")  # UTC+7
USER_AGENT = "yala-flood-watch-pipeline/5.0 (+civic-open-data)"

FLASH_FLOOD_AMPHOES = {"บันนังสตา", "กรงปินัง", "เบตง", "กาบัง", "ธารโต"}
URBAN_BASIN_AMPHOES = {"เมืองยะลา", "รามัน", "ยะหา"}
GLOFAS_AMPHOE_CHECKPOINT = {
    "เมืองยะลา": "pattani_x40a",
    "กรงปินัง": "pattani_x40a",
    "บันนังสตา": "pattani_x40a",
    "รามัน": "saiburi_x273",
}
BANGLANG_DOWNSTREAM_LEAD_TIME = {
    "บันนังสตา": "2–4 ชม.",
    "กรงปินัง": "4–6 ชม.",
    "เมืองยะลา": "6–12 ชม.",
}

LEVEL_META = {
    1: {"label_th": "ปกติ", "color": "#2E7D32", "action_th": "ติดตามข่าวสารพยากรณ์อากาศและสถานการณ์น้ำตามปกติ"},
    2: {"label_th": "เฝ้าระวัง", "color": "#F9A825", "action_th": "ติดตามประกาศอย่างใกล้ชิด เตรียมสิ่งของจำเป็น ยาประจำตัว และสำรองพลังงานอุปกรณ์สื่อสาร"},
    3: {"label_th": "เตือนภัย", "color": "#EF6C00", "action_th": "ขนย้ายทรัพย์สินขึ้นที่สูง ตรวจสอบเส้นทางปลอดภัย และเตรียมแผนอพยพกลุ่มเปราะบาง"},
    4: {"label_th": "เตือนภัยสูง", "color": "#E53935", "action_th": "เตรียมพร้อมอพยพทันที สับเบรกเกอร์ตัดไฟก่อนน้ำเข้าถึงตัวบ้านขณะมือและพื้นยังแห้ง ห้ามสัมผัสอุปกรณ์ไฟฟ้าขณะเปียกหรือยืนแช่น้ำ (กฟภ. 1129) และติดตามประกาศ ปภ.ยะลา (073-203559)"},
    5: {"label_th": "อันตราย", "color": "#B71C1C", "action_th": "อพยพทันทีไปยังศูนย์พักพิงชั่วคราวที่ปลอดภัย หากต้องการความช่วยเหลือเร่งด่วน โทร. 1784, 073-203559 หรือ 1669"},
}

FLOOD_CHECKPOINTS = [
    {"id": "pattani_x40a", "name": "แม่น้ำปัตตานี (สะพานท่าสาป X.40A)", "amphoe": "เมืองยะลา", "lat": 6.54053, "lon": 101.24976},
    {"id": "saiburi_x273", "name": "แม่น้ำสายบุรี (บ้านปายอยือนิ X.273)", "amphoe": "รามัน", "lat": 6.47977, "lon": 101.44474},
]


class ValidationError(Exception):
    pass


def _ict(dt: datetime) -> datetime:
    """Interpret naive datetimes as Asia/Bangkok (UTC+7); convert aware datetimes to ICT."""
    if dt.tzinfo is None:
        return dt.replace(tzinfo=ICT)
    return dt.astimezone(ICT)


def _round_half_up(value: float, decimals: int = 1) -> float:
    """Deterministic half-up rounding with IEEE-754 epsilon compensation for 100% Python <-> Dart parity."""
    scale = 10 ** decimals
    return math.floor(value * scale + 0.5 + 1e-9) / scale


def _clamp(value: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return max(lo, min(hi, value))


def _th(v: Any) -> str:
    if isinstance(v, dict):
        return str(v.get("th") or "").strip()
    return str(v or "").strip()


def _to_float(v: Any) -> float | None:
    if v is None or v == "":
        return None
    try:
        val = float(v)
        return val if math.isfinite(val) else None
    except (ValueError, TypeError):
        return None


def _to_int(v: Any) -> int | None:
    if v is None or v == "":
        return None
    try:
        return int(float(v))
    except (ValueError, TypeError):
        return None


def _haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(max(0.0, min(1.0, a))))


def _http_get_json(url: str, params: dict | None = None, timeout: int = HTTP_TIMEOUT) -> Any:
    last_err: Exception | None = None
    for attempt in range(HTTP_RETRIES + 1):
        try:
            r = requests.get(
                url,
                params=params,
                headers={"User-Agent": USER_AGENT, "Accept": "application/json"},
                timeout=timeout,
            )
            r.raise_for_status()
            return r.json()
        except Exception as e:
            last_err = e
            if attempt < HTTP_RETRIES:
                time.sleep(HTTP_RETRY_BACKOFF * (attempt + 1))
    raise ValidationError(f"HTTP fetch failed for {url}: {last_err}")


def load_registry() -> tuple[dict, dict, dict, dict]:
    with open(REGISTRY_DIR / "stations.yaml", encoding="utf-8") as f:
        stations = yaml.safe_load(f)["stations"]
    with open(REGISTRY_DIR / "amphoes.yaml", encoding="utf-8") as f:
        amphoes = yaml.safe_load(f)["amphoes"]
    with open(REGISTRY_DIR / "contacts.yaml", encoding="utf-8") as f:
        contacts = yaml.safe_load(f)
    with open(REGISTRY_DIR / "shelters.yaml", encoding="utf-8") as f:
        shelters = yaml.safe_load(f)
    return stations, amphoes, contacts, shelters


# ── Source 1: ThaiWater Waterlevel (Primary, Fail-Closed) ───────────────────

# Live-verified agency update cadences (minutes):
# สสน. (HII) & พพภ (DWR) update every 10 min; กฟผ. (EGAT) & ชป. (RID) update every 60 min
AGENCY_UPDATE_INTERVAL_MIN = {
    "สสน.": 10,
    "พพภ": 10,
    "พพภ.": 10,
    "กฟผ.": 60,
    "ชป.": 60,
}


def load_villages_registry() -> list[dict]:
    """Load 449 Yala villages (DOPA + Copernicus DEM MSL) for village/tambon-level warning details."""
    path = REGISTRY_DIR / "yala_villages.json"
    if not path.exists():
        return []
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
        items = raw.get("villages") if isinstance(raw, dict) else None
        return items if isinstance(items, list) else []
    except Exception:
        return []


def infer_update_interval_minutes(agency: str | None) -> int:
    ag = (agency or "").strip()
    return AGENCY_UPDATE_INTERVAL_MIN.get(ag, 60)


def fetch_station_history_7d(
    stations: list[dict],
    now: datetime,
    *,
    days: int = 7,
    url: str | None = None,
) -> dict[str, list[dict]]:
    """Fetch 7-day historical water levels via ThaiWater public waterlevel_graph (best-effort, non-fatal).

    Downsamples 10-minute stations to hourly readings (while preserving the latest valid reading)
    so embedded snapshot history stays compact (~168 pts/station) for offline-first mobile charts.
    """
    now_ict = _ict(now)
    start_date = (now_ict - timedelta(days=days)).strftime("%Y-%m-%d")
    end_date = now_ict.strftime("%Y-%m-%d")
    endpoint = url or WATERLEVEL_GRAPH_URL

    def _fetch_one(st: dict) -> tuple[str, list[dict]]:
        oc = str(st.get("oldcode") or "").strip()
        tid = st.get("tele_station_id")
        stype = str(st.get("station_type") or "tele_waterlevel").strip() or "tele_waterlevel"
        if not oc or not tid:
            return oc, []
        payload = _http_get_json(
            endpoint,
            params={
                "station_type": stype,
                "station_id": str(tid),
                "start_date": start_date,
                "end_date": end_date,
            },
            timeout=12,
        )
        if not isinstance(payload, dict) or str(payload.get("result", "")).upper() != "OK":
            return oc, []
        data = payload.get("data")
        gd = data.get("graph_data") if isinstance(data, dict) else None
        if not isinstance(gd, list):
            return oc, []

        valid_pts: list[dict] = []
        for p in gd:
            if not isinstance(p, dict):
                continue
            ts = str(p.get("datetime") or "").strip()
            val = _to_float(p.get("value"))
            if not ts or val is None:
                continue
            rec: dict[str, Any] = {"t": ts[:16], "v": round(val, 3)}
            q = _to_float(p.get("discharge"))
            if q is not None and q >= 0:
                rec["q"] = round(q, 2)
            valid_pts.append(rec)

        if not valid_pts:
            return oc, []

        # Keep hourly points (:00) plus the very latest reading so 7d offline snapshot stays lean
        if len(valid_pts) > 220:
            compact = [pt for pt in valid_pts if pt["t"].endswith(":00")]
            if not compact or compact[-1]["t"] != valid_pts[-1]["t"]:
                compact.append(valid_pts[-1])
            return oc, compact[-180:]
        return oc, valid_pts[-200:]

    results: dict[str, list[dict]] = {}
    targets = [s for s in stations if s.get("oldcode") and s.get("tele_station_id")]
    if not targets:
        return results

    with ThreadPoolExecutor(max_workers=min(6, len(targets))) as pool:
        futs = {pool.submit(_fetch_one, st): st.get("oldcode") for st in targets}
        for fut in as_completed(futs):
            try:
                oc, pts = fut.result()
                if oc and pts:
                    results[oc] = pts
            except Exception:
                continue
    return results


def fetch_raw(url: str | None = None) -> list[dict]:
    payload = _http_get_json(url or API_URL)
    if not isinstance(payload, dict):
        raise ValidationError("ThaiWater waterlevel response ไม่ใช่ JSON object (fail-closed)")
    if str(payload.get("result", "")).upper() != "OK":
        raise ValidationError(f"ThaiWater result={payload.get('result')!r} != OK (fail-closed)")
    rows = payload.get("data")
    if not isinstance(rows, list) or len(rows) == 0:
        raise ValidationError("ThaiWater waterlevel คืนข้อมูลว่าง (fail-closed)")
    return rows


# ── Source 2: ThaiWater Real-Time Rain (87 Gauges across all 8 amphoes) ─────

def fetch_rain_raw(url: str | None = None) -> list[dict]:
    payload = _http_get_json(url or RAIN_URL)
    if not isinstance(payload, dict) or str(payload.get("result", "")).upper() != "OK":
        raise ValidationError("ThaiWater rain_24h result != OK")
    rows = payload.get("data")
    if not isinstance(rows, list):
        raise ValidationError("ThaiWater rain_24h data ไม่ใช่ list")
    return rows


def normalize_rain(rows: list[dict], now: datetime) -> tuple[list[dict], dict[str, dict]]:
    """Normalize 87 Yala rain gauges and aggregate per amphoe."""
    now_ict = _ict(now)
    gauges: list[dict] = []
    by_amphoe: dict[str, list[dict]] = {}

    for r in rows:
        geo = r.get("geocode") or {}
        if str(geo.get("province_code", PROVINCE_CODE)) != PROVINCE_CODE:
            continue
        st = r.get("station") or {}
        lat = _to_float(st.get("tele_station_lat"))
        lon = _to_float(st.get("tele_station_long"))
        if lat is None or lon is None:
            continue
        if not (YALA_BBOX[0] <= lat <= YALA_BBOX[1] and YALA_BBOX[2] <= lon <= YALA_BBOX[3]):
            continue

        obs_str = r.get("rainfall_datetime")
        obs_at = None
        if isinstance(obs_str, str) and obs_str.strip():
            for fmt in ("%Y-%m-%d %H:%M", "%Y-%m-%d %H:%M:%S"):
                try:
                    obs_at = _ict(datetime.strptime(obs_str.strip(), fmt))
                    break
                except ValueError:
                    continue
        age_min = round((now_ict - obs_at).total_seconds() / 60.0, 1) if obs_at else None
        stale = (age_min is None) or (age_min > RAIN_STALE_MINUTES) or (age_min < -15.0)

        rain_1h = _to_float(r.get("rain_1h"))
        rain_24h = _to_float(r.get("rain_24h"))
        # Filter negative sensor anomalies
        if rain_1h is not None and rain_1h < 0:
            rain_1h = None
        if rain_24h is not None and rain_24h < 0:
            rain_24h = None

        amphoe = _th(geo.get("amphoe_name"))
        rec = {
            "id": r.get("id"),
            "oldcode": str(st.get("tele_station_oldcode") or "").strip(),
            "name": _th(st.get("tele_station_name")),
            "amphoe": amphoe,
            "tumbon": _th(geo.get("tumbon_name")),
            "lat": lat,
            "lon": lon,
            "rain_1h_mm": rain_1h,
            "rain_24h_mm": rain_24h,
            "observed_at": obs_str,
            "age_minutes": age_min,
            "stale": stale,
            "agency": _th((r.get("agency") or {}).get("agency_shortname")),
        }
        gauges.append(rec)
        if amphoe:
            by_amphoe.setdefault(amphoe, []).append(rec)

    amphoe_rain: dict[str, dict] = {}
    for amp, items in by_amphoe.items():
        fresh = [g for g in items if not g["stale"]]
        active = fresh if fresh else items
        r1_vals = [g["rain_1h_mm"] for g in active if g["rain_1h_mm"] is not None]
        r24_vals = [g["rain_24h_mm"] for g in active if g["rain_24h_mm"] is not None]
        amphoe_rain[amp] = {
            "gauge_count": len(items),
            "fresh_gauge_count": len(fresh),
            "max_rain_1h_mm": round(max(r1_vals), 2) if r1_vals else 0.0,
            "avg_rain_1h_mm": round(sum(r1_vals) / len(r1_vals), 2) if r1_vals else 0.0,
            "max_rain_24h_mm": round(max(r24_vals), 2) if r24_vals else 0.0,
            "avg_rain_24h_mm": round(sum(r24_vals) / len(r24_vals), 2) if r24_vals else 0.0,
            "stale": len(fresh) == 0,
            "latest_observed_at": max((g["observed_at"] for g in active if g["observed_at"]), default=None),
            "is_cached_fallback": False,
            "rain_fetched_at": now_ict.isoformat(timespec="seconds"),
        }
    return gauges, amphoe_rain


# ── Source 3: ThaiWater Analyst Dam (Bang Lang Dam — EGAT Hourly + RID Daily)

def fetch_banglang_dam(url: str | None = None) -> dict:
    payload = _http_get_json(url or DAM_URL)
    if not isinstance(payload, dict) or str(payload.get("result", "")).upper() != "OK":
        raise ValidationError("ThaiWater analyst/dam result != OK")
    data = payload.get("data") or {}

    def _find_banglang(items: list[dict]) -> dict | None:
        for item in items:
            dam_info = item.get("dam") or {}
            name_th = _th(dam_info.get("dam_name"))
            if "บางลาง" in name_th:
                return item
        return None

    hourly = _find_banglang(data.get("dam_hourly") or [])
    daily = _find_banglang(data.get("dam_daily") or [])
    if not hourly and not daily:
        raise ValidationError("ไม่พบข้อมูลเขื่อนบางลางใน ThaiWater analyst/dam")

    daily_dam = (daily or {}).get("dam") or {}
    normal_storage = _to_float(daily_dam.get("normal_storage"))
    normal_storage = normal_storage if (normal_storage is not None and normal_storage > 0) else 1454.36
    max_storage = _to_float(daily_dam.get("max_storage"))
    max_storage = max_storage if (max_storage is not None and max_storage > 0) else 1589.83

    def _nonneg(val: float | None) -> float | None:
        return val if (val is not None and val >= 0) else None

    def _first_nonnull(*vals: float | None) -> float | None:
        for v in vals:
            if v is not None:
                return v
        return None

    storage_mcm = _first_nonnull(
        _nonneg(_to_float((hourly or {}).get("dam_storage"))),
        _nonneg(_to_float((daily or {}).get("dam_storage"))),
    )
    storage_pct = _nonneg(_to_float((daily or {}).get("dam_storage_percent")))
    if (storage_pct is None or storage_pct <= 0) and storage_mcm is not None and normal_storage > 0:
        storage_pct = round(100.0 * storage_mcm / normal_storage, 2)

    spilled_hourly = _nonneg(_to_float((hourly or {}).get("dam_spilled"))) or 0.0
    spilled_daily = _nonneg(_to_float((daily or {}).get("dam_spilled"))) or 0.0
    dam_spilled = max(spilled_hourly, spilled_daily)

    released_hourly = _nonneg(_to_float((hourly or {}).get("dam_released")))
    released_daily = _nonneg(_to_float((daily or {}).get("dam_released")))
    inflow_hourly = _nonneg(_to_float((hourly or {}).get("dam_inflow")))
    inflow_daily = _nonneg(_to_float((daily or {}).get("dam_inflow")))
    dam_level = _first_nonnull(
        _nonneg(_to_float((hourly or {}).get("dam_level"))),
        _nonneg(_to_float((daily or {}).get("dam_level"))),
    )

    return {
        "name_th": "เขื่อนบางลาง",
        "amphoe": "บันนังสตา",
        "lat": 6.15473,
        "lon": 101.273,
        "hourly_observed_at": (hourly or {}).get("dam_date"),
        "daily_observed_at": (daily or {}).get("dam_date"),
        "dam_level_msl": dam_level,
        "storage_mcm": storage_mcm,
        "normal_storage_mcm": normal_storage,
        "max_storage_mcm": max_storage,
        "storage_percent": storage_pct,
        "inflow_hourly_mcm": inflow_hourly,
        "inflow_daily_mcm": inflow_daily,
        "released_hourly_mcm": released_hourly,
        "released_daily_mcm": released_daily,
        "spilled_mcm": dam_spilled,
        "spillway_active": dam_spilled > 0,
        "agency": "กฟผ. (รายชั่วโมง) / กรมชลประทาน (รายวัน)",
        "downstream_travel_time": BANGLANG_DOWNSTREAM_LEAD_TIME,
    }


# ── Source 4: Open-Meteo Weather Forecast (All 8 Amphoes in 1 batch request) ─

def fetch_open_meteo_weather(amphoes_reg: dict, now: datetime | None = None) -> dict[str, dict]:
    names = list(amphoes_reg.keys())
    lats = ",".join(str(amphoes_reg[a]["lat"]) for a in names)
    lons = ",".join(str(amphoes_reg[a]["lon"]) for a in names)
    payload = _http_get_json(
        OPEN_METEO_WEATHER_URL,
        params={
            "latitude": lats,
            "longitude": lons,
            "hourly": "precipitation,rain,precipitation_probability",
            "daily": "precipitation_sum,precipitation_probability_max",
            "timezone": "Asia/Bangkok",
            "past_days": 7,
            "forecast_days": 3,
        },
    )
    items = payload if isinstance(payload, list) else [payload]
    now_ict = _ict(now or datetime.now(ICT))
    today_str = now_ict.strftime("%Y-%m-%d")
    out: dict[str, dict] = {}
    for idx, amp in enumerate(names):
        if idx >= len(items):
            continue
        item = items[idx]
        hourly = item.get("hourly") or {}
        daily = item.get("daily") or {}
        precip = [float(x or 0.0) for x in (hourly.get("precipitation") or [])]
        probs = [int(x or 0) for x in (hourly.get("precipitation_probability") or [])]
        times = hourly.get("time") or []
        daily_sums = [float(x or 0.0) for x in (daily.get("precipitation_sum") or [])]
        daily_dates = daily.get("time") or []

        # Align from current ICT hour onward for forecast, and backward for observed rain / API_7d
        now_hour_prefix = now_ict.strftime("%Y-%m-%dT%H:00")
        start_i = 0
        for i, t in enumerate(times):
            if t >= now_hour_prefix:
                start_i = i
                break
        next_6 = precip[start_i:start_i + 6]
        next_24 = precip[start_i:start_i + 24]
        next_72 = precip[start_i:start_i + 72]
        probs_24 = probs[start_i:start_i + 24]

        # Past observed windows from hourly series (research §4.2: R24, R72 & sensor-gap fallback)
        past_24 = precip[max(0, start_i - 24):start_i]
        past_72 = precip[max(0, start_i - 72):start_i]

        # Antecedent Precipitation Index API_7d = sum(P_{t-i} * exp(-i / 4.0)) for i=0..6
        past_daily = [
            daily_sums[k]
            for k in range(min(len(daily_dates), len(daily_sums)))
            if daily_dates[k] <= today_str
        ]
        api_7d = 0.0
        for lag, p_day in enumerate(reversed(past_daily[-7:])):
            api_7d += max(0.0, p_day) * math.exp(-lag / 4.0)

        # Future 3-day daily summary
        future_daily = [
            {"date": daily_dates[k], "mm": round(daily_sums[k], 2)}
            for k in range(min(len(daily_dates), len(daily_sums)))
            if daily_dates[k] >= today_str
        ][:3]

        out[amp] = {
            "source": "Open-Meteo (CC BY 4.0)",
            "past_24h_mm": round(sum(past_24), 2),
            "observed_rain_72h_mm": round(sum(past_72), 2),
            "api_7d_mm": round(api_7d, 2),
            "forecast_6h_mm": round(sum(next_6), 2),
            "forecast_24h_mm": round(sum(next_24), 2),
            "forecast_72h_mm": round(sum(next_72), 2),
            "max_prob_24h_pct": max(probs_24) if probs_24 else 0,
            "hourly_next_24h": [
                {"time": times[start_i + k], "mm": round(next_24[k], 2), "prob": probs_24[k] if k < len(probs_24) else 0}
                for k in range(len(next_24))
            ],
            "daily_3d": future_daily,
            "is_cached_fallback": False,
            "weather_fetched_at": now_ict.isoformat(timespec="seconds"),
        }
    return out


# ── Source 5: Open-Meteo Flood / GloFAS v4 (7-Day River Discharge) ──────────

def fetch_glofas_flood() -> list[dict]:
    lats = ",".join(str(c["lat"]) for c in FLOOD_CHECKPOINTS)
    lons = ",".join(str(c["lon"]) for c in FLOOD_CHECKPOINTS)
    payload = _http_get_json(
        OPEN_METEO_FLOOD_URL,
        params={
            "latitude": lats,
            "longitude": lons,
            "daily": "river_discharge,river_discharge_mean,river_discharge_max",
            "forecast_days": 7,
        },
    )
    items = payload if isinstance(payload, list) else [payload]
    out: list[dict] = []
    for idx, cp in enumerate(FLOOD_CHECKPOINTS):
        if idx >= len(items):
            continue
        daily = items[idx].get("daily") or {}
        dates = daily.get("time") or []
        dis = [_to_float(x) for x in (daily.get("river_discharge") or [])]
        mean = [_to_float(x) for x in (daily.get("river_discharge_mean") or [])]
        mx = [_to_float(x) for x in (daily.get("river_discharge_max") or [])]
        valid_dis = [x for x in dis if x is not None]
        valid_mean = [x for x in mean if x is not None and x > 0]
        peak_dis = max(valid_dis) if valid_dis else None
        avg_mean = (sum(valid_mean) / len(valid_mean)) if valid_mean else None
        ratio = round(peak_dis / avg_mean, 2) if (peak_dis is not None and avg_mean) else None
        out.append({
            **cp,
            "source": "Open-Meteo GloFAS v4 (CC BY 4.0)",
            "unit": "m³/s",
            "peak_discharge_7d": round(peak_dis, 2) if peak_dis is not None else None,
            "mean_discharge_baseline": round(avg_mean, 2) if avg_mean is not None else None,
            "peak_vs_mean_ratio": ratio,
            "daily_7d": [
                {
                    "date": dates[k],
                    "discharge": round(dis[k], 2) if k < len(dis) and dis[k] is not None else None,
                    "mean": round(mean[k], 2) if k < len(mean) and mean[k] is not None else None,
                    "max": round(mx[k], 2) if k < len(mx) and mx[k] is not None else None,
                }
                for k in range(len(dates))
            ],
        })
    return out


# ── Formula v5 Core Engine (Unified Impact-Based Early Warning · 100% Parity with Dart) ──

def _parse_ict_datetime(raw: Any) -> datetime | None:
    if not isinstance(raw, str) or not raw.strip():
        return None
    text = raw.strip()
    try:
        dt = datetime.fromisoformat(text.replace("Z", "+00:00"))
        return _ict(dt)
    except ValueError:
        pass
    for fmt in ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d"):
        try:
            return _ict(datetime.strptime(text, fmt))
        except ValueError:
            continue
    return None


def is_dam_stale(dam: dict | None, now: datetime | None = None) -> bool:
    """Return True (fail-closed) unless Bang Lang Dam telemetry has at least one valid fresh timestamp."""
    if not dam:
        return True
    if dam.get("stale") is True:
        return True
    hourly_raw = dam.get("hourly_observed_at")
    daily_raw = dam.get("daily_observed_at")
    if not hourly_raw and not daily_raw:
        return True

    now_ict = _ict(now or datetime.now(ICT))
    if hourly_raw:
        h_dt = _parse_ict_datetime(hourly_raw)
        if h_dt is not None:
            age_h = (now_ict - h_dt).total_seconds() / 3600.0
            if -0.25 <= age_h <= DAM_HOURLY_STALE_HOURS:
                return False
    if daily_raw:
        d_dt = _parse_ict_datetime(daily_raw)
        if d_dt is not None:
            age_h = (now_ict - d_dt).total_seconds() / 3600.0
            if -0.25 <= age_h <= DAM_DAILY_STALE_HOURS:
                return False
    return True


def compute_dam_signal(
    dam: dict | None,
    amphoe: str,
    now: datetime | None = None,
) -> tuple[float, bool, str | None, float]:
    """Compute D (0..1), spillway_active, downstream lead_time, and inflow_daily_mcm for an amphoe.
    Incorporates Bang Lang Dam inflow surge per research §2.1 (Nov 2024: 130.98 MCM/day).
    Stale dam telemetry is suppressed fail-closed so aged readings never trigger downstream alerts."""
    lead = BANGLANG_DOWNSTREAM_LEAD_TIME.get(amphoe)
    if not lead or not dam:
        return 0.0, False, lead, 0.0
    if is_dam_stale(dam, now=now):
        return 0.0, False, None, 0.0
    spilled = _to_float(dam.get("spilled_mcm")) or 0.0
    storage_pct = _to_float(dam.get("storage_percent")) or 0.0
    released_daily = _to_float(dam.get("released_daily_mcm")) or 0.0
    inflow_daily = _to_float(dam.get("inflow_daily_mcm")) or 0.0

    if spilled > 0:
        return 1.0, True, lead, inflow_daily
    if storage_pct >= 85.0 or released_daily >= 20.0 or inflow_daily >= 90.0:
        return 0.75, False, lead, inflow_daily
    if storage_pct >= 75.0 or released_daily >= 12.0 or inflow_daily >= 50.0:
        return 0.45, False, lead, inflow_daily
    if storage_pct >= 60.0:
        return round(_clamp((storage_pct - 60.0) / 50.0, 0.0, 0.35), 4), False, lead, inflow_daily
    return 0.0, False, lead, inflow_daily


def compute_alert_v5(
    *,
    level_msl: float | None,
    previous_msl: float | None,
    bank_m: float | None,
    watch_m: float | None = None,
    critical_m: float | None = None,
    situation_level: int | None,
    stale: bool,
    datum_unverified: bool = False,
    delta_hours: float | None = 1.0,
    rain_1h_mm: float = 0.0,
    rain_24h_mm: float = 0.0,
    rain_72h_mm: float = 0.0,
    api_7d_mm: float = 0.0,
    forecast_6h_mm: float = 0.0,
    forecast_24h_mm: float = 0.0,
    forecast_72h_mm: float = 0.0,
    glofas_peak_ratio: float | None = None,
    dam_signal: float = 0.0,
    dam_spillway_active: bool = False,
    dam_inflow_daily_mcm: float = 0.0,
    community_reports_60m: int = 0,
    is_flash_flood: bool = False,
    is_urban_basin: bool = False,
    has_water_gauge: bool = True,
    rain_sensor_gap: bool = False,
    lead_time_hours: str | None = None,
) -> dict:
    """Unified Impact-Based Early Warning Engine v5 (100% Parity with Dart AlertEngine.assessV5).

    Layer 1 — Basin & Station Hazard (Gate 2 DEC-022 · spec-unified-impact-early-warning-v5.md):
      - Physical water-stage 5 levels with proactive time_to_bank_h projection (<=6h -> Lv 4, <=24h -> Lv 3).
      - Unverified datum stations (e.g., FOP045) bypass bank-margin suppression and use dH/dt, sit>=5, rain/dam.
      - Non-water early warning (Extreme Urban Pluvial / Extreme Flash Flood / Bang Lang Dam Compound) up to Lv 4.
      - Level 5 strictly reserved for confirmed bank overflow (H >= crit or ThaiWater situation_level >= 5).
    """
    flags: list[str] = []
    reason_codes: list[str] = []

    if rain_sensor_gap:
        flags.append("rain_sensor_gap")
    if datum_unverified:
        flags.append("datum_unverified")

    # 1. Physical Water-Stage Thresholds (watch, mid, high, crit), dH, & time_to_bank_h
    dh = 0.0
    if level_msl is not None and previous_msl is not None and not stale:
        dh = round(level_msl - previous_msl, 4)

    if stale or level_msl is None:
        water_trend = "unknown"
    elif previous_msl is None:
        water_trend = "sideway"
    elif dh > STEADY_BAND_M:
        water_trend = "rising"
    elif dh < -STEADY_BAND_M:
        water_trend = "falling"
    else:
        water_trend = "sideway"

    crit = (
        critical_m
        if (critical_m is not None and critical_m > 0)
        else (bank_m if (bank_m is not None and bank_m > 0) else None)
    )
    watch: float | None = None
    mid_m: float | None = None
    high_m: float | None = None
    if crit is not None and not datum_unverified:
        watch = watch_m if (watch_m is not None and watch_m > 0 and watch_m < crit) else (crit - 1.5)
        mid_m = (watch + crit) / 2.0
        high_m = (mid_m + crit) / 2.0

    dh_per_h: float | None = None
    if delta_hours is not None and delta_hours > 0 and not stale and level_msl is not None and previous_msl is not None:
        dh_per_h = round(dh / delta_hours, 4)

    time_to_bank_h: float | None = None
    if (
        not datum_unverified
        and not stale
        and crit is not None
        and level_msl is not None
        and level_msl < crit
        and dh_per_h is not None
        and dh_per_h >= 0.05
    ):
        time_to_bank_h = round((crit - level_msl) / dh_per_h, 2)

    water_stage_level = 1
    w_val = 0.0
    if stale:
        flags.append("water_stale")
    elif datum_unverified:
        # Unverified gauge datum (e.g., FOP045): evaluate via dH/dt instead of bank-level subtraction
        if level_msl is not None and dh >= 0.30:
            water_stage_level = 3
            w_val = 0.65
            flags.append("datum_unverified_rapid_surge")
            reason_codes.append("rapid_rise")
        elif level_msl is not None and dh >= 0.15:
            water_stage_level = 2
            w_val = 0.40
            flags.append("datum_unverified_rising")
            reason_codes.append("rising_water")
    elif crit is not None and watch is not None and mid_m is not None and high_m is not None and level_msl is not None:
        if level_msl >= crit:
            water_stage_level = 5
            w_base = 1.0
            flags.append("bank_overflow")
            reason_codes.append("bank_overflow")
        elif level_msl >= high_m:
            water_stage_level = 4
            w_base = 0.80 + 0.20 * (level_msl - high_m) / (crit - high_m)
            flags.append("near_bank_high")
            reason_codes.append("near_bank_high")
        elif level_msl >= mid_m:
            w_base = 0.60 + 0.20 * (level_msl - mid_m) / (high_m - mid_m)
            if dh >= 0.30 or (time_to_bank_h is not None and time_to_bank_h <= 6.0):
                water_stage_level = 4
                flags.append("mid_rapid_surge" if dh >= 0.30 else "projected_overflow_6h")
                reason_codes.append("rapid_rise")
                reason_codes.append("mid_bank_level")
            else:
                water_stage_level = 3
                flags.append("mid_bank_warning")
                reason_codes.append("mid_bank_level")
                if dh > STEADY_BAND_M:
                    reason_codes.append("rising_water")
        elif level_msl >= watch:
            w_base = 0.35 + 0.25 * (level_msl - watch) / (mid_m - watch)
            if time_to_bank_h is not None and time_to_bank_h <= 6.0:
                water_stage_level = 4
                flags.append("projected_overflow_6h")
                reason_codes.append("rapid_rise")
                reason_codes.append("near_watch")
            elif dh >= 0.15 or (time_to_bank_h is not None and time_to_bank_h <= 24.0):
                water_stage_level = 3
                flags.append("watch_rapid_rise" if dh >= 0.15 else "projected_overflow_24h")
                reason_codes.append("rising_water")
                reason_codes.append("near_watch")
            else:
                water_stage_level = 2
                flags.append("watch_sideway" if abs(dh) <= STEADY_BAND_M else "watch_level")
                reason_codes.append("near_watch")
        else:
            water_stage_level = 1
            w_base = 0.0

        rise_bonus = 0.0
        if level_msl >= watch:
            if dh >= 0.30:
                rise_bonus = 0.10
                if "rapid_rise" not in flags:
                    flags.append("rapid_rise")
                if "rapid_rise" not in reason_codes:
                    reason_codes.append("rapid_rise")
            elif dh >= 0.15:
                rise_bonus = 0.05
                if "rising_watch" not in flags:
                    flags.append("rising_watch")
                if "rising_water" not in reason_codes:
                    reason_codes.append("rising_water")
        w_val = _clamp(w_base + rise_bonus, 0.0, 1.0)
    else:
        flags.append("no_water_signal")

    # 2. ThaiWater situation_level (1-5 capacity scale; ONLY >=5 = overflow, 4 = fallback when unbanked/unverified)
    agency_overflow_level = 1
    if situation_level is not None and situation_level >= 5 and not stale:
        agency_overflow_level = 5
        flags.append("thaiwater_overflow_sit5")
        reason_codes.append("bank_overflow")
        if crit is None or datum_unverified or level_msl is None:
            w_val = 1.0
    elif situation_level is not None and situation_level >= 5 and stale:
        flags.append("stale_agency_overflow_suppressed")
    elif situation_level == 4 and (crit is None or datum_unverified or level_msl is None) and not stale:
        water_stage_level = max(water_stage_level, 2)
        w_val = max(w_val, 0.35)
        flags.append("w_from_situation_high_fallback")

    # 3. R (Multi-Window Observed Rain: 1h / 24h / 72h)
    r_val = _clamp(
        max(
            max(0.0, rain_1h_mm) / 60.0,
            max(0.0, rain_24h_mm) / 150.0,
            max(0.0, rain_72h_mm) / 260.0,
        ),
        0.0,
        1.0,
    )
    if r_val >= 0.65:
        reason_codes.append("heavy_rain")

    # 4. A (Antecedent Wetness API 7-day)
    a_val = _clamp(max(0.0, api_7d_mm) / 180.0, 0.0, 1.0)
    if a_val >= 0.65:
        reason_codes.append("saturated_soil")

    # 5. F (Multi-Window Forecast Rain + GloFAS Ratio)
    f_rain = max(
        max(0.0, forecast_6h_mm) / 50.0,
        max(0.0, forecast_24h_mm) / 110.0,
        max(0.0, forecast_72h_mm) / 200.0,
    )
    glofas_bonus = 0.0
    if glofas_peak_ratio is not None:
        if glofas_peak_ratio >= 3.0:
            glofas_bonus = 0.25
            flags.append("glofas_high_surge")
            reason_codes.append("river_surge_forecast")
        elif glofas_peak_ratio >= 2.0:
            glofas_bonus = 0.15
            flags.append("glofas_elevated")
            reason_codes.append("river_surge_forecast")
    f_val = _clamp(f_rain + glofas_bonus, 0.0, 1.0)
    if f_rain >= 0.60:
        reason_codes.append("heavy_forecast")

    # 6. D (Bang Lang Dam downstream risk)
    d_val = _clamp(dam_signal, 0.0, 1.0)
    if dam_spillway_active:
        flags.append("dam_spillway_active")
        reason_codes.append("dam_spillway")
    elif d_val >= 0.45:
        reason_codes.append("dam_high_flow")

    # 7. C (Verified external signals, default 0)
    c_val = _clamp(max(0, community_reports_60m) / 5.0, 0.0, 1.0)
    if c_val >= 0.60:
        reason_codes.append("community_reports")

    # 8. Diagnostic Multi-Signal Score (0..100, half-up 1 decimal — ranking tie-breaker)
    raw = (
        0.50 * w_val
        + 0.18 * r_val
        + 0.08 * a_val
        + 0.10 * f_val
        + 0.08 * d_val
        + 0.06 * c_val
    )
    score = _clamp(_round_half_up(100.0 * raw, 1), 0.0, 100.0)
    if score < 20.0:
        score_level = 1
    elif score < 40.0:
        score_level = 2
    elif score < 60.0:
        score_level = 3
    elif score < 80.0:
        score_level = 4
    else:
        score_level = 5

    # 9. Non-Water Early Warning (Proactive Gate up to Lv 4 — Lv 5 strictly reserved for confirmed overflow)
    early_warning_level = 1
    urban_pluvial_triggered = False
    flash_early_triggered = False
    dam_early_triggered = False

    if dam_spillway_active:
        dam_early_triggered = True
        if water_stage_level >= 2 or dam_inflow_daily_mcm >= 90.0:
            early_warning_level = max(early_warning_level, 4)
            flags.append("dam_critical_compound_lv4")
        else:
            early_warning_level = max(early_warning_level, 3)
            flags.append("dam_spillway_floor_lv3")
    elif d_val >= 0.45:
        dam_early_triggered = True
        early_warning_level = max(early_warning_level, 2)
        flags.append("dam_elevated_watch")

    extreme_rain = (rain_1h_mm >= 75.0) or (rain_24h_mm >= 200.0) or (rain_72h_mm >= 300.0)

    if is_urban_basin:
        if extreme_rain and api_7d_mm >= 120.0 and (rain_1h_mm >= 25.0 or forecast_6h_mm >= 30.0):
            urban_pluvial_triggered = True
            early_warning_level = max(early_warning_level, 4)
            flags.append("extreme_urban_pluvial_lv4")
            reason_codes.append("urban_flood_risk")
        else:
            urban_rain = (rain_1h_mm >= 45.0) or (rain_24h_mm >= 140.0) or (rain_72h_mm >= 240.0)
            urban_confirm = (api_7d_mm >= 90.0) or (forecast_6h_mm >= 30.0) or (rain_1h_mm >= 55.0)
            if urban_rain and urban_confirm:
                urban_pluvial_triggered = True
                early_warning_level = max(early_warning_level, 3)
                flags.append("urban_pluvial_override")
                reason_codes.append("urban_flood_risk")

    if is_flash_flood:
        if extreme_rain and api_7d_mm >= 120.0 and (rain_1h_mm >= 30.0 or forecast_6h_mm >= 25.0):
            flash_early_triggered = True
            early_warning_level = max(early_warning_level, 4)
            flags.append("extreme_flash_flood_lv4")
            reason_codes.append("flash_flood_risk")
        elif (r_val >= 0.65 and (api_7d_mm >= 90.0 or f_val >= 0.50 or c_val >= 0.60)) or r_val >= 0.85:
            flash_early_triggered = True
            early_warning_level = max(early_warning_level, 3)
            flags.append("flash_flood_early_warning")
            reason_codes.append("flash_flood_risk")
        elif r_val >= 0.65 or c_val >= 0.60 or (api_7d_mm >= 126.0 and r_val >= 0.45):
            flash_early_triggered = True
            early_warning_level = max(early_warning_level, 2)
            flags.append("flash_flood_watch")
            reason_codes.append("flash_flood_risk")

    # Hard cap: non-water early warning can reach Lv 4 (proactive ready-to-evacuate), NEVER Lv 5
    early_warning_level = min(early_warning_level, 4)

    # 10. Final Level & Transparent Alert Basis
    level = max(water_stage_level, agency_overflow_level, early_warning_level)

    if agency_overflow_level >= 5 and water_stage_level < 5:
        alert_basis = "agency_overflow"
    elif level > water_stage_level and level == early_warning_level:
        alert_basis = "rain_dam_early_warning"
        flags.append("early_warning_non_water")
    elif water_stage_level >= 2:
        alert_basis = "water_stage"
    else:
        alert_basis = "monitoring"

    # 11. Flood Mechanism & Data Confidence
    if dam_spillway_active or dam_early_triggered:
        flood_mechanism = "dam_release"
    elif urban_pluvial_triggered and water_stage_level < 3:
        flood_mechanism = "urban_pluvial"
    elif flash_early_triggered and water_stage_level < 3:
        flood_mechanism = "flash_flood"
    elif water_stage_level >= 2 or agency_overflow_level >= 5:
        flood_mechanism = "riverine_overflow"
    else:
        flood_mechanism = "monitoring"

    if stale or (not has_water_gauge and rain_sensor_gap):
        confidence = "low"
    elif datum_unverified or rain_sensor_gap or not has_water_gauge or (crit is None and situation_level is None):
        confidence = "medium"
    else:
        confidence = "high"

    # 12. Push Eligibility
    has_primary_signal = (
        water_stage_level >= 2
        or agency_overflow_level >= 5
        or dam_spillway_active
        or d_val >= 0.45
        or urban_pluvial_triggered
        or c_val >= 0.60
        or (
            flash_early_triggered
            and (
                early_warning_level >= 4
                or (not has_water_gauge and r_val >= 0.65 and (api_7d_mm >= 90.0 or f_val >= 0.50))
                or r_val >= 0.85
            )
        )
    )
    should_push = (level >= 2) and has_primary_signal

    meta = LEVEL_META[level]
    return {
        "formula_version": FORMULA_VERSION,
        "score": score,
        "score_level": score_level,
        "water_stage_level": water_stage_level,
        "early_warning_level": early_warning_level,
        "floor_level": agency_overflow_level,
        "flash_bonus": 1 if flash_early_triggered else 0,
        "level": level,
        "alert_basis": alert_basis,
        "water_trend": water_trend,
        "time_to_bank_h": time_to_bank_h,
        "label_th": meta["label_th"],
        "color": meta["color"],
        "action_th": meta["action_th"],
        "should_push": should_push,
        "has_primary_signal": has_primary_signal,
        "flood_mechanism": flood_mechanism,
        "confidence": confidence,
        "lead_time_hours": lead_time_hours if (dam_spillway_active or d_val >= 0.45) else None,
        "reason_codes": list(dict.fromkeys(reason_codes)),
        "signals": {
            "W": round(w_val, 4),
            "R": round(r_val, 4),
            "A": round(a_val, 4),
            "F": round(f_val, 4),
            "D": round(d_val, 4),
            "C": round(c_val, 4),
            "dH_m": dh,
        },
        "flags": flags,
    }


def evaluate_terrain_exposure_level(
    basin_level: int,
    exposure_zone: str,
    *,
    overflow_depth_m: float = 0.0,
    rel_height_m: float | None = None,
) -> int:
    """Layer 2 Unified Basin Hazard × Terrain Exposure Matrix (100% Parity with Dart AlertProvider).

    Zone A (Lowland / Backswamp / Valley Floor): tracks Basin Hazard 1:1 (1->1, 2->2, 3->3, 4->4, 5->5).
    Zone B (Floodplain Fringe): lags 1 tier behind Basin Hazard (1->1, 2->1, 3->2, 4->3, 5->4;
           escalates to 5 only if confirmed overflow_depth_m >= rel_height_m).
    Zone C (High Ground / Hills — Option ก): always 1 (safe from river overflow; UI shows advisory note at Lv 3-5).
    """
    lv = max(1, min(5, int(basin_level)))
    zone = (exposure_zone or "A").strip().upper()
    if zone == "C":
        return 1
    if zone == "B":
        if lv <= 2:
            return 1
        if lv == 3:
            return 2
        if lv == 4:
            return 3
        if rel_height_m is not None and overflow_depth_m > 0 and overflow_depth_m >= rel_height_m:
            return 5
        return 4
    return lv


# ── Water Station Normalization + Multi-Source Enrichment ───────────────────

def _glofas_ratio_for_amphoe(amphoe: str, glofas_flood: list[dict] | None) -> float | None:
    if not glofas_flood:
        return None
    cp_id = GLOFAS_AMPHOE_CHECKPOINT.get(amphoe)
    if not cp_id:
        return None
    for cp in glofas_flood:
        if cp.get("id") == cp_id:
            return _to_float(cp.get("peak_vs_mean_ratio"))
    return None


def normalize(
    rows: list[dict],
    registry: dict,
    now: datetime | None = None,
    rain_gauges: list[dict] | None = None,
    amphoe_rain: dict[str, dict] | None = None,
    weather_by_amphoe: dict[str, dict] | None = None,
    banglang_dam: dict | None = None,
    glofas_flood: list[dict] | None = None,
    rain_degraded: bool = False,
    community_reports_by_amphoe: dict[str, int] | None = None,
) -> tuple[list[dict], dict]:
    """Normalize ThaiWater waterlevel rows, apply registry fallback, and score with Formula v5."""
    now_ict = _ict(now or datetime.now(ICT))
    out: list[dict] = []
    seen_codes: set[str] = set()
    stats = {
        "stale": 0,
        "no_situation": 0,
        "no_bank": 0,
        "unknown_registry": 0,
        "bank_from_registry": 0,
        "storage_anomaly": 0,
        "duplicates_skipped": 0,
    }

    for r in rows:
        st = r.get("station") or {}
        geo = r.get("geocode") or {}
        if str(geo.get("province_code", PROVINCE_CODE)) != PROVINCE_CODE:
            continue

        oc = str(st.get("tele_station_oldcode") or "").strip()
        if oc and oc in seen_codes:
            stats["duplicates_skipped"] += 1
            continue
        if oc:
            seen_codes.add(oc)

        reg = registry.get(oc)
        if reg is None:
            stats["unknown_registry"] += 1
        reg_dict = reg or {}

        obs_str = r.get("waterlevel_datetime")
        obs_at = None
        if isinstance(obs_str, str) and obs_str.strip():
            for fmt in ("%Y-%m-%d %H:%M", "%Y-%m-%d %H:%M:%S"):
                try:
                    obs_at = _ict(datetime.strptime(obs_str.strip(), fmt))
                    break
                except ValueError:
                    continue
        age_min = round((now_ict - obs_at).total_seconds() / 60.0, 1) if obs_at else None
        stale = (age_min is None) or (age_min > MAX_STALE_MINUTES) or (age_min < -15.0)

        # Bank level with strict registry fallback (M-1 fix)
        api_bank = _to_float(st.get("left_bank")) or _to_float(st.get("right_bank")) or _to_float(st.get("min_bank"))
        bank = api_bank if (api_bank is not None and api_bank > 0) else None
        bank_source = "api"
        if bank is None:
            reg_bank = _to_float(reg_dict.get("left_bank_m"))
            if reg_bank is not None and reg_bank > 0:
                bank = reg_bank
                bank_source = "registry_fallback"
                stats["bank_from_registry"] += 1
            else:
                bank_source = "none"

        watch_m = _to_float(reg_dict.get("watch_m"))
        critical_m = _to_float(reg_dict.get("critical_m")) or bank

        sit_raw = _to_int(r.get("situation_level"))
        situation = sit_raw if (sit_raw is not None and 1 <= sit_raw <= 5) else None

        storage = _to_float(r.get("storage_percent"))
        storage_anomaly = False
        if storage is not None and (storage < 0 or storage > 200):
            storage_anomaly = True
            storage = None
            stats["storage_anomaly"] += 1

        if stale:
            stats["stale"] += 1
        if situation is None:
            stats["no_situation"] += 1
        if bank is None:
            stats["no_bank"] += 1

        lvl = _to_float(r.get("waterlevel_msl"))
        prev_lvl = _to_float(r.get("waterlevel_msl_previous"))
        lat = _to_float(st.get("tele_station_lat"))
        lon = _to_float(st.get("tele_station_long"))
        amphoe = _th(geo.get("amphoe_name")) or str(reg_dict.get("amphoe") or "")

        wx_amp = (weather_by_amphoe or {}).get(amphoe) or {}

        # Match nearest fresh rain gauge + sensor-gap fallback (research §7: never treat missing sensor as 0)
        r1_mm, r24_mm, nearest_rain_name = 0.0, 0.0, None
        rain_sensor_gap = False
        if rain_gauges and lat is not None and lon is not None:
            fresh_gauges = [g for g in rain_gauges if not g["stale"]]
            pool = fresh_gauges if fresh_gauges else rain_gauges
            if pool:
                nearest = min(pool, key=lambda g: _haversine_km(lat, lon, g["lat"], g["lon"]))
                dist_km = _haversine_km(lat, lon, nearest["lat"], nearest["lon"])
                if dist_km <= 25.0:
                    r1_mm = nearest["rain_1h_mm"] or 0.0
                    r24_mm = nearest["rain_24h_mm"] or 0.0
                    nearest_rain_name = f"{nearest['name']} ({dist_km:.1f} กม.)"
        if rain_degraded:
            rain_sensor_gap = True
            if amphoe_rain and amphoe in amphoe_rain:
                ar = amphoe_rain[amphoe]
                r1_mm = max(r1_mm, ar.get("max_rain_1h_mm", 0.0))
                r24_mm = max(r24_mm, ar.get("max_rain_24h_mm", 0.0))
            r24_mm = max(r24_mm, _to_float(wx_amp.get("past_24h_mm")) or 0.0)
        elif amphoe_rain and amphoe in amphoe_rain:
            ar = amphoe_rain[amphoe]
            if ar.get("stale", False) or ar.get("fresh_gauge_count", 0) == 0:
                rain_sensor_gap = True
                r24_mm = max(r24_mm, _to_float(wx_amp.get("past_24h_mm")) or 0.0)
            else:
                r1_mm = max(r1_mm, ar.get("max_rain_1h_mm", 0.0))
                r24_mm = max(r24_mm, ar.get("max_rain_24h_mm", 0.0))
        elif amphoe_rain is not None and len(amphoe_rain) > 0:
            # Amphoe missing completely from rain feed -> sensor gap fallback
            rain_sensor_gap = True
            r24_mm = max(r24_mm, _to_float(wx_amp.get("past_24h_mm")) or 0.0)

        rain_72h = max(r24_mm, _to_float(wx_amp.get("observed_rain_72h_mm")) or 0.0)
        api_7d = _to_float(wx_amp.get("api_7d_mm"))
        if api_7d is None:
            api_7d = r24_mm
        forecast_6h = _to_float(wx_amp.get("forecast_6h_mm")) or 0.0
        forecast_24h = _to_float(wx_amp.get("forecast_24h_mm")) or 0.0
        forecast_72h = _to_float(wx_amp.get("forecast_72h_mm")) or 0.0
        glofas_ratio = _glofas_ratio_for_amphoe(amphoe, glofas_flood)

        dam_sig, dam_spill, lead_time, dam_inflow = compute_dam_signal(banglang_dam, amphoe, now=now_ict)
        is_flash = (reg_dict.get("risk_zone") == "flash") or (amphoe in FLASH_FLOOD_AMPHOES)
        is_urban = amphoe in URBAN_BASIN_AMPHOES
        datum_unverified = bool(reg_dict.get("datum_unverified", False))

        # Clean real station name & agency early so cadence / delta_hours is known for dH/dt
        api_name = _th(st.get("tele_station_name")).strip()
        reg_display = str(reg_dict.get("display_name") or "").strip()
        clean_name = api_name or reg_display or oc
        agency_short = _th((r.get("agency") or {}).get("agency_shortname")) or str(reg_dict.get("agency") or "")
        update_interval_min = infer_update_interval_minutes(agency_short)
        prev_obs_at = _parse_ict_datetime(r.get("waterlevel_datetime_previous") or r.get("previous_observed_at"))
        if obs_at is not None and prev_obs_at is not None and obs_at > prev_obs_at:
            delta_hours = _clamp((obs_at - prev_obs_at).total_seconds() / 3600.0, 1.0 / 6.0, 6.0)
        else:
            delta_hours = _clamp(update_interval_min / 60.0, 1.0 / 6.0, 6.0)

        assessment = compute_alert_v5(
            level_msl=lvl,
            previous_msl=prev_lvl,
            bank_m=bank,
            watch_m=watch_m,
            critical_m=critical_m,
            situation_level=situation,
            stale=stale,
            datum_unverified=datum_unverified,
            delta_hours=delta_hours,
            rain_1h_mm=r1_mm,
            rain_24h_mm=r24_mm,
            rain_72h_mm=rain_72h,
            api_7d_mm=api_7d,
            forecast_6h_mm=forecast_6h,
            forecast_24h_mm=forecast_24h,
            forecast_72h_mm=forecast_72h,
            glofas_peak_ratio=glofas_ratio,
            dam_signal=dam_sig,
            dam_spillway_active=dam_spill,
            dam_inflow_daily_mcm=dam_inflow,
            community_reports_60m=(community_reports_by_amphoe or {}).get(amphoe, 0),
            is_flash_flood=is_flash,
            is_urban_basin=is_urban,
            has_water_gauge=True,
            rain_sensor_gap=rain_sensor_gap,
            lead_time_hours=lead_time,
        )

        tele_station_id = _to_int(st.get("id"))
        station_type = str(r.get("station_type") or "tele_waterlevel").strip() or "tele_waterlevel"

        eff_crit = critical_m if (critical_m is not None and critical_m > 0) else bank
        eff_watch = (
            watch_m
            if (watch_m is not None and eff_crit is not None and 0 < watch_m < eff_crit)
            else ((eff_crit - 1.5) if eff_crit is not None else None)
        )
        mid_m = round((eff_watch + eff_crit) / 2.0, 3) if (eff_watch is not None and eff_crit is not None) else None
        high_m = round((mid_m + eff_crit) / 2.0, 3) if (mid_m is not None and eff_crit is not None) else None

        rec = {
            "id": r.get("id"),
            "tele_station_id": tele_station_id,
            "station_type": station_type,
            "oldcode": oc,
            "name": clean_name,
            "short_name": str(reg_dict.get("short_name_th") or clean_name).strip(),
            "name_en": str(reg_dict.get("name_en") or "").strip(),
            "name_zh": str(reg_dict.get("name_zh") or "").strip(),
            "name_ms": str(reg_dict.get("name_ms") or "").strip(),
            "river": _th(r.get("river_name")) or str(reg_dict.get("river") or ""),
            "amphoe": amphoe,
            "tumbon": _th(geo.get("tumbon_name")) or str(reg_dict.get("tumbon") or ""),
            "lat": lat,
            "lon": lon,
            "level_msl": lvl,
            "previous_msl": prev_lvl,
            "bank_m": bank,
            "watch_m": watch_m,
            "mid_m": mid_m,
            "high_m": high_m,
            "critical_m": critical_m,
            "bank_source": bank_source,
            "datum_unverified": datum_unverified,
            "remaining_to_bank_m": (
                round(bank - lvl, 3)
                if (bank is not None and lvl is not None and not datum_unverified)
                else None
            ),
            "situation_level": situation,
            "storage_percent": storage,
            "storage_anomaly": storage_anomaly,
            "observed_at": obs_str,
            "age_minutes": age_min,
            "update_interval_minutes": update_interval_min,
            "delta_hours": round(delta_hours, 4),
            "agency": agency_short,
            "risk_zone": reg_dict.get("risk_zone", "unknown"),
            "is_flash_flood": is_flash,
            "registry_known": reg is not None,
            "stale": stale,
            "situation_missing": situation is None,
            "bank_missing": bank is None,
            "rain_1h_mm": round(r1_mm, 2),
            "rain_24h_mm": round(r24_mm, 2),
            "rain_72h_mm": round(rain_72h, 2),
            "api_7d_mm": round(api_7d, 2),
            "rain_sensor_gap": rain_sensor_gap,
            "nearest_rain_gauge": nearest_rain_name,
            "forecast_6h_mm": round(forecast_6h, 2),
            "forecast_24h_mm": round(forecast_24h, 2),
            "forecast_72h_mm": round(forecast_72h, 2),
            "assessment": assessment,
        }
        out.append(rec)
    return out, stats


def _select_watch_villages(
    amphoe_name: str,
    amp_stations: list[dict],
    villages: list[dict] | None,
    limit: int = 6,
) -> list[dict]:
    """Identify lowest-lying / most flood-vulnerable villages & tambons in an amphoe (Copernicus DEM vs river)."""
    if not villages:
        return []
    amp_villages = [
        v for v in villages
        if v.get("amphoe_th") == amphoe_name and _to_float(v.get("elevation_msl")) is not None
    ]
    if not amp_villages:
        return []

    # Reference river water level: governing verified banked station with smallest remaining_to_bank_m
    banked = [
        s for s in amp_stations
        if (
            s.get("level_msl") is not None
            and s.get("bank_m") is not None
            and (s.get("bank_m") or 0) > 0
            and not s.get("datum_unverified", False)
        )
    ]
    ref_water = None
    if banked:
        banked.sort(key=lambda s: s.get("remaining_to_bank_m") if s.get("remaining_to_bank_m") is not None else 999.0)
        ref_water = _to_float(banked[0].get("level_msl"))

    zone_rank = {"A": 0, "B": 1, "C": 2}
    scored: list[tuple[int, float, dict]] = []
    for v in amp_villages:
        elev = _to_float(v.get("elevation_msl"))
        if elev is None:
            continue
        zone = str(v.get("exposure_zone") or "A").strip().upper()
        margin = round(elev - ref_water, 1) if ref_water is not None else None
        key = margin if margin is not None else elev
        scored.append((zone_rank.get(zone, 1), key, {
            "name_th": str(v.get("name_th") or "").strip(),
            "name_en": str(v.get("name_en") or "").strip(),
            "moo": _to_int(v.get("moo")) or 0,
            "tumbon_th": str(v.get("tumbon_th") or "").strip(),
            "elevation_msl": round(elev, 1),
            "exposure_zone": zone,
            "margin_m": margin,
        }))

    scored.sort(key=lambda x: (x[0], x[1], x[2]["tumbon_th"], x[2]["name_th"]))
    return [item for _, _, item in scored[:limit]]


def build_amphoe_summaries(
    amphoes_reg: dict,
    stations: list[dict],
    amphoe_rain: dict[str, dict],
    weather_by_amphoe: dict[str, dict],
    banglang_dam: dict | None,
    glofas_flood: list[dict] | None = None,
    community_reports_by_amphoe: dict[str, int] | None = None,
    villages: list[dict] | None = None,
    now: datetime | None = None,
) -> list[dict]:
    """Produce unified Early Warning assessments for ALL 8 Yala amphoes (including Kabang)."""
    summaries: list[dict] = []
    for amp_name, meta in amphoes_reg.items():
        amp_stations = [s for s in stations if s["amphoe"] == amp_name]
        wx_info = weather_by_amphoe.get(amp_name) or {
            "past_24h_mm": 0.0,
            "observed_rain_72h_mm": 0.0,
            "api_7d_mm": 0.0,
            "forecast_6h_mm": 0.0,
            "forecast_24h_mm": 0.0,
            "forecast_72h_mm": 0.0,
            "max_prob_24h_pct": 0,
            "hourly_next_24h": [],
            "daily_3d": [],
            "is_cached_fallback": False,
        }
        rain_raw_info = amphoe_rain.get(amp_name)
        rain_sensor_gap = (
            rain_raw_info is None
            or rain_raw_info.get("stale", False)
            or rain_raw_info.get("fresh_gauge_count", 0) == 0
        )
        rain_info = rain_raw_info or {
            "gauge_count": 0,
            "fresh_gauge_count": 0,
            "max_rain_1h_mm": 0.0,
            "avg_rain_1h_mm": 0.0,
            "max_rain_24h_mm": _to_float(wx_info.get("past_24h_mm")) or 0.0,
            "avg_rain_24h_mm": _to_float(wx_info.get("past_24h_mm")) or 0.0,
            "stale": True,
            "latest_observed_at": None,
            "is_cached_fallback": False,
        }
        effective_r24 = max(
            rain_info.get("max_rain_24h_mm", 0.0),
            (_to_float(wx_info.get("past_24h_mm")) or 0.0) if rain_sensor_gap else 0.0,
        )
        effective_r72 = max(effective_r24, _to_float(wx_info.get("observed_rain_72h_mm")) or 0.0)
        api_7d = _to_float(wx_info.get("api_7d_mm"))
        if api_7d is None:
            api_7d = effective_r24
        glofas_ratio = _glofas_ratio_for_amphoe(amp_name, glofas_flood)
        dam_sig, dam_spill, lead_time, dam_inflow = compute_dam_signal(banglang_dam, amp_name, now=now)

        fresh_usable = [
            s for s in amp_stations
            if not s.get("stale", False) and s.get("level_msl") is not None
        ]
        if amp_stations:
            # Prefer fresh usable stations as governing station so stale/null gauges never override live telemetry
            candidate_pool = fresh_usable if fresh_usable else amp_stations
            worst = max(candidate_pool, key=lambda s: (s["assessment"]["level"], s["assessment"]["score"]))
            assessment = worst["assessment"]
            gov_station = worst["oldcode"]
        else:
            # Amphoe with 0 water gauges (e.g., อ.กาบัง) — evaluated via real-time rain + API_7d + Open-Meteo forecast!
            assessment = compute_alert_v5(
                level_msl=None,
                previous_msl=None,
                bank_m=None,
                situation_level=None,
                stale=False,
                rain_1h_mm=rain_info["max_rain_1h_mm"],
                rain_24h_mm=effective_r24,
                rain_72h_mm=effective_r72,
                api_7d_mm=api_7d,
                forecast_6h_mm=_to_float(wx_info.get("forecast_6h_mm")) or 0.0,
                forecast_24h_mm=_to_float(wx_info.get("forecast_24h_mm")) or 0.0,
                forecast_72h_mm=_to_float(wx_info.get("forecast_72h_mm")) or 0.0,
                glofas_peak_ratio=glofas_ratio,
                dam_signal=dam_sig,
                dam_spillway_active=dam_spill,
                dam_inflow_daily_mcm=dam_inflow,
                community_reports_60m=(community_reports_by_amphoe or {}).get(amp_name, 0),
                is_flash_flood=bool(meta.get("is_flash_flood", False)),
                is_urban_basin=(amp_name in URBAN_BASIN_AMPHOES),
                has_water_gauge=False,
                rain_sensor_gap=rain_sensor_gap,
                lead_time_hours=lead_time,
            )
            gov_station = None

        watch_areas = _select_watch_villages(amp_name, amp_stations, villages)
        summaries.append({
            "amphoe": amp_name,
            "name_en": meta.get("name_en"),
            "lat": meta.get("lat"),
            "lon": meta.get("lon"),
            "basin": meta.get("basin"),
            "risk_zone": meta.get("risk_zone"),
            "is_flash_flood": bool(meta.get("is_flash_flood", False)),
            "banglang_downstream": bool(meta.get("banglang_downstream", False)),
            "banglang_lead_time_hours": meta.get("banglang_lead_time_hours"),
            "risk_villages_10yr": meta.get("risk_villages_10yr"),
            "water_station_count": len(amp_stations),
            "fresh_water_station_count": len(fresh_usable),
            "governing_station": gov_station,
            "watch_areas": watch_areas,
            "rain": rain_info,
            "weather_forecast": wx_info,
            "assessment": assessment,
            "note": meta.get("note"),
        })

    summaries.sort(key=lambda a: (-a["assessment"]["level"], -a["assessment"]["score"], a["amphoe"]))
    return summaries


def validate(stations: list[dict], stats: dict) -> None:
    """Fail-closed validation gates — any province-wide critical violation raises ValidationError."""
    if not stations:
        raise ValidationError("ไม่มีสถานีวัดระดับน้ำให้เขียน (fail-closed)")
    usable_count = 0
    for s in stations:
        if not s.get("name"):
            raise ValidationError(f"สถานี {s.get('oldcode')} ไม่มีชื่อ")
        lat, lon = s.get("lat"), s.get("lon")
        if not isinstance(lat, (int, float)) or not isinstance(lon, (int, float)):
            raise ValidationError(f"สถานี {s['name']} พิกัดไม่ถูกต้อง")
        if not (YALA_BBOX[0] <= lat <= YALA_BBOX[1] and YALA_BBOX[2] <= lon <= YALA_BBOX[3]):
            raise ValidationError(f"พิกัดสถานี {s['name']} นอกขอบเขตยะลา ({lat},{lon})")
        if s["level_msl"] is None:
            s["unusable_sensor"] = True
        elif not s["stale"]:
            usable_count += 1
    if stats.get("stale", 0) == len(stations) or usable_count == 0:
        raise ValidationError(
            f"ทุกสถานีเก่าเกิน {MAX_STALE_MINUTES} นาทีหรือไม่มีค่าระดับน้ำที่ใช้งานได้ — ต้นทางอาจล่ม (fail-closed)"
        )


def build_snapshot(
    stations: list[dict],
    contacts: dict,
    shelters: dict,
    *,
    amphoes: list[dict] | None = None,
    rain_gauges: list[dict] | None = None,
    banglang_dam: dict | None = None,
    glofas_flood: list[dict] | None = None,
    source_health: dict | None = None,
    degraded_sources: list[str] | None = None,
) -> dict:
    """Build deterministic snapshot body (excludes generated_at & content_hash)."""
    # Strip volatile age_minutes from deterministic body hash? Keep exact observed_at for determinism
    # Note: age_minutes depends on `now`, which is fixed in deterministic tests and reflects run time.
    return {
        "schema_version": SCHEMA_VERSION,
        "formula_version": FORMULA_VERSION,
        "province": {"code": PROVINCE_CODE, "name": "ยะลา", "name_en": "Yala"},
        "sources": {
            "thaiwater_waterlevel": WATERLEVEL_URL,
            "thaiwater_waterlevel_graph": WATERLEVEL_GRAPH_URL,
            "thaiwater_rain_24h": RAIN_URL,
            "thaiwater_dam": DAM_URL,
            "open_meteo_weather": OPEN_METEO_WEATHER_URL,
            "open_meteo_flood": OPEN_METEO_FLOOD_URL,
            "refresh_interval_hint_minutes": 10,
        },
        "source_health": source_health or {},
        "degraded_sources": sorted(degraded_sources or []),
        "banglang_dam": banglang_dam,
        "glofas_flood": glofas_flood or [],
        "amphoes": amphoes or [],
        "stations": sorted(stations, key=lambda s: (s["amphoe"], s["oldcode"] or s["name"])),
        "rain_gauges_summary": {
            "total": len(rain_gauges or []),
            "fresh": sum(1 for g in (rain_gauges or []) if not g.get("stale")),
            "top_rain_24h": sorted(
                [g for g in (rain_gauges or []) if (g.get("rain_24h_mm") or 0) > 0],
                key=lambda g: -(g.get("rain_24h_mm") or 0),
            )[:15],
        },
        "shelters": shelters.get("items", []),
        "shelters_status": shelters.get("status"),
        "shelters_notice_th": shelters.get("notice_th"),
        "contacts": contacts,
    }


def _strip_volatile_for_hash(obj: Any) -> Any:
    """Strip runtime-volatile fields (age_minutes, latency_ms, cache_age_minutes) so identical telemetry hashes identically across runs."""
    if isinstance(obj, dict):
        return {
            k: _strip_volatile_for_hash(v)
            for k, v in obj.items()
            if k not in ("age_minutes", "latency_ms", "cache_age_minutes", "generated_at", "content_hash")
        }
    if isinstance(obj, list):
        return [_strip_volatile_for_hash(v) for v in obj]
    return obj


def content_hash(body: dict) -> str:
    stable = _strip_volatile_for_hash(body)
    canon = json.dumps(stable, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(canon.encode("utf-8")).hexdigest()


def _send_ops_signal(
    *,
    ok: bool,
    summary: str,
    heartbeat_url: str | None = None,
    alert_webhook_url: str | None = None,
) -> bool:
    """Best-effort, non-fatal HTTPS ops dead-man's-switch heartbeat or fail-closed alert webhook."""
    hb = (heartbeat_url if heartbeat_url is not None else os.environ.get("OPS_HEARTBEAT_URL", "")).strip()
    wh = (alert_webhook_url if alert_webhook_url is not None else os.environ.get("OPS_ALERT_WEBHOOK_URL", "")).strip()
    if ok:
        if not hb.startswith("https://"):
            return False
        try:
            requests.get(hb, headers={"User-Agent": USER_AGENT}, timeout=8)
            return True
        except Exception:
            return False

    # Failure path: isolate heartbeat /fail and alert webhook so a timeout in one never blocks the other
    sent = False
    if hb.startswith("https://"):
        try:
            fail_url = hb.rstrip("/") + "/fail"
            requests.post(fail_url, data=summary.encode("utf-8"), headers={"User-Agent": USER_AGENT}, timeout=8)
            sent = True
        except Exception:
            pass
    if wh.startswith("https://"):
        try:
            requests.post(
                wh,
                json={"text": f"[Yala Flood Alert] {summary}", "content": f"[Yala Flood Alert] {summary}"},
                headers={"User-Agent": USER_AGENT, "Content-Type": "application/json"},
                timeout=8,
            )
            sent = True
        except Exception:
            pass
    return sent


def _send_ops_degraded_alert(
    *,
    summary: str,
    alert_webhook_url: str | None = None,
) -> bool:
    """Best-effort, non-fatal HTTPS ops warning when Tier A-Secondary exceeds carry-forward cap."""
    wh = (alert_webhook_url if alert_webhook_url is not None else os.environ.get("OPS_ALERT_WEBHOOK_URL", "")).strip()
    if not wh.startswith("https://"):
        return False
    try:
        requests.post(
            wh,
            json={
                "text": f"[Yala Flood Alert][DEGRADED] {summary}",
                "content": f"[Yala Flood Alert][DEGRADED] {summary}",
            },
            headers={"User-Agent": USER_AGENT, "Content-Type": "application/json"},
            timeout=8,
        )
        return True
    except Exception:
        return False


def _atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + f".{os.getpid()}.tmp")
    tmp.write_text(text, encoding="utf-8")
    os.replace(tmp, path)


def _load_previous_snapshot(prev_snapshot: str | Path | None = None) -> dict | None:
    """Best-effort load of a prior snapshot for secondary-source carry-forward / 30m weather reuse."""
    path = Path(prev_snapshot) if prev_snapshot else (OUT_DIR / "latest.json")
    if not path.exists():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else None
    except Exception:
        return None


def _trim_weather_for_now(
    wx: dict,
    now_ict: datetime,
    *,
    weather_fetched_at: str | None,
    is_cached_fallback: bool,
) -> dict | None:
    """Trim past hours from cached hourly_next_24h and recompute 6h/24h totals from current ICT hour onward."""
    hourly = wx.get("hourly_next_24h")
    if not isinstance(hourly, list) or not hourly:
        return None
    now_hour_prefix = now_ict.strftime("%Y-%m-%dT%H:00")
    remaining = [
        {
            "time": str(pt["time"]),
            "mm": round(float(pt.get("mm") or 0.0), 2),
            "prob": int(pt.get("prob") or 0),
        }
        for pt in hourly
        if isinstance(pt, dict) and str(pt.get("time") or "") >= now_hour_prefix
    ]
    if not remaining:
        return None
    next_6 = [pt["mm"] for pt in remaining[:6]]
    next_24 = [pt["mm"] for pt in remaining[:24]]
    probs_24 = [pt["prob"] for pt in remaining[:24]]
    trimmed = dict(wx)
    trimmed["hourly_next_24h"] = remaining
    trimmed["forecast_6h_mm"] = round(sum(next_6), 2)
    trimmed["forecast_24h_mm"] = round(sum(next_24), 2)
    trimmed["max_prob_24h_pct"] = max(probs_24) if probs_24 else 0
    trimmed["is_cached_fallback"] = is_cached_fallback
    if weather_fetched_at:
        trimmed["weather_fetched_at"] = weather_fetched_at
    return trimmed


def _resolve_prev_source_timestamp(
    prev_snap: dict,
    source_key: str,
    item_ts_field: str,
    item_container_key: str,
) -> tuple[datetime | None, str | None]:
    """Return the original fetch timestamp for a secondary source (never resetting the clock across cycles)."""
    sh = (prev_snap.get("source_health") or {}).get(source_key) or {}
    raw_ts = sh.get("fetched_at")
    if not raw_ts:
        for amp in (prev_snap.get("amphoes") or []):
            if not isinstance(amp, dict):
                continue
            sub = amp.get(item_container_key) or {}
            if isinstance(sub, dict) and sub.get(item_ts_field):
                raw_ts = sub[item_ts_field]
                break
    if not raw_ts:
        raw_ts = prev_snap.get("generated_at")
    dt = _parse_ict_datetime(raw_ts)
    return dt, (dt.isoformat(timespec="seconds") if dt else None)


def _try_reuse_previous_weather(
    prev_snap: dict | None,
    amphoes_reg: dict,
    now_ict: datetime,
) -> tuple[dict[str, dict] | None, str | None, float | None]:
    """Reuse previous Open-Meteo weather if status=='ok', age <= 30 min, and all 8 amphoes have future hourly data."""
    if not prev_snap:
        return None, None, None
    sh_wx = (prev_snap.get("source_health") or {}).get("open_meteo_weather") or {}
    if sh_wx.get("status") != "ok":
        return None, None, None
    fetched_dt, fetched_str = _resolve_prev_source_timestamp(
        prev_snap, "open_meteo_weather", "weather_fetched_at", "weather_forecast"
    )
    if fetched_dt is None:
        return None, None, None
    age_min = (now_ict - fetched_dt).total_seconds() / 60.0
    if age_min < -5.0 or age_min > WEATHER_REUSE_CACHE_MINUTES:
        return None, None, None

    prev_amphoes = {
        a.get("amphoe"): a
        for a in (prev_snap.get("amphoes") or [])
        if isinstance(a, dict) and a.get("amphoe")
    }
    reused: dict[str, dict] = {}
    for amp_name in amphoes_reg.keys():
        prev_amp = prev_amphoes.get(amp_name)
        if not prev_amp:
            return None, None, None
        wx = prev_amp.get("weather_forecast")
        if not isinstance(wx, dict) or wx.get("is_cached_fallback") is True:
            return None, None, None
        trimmed = _trim_weather_for_now(
            wx,
            now_ict,
            weather_fetched_at=wx.get("weather_fetched_at") or fetched_str,
            is_cached_fallback=False,
        )
        if trimmed is None:
            return None, None, None
        reused[amp_name] = trimmed
    return reused, fetched_str, round(age_min, 1)


def _try_carry_forward_weather(
    prev_snap: dict | None,
    amphoes_reg: dict,
    now_ict: datetime,
) -> tuple[dict[str, dict], str | None, float | None]:
    """Carry forward Open-Meteo hourly forecast when live fetch fails and original fetch age <= 6 hours."""
    if not prev_snap:
        return {}, None, None
    fetched_dt, fetched_str = _resolve_prev_source_timestamp(
        prev_snap, "open_meteo_weather", "weather_fetched_at", "weather_forecast"
    )
    if fetched_dt is None:
        return {}, None, None
    age_min = (now_ict - fetched_dt).total_seconds() / 60.0
    if age_min < -15.0 or age_min > WEATHER_FALLBACK_MAX_AGE_MINUTES:
        return {}, None, None

    prev_amphoes = {
        a.get("amphoe"): a
        for a in (prev_snap.get("amphoes") or [])
        if isinstance(a, dict) and a.get("amphoe")
    }
    carried: dict[str, dict] = {}
    for amp_name in amphoes_reg.keys():
        prev_amp = prev_amphoes.get(amp_name)
        if not prev_amp:
            continue
        wx = prev_amp.get("weather_forecast")
        if not isinstance(wx, dict):
            continue
        trimmed = _trim_weather_for_now(
            wx,
            now_ict,
            weather_fetched_at=wx.get("weather_fetched_at") or fetched_str,
            is_cached_fallback=True,
        )
        if trimmed is not None:
            carried[amp_name] = trimmed
    return carried, fetched_str, round(age_min, 1)


def _try_carry_forward_rain(
    prev_snap: dict | None,
    amphoes_reg: dict,
    now_ict: datetime,
) -> tuple[dict[str, dict], str | None, float | None]:
    """Carry forward ThaiWater per-amphoe rain when live rain_24h fails and original fetch age <= 3 hours."""
    if not prev_snap:
        return {}, None, None
    fetched_dt, fetched_str = _resolve_prev_source_timestamp(
        prev_snap, "thaiwater_rain_24h", "rain_fetched_at", "rain"
    )
    if fetched_dt is None:
        return {}, None, None
    age_min = (now_ict - fetched_dt).total_seconds() / 60.0
    if age_min < -15.0 or age_min > RAIN_FALLBACK_MAX_AGE_MINUTES:
        return {}, None, None

    carried: dict[str, dict] = {}
    for amp in (prev_snap.get("amphoes") or []):
        if not isinstance(amp, dict):
            continue
        amp_name = amp.get("amphoe")
        if amp_name not in amphoes_reg:
            continue
        r = amp.get("rain")
        if not isinstance(r, dict):
            continue
        # Require actual prior rain telemetry (not an empty placeholder from an earlier outage)
        if (r.get("gauge_count") or 0) <= 0 and not r.get("latest_observed_at"):
            continue
        rec = dict(r)
        rec["is_cached_fallback"] = True
        if fetched_str and not rec.get("rain_fetched_at"):
            rec["rain_fetched_at"] = fetched_str
        carried[amp_name] = rec
    return carried, fetched_str, round(age_min, 1)


def _try_carry_forward_dam(
    prev_snap: dict | None,
    now_ict: datetime,
) -> tuple[dict | None, str | None, float | None]:
    """Carry forward Bang Lang Dam telemetry (incl. spillway_active) when live fetch fails and fetch age <= 3 hours."""
    if not prev_snap:
        return None, None, None
    prev_dam = prev_snap.get("banglang_dam")
    if not isinstance(prev_dam, dict) or prev_dam.get("storage_percent") is None:
        return None, None, None

    sh = (prev_snap.get("source_health") or {}).get("thaiwater_dam") or {}
    raw_ts = sh.get("fetched_at") or prev_dam.get("dam_fetched_at") or prev_snap.get("generated_at")
    fetched_dt = _parse_ict_datetime(raw_ts) if raw_ts else None
    if fetched_dt is None:
        return None, None, None

    age_min = (now_ict - fetched_dt).total_seconds() / 60.0
    fetched_str = fetched_dt.isoformat(timespec="seconds")
    if age_min < -15.0 or age_min > DAM_FALLBACK_MAX_AGE_MINUTES:
        return None, fetched_str, round(age_min, 1)

    rec = dict(prev_dam)
    rec["is_cached_fallback"] = True
    rec["dam_fetched_at"] = fetched_str
    rec["stale"] = is_dam_stale(rec, now=now_ict)
    return rec, fetched_str, round(age_min, 1)


def run_pipeline(
    sync_mobile_asset: bool = False,
    now: datetime | None = None,
    skip_ok_heartbeat: bool = False,
    prev_snapshot: str | Path | None = None,
    force_weather: bool = False,
) -> tuple[int, dict | None]:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    now_ict = _ict(now or datetime.now(ICT))
    degraded: list[str] = []
    source_health: dict[str, dict] = {}
    prev_snap = _load_previous_snapshot(prev_snapshot)

    try:
        registry_st, amphoes_reg, contacts, shelters = load_registry()

        # 1. Primary: ThaiWater Waterlevel (Fail-Closed)
        t0 = time.monotonic()
        water_rows = fetch_raw()
        source_health["thaiwater_waterlevel"] = {
            "status": "ok",
            "tier": "A",
            "count": len(water_rows),
            "latency_ms": round((time.monotonic() - t0) * 1000),
        }

        # Pre-check 30m Open-Meteo reuse cache (pure local check) before parallel secondary fetches
        reused_wx: dict[str, dict] | None = None
        reused_ts: str | None = None
        reused_age: float | None = None
        if not force_weather:
            reused_wx, reused_ts, reused_age = _try_reuse_previous_weather(
                prev_snap, amphoes_reg, now_ict
            )

        # Fetch independent secondary sources concurrently while preserving deterministic post-processing order
        def _timed_call(fn, *call_args, **call_kwargs) -> tuple[Any, Exception | None, int]:
            t_start = time.monotonic()
            try:
                val = fn(*call_args, **call_kwargs)
                return val, None, round((time.monotonic() - t_start) * 1000)
            except Exception as exc:
                return None, exc, round((time.monotonic() - t_start) * 1000)

        sec_results: dict[str, tuple[Any, Exception | None, int]] = {}
        with ThreadPoolExecutor(max_workers=4) as pool:
            futs = {
                pool.submit(_timed_call, fetch_rain_raw): "rain",
                pool.submit(_timed_call, fetch_banglang_dam): "dam",
                pool.submit(_timed_call, fetch_glofas_flood): "glofas",
            }
            if reused_wx is None:
                futs[pool.submit(_timed_call, fetch_open_meteo_weather, amphoes_reg, now=now_ict)] = "weather"
            for fut in as_completed(futs):
                sec_results[futs[fut]] = fut.result()

        # 2. Secondary (High): ThaiWater Real-Time Rain (87 gauges) + <=3h carry-forward fallback
        rain_gauges: list[dict] = []
        amphoe_rain: dict[str, dict] = {}
        rain_rows_val, rain_err, rain_latency_ms = sec_results["rain"]
        if rain_err is None:
            try:
                rain_gauges, amphoe_rain = normalize_rain(rain_rows_val, now_ict)
                source_health["thaiwater_rain_24h"] = {
                    "status": "ok",
                    "tier": "A",
                    "count": len(rain_gauges),
                    "amphoes_covered": len(amphoe_rain),
                    "fetched_at": now_ict.isoformat(timespec="seconds"),
                    "latency_ms": rain_latency_ms,
                }
            except Exception as e:
                rain_err = e
        if rain_err is not None:
            degraded.append("thaiwater_rain_24h")
            carried_rain, rain_fetched_at, rain_age_min = _try_carry_forward_rain(
                prev_snap, amphoes_reg, now_ict
            )
            if carried_rain:
                amphoe_rain = carried_rain
                source_health["thaiwater_rain_24h"] = {
                    "status": "degraded",
                    "tier": "A",
                    "error": str(rain_err),
                    "carry_forward": True,
                    "degraded_exceeded_cap": False,
                    "amphoes_covered": len(carried_rain),
                    "fetched_at": rain_fetched_at,
                    "cache_age_minutes": rain_age_min,
                }
            else:
                source_health["thaiwater_rain_24h"] = {
                    "status": "degraded",
                    "tier": "A",
                    "error": str(rain_err),
                    "carry_forward": False,
                    "degraded_exceeded_cap": True,
                }

        # 3. Secondary (High): ThaiWater Analyst Dam (Bang Lang Dam) + <=3h carry-forward fallback
        banglang_dam: dict | None = None
        dam_val, dam_err, dam_latency_ms = sec_results["dam"]
        if dam_err is None:
            try:
                banglang_dam = dam_val
                dam_stale = is_dam_stale(banglang_dam, now=now_ict)
                banglang_dam["stale"] = dam_stale
                banglang_dam["dam_fetched_at"] = now_ict.isoformat(timespec="seconds")
                source_health["thaiwater_dam"] = {
                    "status": "degraded" if dam_stale else "ok",
                    "tier": "A",
                    "stale": dam_stale,
                    "storage_percent": banglang_dam.get("storage_percent"),
                    "spillway_active": banglang_dam.get("spillway_active"),
                    "fetched_at": now_ict.isoformat(timespec="seconds"),
                    "latency_ms": dam_latency_ms,
                }
                if dam_stale:
                    degraded.append("thaiwater_dam")
            except Exception as e:
                banglang_dam = None
                dam_err = e
        if dam_err is not None:
            degraded.append("thaiwater_dam")
            carried_dam, dam_fetched_at, dam_age_min = _try_carry_forward_dam(
                prev_snap, now_ict
            )
            if carried_dam is not None:
                banglang_dam = carried_dam
                source_health["thaiwater_dam"] = {
                    "status": "degraded",
                    "tier": "A",
                    "error": str(dam_err),
                    "carry_forward": True,
                    "degraded_exceeded_cap": False,
                    "stale": carried_dam.get("stale"),
                    "storage_percent": carried_dam.get("storage_percent"),
                    "spillway_active": carried_dam.get("spillway_active"),
                    "fetched_at": dam_fetched_at,
                    "cache_age_minutes": dam_age_min,
                }
            else:
                health_entry: dict[str, Any] = {
                    "status": "degraded",
                    "tier": "A",
                    "error": str(dam_err),
                    "carry_forward": False,
                    "degraded_exceeded_cap": True,
                }
                if dam_fetched_at is not None:
                    health_entry["fetched_at"] = dam_fetched_at
                if dam_age_min is not None:
                    health_entry["cache_age_minutes"] = dam_age_min
                source_health["thaiwater_dam"] = health_entry

        # 4. Secondary: Open-Meteo Weather Forecast (8 amphoes) + 30m reuse cache + <=6h carry-forward fallback
        weather_by_amphoe: dict[str, dict] = {}
        if reused_wx is not None:
            weather_by_amphoe = reused_wx
            source_health["open_meteo_weather"] = {
                "status": "ok",
                "tier": "B",
                "amphoes_covered": len(weather_by_amphoe),
                "cached_reuse": True,
                "fetched_at": reused_ts,
                "cache_age_minutes": reused_age,
                "latency_ms": 0,
            }
        else:
            wx_val, wx_err, wx_latency_ms = sec_results["weather"]
            if wx_err is None:
                weather_by_amphoe = wx_val
                source_health["open_meteo_weather"] = {
                    "status": "ok",
                    "tier": "B",
                    "amphoes_covered": len(weather_by_amphoe),
                    "cached_reuse": False,
                    "fetched_at": now_ict.isoformat(timespec="seconds"),
                    "latency_ms": wx_latency_ms,
                }
            else:
                degraded.append("open_meteo_weather")
                carried_wx, wx_fetched_at, wx_age_min = _try_carry_forward_weather(
                    prev_snap, amphoes_reg, now_ict
                )
                if carried_wx:
                    weather_by_amphoe = carried_wx
                    source_health["open_meteo_weather"] = {
                        "status": "degraded",
                        "tier": "B",
                        "error": str(wx_err),
                        "carry_forward": True,
                        "amphoes_covered": len(carried_wx),
                        "fetched_at": wx_fetched_at,
                        "cache_age_minutes": wx_age_min,
                    }
                else:
                    source_health["open_meteo_weather"] = {"status": "degraded", "tier": "B", "error": str(wx_err)}

        # 5. Secondary: Open-Meteo GloFAS v4 Flood Forecast
        glofas_flood: list[dict] = []
        glofas_val, glofas_err, glofas_latency_ms = sec_results["glofas"]
        if glofas_err is None:
            glofas_flood = glofas_val
            source_health["open_meteo_flood"] = {
                "status": "ok",
                "tier": "B",
                "checkpoints": len(glofas_flood),
                "latency_ms": glofas_latency_ms,
            }
        else:
            degraded.append("open_meteo_flood")
            source_health["open_meteo_flood"] = {"status": "degraded", "tier": "B", "error": str(glofas_err)}

        # Normalize, validate (Fail-Closed), and score all stations + 8 amphoes (0% UGC per DEC-020)
        stations, stats = normalize(
            water_rows,
            registry_st,
            now=now_ict,
            rain_gauges=rain_gauges,
            amphoe_rain=amphoe_rain,
            weather_by_amphoe=weather_by_amphoe,
            banglang_dam=banglang_dam,
            glofas_flood=glofas_flood,
            rain_degraded=("thaiwater_rain_24h" in degraded),
        )
        validate(stations, stats)

        # Secondary (Best-Effort): 7-Day Historical Water Levels for offline-ready 7d station charts
        try:
            t_hist = time.monotonic()
            hist_map = fetch_station_history_7d(stations, now_ict, days=7)
            for s in stations:
                oc = s.get("oldcode")
                if oc and oc in hist_map:
                    s["history_7d"] = hist_map[oc]
            source_health["thaiwater_waterlevel_graph_7d"] = {
                "status": "ok" if hist_map else "degraded",
                "tier": "A",
                "stations_covered": len(hist_map),
                "latency_ms": round((time.monotonic() - t_hist) * 1000),
            }
        except Exception as e:
            source_health["thaiwater_waterlevel_graph_7d"] = {
                "status": "degraded",
                "tier": "A",
                "error": str(e),
            }

        villages_reg = load_villages_registry()
        amphoe_summaries = build_amphoe_summaries(
            amphoes_reg,
            stations,
            amphoe_rain,
            weather_by_amphoe,
            banglang_dam,
            glofas_flood=glofas_flood,
            villages=villages_reg,
            now=now_ict,
        )

        body = build_snapshot(
            stations,
            contacts,
            shelters,
            amphoes=amphoe_summaries,
            rain_gauges=rain_gauges,
            banglang_dam=banglang_dam,
            glofas_flood=glofas_flood,
            source_health=source_health,
            degraded_sources=degraded,
        )
        digest = content_hash(body)
        generated_at = now_ict.isoformat(timespec="seconds")
        payload = {**body, "generated_at": generated_at, "content_hash": digest}
        payload_text = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
        raw_sha256 = hashlib.sha256(payload_text.encode("utf-8")).hexdigest()

        ts = now_ict.strftime("%Y%m%d-%H%M%S")
        snap_path = OUT_DIR / f"snapshot-{ts}-{digest[:8]}.json"
        _atomic_write(snap_path, payload_text)
        _atomic_write(OUT_DIR / "latest.json", payload_text)

        manifest = {
            "schema_version": SCHEMA_VERSION,
            "formula_version": FORMULA_VERSION,
            "generated_at": generated_at,
            "count": len(stations),
            "amphoe_count": len(amphoe_summaries),
            "rain_gauge_count": len(rain_gauges),
            "content_hash": digest,
            "snapshot_sha256": raw_sha256,
            "snapshot": snap_path.name,
            "snapshot_path": f"history/{snap_path.name}",
            "degraded_sources": sorted(degraded),
            "source_health": source_health,
            "stats": stats,
        }
        manifest_text = json.dumps(manifest, ensure_ascii=False, indent=2)
        _atomic_write(OUT_DIR / "manifest.json", manifest_text)

        # Compact split history artifact (for thin-client 7d history fetching alongside latest.json)
        history_bundle = {
            "generated_at": generated_at,
            "content_hash": digest,
            "stations": {
                s["oldcode"]: s.get("history_7d", [])
                for s in stations
                if s.get("oldcode") and s.get("history_7d")
            },
        }
        _atomic_write(
            OUT_DIR / "history_7d.json",
            json.dumps(history_bundle, ensure_ascii=False, separators=(",", ":")),
        )

        if sync_mobile_asset:
            _atomic_write(MOBILE_ASSET_DIR / "latest.json", payload_text)
            _atomic_write(MOBILE_ASSET_DIR / "manifest.json", manifest_text)

        max_lv = max((a["assessment"]["level"] for a in amphoe_summaries), default=1)
        ok_summary = (
            f"OK v{FORMULA_VERSION} stations={len(stations)} rain_gauges={len(rain_gauges)} "
            f"amphoes={len(amphoe_summaries)} max_level={max_lv} "
            f"degraded={len(degraded)} hash={digest[:12]}"
        )
        print(ok_summary)
        tier_a_sec_exceeded = [
            src
            for src in ("thaiwater_rain_24h", "thaiwater_dam")
            if (source_health.get(src) or {}).get("degraded_exceeded_cap")
        ]
        if tier_a_sec_exceeded:
            degraded_msg = (
                f"TIER_A_SECONDARY_DEGRADED_EXCEEDED_CAP: sources={','.join(tier_a_sec_exceeded)} "
                f"stations={len(stations)} max_level={max_lv} hash={digest[:12]}"
            )
            print(degraded_msg, file=sys.stderr)
            _send_ops_degraded_alert(summary=degraded_msg)
        if not skip_ok_heartbeat:
            _send_ops_signal(ok=True, summary=ok_summary)
        return 0, payload
    except ValidationError as e:
        err_msg = f"PIPELINE_FAIL_CLOSED: {e}"
        print(err_msg, file=sys.stderr)
        _send_ops_signal(ok=False, summary=err_msg)
        return 1, None
    except Exception as e:
        err_msg = f"PIPELINE_FAIL_CLOSED: unexpected error: {e!r}"
        print(err_msg, file=sys.stderr)
        _send_ops_signal(ok=False, summary=err_msg)
        return 1, None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Yala Flood Watch Multi-Source Pipeline")
    parser.add_argument(
        "--sync-mobile-asset",
        action="store_true",
        help="Also copy latest.json + manifest.json into mobile/app/assets/snapshots/ for offline-first bundle",
    )
    parser.add_argument(
        "--skip-ok-heartbeat",
        action="store_true",
        help="Defer OPS_HEARTBEAT_URL success ping until post-publish/post-push workflow step",
    )
    parser.add_argument(
        "--ping-heartbeat",
        action="store_true",
        help="Send post-publish OPS_HEARTBEAT_URL ping using backend/output/manifest.json without re-running pipeline",
    )
    parser.add_argument(
        "--prev-snapshot",
        type=str,
        default=None,
        help="Path to previous snapshot JSON for secondary carry-forward / 30m weather cache (defaults to backend/output/latest.json)",
    )
    parser.add_argument(
        "--force-weather",
        action="store_true",
        help="Bypass 30-minute Open-Meteo reuse cache and force a fresh live fetch",
    )
    args = parser.parse_args(argv if argv is not None else [])
    if args.ping_heartbeat:
        manifest_path = OUT_DIR / "manifest.json"
        if not manifest_path.exists():
            print("HEARTBEAT_ERROR: manifest.json missing", file=sys.stderr)
            return 1
        man = json.loads(manifest_path.read_text(encoding="utf-8"))
        summary = (
            f"PUBLISHED v{man.get('formula_version')} stations={man.get('count')} "
            f"amphoes={man.get('amphoe_count')} hash={str(man.get('content_hash') or '')[:12]}"
        )
        _send_ops_signal(ok=True, summary=summary)
        print(f"HEARTBEAT_OK {summary}")
        return 0
    rc, _ = run_pipeline(
        sync_mobile_asset=args.sync_mobile_asset,
        skip_ok_heartbeat=args.skip_ok_heartbeat,
        prev_snapshot=args.prev_snapshot,
        force_weather=args.force_weather,
    )
    return rc


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
