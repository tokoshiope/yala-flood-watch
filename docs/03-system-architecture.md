# 03 — สถาปัตยกรรมระบบ (System Architecture)

> **เอกสารฐาน 03** · อัปเดต v3.1 (**2026-12-08**, `DEC-010`, `DEC-016`, `DEC-020`, `DEC-023`, `DEC-025`–`DEC-031`) · สถานะ: **Production Architecture (`formula_version = 5`, `schema_version = 2`, Flutter iOS-First, 0% UGC)**

---

## 1. ภาพรวมสถาปัตยกรรม

```mermaid
flowchart TD
    subgraph SRC["5 Public Zero-Key Data Sources"]
        A1["ThaiWater Waterlevel 14 + 7d Graph (Fail-Closed)"]
        A2["ThaiWater Rain 24h (87 Gauges)"]
        A3["ThaiWater Bang Lang Dam (EGAT/RID)"]
        A4["Open-Meteo 72h & Past 7d (CC BY 4.0)"]
        A5["Open-Meteo GloFAS v4 7d (CC BY 4.0)"]
    end

    subgraph PIPE["GitHub Actions Cron (*/10 min · concurrency group)"]
        B1["pipeline.py: Fetch + Retry + Carry-Forward"]
        B2["Validate (Fail-Closed) + Normalize + Formula v5"]
        B3["Atomic Snapshot + Raw-Byte SHA-256 manifest.json"]
        B4["publish_supabase.py (Upload + Prune keep_history=72)"]
        B5["notify_fcm.py (30m Cooldown · 3h Hysteresis · 3600s TTL)"]
        B6["Post-Publish OPS_HEARTBEAT_URL"]
    end

    subgraph CLOUD["Shared Supabase Project #2 + Firebase"]
        C1["Storage Bucket: snapshots (Public Read CDN)"]
        C2["Storage State: state/fcm_state.json"]
        C3["FCM / APNs Topics (yala_flood_all + 8 Amphoes)"]
    end

    subgraph EDGE["Clients (Offline-First · 0% UGC · Data Not Collected)"]
        E1["Flutter iOS App (net.yala.floodapp · OSM + GeoThai 449)"]
        E2["GitHub Pages Legal/Guide Web (web/)"]
        E3["Provincial Dashboard (tools/dashboard/)"]
    end

    A1 & A2 & A3 & A4 & A5 --> B1 --> B2 --> B3 --> B4
    B4 --> C1
    B4 --> B5 --> C3 --> E1
    B5 <--> C2
    B5 --> B6
    C1 --> E1 & E3
```

### หลักการออกแบบหลัก
- **Serverless & Near-Zero Marginal Cost (฿0/ด.):** Precompute ทุก 10 นาทีใน GitHub Actions → เสิร์ฟ static JSON ผ่าน Supabase CDN (ไม่มี compute ต่อผู้ใช้)
- **Tiered Fail-Closed & End-to-End Integrity (`DEC-031`):**
  - **Tier A-Primary (ระดับน้ำ 14 สถานี):** **Hard Fail-Closed** — ผิดพลาด/ว่าง/เก่าทั้งหมด/นอกกรอบยะลา → `exit 1` ห้ามเขียนทับ snapshot
  - **Tier A-Secondary (ฝน 24 ชม. + เขื่อนบางลาง):** **Degraded + Carry-Forward Cap ≤ 3 ชม.** (คง `spillway_active` และบันทึก `degraded_sources` + อายุ carry-forward) → หากเกิน cap (`> 3 ชม.`) เคลียร์ค่า ติด `degraded_exceeded_cap: true` และยิง warning ไปยัง `OPS_ALERT_WEBHOOK_URL`
  - **แยกสัญญา CDN v2 vs Bundled/Cached:** ฝั่ง CDN (`fetchRemoteSnapshot`) บังคับ `schema_version == 2` แบบ strict (`is num && == 2`) และต้องมี `snapshot_sha256` (raw bytes) ไม่ว่างทุกครั้งก่อนตรวจด้วย pure-Dart FIPS 180-4 SHA-256 และเขียนแคช; ส่วน Bundled/Cached (`loadCachedOrBundledSnapshot`) ใช้โหมดออฟไลน์โดยบังคับ `schema_version == 2` แบบ strict เช่นกัน
- **Offline-First & Privacy-by-Design (`0% UGC` / `Data Not Collected`):** คู่มืออพยพ เบอร์ฉุกเฉิน ศูนย์พักพิง ขอบเขต GeoJSON 449 หมู่บ้าน DEM และประกาศเสียง (`AVSpeechSynthesizer`) ทำงานออฟไลน์ 100%; พิกัด GPS (`When In Use`) และ Family Watchlist เก็บในเครื่องเท่านั้น + ปุ่มลบข้อมูล PDPA

---

## 2. ส่วนประกอบหลักและสถานะจริง

| ส่วนประกอบ | เทคโนโลยี / ไฟล์หลัก | หน้าที่สำคัญ |
|---|---|---|
| **Ingestion & Engine** | `backend/pipeline.py` (`.github/workflows/data-pipeline.yml`, `*/10 * * * *`) | ดึง 5 แหล่ง, Open-Meteo 30m cache + carry-forward (`<=6h` weather, `<=3h` rain, `<=3h` dam รวม `spillway_active`), `is_dam_stale` (12h/48h), `compute_alert_v5`, Tier A-Primary hard fail-closed `validate()` |
| **CDN Publisher & Pruner** | `backend/publish_supabase.py` (Supabase Storage `snapshots`) | Atomic upload `history/snapshot-*.json` → `latest.json` → `manifest.json` (ทีหลังสุด) + `prune_snapshot_history(keep=72)` (~24 MB max บน Shared Project #2) |
| **Push Dispatcher** | `backend/notify_fcm.py` (FCM v1 + APNs) | ส่งหัวข้อ `yala_flood_all` + 8 อำเภอ (`yala_flood_<slug>`), 30m cooldown, 3h hysteresis, `apns-expiration` + `android.ttl` (3600s), partial-failure state save + durable `state/fcm_state.json` |
| **Ops Monitoring** | `OPS_HEARTBEAT_URL` / `OPS_ALERT_WEBHOOK_URL` | Dead-man's-switch HTTPS-only รัน **หลัง publish + push สำเร็จ** (`--skip-ok-heartbeat` + `--ping-heartbeat`) + ยิง warning ไปยัง `OPS_ALERT_WEBHOOK_URL` ทันทีเมื่อ Tier A-Secondary (`rain_24h`/`dam`) เกิน carry-forward cap (`> 3 ชม.`) |
| **Mobile App** | Flutter iOS-First (`mobile/app/`, `1.0.4`, 4 แท็บ) | CDN-first (strict `schema_version == 2` + mandatory `snapshot_sha256`) + File-backed/Bundled fallback + Isolate `_runCompute` + Lazy GeoJSON + OpenStreetMap `CachingTileProvider` (`yala_map_tiles_v2`, 500 tiles) + 4 ภาษา |
| **Database / Security** | `supabase/migrations/0001_*.sql` & `0002_drop_legacy_ugc_view.sql` | 0% UGC; ลบ legacy view `public_community_reports` และ revoke anon `submit_community_report` แล้ว (Supabase Security Advisor **0 ERRORS**) |
| **Legal Web & Guide** | `web/{index,guide,privacy,terms}.html` (`deploy-pages.yml`) | GitHub Pages (`tokoshiope.github.io/yala-flood-watch/`) PDPA, Terms, Life-Safety Disclaimer และคู่มืออพยพ |

---

## 3. สัญญา Snapshot & Manifest (`schema_version = 2`, `formula_version = 5`)

- **`manifest.json` (เขียนและอัปโหลดทีหลังสุดเสมอ):** ประกอบด้วย `schema_version: 2`, `formula_version: 5`, `snapshot_path` (`history/snapshot-YYYYMMDD-HHMMSS-<hash8>.json`), `snapshot_sha256` (SHA-256 ของ raw bytes), `content_hash` (canonical SHA-256 ไม่รวม volatile fields เช่น `generated_at`/`age_minutes`/`latency_ms`), `generated_at` (ICT `UTC+7`), `count` (14), `amphoe_count` (8)
- **`latest.json` / `history/snapshot-*.json`:** รวม `province` (`code: "95"`), `banglang_dam`, `stations` (14 สถานีพร้อม `history_7d`, `watch_m`, `critical_m`, `datum_unverified`, `delta_hours`, `stale`), `amphoes` (8 อำเภอพร้อม `level`, `alert_basis`, `watch_areas`, `hourly_next_24h`, `is_cached_fallback`, `weather_fetched_at`), `shelters` (12 แห่ง OTA), `contacts`, `degraded_sources`
- **Client Verification (`SnapshotService`):** ฝั่ง CDN (`fetchRemoteSnapshot`) ดึง `manifest.json` → บังคับ `schema_version is num && == 2` และ `snapshot_sha256.isNotEmpty` (ห้ามข้ามตรวจ hash) → ดึงไฟล์จาก `snapshot_path` (fallback `latest.json`) → ตรวจ raw-byte SHA-256 (`sha256_util.dart`) → ตรวจ `schema_version == 2` แบบ strict + `province.code == "95"` + Yala bbox (`5.5–7.2`, `100.5–101.9`) + `isFinite` → แปลงโมเดล + ตรวจ anti-rollback (`generated_at >= cached`) **ก่อนเขียนลงดิสก์แคช** (แยกชัดเจนจาก bundled/cached offline fallback และห้ามประเมิน alert ใหม่จากแคชออฟไลน์)

---

## 4. แผนป้องกัน Race Condition & Shared Supabase Guardrails

| ความเสี่ยง | กลไกป้องกัน |
|---|---|
| **Cron ซ้อน (Overlap)** | `concurrency: { group: data-pipeline, cancel-in-progress: false }` ใน `.github/workflows/data-pipeline.yml` |
| **ไฟล์ไม่สมบูรณ์ / อ่านชนเขียน** | Local `*.tmp` → `os.replace()`; CDN อัปโหลด `history/snapshot-*.json` ก่อน แล้วค่อย `latest.json` และ `manifest.json` ทีหลังสุด |
| **Push ซ้ำ / หมดอายุ / ส่งสำเร็จบางส่วน** | `event_id` + `apns-expiration`/`android.ttl` (3600s) + 30m Cooldown + บันทึก state สำหรับหัวข้อที่ส่งผ่านก่อน `exit 1` |
| **Shared Supabase Storage เต็ม** | `prune_snapshot_history(HISTORY_RETENTION_COUNT=72)` (~24 MB max), regex `SAFE_HISTORY_SNAPSHOT_RE` กันลบผิดไฟล์, **ห้ามรัน `supabase db reset` และห้ามแตะ `ev-snapshots`/ตาราง EV in 1** |
| **Basemap Tile Poisoning** | OpenStreetMap + magic-byte validation (`isValidTileImageBytes`) + `throw TileLoadException` (ไม่คืน 1×1 PNG ใสใน prod) + `EvictErrorTileStrategy.notVisibleRespectMargin` + atomic `flush: true` (`LL-019`, `LL-020`) |
