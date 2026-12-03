# 02 — รายงานการค้นพบข้อมูล (Data Discovery Report)

> **เอกสารฐาน 02** · อัปเดต v3.0 (**2026-12-02**, `DEC-011`, `DEC-013`, `DEC-022`, `DEC-027`, `DEC-028`) · ทะเบียนแหล่งอ้างอิงเต็มดู [`data-provenance.md`](data-provenance.md)

---

## 1. แหล่งข้อมูลจริงที่เชื่อมต่อแล้ว (5 Live Sources · 0 API Key) + แผนที่ฐาน

| # | แหล่งข้อมูล | Endpoint / วิธี | ความถี่จริง | สิทธิ์ / License | สถานะ |
|---:|---|---|---|---|---|
| 1 | **ThaiWater Waterlevel** (14 สถานี) + `waterlevel_graph` (7d) | `GET .../public/waterlevel?province_code=95` & `public/waterlevel_graph` | 10 นาที (สสน./พพภ.) · 60 นาที (กฟผ./ชป.) | Thai Public Open Water Data | ✅ **Primary (Fail-Closed)** |
| 2 | **ThaiWater Rain 24h** (87 สถานี ครบ 8 อำเภอรวม กาบัง 4 สถานี) | `GET .../public/rain_24h?province_code=95` | 10–60 นาที | Thai Public Open Water Data | ✅ **Active** (Carry-forward `<= 3h`) |
| 3 | **ThaiWater Analyst Dam** (เขื่อนบางลาง) | `GET .../analyst/dam` (กฟผ. รายชม. + ชป. รายวัน) | รายชั่วโมง / รายวัน | Thai Public Open Water Data | ✅ **Active** (`is_dam_stale` 12h/48h) |
| 4 | **Open-Meteo Weather Forecast** (72h + Past 7d `API_7d`) | `GET https://api.open-meteo.com/v1/forecast` (8 อำเภอ) | รายชั่วโมง (reuse cache 30m) | CC BY 4.0 | ✅ **Active** (Carry-forward `<= 6h`) |
| 5 | **Open-Meteo Flood / GloFAS v4** (7d discharge) | `GET https://flood-api.open-meteo.com/v1/flood` (`X.40A` & `X.273`) | รายวัน | CC BY 4.0 | ✅ **Active** |
| 6 | **OpenStreetMap Basemap Tiles** (`CachingTileProvider`) | `https://tile.openstreetmap.org/{z}/{x}/{y}.png` (`User-Agent: YalaFloodAlert/1.0 (net.yala.floodapp)`) | Static + 500-tile cache (`yala_map_tiles_v2`) | ODbL (`© OpenStreetMap contributors`) | ✅ **Active** (แทน CARTO `LL-020`) |
| — | *TMD API / GISTDA เช็คน้ำ / DDPM Cell Broadcast* | *ต้องมี API key / ไม่มี public API / inbound ภาครัฐ* | — | — | ⚠️ ไม่ใช้ใน production (ทดแทนด้วย #2–#5) |

---

## 2. ThaiWater Waterlevel API — โครงสร้างและพฤติกรรมที่ตรวจพบจริง

- **Endpoint:** `GET https://api-v3.thaiwater.net/api/v1/thaiwater30/public/waterlevel?province_code=95` (`HTTP/2 200`, `{"result":"OK","data":[14 items]}`)
- **Fields สำคัญ:** `id`, `waterlevel_datetime` (ICT `UTC+7`), `waterlevel_msl`, `waterlevel_msl_previous`, `situation_level` (**สเกล 1–5 สสน.:** `1=น้อยวิกฤต ≤10%`, `2=น้อย 10–30%`, `3=ปกติ 30–70%`, `4=มาก 70–100%`, `5=ล้นตลิ่ง >100%` — `LL-002`), `storage_percent`, `diff_wl_bank` (`ตลิ่ง - ระดับน้ำ`), `station.{tele_station_oldcode, tele_station_name.th, tele_station_lat/long, left_bank/right_bank/min_bank, ground_level}`, `geocode.{amphoe_name.th, tumbon_name.th, province_code}`, `agency.agency_shortname.th`, `river_name`
- **ข้อควรระวังจาก Live Probe:**
  - ไม่มี `Cache-Control`/`ETag`/`Last-Modified` และไม่รับ query `station_code=` (คืนครบ 14 สถานีเสมอ)
  - 5/14 สถานีส่ง `situation_level = null` (`BLGTU05`, `BLGTU06`, `X.77`, `X.273`, `X.40A`) → ใช้เกณฑ์ `watch_m/critical_m` ใน `stations.yaml`
  - 2/14 สถานีมี `left_bank = 0` (`BLGTU06` ฝายละแอ, `BLGTU05` เขื่อนบางลาง) → ไม่คำนวณ bank margin
  - 1 สถานี (`FOP045`) มี `storage_percent = -0.31` และ `left_bank = 25.128` เทียบ `ground = 5.95` / `level ~ 5.79` → ติดธง **`datum_unverified: true`** (`LL-004`)
  - 1 สถานี (`PAT002`) ระดับน้ำปกติหน้าเขื่อนทดน้ำอยู่ที่ `12.43–13.00 ม.` → ปรับ `watch_m = 13.30` (`LL-003`)

---

## 3. ทะเบียนสถานีวัดระดับน้ำ 14 แห่ง จ.ยะลา (`province_code=95`)

| # | รหัส | ชื่อสถานี | แม่น้ำ/คลอง | อำเภอ | ตำบล | พิกัด (`lat, lon`) | ตลิ่ง (ม.) | `watch / crit` (v5) | Flash | หน่วยงาน |
|---:|---|---|---|---|---|---|---:|---|:--:|---|
| 1 | `PAT002` | เมืองยะลา | เขื่อนปัตตานี | เมืองยะลา | ตาเซะ | `6.67525, 101.286354` | 13.85 | `13.30 / 13.85` | | สสน. |
| 2 | `PAT001` | บันนังสตา | แม่น้ำปัตตานี | บันนังสตา | บันนังสตา | `6.262041, 101.268036` | 38.678 | `36.80 / 38.678` | ✅ | สสน. |
| 3 | `BLGTD03` | สะพานท่าสาป | แม่น้ำปัตตานี | เมืองยะลา | สะเตง | `6.552715, 101.266197` | 17.29 | `15.80 / 17.29` | | กฟผ. |
| 4 | `BLGTD01` | สะพานท้ายเขื่อนบางลาง | แม่น้ำปัตตานี | บันนังสตา | บาเจาะ | `6.160477, 101.276104` | 48.678 | `46.68 / 48.678` | ✅ | กฟผ. |
| 5 | `BLGTD04` | อาคารสูบน้ำดิบ (ยะหา) | คลองเล็ก | ยะหา | บาโร๊ะ | `6.47481, 101.139521` | 31.55 | `29.55 / 31.55` | | กฟผ. |
| 6 | `BLGTU02` | สะพานบ้าน กม.29 (เบตง) | แม่น้ำปัตตานี | เบตง | อัยเยอร์เวง | `5.920578, 101.182086` | 120.37 | `118.37 / 120.37` | ✅ | กฟผ. |
| 7 | `BLGTD02` | สะพานหัวสะพาน | แม่น้ำปัตตานี | บันนังสตา | บาเจาะ | `6.262132, 101.268237` | 40.71 | `38.71 / 40.71` | ✅ | กฟผ. |
| 8 | `MOU454` | คลองเบตง (ชุมชนกุนุงจนอง) | คลองตาโล๊ะ | เบตง | เบตง | `5.785312, 101.058685` | 286.432 | `284.43 / 286.432` | ✅ | พพภ |
| 9 | `FOP045` | สะพานข้ามแม่น้ำปัตตานี | แม่น้ำปัตตานี | กรงปินัง | กรงปินัง | `6.411704, 101.27776` | 25.128 ⚠️ | `datum_unverified` | ✅ | พพภ |
| 10 | `BLGTU06` | ฝายละแอ | คลองละแอ | บันนังสตา | เขื่อนบางลาง | `6.143055, 101.309167` | **0** | unbanked | ✅ | กฟผ. |
| 11 | `X.77` | บ้านหัวสะพาน | คลองใหญ่ | ธารโต | คีรีเขต | `6.1525, 101.080902` | 40.30 | `38.00 / 39.70` (สทภ.8) | ✅ | ชป. |
| 12 | `BLGTU05` | เขื่อนบางลาง | แม่น้ำปัตตานี | บันนังสตา | เขื่อนบางลาง | `6.153667, 101.273116` | **0** | unbanked | ✅ | กฟผ. |
| 13 | `X.273` | บ้านปายอยือนิ | แม่น้ำสายบุรี | รามัน | ตะโล๊ะหะลอ | `6.47977, 101.44474` | 16.50 | `15.00 / 16.50` | | ชป. |
| 14 | `X.40A` | บ้านท่าสาป | แม่น้ำปัตตานี | เมืองยะลา | สะเตง | `6.54053, 101.249763` | 16.50 | `15.50 / 16.50` (สทภ.8) | | ชป. |

---

## 4. เบอร์ฉุกเฉินยืนยันแล้ว (`DEC-013`, `DEC-026`) & รายการรอยืนยัน

- **ยืนยันแล้ว (`verified`):** **`1784`** (ปภ. ส่วนกลาง · LINE `@1784DDPM`), **`073-203559`** (ปภ.ยะลา 073-203559–64), **`073-212345`** (ปภ.เทศบาลนครยะลา 24 ชม. · LINE `@yalacity`), **`1669`** (สพฉ.), **`199`** (ดับเพลิง/สาธารณภัย), **`191`** (ตำรวจ), **`073-228934`** (รพ.ยะลา), **`073-340141`** (มทบ.46), **`1677`** (ร่วมด้วยช่วยกัน — อาสาสมัคร, *ไม่ใช่ ปภ.*), **`1129`** (กฟภ. ไฟฟ้า)
- **รอยืนยันจาก ปภ.ยะลา (`pending_ddpm_verify` / `is_historical_unconfirmed`):** เบอร์ตรง 7 อำเภอรอบนอก + พิกัดหน้าประตูศูนย์พักพิง 5 แห่งในเมือง + รายชื่อ/พิกัดศูนย์พักพิง 7 อำเภอรอบนอก + สถิติหมู่บ้านเสี่ยง 10 ปี อ.กาบัง (ดู [`launch/ddpm-yala-verification-letter.md`](launch/ddpm-yala-verification-letter.md))

---

## 5. นโยบาย Fail-Closed & Graceful Degradation

| สถานการณ์ | พฤติกรรมระบบ |
|---|---|
| ThaiWater Waterlevel ล่ม / `result != "OK"` / 0 records / out-of-bbox / ทุกสถานี `level_msl=None` หรือ `stale` | **Fail-Closed (`exit 1`)** — ไม่เขียนทับ `latest.json`/`manifest.json` เดิม; UI คงแคชล่าสุด + ป้าย stale |
| สถานีเดียว `stale` หรือ `level_msl=None` | บล็อก `situation_level >= 5` (`stale_agency_overflow_suppressed`), เลือกสถานีสดเป็น governing station |
| Open-Meteo Weather ล่ม / 429 | Carry-forward จาก snapshot ก่อนหน้า `<= 6 ชม.` (ตัดชั่วโมงเก่า + ติด `is_cached_fallback: true` + ลง `degraded_sources`) |
| ThaiWater Rain 24h ล่ม | Carry-forward `<= 3 ชม.` + fallback สถานีใกล้เคียง/Open-Meteo (`rain_sensor_gap`) |
| เขื่อนบางลางข้อมูลเก่า (`hourly > 12h` / `daily > 48h`) | `is_dam_stale() == True` → ไม่ใช้กระตุ้นเตือนภัย |
| SHA-256 `snapshot_sha256` ไม่ตรง / `schema_version != 2` / ย้อนเวลา (rollback) | Client (`SnapshotService`) **ปฏิเสธ snapshot** ก่อนเขียนแคชและใช้แคชเดิมที่ผ่านการตรวจแล้ว |
