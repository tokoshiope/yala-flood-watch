# Feature Spec: Unified Impact-Based Early Warning Framework (`formula_version = 5`)

- **Date:** 2026-11-27 · **Status:** **Implemented & Active** (Gate 2 Approved `DEC-022`, Hardened `DEC-026` · QA v9 `PASS` & High-5 `GO`)
- **Scope:** Yala Province (`province_code = "95"`, 8 Amphoes, 58 Subdistricts, 449 Villages, 14 Telemetry Stations) · **Supersedes:** `spec-water-stage-alert-v4.md`

---

## 1. Unified 5-Level Citizen Semantics (All Screens & Push)

| Level | Thai Label | Color | Citizen-Facing Meaning |
|---:|---|---|---|
| **5** | **อันตราย** | `#B71C1C` | **น้ำท่วมพื้นที่แล้ว ต้องอพยพ** |
| **4** | **เตือนภัยสูง** | `#E53935` | **พื้นที่ใกล้เคียงอยู่ระดับอันตราย หรือน้ำจ่อล้นตลิ่ง/ฝนวิกฤต ระดับน้ำอาจเพิ่มมาสูงถึงได้ พร้อมอพยพทันที** |
| **3** | **เตือนภัย** | `#EF6C00` | **มีแนวโน้มที่จะต้องอพยพภายใน 24 ชม. หรือเร็วกว่านั้น หรือกะทันหัน** |
| **2** | **เฝ้าระวัง** | `#F9A825` | **ระดับที่ต้องเริ่มเตรียมตัวพร้อมรับมือน้ำท่วม** |
| **1** | **ปกติ** | `#2E7D32` | **ต่ำกว่าระดับเฝ้าระวัง ไม่มีปัจจัยต้องรับมือ** |

---

## 2. Layer 1 — Basin & Station Hazard Engine (`compute_alert_v5` ↔ `AlertEngine.assessV5`)

### Station Threshold & Datum Calibration (`backend/registry/stations.yaml`)
- **RID8 (สทภ.8) Official:** `X.40A` บ้านท่าสาป (`watch_m = 15.50`, `critical_m = 16.50`), `X.77` บ้านหัวสะพาน (`watch_m = 38.00`, `critical_m = 39.70`)
- **`PAT002` เมืองยะลา:** `watch_m = 13.30 m` (`mid = 13.575`, `high = 13.7125`, `critical_m = 13.85`) above normal controlled pool (`12.43–13.00 m`)
- **`FOP045` สะพานกรงปินัง:** `datum_unverified: true` (`lvl 5.79` vs `bank 25.128`, `ground 5.95`) — bypass `bank - level` suppression; evaluate via `dH/dt`, `situation_level == 5`, rain/dam, `confidence = "medium"`
- **Other Banked Stations:** `mid = (watch + crit) / 2.0`, `high = (mid + crit) / 2.0`, `steady_band = 0.05 m`
- **Time-to-Bank (`DEC-026` HIGH-3):** `dh_per_h = dH / delta_hours`; `time_to_bank_h = (crit - level_msl) / dh_per_h` when `dh_per_h >= 0.05` and `level_msl < crit` (fail-closed `None` if cadence unknown). Dam stale guard: `is_dam_stale()` (`hourly > 12h`, `daily > 48h`).

### 5-Level Rules (`level = max(water_stage_level, agency_overflow_level, early_warning_level)`)

| Level | Physical Water-Stage (`water_stage_level`, fresh only) | Early Warning (`early_warning_level`, max **Lv 4**) |
|---:|---|---|
| **5** | `H >= crit` **or** (`situation_level >= 5` and `not stale`) | *(Reserved for confirmed overflow — never rain alone)* |
| **4** | `high <= H < crit`, **or** (`mid <= H < high` & `dH >= +0.30`), **or** (`H >= watch` & `time_to_bank_h <= 6.0`) | • **Extreme Urban (`is_urban_basin`):** (`rain_1h>=75` or `rain_24h>=200` or `rain_72h>=300`) & `api_7d>=120` & (`rain_1h>=25` or `forecast_6h>=30`)<br>• **Extreme Flash (`is_flash_flood`, incl. กาบัง):** same extreme rain & `api_7d>=120` & (`rain_1h>=30` or `forecast_6h>=25`)<br>• **Bang Lang Dam Critical:** `dam_spillway_active` & (`water_stage_level>=2` or `inflow_daily>=90`) |
| **3** | `mid <= H < high`, **or** (`watch <= H < mid` & `dH >= +0.15`), **or** (`H >= watch` & `time_to_bank_h <= 24.0`) | • **Bang Lang Spillway Active** (`spilled > 0`, downstream 2–12h)<br>• **Heavy Urban (`is_urban_basin`):** (`rain_1h>=45` or `rain_24h>=140` or `rain_72h>=240`) & (`api_7d>=90` or `forecast_6h>=30` or `rain_1h>=55`)<br>• **Flash Flood:** (`R>=0.65` & (`api_7d>=90` or `F>=0.50` or `C>=0.60`)) or `R>=0.85` |
| **2** | `watch <= H < mid` (sideway / falling / slow rise) | • **Dam Elevated:** `storage>=75%` or `released>=12` or `inflow>=50` (`D>=0.45`)<br>• **Flash/Wet-Soil Watch:** `is_flash_flood` & (`R>=0.65` or `C>=0.60` or (`api_7d>=126` & `R>=0.45`)) |
| **1** | `H < watch` (`sit` in `{1,2,3,None}`; `sit==4` Lv 2 fallback only for unbanked gauges) | No qualifying triggers |

- **Hysteresis & Cooldown:** **3-hour Hysteresis** & **30-minute Cooldown** end-to-end (`notify_fcm.py` & `AlertEngine`).

---

## 3. Layer 2 — Local Terrain Exposure Matrix (Zone A / B / C · 449 Villages & DEM)

Near-bank anchoring (`<= 5 km` of verified riverine station in same amphoe) + Tambon Valley-Floor relative elevation (`el - min_tambon_village_elev`):
- **Zone A (100 villages — Lowland / Backswamp / Valley Floor):** `elev <= bank + 1.5 m` (≤5 km) or `rel_height <= 5.0 m` (e.g., Sateng backswamp `14–18 m`: เวฬุวัน, บ้านร่ม, จารูพัฒนา, คูหามุข, สันติสุข)
- **Zone B (66 villages — Floodplain Fringe):** `bank + 1.5 < elev <= bank + 5.0 m` or `5.0 < rel_height <= 15.0 m` (e.g., ตลาดเก่าซอย 8, หลังวัดเมืองยะลา, ห้าแยกกำปงบาโงย, จารูนอก `19–22 m`)
- **Zone C (283 villages — High Ground / Hills):** Above Zone B

| Basin Level (Layer 1) | Zone A | Zone B | Zone C (Option ก) |
|---:|---|---|---|
| **1** | 1 | 1 | 1 |
| **2** | 2 | 1 | 1 |
| **3** | 3 | 2 | 1 + advisory note |
| **4** | 4 *(proactive)* | 3 | 1 + road/utility advisory *(+ hillside/landslide note in steep amphoes)* |
| **5** | **5** *(evacuate)* | **4** → **5** if `overflow_depth_m >= rel_height_B` | 1 + *"บ้านคุณอยู่สูงพ้นระดับน้ำแม่น้ำ แต่พื้นที่ลุ่มในอำเภออยู่ระดับอันตราย — ระวังเส้นทางสัญจร/ไฟฟ้า-ประปา"* |

- **Map DEM Alignment:** Basin Lv 1 always renders calm green; as Basin Lv rises (`2→5`), Zone A shifts first (`amber→orange→coral→deep red`), Zone B follows one tier behind, Zone C stays green.
- **Verification:** Python↔Dart parity `TV5-1..TV5-16` + Backtest 2567–2568 (`POD=1.00 / FAR=0.00 / CSI=1.00`) + Independent QA `PASS`/`GO`.
