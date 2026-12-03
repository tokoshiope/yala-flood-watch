# 04 — หลักการคำนวณหลัก (Core Methodology · `formula_version = 5`)

> **เอกสารฐาน 04** · **สูตรปัจจุบัน: `formula_version = 5` (Unified Impact-Based Early Warning Framework · Gate 2 Approved `DEC-022` & Hardened `DEC-026`)**
> **สเปกต้นฉบับ:** [`specs/spec-unified-impact-early-warning-v5.md`](specs/spec-unified-impact-early-warning-v5.md) · **Python ↔ Dart Parity 100%:** `backend/pipeline.py` (`compute_alert_v5`) ↔ `mobile/app/lib/services/alert_engine.dart` (`AlertEngine.assessV5`)

---

## 1. ความหมายระดับแจ้งเตือน 1–5 เอกภาพทุกหน้าจอ (Citizen Semantics)

| ระดับ | ภาษาไทย | สี | ความหมายมาตรฐาน (Map / Amphoe / Village / Station / Push) |
|---:|---|---|---|
| **5** | **อันตราย** | `#B71C1C` | **น้ำท่วมพื้นที่แล้ว ต้องอพยพ** |
| **4** | **เตือนภัยสูง** | `#E53935` | **พื้นที่ใกล้เคียงอยู่ระดับอันตราย หรือน้ำจ่อล้นตลิ่ง/ฝนวิกฤต ระดับน้ำอาจเพิ่มมาสูงถึงได้ พร้อมอพยพทันที** *(รวมคำแนะนำตัดไฟ กฟภ. 1129 ขณะมือและพื้นยังแห้ง)* |
| **3** | **เตือนภัย** | `#EF6C00` | **มีแนวโน้มที่จะต้องอพยพภายใน 24 ชม. หรือเร็วกว่านั้น หรือกะทันหัน** |
| **2** | **เฝ้าระวัง** | `#F9A825` | **ระดับที่ต้องเริ่มเตรียมตัวพร้อมรับมือน้ำท่วม** |
| **1** | **ปกติ** | `#2E7D32` | **ต่ำกว่าระดับเฝ้าระวัง ไม่มีปัจจัยต้องรับมือ** |

---

## 2. Layer 1 — Basin & Station Hazard Engine (`compute_alert_v5` ↔ `assessV5`)

### 2.1 เกณฑ์รายสถานีและการจัดการ Datum (`backend/registry/stations.yaml`)
- **เกณฑ์ทางการ สทภ.8 (2568):** `X.40A` บ้านท่าสาป (`watch_m = 15.50`, `critical_m = 16.50`) · `X.77` บ้านหัวสะพาน (`watch_m = 38.00`, `critical_m = 39.70`) · `X.273` บ้านปายอยือนิ (`watch_m = 15.00`, `critical_m = 16.50`)
- **`PAT002` เมืองยะลา (หน้าเขื่อนทดน้ำปัตตานี):** ปรับ `watch_m = 13.30 m` (`mid = 13.575`, `high = 13.7125`, `critical_m = 13.85`) เหนือระดับควบคุมปกติ (`12.43–13.00 m`) เพื่อตัด false Lv 2 ในวันแห้ง (`LL-003`)
- **`FOP045` สะพานกรงปินัง (`datum_unverified: true`):** ไม่ใช้ `bank - level` (`19.3 m` gap) กดระดับเตือน; ประเมินจาก `dH/dt`, `situation_level == 5`, ฝน/เขื่อน และตั้ง `confidence = "medium"` (`LL-004`)
- **เกณฑ์กึ่งกลาง:** `mid = (watch + crit) / 2.0`, `high = (mid + crit) / 2.0`, `steady_band = ±0.05 m`
- **อัตราการขึ้นต่อชั่วโมง (`delta_hours` — `DEC-026` HIGH-3):** `dh = round(H - H_prev, 4)`, `dh_per_h = dh / delta_hours` (จากช่วงเวลาจริงหรือความถี่หน่วยงาน; ถ้าไม่ทราบ cadence → fail-closed `time_to_bank_h = None`). เมื่อ `dh_per_h >= 0.05` และ `H < crit`: `time_to_bank_h = round((crit - H) / dh_per_h, 2)`
- **สเกล ThaiWater `situation_level` 1–5 (`LL-002`):** `1` น้อยวิกฤต (≤10%), `2` น้อย (10–30%), `3` ปกติ (30–70%) → ไม่ใช่สัญญาณน้ำท่วม; `4` มาก (70–100%) → ใช้เป็น Lv 2 fallback **เฉพาะสถานีไร้ตลิ่ง/unverified**; `5` ล้นตลิ่ง (>100%) → ยืนยัน **Lv 5 เฉพาะเมื่อ `stale == False`** (`stale == True` → บล็อกด้วย flag `stale_agency_overflow_suppressed`, `DEC-026` HIGH-1)

### 2.2 เกณฑ์ระดับน้ำและเตือนภัยล่วงหน้า (Proactive Early Warning ≤ Lv 4)

| ระดับ | เงื่อนไขระดับน้ำ (`water_stage_level` · ต้อง `fresh`) | เงื่อนไขเตือนภัยล่วงหน้า (`early_warning_level`, เพดานสูงสุด **Lv 4**) |
|---:|---|---|
| **5** | `H >= crit` **หรือ** (`situation_level >= 5` และ `not stale`) | *(สงวนเฉพาะน้ำล้นตลิ่งจริง — ห้ามกระตุ้นจากฝน/เขื่อนอย่างเดียว)* |
| **4** | `high <= H < crit` **หรือ** (`mid <= H < high` & `dH >= +0.30`) **หรือ** (`H >= watch` & `time_to_bank_h <= 6.0`) | • **Urban Pluvial รุนแรง (`is_urban_basin`):** (`rain_1h>=75` or `rain_24h>=200` or `rain_72h>=300`) & `api_7d>=120` & (`rain_1h>=25` or `forecast_6h>=30`)<br>• **Flash Flood รุนแรง (`is_flash_flood` รวม อ.กาบัง):** ฝนสุดขั้วเดียวกัน & `api_7d>=120` & (`rain_1h>=30` or `forecast_6h>=25`)<br>• **เขื่อนบางลางวิกฤต (`not is_dam_stale`):** `dam_spillway_active` & (`water_stage_level>=2` or `inflow_daily>=90`) |
| **3** | `mid <= H < high` **หรือ** (`watch <= H < mid` & `dH >= +0.15`) **หรือ** (`H >= watch` & `time_to_bank_h <= 24.0`) | • **เขื่อนบางลางเปิด Spillway** (`spilled > 0` · น้ำถึง บันนังสตา 2–4 ชม., กรงปินัง 4–6 ชม., เมืองยะลา 6–12 ชม.)<br>• **Urban Pluvial หนัก:** (`rain_1h>=45` or `rain_24h>=140` or `rain_72h>=240`) & (`api_7d>=90` or `forecast_6h>=30` or `rain_1h>=55`)<br>• **Flash Flood:** (`R>=0.65` & (`api_7d>=90` or `F>=0.50` or `C>=0.60`)) or `R>=0.85` |
| **2** | `watch <= H < mid` (sideway / ลดลง / ขึ้นช้า) | • **เขื่อนบางลางสูง (`not is_dam_stale`):** `storage>=75%` or `released>=12` or `inflow>=50` (`D>=0.45`)<br>• **Flash/Wet-Soil Watch:** `is_flash_flood` & (`R>=0.65` or `C>=0.60` or (`api_7d>=126` & `R>=0.45`)) |
| **1** | `H < watch` (และ `sit` ใน `{1,2,3,None}`) | ไม่มีเงื่อนไขฝน/ดิน/เขื่อนเข้าเกณฑ์ |

- **ผลระดับสุดท้าย:** `level = max(water_stage_level, agency_overflow_level, early_warning_level)` · กำกับ `alert_basis` (`water_stage` / `agency_overflow` / `rain_dam_early_warning` / `monitoring`)
- **ความสดข้อมูลเขื่อน (`is_dam_stale` — `DEC-026` HIGH-3):** ข้อมูลรายชั่วโมง (กฟผ.) เก่า `> 12 ชม.` หรือรายวัน (ชป.) เก่า `> 48 ชม.` (หรือไม่มี timestamp) → ปฏิเสธสัญญาณเขื่อน (`D = 0`)
- **ตัวแปรประกอบ:** `R = clamp(max(rain_1h/60, rain_24h/150, rain_72h/260), 0, 1)` · `API_7d = Σ_{i=0..6} P_{t-i}·exp(-i/4.0)` (`A = clamp(api_7d/180, 0, 1)`) · `F = clamp(max(f6/50, f24/110, f72/200) + glofas_bonus, 0, 1)` (`ratio>=3.0 → +0.25`, `>=2.0 → +0.15`) · `C = 0` (0% UGC)
- **Diagnostic Score (0–100 สำหรับจัดลำดับ):** `round_half_up_1(100 * (0.50W + 0.18R + 0.08A + 0.10F + 0.08D + 0.06C))` ใช้ `floor(v*10 + 0.5 + 1e-9)/10` ตรงกันทั้ง Python และ Dart (`level` ยึดตารางด้านบน ไม่ใช่ raw score)
- **Hysteresis, Cooldown & Push Gate:** Hysteresis **3 ชั่วโมง** · Cooldown **30 นาที** (ยกเว้นระดับเพิ่มสูงขึ้นส่งทันที) · ห้าม Push จากฝนเบาอย่างเดียว (`should_push` ต้องมี `level >= 2` + สัญญาณหลัก) · **ห้ามประเมิน Push ใหม่จากแคชออฟไลน์** (`WaterSource.network` เท่านั้น)

---

## 3. Layer 2 — Local Terrain Exposure Matrix (Zone A / B / C · 449 หมู่บ้าน)

แยกพื้นที่ 449 หมู่บ้าน (และหมุด GPS/ผู้ใช้) เป็น 3 โซนจากระยะสถานีแม่น้ำใกล้สุด (`<= 5 km`) หรือความสูงเทียบพื้นหุบเขาตำบล (`elev - min_tambon_elev`) เพื่อแก้ปัญหา Backswamp Paradox (`LL-011`):
- **Zone A (100 หมู่บ้าน · ที่ลุ่มต่ำ/แอ่ง/พื้นหุบเขา):** `elev <= bank + 1.5 m` (≤5 กม.) หรือ `rel_height <= 5.0 m`
- **Zone B (66 หมู่บ้าน · ชายขอบน้ำท่วม):** `bank + 1.5 < elev <= bank + 5.0 m` หรือ `5.0 < rel_height <= 15.0 m`
- **Zone C (283 หมู่บ้าน · ที่ดอน/เนินเขา):** สูงกว่า Zone B

| Basin Hazard (Layer 1) | Zone A | Zone B | Zone C (Option ก) |
|---:|---|---|---|
| **1 — ปกติ** | 1 | 1 | 1 |
| **2 — เฝ้าระวัง** | 2 | 1 | 1 |
| **3 — เตือนภัย** | 3 | 2 | 1 + ข้อความแนะนำ |
| **4 — เตือนภัยสูง** | 4 | 3 | 1 + ข้อความระวังเส้นทาง/สาธารณูปโภค *(+ คำเตือนดินสไลด์ในอำเภอภูเขา)* |
| **5 — อันตราย** | **5** | **4** *(ขึ้น 5 หาก `overflow_depth_m >= rel_height_B`)* | 1 + *"บ้านคุณอยู่สูงพ้นระดับน้ำแม่น้ำ แต่พื้นที่ลุ่มในอำเภออยู่ระดับอันตราย — ระวังเส้นทางสัญจร/ไฟฟ้า-ประปา"* |

---

## 4. Station Registry Schema & Verification Suites

- **Dynamic Registry (`backend/registry/stations.yaml`):** เก็บ `code`, `source_id`, `name_th/en`, `river`, `amphoe_th/tumbon_th`, `lat/lon`, `left_bank_m`, `watch_m`, `critical_m`, `ground_level`, `agency`, `flash_flood`, `datum_unverified`, `active` — ห้าม hardcode ในโค้ด; เปลี่ยนเกณฑ์ต้องผ่าน Gate 2 + unit tests
- **ชุดทดสอบยืนยัน Parity & Backtest:**
  - Python ↔ Dart Parity Test Vectors (`TV5-1`..`TV5-16`): `backend/tests/test_pipeline.py` & `mobile/app/test/alert_engine_test.dart`
  - Life-Safety 5 HIGH Regression Tests: `backend/tests/test_life_safety_high5.py` & `mobile/app/test/life_safety_high5_test.dart`
  - Historical Flood Replay 2567–2568 (`backend/backtest_yala_2567_2568.py`): **`POD=1.00 / FAR=0.00 / CSI=1.00`** (9/9 scenarios — [`qa/backtest-yala-2567-2568.md`](qa/backtest-yala-2567-2568.md))

---

## 5. ประวัติวิวัฒนาการสูตร (Formula Evolution Summary)
- **v1 (`DEC-003`):** `0.50W + 0.25R + 0.15F + 0.10C`, Hysteresis 2h (Baseline ก่อนเชื่อม 5 แหล่ง)
- **v2 (`DEC-012`):** `0.45W + 0.22R + 0.13F + 0.10D + 0.10C` + `dH/dt` + เขื่อนบางลาง 6–12 ชม. + Flash Flood อ.กาบัง (`TV2-1..10`)
- **v3 (`DEC-018`):** `0.38W + 0.22R + 0.10A + 0.12F + 0.10D + 0.08C` + `watch_m/critical_m` สทภ.8 + `API_7d` + GloFAS + Urban Pluvial Override + Hysteresis 3h (`TV3-1..10`)
- **v4 (`DEC-021`):** Water-Stage Primary 5 ระดับ + แก้สเกล `situation_level` 1–5 + Non-water Early Warning ≤ Lv 3 (`TV4-1..14`)
- **v5 (`DEC-022`, `DEC-026` — Active):** Unified Impact-Based Layer 1 (Early Warning ≤ Lv 4, `PAT002 13.30`, `FOP045 datum_unverified`, `delta_hours`, `is_dam_stale`, stale overflow suppression) + Layer 2 Zone A/B/C Matrix
