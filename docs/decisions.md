# Decisions Log (Living File · `DEC-001`–`DEC-031`)

> บันทึกการตัดสินใจทุกข้อตามลำดับ (`AGENTS.md §1`) · สำหรับรายละเอียดเต็มของสูตร/สถาปัตยกรรมดู `docs/01`–`04` และ `docs/specs/`

---

## `DEC-001` — ขอบเขตภูมิศาสตร์: เฉพาะจังหวัดยะลา (2026-11-23 · Accepted)
- **ตัดสินใจ:** MVP และเวอร์ชันปัจจุบันให้บริการเฉพาะ **จ.ยะลา 8 อำเภอ** (เมืองยะลา, รามัน, ยะหา, กรงปินัง, เบตง, บันนังสตา, ธารโต, กาบัง · `province_code=95`); การขยายจังหวัดต้องผ่าน Gate 1
- **เหตุผล:** ข้อมูลยะลาครบ (14 สถานีน้ำ + 87 สถานีฝน), มีภัยจริง พ.ย. 2568, วัดผลได้เร็ว · **กระทบ:** ทุกเอกสาร, registry, pipeline, mobile

## `DEC-002` — โมเดลราคา: ฟรี 100% ตลอดชีพ ไม่มี IAP/โฆษณา (2026-11-23 · Accepted)
- **ตัดสินใจ:** ไม่มี paywall/IAP/subscription/โฆษณา; แอปสาธารณประโยชน์ ระดมทุนผ่านภาครัฐ/มูลนิธิ/ESG เท่านั้น · **กระทบ:** ตัด Billing/IAP ออกจาก roadmap ทั้งหมด

## `DEC-003` — สูตรคะแนนเตือนภัย v1 (2026-11-23 · Superseded by `DEC-012` → `DEC-022`)
- **ตัดสินใจ:** `Score = 0.5W + 0.25R + 0.15F + 0.10C` ระดับ 1–5 (ออกแบบก่อนพบ ThaiWater `analyst/dam` และ `rain_24h` 87 สถานี)

## `DEC-004` — Tech Stack (2026-11-23 · Confirmed in `DEC-006` & `DEC-010`)
- **ตัดสินใจ:** คง Flutter iOS-First

## `DEC-005` — โครงสร้าง Repository มาตรฐาน (2026-11-23 · Superseded by `DEC-009`)

## `DEC-006` — Gate 1 & Gate 2 รอบแรก (2026-11-23 · Accepted)
- **ตัดสินใจ:** Founder อนุมัติ MVP เฉพาะยะลา, ฟรีทั้งหมด, คง Flutter, pipeline snapshot/CDN + FCM

## `DEC-007` — Dynamic Registry แยกจาก API (2026-11-23 · Accepted)
- **ตัดสินใจ:** แยก `stations.yaml`, `amphoes.yaml`, `contacts.yaml`, `shelters.yaml` เป็นแหล่งความจริงใน `backend/registry/` แนบเข้า snapshot แทนการ hardcode

## `DEC-008` — Fail-Closed + `MAX_STALE_MINUTES` (2026-11-23 · Accepted)
- **ตัดสินใจ:** `pipeline.py` ต้อง `exit(1)` และห้ามเขียนทับ snapshot เดิมเมื่อ Primary ThaiWater waterlevel ว่าง/ล่ม/ทุกสถานีเก่าเกินเกณฑ์ หรือพิกัดนอกขอบเขตยะลา

## `DEC-009` — ย้าย Workspace & อัปเกรด Charter v2.0 (2026-11-24 · Gate 1+2 Approved)
- **ตัดสินใจ:** คัดลอกโปรเจกต์ไปพัฒนาต่อพร้อม git history และอัปเกรด `AGENTS.md`/`README.md` เป็น Life-Safety Charter (ต่อมาย้ายเข้า `apps/yala-flood/` ภายใต้ Makubex monorepo) · **กระทบ:** `AGENTS.md`, `README.md`, `docs/tasks.md`

## `DEC-010` — สถาปัตยกรรม iOS-First: คง Flutter + Interactive Preview (2026-11-24 · Approved)
- **ตัดสินใจ:** ใช้ Flutter iOS-First (`mobile/app/ios/` + `Info.plist`) คู่กับ Interactive iOS Preview Server (`mobile/preview/serve.py`) · **เหตุผล:** มี Flutter/Xcode พร้อม โค้ดเดิมเสถียร รองรับขยาย Android ภายหลัง · **กระทบ:** `mobile/app/ios/`, `mobile/app/lib/`, `mobile/preview/`

## `DEC-011` — เชื่อมต่อ 5 แหล่งข้อมูลสาธารณะจริง ฟรี 0 API Key (2026-11-24 · Gate 2 Approved)
- **ตัดสินใจ:** เชื่อม 5 แหล่งที่ผ่าน Live Probe: (1) ThaiWater `public/waterlevel?province_code=95` (14 สถานี), (2) ThaiWater `public/rain_24h?province_code=95` (87 สถานีครบ 8 อำเภอรวม กาบัง), (3) ThaiWater `analyst/dam` (เขื่อนบางลาง กฟผ.+ชป.), (4) Open-Meteo Weather 72h (`CC BY 4.0`), (5) Open-Meteo Flood / GloFAS v4 7d (`CC BY 4.0`) · **กระทบ:** `backend/pipeline.py`, `backend/registry/amphoes.yaml`, `docs/02-data-discovery-report.md`

## `DEC-012` — สูตรแจ้งเตือนล่วงหน้า `formula_version = 2` (2026-11-24 · Superseded by `DEC-018` → `DEC-022`)
- **ตัดสินใจ:** `Score = 100*(0.45W + 0.22R + 0.13F + 0.10D + 0.10C)` + `dH/dt` (+0.15/+0.08) + เขื่อนบางลาง `D` (2–12 ชม.; `spilled > 0` → Lv 3) + Flash Flood Override (+2 max) + กฎ "ฝนอย่างเดียวไม่ Push" (ยกเว้น อ.กาบังที่ไร้สถานีน้ำเมื่อ `R>=0.8 & F>=0.5`) · **กระทบ:** `backend/pipeline.py`, `alert_engine.dart`, `docs/04`, `docs/specs/spec-multisource-early-warning-v2.md`

## `DEC-013` — แก้ไขเบอร์ฉุกเฉินและมาตรฐานข้อมูลศูนย์พักพิง (2026-11-24 · Gate 2 Approved)
- **ตัดสินใจ:** แก้ความผิดพลาด `1677` → ข้อมูลยืนยันแล้ว: **`1784`** (ปภ. / `@1784DDPM`), **`073-203559`** (ปภ.ยะลา 073-203559–64), **`073-212345`** (ปภ.เทศบาลนครยะลา), **`1669`** (สพฉ.), **`199`** (ดับเพลิง), **`191`** (ตำรวจ), **`073-340141`** (มทบ.46), **`073-228934`** (รพ.ยะลา), แยก **`1677`** (ร่วมด้วยช่วยกัน) และติดสถานะ `verified`/`pending_ddpm_verify` บนศูนย์พักพิง · **กระทบ:** `backend/registry/{contacts,shelters}.yaml`, `app_config.dart`, `emergency/sos/shelters`

## `DEC-014` — GeoJSON 8 อำเภอ + เวลาไทย UTC+7 + 4 ภาษา + Phase 2 Cloud Bridge (2026-11-24 · Approved)
- **ตัดสินใจ:** เพิ่มขอบเขต `yala_amphoes.geojson`, แสดงเวลา UTC+7 ทุกจุด, รองรับ 4 ภาษา (`th/en/zh/ms`), นำทาง Google Maps Directions URL ฟรี, สร้าง Supabase Schema `0001_initial_yala_flood_schema.sql`, `backend/publish_supabase.py`, Flutter `SnapshotService`, และ Legal Web `web/` + GitHub Pages · **กระทบ:** `backend/registry/`, `backend/publish_supabase.py`, `supabase/migrations/`, `web/`, `mobile/app/lib/`

## `DEC-015` — UX v3 สำหรับประชาชน: แผนที่ 3 ระดับความสูง DEM, ศูนย์พักพิงอ้างอิง, ลิงก์ LINE/FB HTTP 200 (2026-11-24 · Approved)
- **ตัดสินใจ:** ชื่อไทย `แจ้งเตือนน้ำท่วมยะลา`, กรอบเขื่อนบางลางด้านบน, แผนที่เฉพาะยะลา 3 ระดับ (`8 อำเภอ → 58 ตำบล → 449 หมู่บ้าน` + Copernicus DEM MSL), ศูนย์พักพิง 8 อำเภอติดป้าย `อ้างอิงจากข้อมูลเดิม รอยืนยัน` (ตัด "พิกัดโดยประมาณ"), ลิงก์ LINE/FB ที่ตรวจ HTTP 200 (`@1784DDPM`, `@yalacity`, `DDPMNews`, `thainems`, `pryalahospital`, `ruamduay`), ซ่อนศัพท์เทคนิคสูตรจาก UI, แยกสวิตช์เสียงแจ้งเตือน vs Notification · **กระทบ:** `backend/registry/*`, `mobile/app/assets/geo/`, `mobile/app/lib/`, `web/`

## `DEC-016` — ปิดงานวิศวกรรม Phase 3 & 4 Pre-Release (2026-11-24 · Approved · QA v3 `PASS`)
- **ตัดสินใจ:** (1) ไอคอน iOS 15 ขนาด (No-Alpha `1024×1024`), `PrivacyInfo.xcprivacy` ใน `project.pbxproj` (`plutil -lint OK`), `ITSAppUsesNonExemptEncryption=false`, `UIBackgroundModes=[remote-notification]`, Bundle ID `net.yala.floodapp` (`0.4.0+4`); (2) FCM Topic ASCII รายอำเภอ (`yala_flood_all` + 8 อำเภอ) ตรงกันระหว่าง `NotificationService` ↔ `backend/notify_fcm.py` (30m cooldown, 2h hysteresis, `actions/cache@v4`, SHA-256 fail-closed); (3) `largeTextMode` + 4-language `Locale` + fail-closed `SnapshotService` cache + `public_community_reports` view; (4) `ci.yml`, `release_preflight.sh`, Launch Kit (`docs/launch/`) · **อ้างอิง:** [`qa/archive-audit-history.md`](qa/archive-audit-history.md) · **กระทบ:** `mobile/app/{ios,lib,scripts}/`, `backend/notify_fcm.py`, `supabase/migrations/`, `.github/workflows/`, `docs/launch/`

## `DEC-017` — Pre-TestFlight Lean, Stability, iOS APNs & Security Hardening (2026-11-24 · QA v4 `PASS`)
- **ตัดสินใจ:** (1) รอ APNs token สูงสุด 6s + `onRegistered` re-sync + เก็บ topic ใน `SharedPreferences` (ลด FCM sync 9→0 calls) + non-blocking `initializePush`; (2) ตัด double CDN fetch + `WidgetsBindingObserver` `refreshIfStale()` + ปิด HTTP client ใน `dispose()`; (3) บังคับ `https://`, `utf8.decode`, Yala bbox + `isFinite`/`NaN` guard, GPS timeout 15s, sanitize `tel:`, PDPA wipe ครบ 5 keys; (4) ผูก `Runner.entitlements` + `GoogleService-Info.plist` + Automatic Signing (`4884CSRPSY`) + Upload TestFlight `0.4.0+4` (24.0 MB) · **อ้างอิง:** [`qa/archive-audit-history.md`](qa/archive-audit-history.md) · **กระทบ:** `mobile/app/lib/`, `mobile/app/ios/Runner/`, `mobile/app/test/security_and_hardening_test.dart`

## `DEC-018` — `formula_version = 3` (Research-Calibrated) & UX v4 8-Point Overhaul (2026-11-24 · QA v5 `PASS` · Superseded Formula by `DEC-021`/`DEC-022`)
- **ตัดสินใจ:** อัปเกรดสูตร v3 (`0.38W+0.22R+0.10A+0.12F+0.10D+0.08C`, เกณฑ์ สทภ.8 `X.40A`/`X.77`, `R1/R24/R72`, `API_7d`, GloFAS bonus, `inflow_daily`, Bank-Overflow & Urban Pluvial Overrides, `rain_sensor_gap`, Hysteresis 3h) + แก้ iOS Dark Mode contrast, ขอบเขตเว้าโค้ง GADM 4.1, ชั้นสี DEM 1,607 เซลล์, ป้ายชื่อสถานีจริง (`บ้านปายอยือนิ`), คู่มือระดับ 1–5 ในตั้งค่า, GPS/ปักหมุดเทียบความสูง, แปลครบ 4 ภาษา (`0.5.0+5`/`6`) · **อ้างอิง:** `docs/specs/spec-early-warning-v3-and-ux-v4.md`, [`qa/archive-audit-history.md`](qa/archive-audit-history.md) · **กระทบ:** `backend/pipeline.py`, `backend/registry/*`, `mobile/app/{assets,lib,test}/`

## `DEC-019` — Option C: Smart SOS Dispatch & Tier C Community Reports (2026-11-24 · QA v6 `PASS` · **Retired by `DEC-020`**)
- **ตัดสินใจ:** ปลดล็อคส่ง SOS ผ่าน SMS (`%20`), LINE Share, Copy+`@1784DDPM`/`@yalacity` + รายงานชุมชน Tier C (ปัดเศษพิกัด ~110 ม. + SHA-256 `device_hash` + ลบ 90 วัน) บน `1.0.0+7` *(ต่อมาตัดออกทั้งหมดใน `DEC-020` เพื่อสอดคล้อง 0% UGC / `Data Not Collected`)* · **อ้างอิง:** `docs/specs/spec-sos-dispatch-and-community-reports.md`, [`qa/archive-audit-history.md`](qa/archive-audit-history.md)

## `DEC-020` — v1.0.1+8: Apple Guideline 2.1, **0% UGC / `Data Not Collected`** & 6-Point UX/Telemetry Upgrade (2026-11-26 · Gate 1+2+3 Approved · QA v7 `PASS`)
- **ตัดสินใจ:** (1) ไอคอนแบบที่ 2 ครบ 15 ขนาด (No-Alpha); (2) **ตัด SOS Messaging และ UGC ออก 100%** คงเฉพาะช่องทางโทร/LINE/FB + ปรับ `PrivacyInfo.xcprivacy` = `NSPrivacyCollectedDataTypes = []` (`Data Not Collected`); (3) กราฟแท่งพยากรณ์ฝนแนว iOS Weather; (4) แสดง **ระยะเหลือถึงตลิ่ง** เป็นตัวเลขหลัก + กราฟย้อนหลัง 7 วัน (`waterlevel_graph`) + อัปเกรด Cron เป็น **ทุก 10 นาที** (`max-age=120s`); (5) แสดงหมู่บ้าน/ตำบลเฝ้าระวัง (`watch_areas`); (6) ปุ่มโทรศูนย์พักพิงแสดงเบอร์ชัด + ชุดตอบ Guideline 2.1 ครบ 6 ข้อ · **อ้างอิง:** `docs/specs/spec-v1-0-1-appstore-polish.md`, [`qa/archive-audit-history.md`](qa/archive-audit-history.md)

## `DEC-021` — `formula_version = 4`: Water-Stage Primary & ThaiWater `situation_level` 1–5 Fix (2026-11-27 · Gate 2+3 Approved · QA v8 `PASS` · Superseded by `DEC-022`)
- **ตัดสินใจ:** ปรับ 5 ระดับตาม physical water stage (`watch / mid / high / crit`, `steady_band ±0.05m`), แก้บั๊กสเกล `situation_level` 1–5 (`1–3` ปกติ, `4` fallback ไร้ตลิ่ง, `5` ล้นตลิ่ง), จำกัด non-water early warning ≤ Lv 3, คง Hysteresis 3h + Cooldown 30m, เพิ่ม `RiskLevel.high` + เส้น `mid` บนกราฟ → Upload TestFlight `1.0.1 (9)` · **อ้างอิง:** `docs/specs/spec-water-stage-alert-v4.md`, [`qa/archive-audit-history.md`](qa/archive-audit-history.md)

## `DEC-022` — **`formula_version = 5`**, GeoThai Zero-Overlap Boundaries, Official Thai Copy, Rain `%` Chart, Offline Guide & Charter v3.0 (2026-11-27 · Gate 2+3 Approved · QA v9 `PASS`)
- **ตัดสินใจ:** (1) **`formula_version = 5`** (`PAT002 watch_m=13.30`, `FOP045 datum_unverified=true`, Layer 1 เตือนล่วงหน้า ≤ Lv 4 เมื่อ `time_to_bank_h<=6h` / `inflow>=90` / ฝนเมือง 72h `>=300mm`, Layer 2 Zone A/B/C ครบ 449 หมู่บ้าน + Zone C Option ก); (2) ขอบเขตเว้าโค้ง `GeoThai/boundaries` (`0.000000%` error อำเภอ-ตำบล, 6-decimal Voronoi `0` self-intersections/crossings); (3) ภาษาราชการกระชับ 4 ภาษา; (4) กราฟฝนแสดง `%` ทุกชั่วโมง; (5) คู่มือใช้แอป+อพยพ Hybrid Offline-First (`guide_screen.dart` + `web/guide.html`); (6) ลีนโค้ดเบสตัดสูตร v2/v3/v4 และ 5 ไฟล์ Dart ตาย; (7) Charter v3.0 + `lessons-learned.md` + `data-provenance.md` → Upload TestFlight `1.0.1 (10)` · **อ้างอิง:** `docs/specs/spec-unified-impact-early-warning-v5.md`, [`qa/archive-audit-history.md`](qa/archive-audit-history.md)

## `DEC-023` — P0–P2 Startup Production & UX Overhaul (2026-11-27/28 · Gate 3 Approved · QA v10 `PASS` · Apple-First)
- **ตัดสินใจ:** CDN-First (`Station.fromSnapshotJson`, `Shelter.fromJson`), Offline tile cache (`CachingTileProvider`, `C617.1`), Push Tap Nav + Multi-Topic FCM, HTTPS `OPS_HEARTBEAT_URL`/`OPS_ALERT_WEBHOOK_URL` + Durable Supabase `state/fcm_state.json`, Onboarding 15s, Family Watchlist 5 จุด, 1-Tap LINE Share Card (0% PII), OTA Shelters เรียงใกล้สุด, Offline Voice Briefing (`AVSpeechSynthesizer` 4 ภาษา), Isolate `compute()` + File Cache + Polygon Memoization, และ Historical Backtest 2567–2568 (`POD=1.00 / FAR=0.00`) → Upload TestFlight `1.0.1 (11)` (Android Deferred) · **อ้างอิง:** `docs/specs/spec-p0-p2-startup-upgrade.md`, [`qa/backtest-yala-2567-2568.md`](qa/backtest-yala-2567-2568.md), [`qa/archive-audit-history.md`](qa/archive-audit-history.md)

## `DEC-024` — ข้อเสนอจัดลำดับงานจากการประเมินความพร้อมภาคสนาม (2026-11-29 · Proposed → Executed in `DEC-026`)
- **ตัดสินใจ:** รับ `HOLD` จาก Product Readiness Audit (5 HIGH + 4 MEDIUM) และจัดลำดับปิดความเสี่ยงด้านความสด, SHA-256 integrity, `delta_hours`/dam staleness, FCM TTL/heartbeat และ PEA/shelter copy ก่อนขยายฟีเจอร์รอบใหม่ · **อ้างอิง:** [`qa/archive-audit-history.md`](qa/archive-audit-history.md)

## `DEC-025` — Shared Supabase Hardening: P0-1 Retention Pruning & P0-2 Drop Legacy UGC View (2026-12-01 · Gate 2 Approved · QA `GO` · Live SQL Verified)
- **ตัดสินใจ:** (1) `prune_snapshot_history()` ใน `backend/publish_supabase.py` (`HISTORY_RETENTION_COUNT = 72` ≈ 12h / ~24 MB max, `SAFE_HISTORY_SNAPSHOT_RE`, ปกป้อง current snapshot, non-fatal `PRUNE_WARNING`); (2) `supabase/migrations/0002_drop_legacy_ugc_view.sql` ลบ `public.public_community_reports` และ revoke `EXECUTE` ของ `PUBLIC, anon, authenticated` บน `submit_community_report(...)` โดยคงตาราง/EV in 1 ไว้ครบ → Supabase Security Advisor **0 ERRORS** · **อ้างอิง:** [`qa/audit-2026-12-01-p0-shared-supabase-hardening.md`](qa/audit-2026-12-01-p0-shared-supabase-hardening.md) · **กระทบ:** `backend/publish_supabase.py`, `backend/tests/test_publish_supabase.py`, `supabase/migrations/0002_drop_legacy_ugc_view.sql`

## `DEC-026` — ปิด 5 HIGH Life-Safety Findings สำหรับ Build `1.0.2 (12)` (2026-12-01 · Gate 3 Approved · QA `GO` / User Tester `PASS`)
- **ตัดสินใจ:** ปิดครบทั้ง 5 HIGH จาก Product Readiness Audit โดยคง `formula_version = 5` & 0% UGC: (HIGH-1) `validate()` ปฏิเสธ `level_msl is None`, บล็อก `situation_level >= 5` เมื่อ `stale=True`, เลือกสถานีสดเป็น governing, ไม่ประเมินแจ้งเตือนใหม่จากแคชออฟไลน์; (HIGH-2) `snapshot_sha256` (raw bytes) + `snapshot_path` ใน `manifest.json` + pure-Dart FIPS 180-4 SHA-256 (`sha256_util.dart`) + `schema_version == 2` + anti-rollback ก่อนเขียนแคช; (HIGH-3) `delta_hours` rate scaling + `is_dam_stale` (12h/48h); (HIGH-4) `apns-expiration` + `android.ttl` (3600s) + partial-failure state save + post-publish `OPS_HEARTBEAT_URL`; (HIGH-5) คำแนะนำไฟฟ้า กฟภ. 1129 (มือและพื้นยังแห้ง) ครบ 4 ภาษา + Call-first + กล่องยืนยันศูนย์ประวัติ → Upload TestFlight `1.0.2 (12)` · **อ้างอิง:** [`qa/audit-2026-12-01-high5-life-safety.md`](qa/audit-2026-12-01-high5-life-safety.md)

## `DEC-027` — ซ่อมแผนที่ฐาน OSM, เอกภาพชื่อ `Yala Flood Alert` & ปักหมุดการ์ดพร้อม Critical Strip (2026-12-01 · Gate 3 Approved · QA `GO` / User Tester `PASS`)
- **ตัดสินใจ:** (1) ยกเลิกคืน 1×1 PNG ใสใน prod (`throw TileLoadException` + `EvictErrorTileStrategy`, `LL-019`), ย้ายแผนที่ฐานหลักจาก CARTO (`HTTP 200 API KEY REQUIRED`, `LL-020`) เป็น **OpenStreetMap** + GPU Dark Mode `ColorFiltered` + `yala_map_tiles_v2` + `User-Agent: YalaFloodAlert/1.0 (net.yala.floodapp)` + `CameraConstraint.containCenter`; (2) ปรับชื่ออังกฤษทุกไฟล์เป็น **`Yala Flood Alert`** (คงชื่อไทย `แจ้งเตือนน้ำท่วมยะลา` และ IDs เดิม); (3) ปักหมุดอำเภอ/สถานีใน `AlertsScreen` (ลบใน PDPA wipe) + เรียง `level DESC` + บังคับแสดง Critical Strip Lv 4–5 ด้านบนเสมอ → Upload TestFlight `1.0.2 (13)` · **กระทบ:** `mobile/app/lib/`, `mobile/app/test/map_branding_pin_test.dart`, `web/*.html`, `docs/launch/app-store-metadata.md`, `backend/pipeline.py`

## `DEC-028` — Phase A+B Overhaul: Rain Resilience, 449/449 Geo Precision, 5-Tab UX & Clean Map (2026-12-02 · Gate 1+2+3 Approved · QA `GO` / User Tester `PASS`)
- **ตัดสินใจ:** (1) คง `flutter_map` + OpenStreetMap (ไม่ย้าย Google Maps SDK); (2) โครงสร้าง **5 แท็บ** (`แผนที่ · สถานการณ์ · สถานีน้ำ · ฉุกเฉิน · ตั้งค่า`) + Deep Link `yalaflood://stations` + ลบไฟล์เก่า `sos_screen.dart`/`shelters_screen.dart`; (3) Open-Meteo 30m cache (`--force-weather`) + carry-forward (`<=6h` weather, `<=3h` rain, `is_cached_fallback`, คง `degraded_sources` และ Primary Waterlevel Fail-Closed); (4) แผนที่สะอาดระบายสีเฉพาะ Lv ≥ 2 + สวิตช์ DEM (ปิดเริ่มต้น กดปิดได้ทั้ง FAB และ legend) + หมุดศาลากลาง + 8 ที่ว่าการอำเภอ + หมุดสถานีเล็กมุมมองจังหวัด + โซนประมาณการ **449/449** (`0.000298%` max err, `0` self-intersections/crossings); (5) `AmphoeDetailScreen` ครบทุกหมู่บ้าน + `ThemeMode` (`system/light/dark`) → Push `5e7875e` + Upload TestFlight **`1.0.3 (14)`** · **อ้างอิง:** [`qa/audit-2026-12-02-phase-ab-overhaul.md`](qa/audit-2026-12-02-phase-ab-overhaul.md)

## `DEC-029` — `v1.0.4` Batch 1–3: Egress/Perf, Localized Anti-Fatigue Push (`th/ms/en/zh`), 4-Tab Simplicity & Offline Resilience (2026-12-08 · Gate 1 Approved · Post-`1.0.3` Public Release)
- **ตัดสินใจ:** หลังปล่อย `1.0.3 (14)` เป็น public แล้ว อนุมัติยกระดับ 3 กลุ่มพร้อมกันโดยคง `formula_version = 5` & 0% UGC / `Data Not Collected`: (1) **Batch 1:** Manifest hash short-circuit (0 snapshot GETs เมื่อ hash ตรง ลด Egress Shared Supabase #2) + Isolate `_runCompute` + Lazy GeoJSON (53 KB cold start + non-blocking hydration สำหรับหมุด/ครอบครัว/Lv ≥ 2) + แบนเนอร์เตือนข้อมูลเก่า `>2 ชม.` ครบ 4 ภาษา; (2) **Batch 2:** Push 4 ภาษา (`th` คง topic เดิม backward-compatible 100% กับ `1.0.3`, เพิ่ม `_ms`/`_en`/`_zh` + คงกฎ กฟภ. `LL-017` ครบ 4 ภาษา) + Anti-Fatigue Cooldown (`3 ชม.` สำหรับ Lv 2–3 เดิม, `30 นาที` สำหรับ Lv 4–5 เดิม, แจ้งทันทีเมื่อระดับเพิ่ม); (3) **Batch 3:** ยุบ 5→4 แท็บ (`แผนที่ · สถานการณ์ [อำเภอ|สถานีน้ำ] · ฉุกเฉิน · ตั้งค่า` + คง `yalaflood://stations`) + การ์ดสงบ `"สถานะพื้นที่ฉัน"` + OSM HTTP 429/503 polite backoff + แผนที่เวกเตอร์ออฟไลน์ + Anti-Thundering-Herd backoff · **อ้างอิง:** [`specs/spec-v1-0-4-ux-perf-push-resilience.md`](specs/spec-v1-0-4-ux-perf-push-resilience.md), `LL-023`

## `DEC-030` — Cross-App Tooling & CI Alignment (2026-12-08 · Approved by Founder · Makubex Standards v3.2)
- **ตัดสินใจ:** ยกระดับ `ci.yml` เพิ่ม `python3 -m compileall -q` ก่อน `pytest` ให้สอดคล้องกับ 4-Gate CI Matrix กลาง (`playbooks/engineering-standards.md §11`), ล้างแคช `.DS_Store`/`.pytest_cache`, และยืนยันคง Flutter + `pytest` เป็น Intentional Divergence ตามโดเมน Life-Safety · **กระทบ:** `.github/workflows/ci.yml`, `../../playbooks/engineering-standards.md`

## `DEC-031` — Tier A-Primary vs Tier A-Secondary Fail-Closed Policy, Dam Carry-Forward (`<=3h`) & Strict CDN v2 Integrity Contract (2026-12-08 · Gate 2 Approved by Founder + `makubex-critic`)
- **ตัดสินใจ:** (1) แยกนโยบาย Fail-Closed เป็น 2 ชั้นชัดเจน: **Tier A-Primary** (`thaiwater_waterlevel` 14 สถานี) = **Hard Fail-Closed** (`exit 1` ห้ามทับ snapshot) และ **Tier A-Secondary** (`thaiwater_rain_24h` + `thaiwater_dam` เขื่อนบางลาง) = **Degraded + Carry-Forward Cap ≤ 3 ชม.** (คงค่าเขื่อนรวม `spillway_active` พร้อม `degraded_sources` และ `cache_age_minutes`); หากเกิน cap (`> 3 ชม.`) เคลียร์ค่า ติด `degraded_exceeded_cap: true` และยิง warning ไปยัง `OPS_ALERT_WEBHOOK_URL` แทนการเงียบเมื่อ heartbeat ยังเขียว; (2) แยกสัญญา **CDN v2 vs Bundled/Cached** ใน `SnapshotService`: บังคับ `schema_version is num && == 2` แบบ strict (ปฏิเสธเมื่อหายหรือผิดชนิด) และบังคับ `snapshot_sha256.isNotEmpty` สำหรับ CDN v2 (`fetchRemoteSnapshot`) โดยไม่กระทบ bundled/cached offline fallback · **กระทบ:** `backend/pipeline.py`, `backend/tests/test_life_safety_high5.py`, `mobile/app/lib/services/snapshot_service.dart`, `mobile/app/test/{life_safety_high5_test,alert_engine_test}.dart`, `docs/03-system-architecture.md`
