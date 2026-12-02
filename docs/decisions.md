# Decisions Log (Living File)

## DEC-001 — ขอบเขตภูมิศาสตร์: เฉพาะจังหวัดยะลาก่อน
- **วันที่:** 2026-11-23
- **สถานะ:** ยืนยันแล้วโดย Founder
- **ตัดสินใจ:** MVP แรกเฉพาะ จ.ยะลา (8 อำเภอเป้าหมาย: เมืองยะลา รามัน ยะหา กรงปินัง เบตง บันนังสตา ธารโต กาบัง) ขยายภาคใต้ต่อใน Phase 6
- **เหตุผล:** ข้อมูลยะลาครบ (14 สถานีวัดระดับน้ำ + 87 สถานีฝน), มีภัยจริง (พ.ย. 2568), ทดสอบและวัดผลได้เร็ว
- **กระทบ:** ทุกเอกสาร baseline, dashboard, wireframe, tasks

## DEC-002 — โมเดลราคา: ฟรีทั้งหมด ไม่มี IAP
- **วันที่:** 2026-11-23
- **สถานะ:** ยืนยันแล้วโดย Founder
- **ตัดสินใจ:** ไม่มี paywall/IAP/subscription ตามคำร้องขอของ Founder (แอพสาธารณประโยชน์)
- **เหตุผล:** ผู้ใช้คือประชาชนในพื้นที่เสี่ยง; เสนอต่อทุนจากภาครัฐ/มูลนิธิ/ESG
- **กระทบ:** ตัดส่วน Billing/IAP ออกจาก roadmap ทั้งหมด

## DEC-003 — สูตรคะแนนเตือนภัย v1 (Superseded by DEC-012)
- **วันที่:** 2026-11-23
- **สถานะ:** Superseded by `DEC-012` (`formula_version = 2`)
- **ตัดสินใจ:** `Score = 0.5×W + 0.25×R + 0.15×F + 0.10×C` ระดับ 1–5
- **เหตุผล:** ออกแบบก่อนพบ ThaiWater `analyst/dam` (เขื่อนบางลาง) และ `rain_24h` (87 สถานี)

## DEC-004 — Tech Stack (Confirmed in DEC-006 & DEC-010)
- **วันที่:** 2026-11-23
- **สถานะ:** ยืนยันแล้ว (คง Flutter iOS-First)

## DEC-005 — โครงสร้าง Repository มาตรฐาน (Superseded by DEC-009)
- **วันที่:** 2026-11-23
- **สถานะ:** Superseded by `DEC-009`

## DEC-006 — Gate 1 & Gate 2 รอบแรก (2026-11-23)
- **ตัดสินใจ:** Founder อนุมัติ MVP เฉพาะยะลา, ฟรีทั้งหมด, คง Flutter, pipeline snapshot/CDN + FCM

## DEC-007 — Dynamic Registry แยกจาก API
- **วันที่:** 2026-11-23
- **สถานะ:** ยืนยันแล้ว (ขยายใน Phase 1.5 เพิ่ม `amphoes.yaml`)
- **ตัดสินใจ:** แยก `stations.yaml`, `amphoes.yaml`, `contacts.yaml`, `shelters.yaml` เป็นแหล่งความจริงใน repo และแนบเข้า snapshot

## DEC-008 — Fail-Closed + MAX_STALE_MINUTES
- **วันที่:** 2026-11-23
- **สถานะ:** ยืนยันแล้ว
- **ตัดสินใจ:** pipeline exit(1) และไม่เขียนทับ snapshot เดิมเมื่อ Primary ThaiWater waterlevel ว่าง/ล่ม/ทุกสถานีเก่าเกินเกณฑ์ หรือพิกัดนอกขอบเขตยะลา

## DEC-009 — ย้าย Workspace พัฒนาหลักมาที่ `/Users/tokyo/Documents/Yala Flood` และอัปเกรด Charter v2.0
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ อนุมัติโดย Founder (Gate 1+2)
- **ตัดสินใจ:** คัดลอกโปรเจกต์พร้อม git history มาพัฒนาต่อที่ `/Users/tokyo/Documents/Yala Flood` โดยคง `/Users/tokyo/Documents/yala-flood-app` เป็นสำรองที่ไม่ถูกแก้ไข และอัปเกรด `AGENTS.md` / `README.md` เป็น **Life-Safety Hybrid Pragmatic 5-Agent Charter v2.0** (เทียบเท่า/เหนือกว่า `GPF Project` และ `EV in 1`)
- **เหตุผล:** รักษาสำรองเดิมปลอดภัย 100% และยกระดับมาตรฐานความปลอดภัยด้านข้อมูลภัยพิบัติ (Zero-Hallucination Emergency Data, Multi-Source Attribution, Simulation Replay Harness)
- **กระทบ:** `AGENTS.md`, `README.md`, `docs/tasks.md`

## DEC-010 — สถาปัตยกรรม iOS-First: คง Flutter (`mobile/app/ios/`) + Interactive iOS Preview Server
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ อนุมัติโดย Founder (มอบอำนาจ Chief Architect พิจารณาแนวทางที่เสถียรที่สุด)
- **ตัดสินใจ:** ใช้ **Flutter iOS-First** โดยสร้างโฟลเดอร์ `mobile/app/ios/` (พร้อม `Info.plist` สิทธิ์ตำแหน่ง/โทร/แผนที่สำหรับ Xcode 27.2) คู่กับ **Interactive iOS Simulator Preview** (`mobile/preview/serve.py`) ที่ดึงฐานข้อมูลจริง 5 แหล่ง + โหมดจำลองภัยพิบัติ
- **เหตุผล:** (1) เครื่องพัฒนาติดตั้ง Flutter 3.50.1 และ Xcode 27.2 พร้อมอยู่แล้ว ไม่มี Node.js (2) โค้ด Flutter เดิมมีโครงสร้างแผนที่ OSM/แคช/Provider/30+ tests ที่ดีอยู่แล้ว ประหยัดเวลาและเสถียรกว่าเขียนใหม่ทั้งหมด (3) รองรับต่อยอด Android ในอนาคตโดยไม่เพิ่มต้นทุนสถาปัตยกรรม
- **กระทบ:** `mobile/app/ios/`, `mobile/app/lib/`, `mobile/preview/`

## DEC-011 — เชื่อมต่อฐานข้อมูลสาธารณะจริง 5 แหล่ง (ฟรี 100% ไม่ต้องใช้ API Key)
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ อนุมัติโดย Founder (Gate 2)
- **ตัดสินใจ:** เชื่อมต่อ 5 แหล่งข้อมูลจริงที่ผ่านการทดสอบ Live Probe แล้ว:
  1. ThaiWater `public/waterlevel?province_code=95` (14 สถานีวัดระดับน้ำ)
  2. ThaiWater `public/rain_24h?province_code=95` (87 สถานีฝนจริง ครบทั้ง 8 อำเภอรวม อ.กาบัง)
  3. ThaiWater `analyst/dam` (เขื่อนบางลาง กฟผ. รายชั่วโมง + กรมชลประทาน รายวัน)
  4. Open-Meteo Weather Forecast (`CC BY 4.0`, พยากรณ์ฝน 24–72 ชม. ทั้ง 8 อำเภอ)
  5. Open-Meteo Flood / GloFAS v4 (`CC BY 4.0`, พยากรณ์ปริมาณน้ำท่า 7 วัน ลุ่มน้ำปัตตานี & สายบุรี)
- **เหตุผล:** ทำให้ตัวแปร `W`, `R`, `F`, `D` ทำงานด้วยข้อมูลจริงทั้งหมดทันที ปิดจุดบอด อ.กาบัง (0 สถานีวัดน้ำแต่มี 4 สถานีฝน) และให้ Lead-Time เตือนภัยล่วงหน้าได้จริงโดยต้นทุน ฿0
- **กระทบ:** `backend/pipeline.py`, `backend/registry/amphoes.yaml`, `docs/02-data-discovery-report.md`

## DEC-012 — อัปเกรดสูตรแจ้งเตือนล่วงหน้าเป็น `formula_version = 2`
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ อนุมัติโดย Founder (Gate 2)
- **ตัดสินใจ:**
  - สูตรหลัก: `Score = clamp(round(100 * (0.45*W + 0.22*R + 0.13*F + 0.10*D + 0.10*C), 1), 0, 100)`
  - `W` รวมโบนัสอัตราการขึ้นของน้ำ (`dH/dt >= 0.30 ม./รอบ` → +0.15, `>= 0.15 ม./รอบ` → +0.08, clamp 0..1)
  - `R = clamp(max(rain_1h / 60, rain_24h / 150), 0, 1)` จาก 87 สถานีฝนจริง
  - `F = clamp(forecast_24h / 120, 0, 1)` จาก Open-Meteo รายอำเภอ
  - `D` = สัญญาณเขื่อนบางลางสำหรับอำเภอท้ายเขื่อน (บันนังสตา 2–4 ชม., กรงปินัง 4–6 ชม., เมืองยะลา 6–12 ชม.): `dam_spilled > 0` → `D = 1.0` + บังคับขั้นต่ำ Level 3 (เตือนภัยล่วงหน้า); `storage >= 85%` หรือ `release >= 20 MCM/day` → `D = 0.75`; `storage >= 75%` หรือ `release >= 12 MCM/day` → `D = 0.45`; นอกนั้น scale ตามสัดส่วน (อำเภอนอกท้ายเขื่อน `D = 0`)
  - `C = clamp(report_count_60min / 5, 0, 1)`
  - Flash Flood Override (บันนังสตา, กรงปินัง, เบตง, กาบัง, ธารโต): `R >= 0.7` (+1), `C >= 0.6` (+1), `dH/dt >= 0.30` (+1) รวมสูงสุด +2 ไม่เกิน Level 5
  - กฎกัน False Alarm ("ฝนอย่างเดียวไม่ Push"): Push เมื่อ Level ≥ 2 และมีสัญญาณหลัก (`W > 0` หรือ `situation_level >= 2` หรือ `D >= 0.45` หรือ `C >= 0.6` หรือกรณีเขต Flash Flood ที่ไม่มีสถานีวัดน้ำเช่น กาบัง เมื่อ `R >= 0.8` ร่วมกับ `F >= 0.5`)
- **เหตุผล:** สะท้อนกายภาพจริงของลุ่มน้ำปัตตานี–สายบุรี แจ้งเตือนล่วงหน้าได้ 2–12 ชม. ก่อนน้ำล้นตลิ่ง พร้อมควบคุม False Alarm
- **กระทบ:** `backend/pipeline.py`, `mobile/app/lib/services/alert_engine.dart`, `docs/04-core-methodology.md`, `docs/specs/spec-multisource-early-warning-v2.md`

## DEC-013 — แก้ไขเบอร์โทรศัพท์ฉุกเฉินและมาตรฐานข้อมูลศูนย์พักพิง (Zero-Hallucination Rule)
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ อนุมัติโดย Founder (Gate 2)
- **ตัดสินใจ:** แก้ไขข้อผิดพลาดที่ระบุ `1677` เป็นกรม ปภ. → เปลี่ยนเป็นข้อมูลที่ตรวจสอบยืนยันแล้ว: **1784** (สายด่วนนิรภัย กรม ปภ. + LINE `@1784DDPM`), **073-203559** (สำนักงาน ปภ.ยะลา 073-203559–64), **073-212345** (ปภ.เทศบาลนครยะลา 24 ชม.), **1669** (เจ็บป่วยฉุกเฉิน สพฉ.), **199** (ดับเพลิง/ภัยพิบัติ), **191** (ตำรวจ), **073-340141** (ศูนย์บรรเทาสาธารณภัย มทบ.46), **073-228934** (รพ.ยะลา), **1677** (ร่วมด้วยช่วยกัน) และติดป้ายสถานะ `verified` / `pending_ddpm_verify` บนจุดพักพิงทุกแห่ง
- **เหตุผล:** ป้องกันความเข้าใจผิดในสถานการณ์วิกฤตชีวิต
- **กระทบ:** `backend/registry/contacts.yaml`, `backend/registry/shelters.yaml`, `mobile/app/lib/config/app_config.dart`, `mobile/app/lib/screens/sos_screen.dart`, `mobile/app/lib/screens/shelters_screen.dart`

## DEC-014 — Google Maps Foundation + GeoJSON 8 อำเภอ + เวลาไทย UTC+7 + 4 ภาษา + Phase 2 Cloud Bridge
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ อนุมัติโดย Founder
- **ตัดสินใจ:**
  1. ใช้ **Google Maps** เป็นแผนที่ฐานหลักพร้อมขอบเขตจริง 8 อำเภอ จ.ยะลา (`yala_amphoes.geojson`, 13.9 KB) ระบายสีตามระดับแจ้งเตือน 1–5 และใช้ Google Maps Directions URL (Free SKU) นำทางไปยัง **ศูนย์พักพิง**
  2. แสดงเวลาอัปเดตทุกจุดเป็น **เวลาประเทศไทย (UTC+7)** อย่างชัดเจน และปรับกราฟพยากรณ์ฝนรายชั่วโมงเป็นแถบเลื่อนลงมาพร้อมช่องเวลา (UTC+7)
  3. รองรับเมนูเลือกภาษา **4 ภาษา** (`ไทย`, `English`, `中文`, `Bahasa Melayu`) ทั้งใน iOS Prototype และ Flutter App
  4. ดำเนิน **Phase 2 Cloud Bridge**: สร้าง Supabase Schema + RLS + PDPA 90-day retention (`supabase/migrations/0001_initial_yala_flood_schema.sql`), Atomic CDN Publisher (`backend/publish_supabase.py`), Flutter `SnapshotService` (CDN + Offline Asset), และหน้า Legal Web PDPA/Terms (`web/` + GitHub Pages workflow)
- **กระทบ:** `backend/registry/yala_amphoes.geojson`, `backend/publish_supabase.py`, `supabase/migrations/`, `web/`, `mobile/preview/`, `mobile/app/lib/`

## DEC-015 — UX v3 สำหรับประชาชน: แผนที่เฉพาะยะลา 3 ระดับความสูง (อำเภอ→ตำบล→หมู่บ้าน), ย้ายข้อมูลไปแถบ "ข้อมูล", ศูนย์พักพิงอ้างอิงเดิม, ลิงก์ LINE/Facebook ที่ตรวจสอบ HTTP 200 แล้ว, และซ่อนภาษาเทคนิค
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ อนุมัติโดย Founder
- **ตัดสินใจ:**
  1. เปลี่ยนชื่อแถบหัวบนสุดและชื่อแอปเป็น **`แจ้งเตือนน้ำท่วมยะลา`**, เปลี่ยนแถบ 1 เป็น **`แผนที่`**, และย้ายกรอบ **เขื่อนบางลาง** ขึ้นมาด้านบนต่อจากแถบหัวเรื่อง
  2. แผนที่ Google Maps แสดง **เฉพาะเขต จ.ยะลา** (Mask พื้นที่นอกจังหวัด + ล็อกขอบเขต) พร้อมข้อมูลจริง **8 อำเภอ → 58 ตำบล (`yala_subdistricts.geojson`) → 449 หมู่บ้าน (`yala_villages.json`, DOPA)** เสริมความสูงภูมิประเทศจริงจาก Open-Meteo Copernicus DEM (MSL) เพื่อระบายสีระดับน้ำท่วมถึงตามความสูงพื้นที่เทียบระดับน้ำแม่น้ำ และกดขยาย/ย้อนกลับได้ครบทั้ง 3 ระดับ
  3. ย้ายกราฟพยากรณ์ฝนรายชั่วโมง (UTC+7), สรุป 8 อำเภอ และรายการสถานี 14 แห่งไปรวมที่แถบ 2 เปลี่ยนชื่อเป็น **`ข้อมูล`**
  4. สืบค้นและรวบรวมศูนย์พักพิงที่เคยใช้รับผู้ประสบภัยน้ำท่วม จ.ยะลา (พ.ศ. 2567–2568) ครบทั้ง 8 อำเภอ (เช่น วัดนิโรธสังฆาราม ต.สะเตง, วัดรังสิตาวาส ต.กายูบอเกาะ อ.รามัน, อาคารอเนกประสงค์/หอประชุมอีก 6 อำเภอ) โดยเอาป้าย `"ชื่อทางการ (พิกัดโดยประมาณ)"` ออก และติดป้าย **`อ้างอิงจากข้อมูลเดิม รอยืนยัน`** สำหรับศูนย์ต่างอำเภอ
  5. เพิ่มช่องทาง **LINE** และ **Facebook** ที่ตรวจสอบการเข้าถึงจริง (`HTTP 200 OK`) ใน `contacts.yaml` v3, iOS Prototype และ `SosScreen` (`@1784DDPM`, `@yalacity`, `facebook.com/DDPMNews`, `thainems`, `pryalahospital`, `ruamduay`) โดยตัดลิงก์ที่ไม่ตอบสนอง (`niems.go.th` timeout, `disaster.go.th` 403) ออก
  6. ซ่อนศัพท์เทคนิค (`formula_version`, สูตร `W/R/F/D/C`, คะแนนดิบ, `SHA-256`, `Degraded`) ออกจากหน้าจอประชาชน ขณะยังคงตรรกะ `formula_version = 2` และชุดทดสอบ parity เบื้องหลัง 100%
  7. เพิ่มสวิตช์แยกในหน้าตั้งค่า: **เปิด/ปิดเสียงแจ้งเตือน** (`!quietMode`) และ **เปิด/ปิดข้อความ Notification** (`pushEnabled`)
- **กระทบ:** `backend/registry/yala_subdistricts.geojson`, `backend/registry/yala_villages.json`, `backend/registry/contacts.yaml`, `backend/registry/shelters.yaml`, `mobile/preview/serve.py`, `mobile/preview/index.html`, `mobile/app/ios/Runner/Info.plist`, `mobile/app/lib/`, `mobile/app/assets/geo/`, `web/`

## DEC-016 — ปิดงานวิศวกรรม Phase 3 & 4 Pre-Release ครบทุกชิ้น (iOS App Store Readiness, FCM Topic Engine, Privacy Manifest, Launch Kit และ Independent QA `PASS`)
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ อนุมัติโดย Founder (แยกดำเนินงานคู่ขนาน Track 1 Founder / Track 2 AI Team) · Independent QA **`PASS`** (`docs/qa/audit-2026-11-24-v3-pre-release.md`)
- **ตัดสินใจ:**
  1. **iOS App Store Readiness:** สร้างไอคอนแอปจริง 15 ขนาด (No-Alpha, `1024×1024` ผ่าน `sips`), สร้างและลงทะเบียน `PrivacyInfo.xcprivacy` ใน `Runner.xcodeproj/project.pbxproj` (`plutil -lint OK`), เพิ่ม `ITSAppUsesNonExemptEncryption=false` และ `UIBackgroundModes=[remote-notification]`, และจัดให้ Bundle ID (`net.yala.floodapp`) และเวอร์ชัน (`0.4.0+4`) ตรงกันทุกไฟล์
  2. **FCM Topic Push รายอำเภอ (ASCII Standard):** จัดทำระบบติดตามหัวข้อ `yala_flood_all` + 8 อำเภอ (`yala_flood_<slug>`) ตรงกัน 100% ระหว่าง `mobile/app/lib/services/notification_service.dart` และ `backend/notify_fcm.py` (รองรับ Cooldown 30 นาที, หมดอายุ Hysteresis 2 ชม., Escalation ทันที, เก็บสถานะข้ามรอบด้วย `actions/cache@v4`, และ Fail-Closed เมื่อ SHA-256 ไม่ตรง) พร้อมรองรับการปิดเสียงจริงบน iOS/Android

## DEC-017 — Pre-TestFlight Lean, Stability, iOS APNs & Security Hardening + Independent QA v4 `PASS`
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ ผ่าน Independent QA Re-Audit **`PASS`** (`docs/qa/audit-2026-11-24-v4-testflight-hardening.md`)
- **ตัดสินใจ:** ก่อนอัปโหลดบิลด์ `0.4.0+4` ขึ้น Apple TestFlight ได้ปรับจูนความลีน เสถียรภาพบน iPhone จริง และความปลอดภัยครบทุกจุด:
  1. **iOS Push Reliability & Lean Topic Sync:** รอ APNs Token บน iOS/macOS แบบมีเพดาน (6s) ก่อนเปิด `_pushConfigured` และ subscribe topic, ฟัง `onRegistered` เพื่อ re-sync อัตโนมัติ, ย้าย `initializePush` เป็น non-blocking หลังเปิดหน้าจอ, และบันทึกหัวข้อใน `SharedPreferences` ลดการยิง FCM ซ้ำตอนเปิดแอปจาก 9 ครั้ง → 0 ครั้ง
  2. **Lean Startup & Lifecycle Refresh:** ยกเลิกการโหลด CDN ซ้ำ 2 รอบตอนเปิดแอป (`hydrate()` โหลด 3 ชั้นแผนที่ + แคช/Bundled แบบขนาน แล้วค่อย `refresh()` 1 ครั้ง), เชื่อม `WidgetsBindingObserver` รีเฟรชเมื่อกลับมาเปิดแอปตาม `settings.refreshMinutes`, และปิด HTTP client ใน `dispose()`
  3. **Client Security & PDPA Completeness:** บังคับ `https://` บน CDN + ดึง `manifest.json` และ `latest.json` ขนานพร้อม `utf8.decode`, ตรวจขอบเขตพิกัดยะลา (`5.5–7.2`, `100.5–101.9`) + กัน `TypeError`/`NaN` แบบ Fail-Closed, ตั้ง GPS timeout 15 วินาที, sanitize เบอร์ `tel:`, บังคับ `https` บนลิงก์ภายนอก, และลบ `subscribedTopicPrefsKey` ใน `LocalStore.deleteAllUserData()`
  4. **Xcode Signing & Production IPA:** สร้าง `Runner.entitlements` (`aps-environment`), ผูก `GoogleService-Info.plist`, ตั้ง Automatic Signing (`4884CSRPSY`), และสร้าง Release IPA ชี้ไปที่ Supabase CDN จริง (`https://ibrdiroqzgqykxpttafj.supabase.co/storage/v1/object/public/snapshots`) ผ่าน `pytest 28/28`, `flutter analyze 0 issues`, `flutter test 50/50`
- **กระทบ:** `mobile/app/lib/main.dart`, `mobile/app/lib/config/app_config.dart`, `mobile/app/lib/services/notification_service.dart`, `mobile/app/lib/services/snapshot_service.dart`, `mobile/app/lib/services/thai_water_service.dart`, `mobile/app/lib/services/local_store.dart`, `mobile/app/lib/state/alert_provider.dart`, `mobile/app/lib/screens/sos_screen.dart`, `mobile/app/lib/screens/shelters_screen.dart`, `mobile/app/test/security_and_hardening_test.dart`, `mobile/app/ios/Runner/Runner.entitlements`, `mobile/app/ios/Runner.xcodeproj/project.pbxproj`
  3. **Accessibility & Fail-Closed Client Cache:** เพิ่ม `largeTextMode` (โหมดตัวอักษรใหญ่ผู้สูงอายุ) + 4-language `Locale` binding ใน `main.dart`, อัปเกรด `SnapshotService` ให้ตรวจ `manifest.json` `content_hash` + `province.code == '95'` และแคช Snapshot ที่ผ่านการตรวจในเครื่อง (`AppConfig.cacheSnapshotKey`), และจำกัด `community_reports` RLS ไม่ให้เปิดเผย `device_hash` (สร้าง `public_community_reports` view)
  4. **CI/CD & Founder Launch Kit:** เพิ่ม `.github/workflows/ci.yml`, สคริปต์ `mobile/app/scripts/release_preflight.sh`, และชุดเอกสารพร้อมใช้ (`docs/launch/founder-action-guide.md`, `docs/launch/app-store-metadata.md`, `docs/launch/ddpm-yala-verification-letter.md`)
- **กระทบ:** `mobile/app/ios/`, `mobile/app/lib/`, `mobile/app/scripts/`, `backend/notify_fcm.py`, `supabase/migrations/`, `.github/workflows/`, `docs/launch/`, `docs/qa/`

## DEC-018 — อัปเกรดสูตรเตือนภัย `formula_version = 3` (อิงบทวิจัยน้ำท่วมยะลา 2567–2568) และ UX v4 ครบ 8 รายการ (Dark Mode, ขอบเขตเว้าโค้ง GADM 4.1, ชั้นสีไล่ระดับความสูง DEM, ป้ายชื่อสถานีจริง, หมุด/GPS ผู้ใช้, คำอธิบายระดับแจ้งเตือน และแปลครบ 4 ภาษา)
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ ผ่าน Independent QA Re-Audit **`PASS`** (`docs/qa/audit-2026-11-24-v5-formula3-ux4.md`) · บิลด์ `0.5.0+5` · ผ่าน `pytest 42/42`, `flutter analyze 0 issues`, `flutter test 66/66`
- **ตัดสินใจ:**
  1. **อัปเกรดสูตรเตือนภัยเป็น `formula_version = 3` (Python ↔ Dart Parity 100%):** สังเคราะห์จาก `docs/วิจัยระบบเตือนภัยน้ำท่วมยะลา-กรอบข้อมูลและเกณฑ์คำนวณ.md` เพิ่มเกณฑ์ระดับน้ำรายสถานี สทภ.8 ปี 2568 (`X.40A: 15.50/16.50 ม.`, `X.77: 38.00/39.70 ม.`, `X.273: 15.00/16.50 ม.`), น้ำหนัก 6 สัญญาณ (`0.38W + 0.22R + 0.10A + 0.12F + 0.10D + 0.08C`), ฝนสะสมหลายช่วงเวลา (`R1/R24/R72`), ความชื้นดินสะสม `API_7d` จาก Open-Meteo `past_days=7`, โบนัส GloFAS v4, สัญญาณน้ำไหลเข้าเขื่อนบางลาง (`inflow_daily >= 50/90 MCM`), Physical Bank-Overflow Override (แก้ช่องโหว่ พ.ย. 2568 ที่ ชป. ไม่มี `situation_level`), Urban Pluvial Override (เมืองยะลา/รามัน/ยะหา ฝน 3 วัน 333.8 มม. แม้อ่างบางลาง 57%), Sensor-Gap Fallback + ระดับความเชื่อมั่น (`confidence`), และขยาย Hysteresis เป็น 3 ชม.
  2. **แก้ไข iOS Dark Mode Contrast ครบทุกหน้าจอและแผนที่:** ปรับป้ายชื่ออำเภอ/ตำบล/หมู่บ้าน/สถานีบนแผนที่ให้ใช้พื้นหลัง `#0F172A` + ตัวอักษรขาวในโหมดมืด และพื้นขาว + ตัวอักษร `#0F172A` ในโหมดสว่าง พร้อมปรับสีข้อความ/แบนเนอร์/กราฟ `_LevelTrendPainter`/การ์ดในทุกแท็บให้ผ่านเกณฑ์คอนทราสต์ชัดเจน
  3. **เส้นขอบเว้าโค้งจริงตามพื้นที่อ้างอิง:** เปลี่ยนขอบเขต 8 อำเภอ (เฉลี่ย 140 จุด/อำเภอ) และ 58 ตำบล (เฉลี่ย 42.2 จุด/ตำบล สูงสุด 181 จุด) เป็นขอบเขตเว้าโค้งความละเอียดสูงจาก GADM 4.1 พร้อมสร้างโซนหมู่บ้านเว้าโค้งตามภูมิประเทศ (`yala_village_zones.geojson`, 422 โซน) ภายในขอบเขตตำบลจริง
  4. **ป้ายสถานีชื่อจริง:** ปรับ `StationMarker` แสดงชื่อสถานีจริง (เช่น `บ้านปายอยือนิ` แทนรหัส `X.273`) รองรับทั้ง 4 ภาษา
  5. **คำอธิบายระดับการแจ้งเตือน 1–5 ในแถบตั้งค่า:** เพิ่มการ์ดอธิบายความหมาย สี เกณฑ์ และวิธีปฏิบัติตัวครบทั้ง 5 ระดับ พร้อมคำอธิบายชั้นสีไล่ระดับความสูงบนแผนที่
  6. **Layer สีไล่ระดับจริงตามค่าความสูงภูมิประเทศ (ม.รทก.):** เก็บข้อมูล Copernicus DEM ครบ 100% (`1,607/1,607` เซลล์ในยะลา) สร้าง `yala_elevation_zones.geojson` (356 โซนความสูง) และ `yala_dem_grid.json` ระบายสีไล่ระดับจริงจากที่ราบลุ่มริมแม่น้ำถึงภูเขาเทียบระดับน้ำแม่น้ำล่าสุด
  7. **พิกัด GPS เครื่องผู้ใช้ & ปักหมุดบนแผนที่:** เพิ่มปุ่ม "ตำแหน่งของฉัน" (ขอ PDPA Consent ก่อนทุกครั้ง) และโหมดปักหมุด/กดค้างบนแผนที่ คำนวณอำเภอ/ตำบล, ความสูงพื้นที่จริง (ม.รทก.) แบบออฟไลน์, สถานีใกล้สุด, ส่วนต่างความสูงกับระดับน้ำ (`+/- ม.`) และระดับแจ้งเตือนเฉพาะจุด (ลบออกทั้งหมดเมื่อกดลบข้อมูล PDPA)
  8. **แปลครบ 4 ภาษาเต็มรูปแบบ (`th`/`en`/`zh`/`ms`):** แปลข้อความ UI, ป้ายชื่อสถานี 14 แห่ง, 8 อำเภอ, ตำบล/หมู่บ้าน, 12 ศูนย์พักพิง, 9 ช่องทางฉุกเฉิน, ระดับแจ้งเตือน 1–5, ประเภท/สถานะ SOS, แบนเนอร์ และกราฟครบทุกหน้าจอ
- **กระทบ:** `backend/pipeline.py`, `backend/notify_fcm.py`, `backend/registry/stations.yaml`, `backend/registry/yala_*.geojson`, `backend/registry/yala_dem_grid.json`, `backend/tests/test_pipeline.py`, `mobile/app/assets/geo/`, `mobile/app/assets/snapshots/`, `mobile/app/lib/`, `mobile/app/test/`, `docs/specs/spec-early-warning-v3-and-ux-v4.md`

## DEC-019 — ปลดล็อคส่ง SOS จริง (ทางเลือก C — Hybrid v1.0): Smart SOS Dispatch แบบ Zero-Server PII + รายงานจุดน้ำท่วมชุมชน Tier C (Supabase RLS + PDPA 90 วัน)
- **วันที่:** 2026-11-24
- **สถานะ:** ✅ อนุมัติ Gate 2 โดย Founder · ผ่าน Independent QA Re-Audit **`PASS`** (`docs/qa/audit-2026-11-24-v6-sos-option-c.md`) · เวอร์ชัน `1.0.0+7` · ผ่าน `pytest 47/47`, `flutter analyze 0 issues`, `flutter test 77/77`, `plutil -lint OK`
- **ตัดสินใจ:**
  1. **ปลดล็อค Smart Real SOS Dispatch (Zero-Server PII):** เปลี่ยนหน้า SOS จากบันทึกในเครื่องอย่างเดียวเป็นการสร้างชุดข้อความ SOS ครบถ้วน (ประเภทเหตุ, พิกัด GPS ±ความแม่นยำ, ลิงก์ Google Maps, อำเภอ/ตำบล/ความสูงพื้นที่ MSL เทียบระดับน้ำจากข้อมูลออฟไลน์, เบอร์โทร และรายละเอียดเพิ่มเติม) ส่งออกจริงทันทีผ่าน **SMS (`sms:?body=` เข้ารหัส `%20` ปลอดบั๊ก `+` บน iOS ใช้ได้แม้เน็ตล่ม)**, **LINE Share (`https://line.me/R/share`)**, **คัดลอก+เปิด LINE ทางการ (`@1784DDPM`, `@yalacity`)** และ **โทรด่วน (`1784` / `073-203559` / `1669`)** พร้อมแถบยืนยันสถานะแบบติดขอบบนใน Modal Sheet และเก็บประวัติ/เบอร์โทรไว้ในเครื่องเท่านั้น
  2. **เปิดใช้รายงานสถานการณ์น้ำชุมชน (Tier C — Anonymous Supabase RPC):** เชื่อมต่อ `submit_community_report` และวิว `public_community_reports` ใน Supabase Schema เดิม (ปัดเศษพิกัด ~110 ม. ทศนิยม 3 ตำแหน่ง, รหัส `device_hash` SHA-256 64 ตัวอักษรจาก Salt ในเครื่องที่ลบทิ้งได้ในปุ่ม PDPA, ไม่ส่งชื่อ/เบอร์โทร, จำกัด 1 ครั้ง/ชม., ลบอัตโนมัติใน 90 วัน, และ Fail-Closed เมื่อไม่ได้ตั้งค่า `YALA_SUPABASE_ANON_KEY`)
  3. **เชื่อม Tier C เข้า Backend Pipeline + PDPA Purge อัตโนมัติ:** เพิ่ม `fetch_community_reports_60m()` ใน `backend/pipeline.py` (กรองเฉพาะ `trust_score >= 3` และอำเภอในยะลาเท่านั้น · degrade อย่างปลอดภัยหาก Supabase ไม่ตอบ · ไม่สามารถเป็นเงื่อนไขเดียวในการสั่ง Level 5) และเรียก `purge_expired_reports` RPC อัตโนมัติหลังอัปโหลด Snapshot ใน `backend/publish_supabase.py` พร้อมบังคับ `https://` ก่อนส่ง `SUPABASE_SERVICE_ROLE_KEY`
  4. **สอดคล้อง App Store & PDPA 100%:** เพิ่ม `sms` ใน `Info.plist`, เพิ่ม `CoarseLocation` + `OtherUserContent` (ไม่ผูกตัวตน/ไม่ติดตาม) ใน `PrivacyInfo.xcprivacy`, อัปเดต `web/privacy.html` และ `docs/launch/app-store-metadata.md` (พร้อม URL GitHub Pages จริง) และปรับเวอร์ชันเป็น `1.0.0+7` พร้อมส่งขึ้น Apple App Store
- **กระทบ:** `docs/specs/spec-sos-dispatch-and-community-reports.md`, `mobile/app/lib/services/sos_dispatch_service.dart`, `mobile/app/lib/services/community_report_service.dart`, `mobile/app/lib/screens/sos_screen.dart`, `mobile/app/lib/state/alert_provider.dart`, `mobile/app/lib/config/app_config.dart`, `mobile/app/lib/services/local_store.dart`, `mobile/app/lib/models/sos_request.dart`, `mobile/app/lib/l10n/app_strings.dart`, `mobile/app/ios/Runner/Info.plist`, `mobile/app/ios/Runner/PrivacyInfo.xcprivacy`, `mobile/app/pubspec.yaml`, `mobile/app/scripts/release_preflight.sh`, `mobile/app/test/sos_and_community_test.dart`, `mobile/app/test/security_and_hardening_test.dart`, `backend/pipeline.py`, `backend/publish_supabase.py`, `backend/tests/test_pipeline.py`, `.github/workflows/data-pipeline.yml`, `web/privacy.html`, `docs/launch/app-store-metadata.md`

## DEC-020 — ปรับปรุงแอป v1.0.1+8 ครบ 6 รายการ (ไอคอนแบบที่ 2, ตัด SOS/UGC 100%, กราฟแท่งฝนแนว iOS Weather, ระยะเหลือถึงตลิ่ง + กราฟย้อนหลัง 7 วัน + อัปเดตทุก 10 นาที, เตือนชัดเจนระดับหมู่บ้าน/ตำบล, ปุ่มโทรศูนย์พักพิงแสดงเบอร์) + ชุดตอบกลับ Apple Guideline 2.1
- **วันที่:** 2026-11-26
- **สถานะ:** ✅ Founder อนุมัติ Gate 1 & 2 (เลือกไอคอนแบบที่ 2 + ยืนยันตัด SOS & Community Report UGC ออกทั้งหมด) · ผ่าน Independent QA Re-Audit v7 **`PASS`** (`docs/qa/audit-2026-11-26-v7-appstore-polish.md`) · ผ่าน `pytest 51/51`, `flutter analyze 0 issues`, `flutter test 84/84`, `plutil -lint OK` · รอ Founder อนุมัติ **Gate 3**
- **ตัดสินใจ:**
  1. **เปลี่ยนไอคอนแอปเป็นแบบที่ 2 (Modernized Reference — "YALA FLOOD" + กระดิ่งเตือนภัย + บ้านสีขาว + คลื่นน้ำท่วม):** สร้างครบทั้ง 15 ขนาดใน `AppIcon.appiconset` (ยืนยัน RGB No-Alpha 100%) รวมถึง `design/app-icon-1024.png` และ `web/icon-512.png`
  2. **ตัดฟีเจอร์ส่งข้อความ SOS และรายงานจุดน้ำท่วมชุมชน (UGC) ออกทั้งหมด (0% UGC · 0% Server PII):** หน้าฉุกเฉินคงเฉพาะแบนเนอร์คำเตือนความปลอดภัยและช่องทางติดต่อทางการที่ยืนยันแล้ว (เบอร์โทร 9 ช่องทาง + LINE + Facebook), หยุดการดึง `fetchRecentReports()` บน `AlertProvider`, ปรับ `Info.plist` (ตัด `sms` และคำอ้าง SOS), ปรับ `PrivacyInfo.xcprivacy` เป็น `NSPrivacyCollectedDataTypes = []` ให้ตรง 100% กับ App Store Connect **"Data Not Collected"**, และอัปเดต `web/privacy.html` + `docs/launch/app-store-metadata.md` (พร้อมคำตอบครบ 6 ข้อตาม Apple Guideline 2.1 และสคริปต์อัดวิดีโอบน iPhone จริง)
  3. **กราฟแท่งพยากรณ์ฝนรายชั่วโมงแนว iOS Weather:** เปลี่ยน `_RainForecastCard` เป็นกราฟแท่งแนวตั้งมุมมนเลื่อนซ้าย-ขวาได้ 24 ชม. พร้อมแกน Y (มม.), ป้าย % โอกาสฝนตก, แตะดูค่ารายชั่วโมง, สีข้อความผ่าน WCAG AA ทั้ง Light/Dark Mode และรองรับจอแคบ 375pt + โหมดตัวอักษรใหญ่ 1.35× โดยไม่ล้น
  4. **สถานีวัดระดับน้ำเน้น "ระยะเหลือถึงตลิ่ง" + กราฟแนวโน้มย้อนหลัง 7 วัน + อัปเดตความละเอียดสูงทุก 10 นาที:**
     - ยืนยันความถี่จริงจาก ThaiWater API v3: **สสน./พพภ. อัปเดตทุก 10 นาที**, **กฟผ./ชป. อัปเดตทุก 1 ชม.** และเชื่อมต่อ Public API `waterlevel_graph` ฟรีเพื่อดึงข้อมูลย้อนหลัง 7 วันเต็มความละเอียด (10 นาที / 1 ชม.)
     - อัปเกรด GitHub Actions Pipeline จากทุก 15 นาที → **ทุก 10 นาที (`*/10 * * * *`)**, ลด CDN `max-age` ของ `latest.json` เหลือ 120 วินาที, และแนบ `history_7d` สำรองใน Snapshot ให้ดูกราฟ 7 วันแบบออฟไลน์ได้ทันที
     - หน้า `AlertsScreen` และ `StationDetailScreen` แสดง **ระยะเหลือถึงตลิ่ง** เป็นตัวเลขหลักตัวใหญ่ พร้อมป้ายความถี่อัปเดตจริง และกราฟโต้ตอบได้ (สลับ `24 ชม.` / `3 วัน` / `7 วัน` + แตะลากดูค่ารายจุด + เส้นประตลิ่ง/เฝ้าระวัง)
  5. **สถานการณ์รายละเอียดระบุชื่อหมู่บ้านและตำบลชัดเจน:** เพิ่ม `watch_areas` ใน `backend/pipeline.py` และ `watchVillagesForAmphoe()` / `watchVillagesNearStation()` ใน `AlertProvider` เพื่อแสดงชื่อหมู่บ้าน (ม.XX) และตำบลที่มีความเสี่ยง/พื้นที่ลุ่มต่ำบนการ์ดสถานการณ์ 8 อำเภอ (รวม อ.กาบัง), การ์ดแจ้งเตือน และหน้าสถานี ครบ 4 ภาษา
  6. **ปุ่มโทรศูนย์พักพิงแสดงเบอร์โทรชัดเจน:** เปลี่ยนข้อความปุ่มเป็น `กดโทร 073-212345` / `กดโทร 073-203559` (รองรับ EN/ZH/MS พร้อม `FittedBox` ป้องกันข้อความตัดขาด)
- **กระทบ:** `backend/pipeline.py`, `backend/publish_supabase.py`, `backend/tests/test_pipeline.py`, `.github/workflows/data-pipeline.yml`, `design/app-icon-1024.png`, `web/icon-512.png`, `web/privacy.html`, `docs/launch/app-store-metadata.md`, `docs/specs/spec-v1-0-1-appstore-polish.md`, `docs/qa/audit-2026-11-26-v7-appstore-polish.md`, `mobile/app/pubspec.yaml`, `mobile/app/ios/Runner/Info.plist`, `mobile/app/ios/Runner/PrivacyInfo.xcprivacy`, `mobile/app/ios/Runner/Assets.xcassets/AppIcon.appiconset/`, `mobile/app/assets/snapshots/`, `mobile/app/lib/config/app_config.dart`, `mobile/app/lib/l10n/app_strings.dart`, `mobile/app/lib/models/station.dart`, `mobile/app/lib/models/flood_snapshot.dart`, `mobile/app/lib/services/thai_water_service.dart`, `mobile/app/lib/state/alert_provider.dart`, `mobile/app/lib/screens/alerts_screen.dart`, `mobile/app/lib/screens/station_detail_screen.dart`, `mobile/app/lib/screens/sos_screen.dart`, `mobile/app/lib/screens/shelters_screen.dart`, `mobile/app/lib/screens/app_shell.dart`, `mobile/app/test/app_smoke_test.dart`, `mobile/app/test/sos_and_community_test.dart`, `mobile/app/test/v1_0_1_improvements_test.dart`

## DEC-021 — อัปเกรดเกณฑ์แจ้งเตือน 5 ระดับเป็น `formula_version = 4` (Water-Stage Primary + แก้บั๊กสเกล ThaiWater `situation_level` 1–5 + แบบที่ 1 เตือนฝน/เขื่อนสูงสุด Lv 3 + คง Hysteresis 3 ชม.)
- **วันที่:** 2026-11-27
- **สถานะ:** ✅ Founder อนุมัติ **Gate 2 & Gate 3** (แบบที่ 1 + คง Hysteresis 3 ชม.) · ผ่าน Independent QA Re-Audit v8 **`PASS`** (`docs/qa/audit-2026-11-27-v8-formula-v4.md`) · ผ่าน `pytest 67/67`, `flutter analyze 0 issues`, `flutter test 99/99` · Push GitHub (`403b8a7`) และอัปโหลด TestFlight **`1.0.1 (Build 9)`** สำเร็จสมบูรณ์ (`** EXPORT SUCCEEDED **`)
- **ตัดสินใจ:**
  1. **เกณฑ์ระดับน้ำ 5 ระดับหลัก (`compute_alert_v4` ↔ `AlertEngine.assessV4` · 100% Python ↔ Dart Parity `TV4-1`–`TV4-14`):** กำหนด `watch = watch_m`, `crit = critical_m ?? bank_m`, `mid = (watch + crit) / 2`, `high = (mid + crit) / 2` และช่วงทรงตัว `steadyBand = ±0.05 ม.`
     - **ระดับ 1 ปกติ:** `H < watch` (ต่ำกว่าเส้นเฝ้าระวัง)
     - **ระดับ 2 เฝ้าระวัง:** `watch <= H < mid` และแนวโน้ม side way / ลดลง / ขึ้นช้า (`dH < +0.15`)
     - **ระดับ 3 เตือนภัย:** `mid <= H < high` (อยู่ที่เส้นกึ่งกลางระหว่างเฝ้าระวังและตลิ่ง) หรือ `watch <= H < mid` พร้อมขึ้นเร็ว (`dH >= +0.15`)
     - **ระดับ 4 เตือนภัยสูง:** `high <= H < crit` (สูงกว่าเส้นกึ่งกลางเข้าใกล้ตลิ่ง `75%–99%`) หรือ `mid <= H < high` พร้อมพุ่งขึ้นรุนแรง (`dH >= +0.30`)
     - **ระดับ 5 อันตราย:** `H >= crit` (แตะหรือเลยเส้นตลิ่ง / เกณฑ์วิกฤต สทภ.8)
  2. **แก้บั๊กสเกล `situation_level` ของ ThaiWater (1–5):** สสน. นิยาม `1=น้อยวิกฤต ≤10%`, `2=น้อย 10–30%`, `3=ปกติ 30–70%`, `4=มาก 70–100%`, `5=ล้นตลิ่ง >100%` — แก้ทั้ง `normalize()` (`1 <= sit <= 5`), `compute_alert_v4`, `assessV4`, `RiskLevel.fromSituation`, `AlertLevel.fromSituation`, และ `Station.riskLevel` ให้ `1–3` ไม่ใช่สัญญาณน้ำท่วม, `4` ใช้เป็น Fallback เฝ้าระวังเฉพาะสถานีไร้ตลิ่ง (ไม่หลอกดันสถานีต่ำกว่าเส้นเฝ้าระวังเป็นเตือนภัยสูง), และ `5` ยืนยันล้นตลิ่งระดับ 5
  3. **แบบที่ 1 — เตือนภัยล่วงหน้าจากฝน/เขื่อน สูงสุดระดับ 3 พร้อมระบุเหตุผลชัดเจน:** ฝนท่วมขังเขตเมือง (`Urban Pluvial`), น้ำป่า 5 อำเภอลาดชัน (รวม อ.กาบังที่ไร้สถานีน้ำ), และเขื่อนบางลางเปิด Spillway ยังเตือนล่วงหน้าได้แต่จำกัดเพดานที่ **ระดับ 3 (`early_warning_level <= 3`)** พร้อมส่ง `alert_basis = "rain_dam_early_warning"`, แสดงป้าย `"เตือนภัยล่วงหน้าจากฝน/เขื่อน"` ใน `AlertsScreen` (4 ภาษา) และแนบในหัวข้อ FCM ทั้งรายอำเภอและ `yala_flood_all`
  4. **คง Hysteresis 3 ชม. & Cooldown 30 นาที + อัปเกรด UI ครบ 5 ระดับ:** เพิ่ม `RiskLevel.high` (Lv 4) ให้ตรง 1:1 กับ `AlertLevel` 1–5, เพิ่มเส้นประ **กึ่งกลาง (`mid`)** สีส้มบนกราฟ `StationDetailScreen`, อัปเดตคำอธิบาย 5 ระดับครบ 4 ภาษาใน `AppStrings`, และเพิ่มตัวเลือก `5 — อันตราย` + clamp dropdown ใน `SettingsScreen`
- **กระทบ:** `docs/specs/spec-water-stage-alert-v4.md`, `docs/qa/audit-2026-11-27-v8-formula-v4.md`, `backend/pipeline.py`, `backend/notify_fcm.py`, `backend/tests/test_pipeline.py`, `backend/output/{latest.json,manifest.json,snapshot-20261127-063500-f1813715.json}`, `mobile/app/assets/snapshots/{latest.json,manifest.json}`, `mobile/app/lib/config/app_config.dart`, `mobile/app/lib/models/{risk_level.dart,station.dart,flood_snapshot.dart}`, `mobile/app/lib/services/{alert_engine.dart,notification_service.dart}`, `mobile/app/lib/state/alert_provider.dart`, `mobile/app/lib/l10n/app_strings.dart`, `mobile/app/lib/screens/{station_detail_screen.dart,alerts_screen.dart,settings_screen.dart}`, `mobile/app/test/{alert_engine_test.dart,station_parse_test.dart,thai_water_service_test.dart,app_smoke_test.dart}`

## DEC-022 — Gate 2 `formula_version = 5`, Curved Zero-Overlap Boundaries, Official Thai Copy, Rain `%` Chart, Offline-First Guides, Lean Hygiene & Charter v3.0
- **วันที่:** 2026-11-27 · **สถานะ:** `ACCEPTED (Gate 2 Approved · Independent QA v9 PASS)`
- **การตัดสินใจ:**
  1. **อัปเกรดเป็น `formula_version = 5` (Unified Impact-Based Early Warning Framework):** ปรับฐาน `PAT002 watch_m = 13.30 m`, ติดธง `FOP045 datum_unverified = true`, ยกระดับเตือนล่วงหน้า Layer 1 สูงสุดถึงระดับ 4 (`time_to_bank_h <= 6 ชม.` / น้ำไหลเข้าเขื่อนบางลาง `>= 90 ล้าน ลบ.ม./วัน` / ฝนเมือง 72 ชม. `>= 300 มม.`) โดยสงวนระดับ 5 เฉพาะน้ำล้นตลิ่งจริง, และใช้เมทริกซ์ภูมิประเทศ Layer 2 (`Zone A / B / C`) ครบทั้ง 449 หมู่บ้าน + 356 DEM bands พร้อมข้อความแนะนำทางเลือก ก สำหรับพื้นที่สูง (Zone C)
  2. **ขอบเขตเว้าโค้งไร้การซ้อนทับ (`GeoThai/boundaries` + Exact Planar Half-Edge):** เปลี่ยนมาใช้ขอบเขต 8 อำเภอ / 58 ตำบล (`6,075` จุดเว้าโค้งตาม DOPA) ที่มีค่าคลาดเคลื่อนพื้นที่อำเภอ-ตำบล `0.000000%` (แก้บั๊กธารโต `+32.56%` / เบตง `-18.69%`) และแบ่งเขต 444 โซนหมู่บ้าน (`468` วงแหวน ทศนิยม 6 ตำแหน่ง) แบบเวกเตอร์โค้งแนบสนิทขอบตำบล `0` self-intersections และ `0` pairwise crossings
  3. **ภาษาราชการ กระชับ เข้าใจง่าย (4 ภาษา):** ปรับข้อความระดับเตือนภัย Push/UI ทั้งหมดให้สอดคล้องมาตรฐาน ปภ./สสน. ไม่มีคำสแลงหรือศัพท์สูตรเทคนิค ซิงก์ครบ `th`/`en`/`zh`/`ms`
  4. **กราฟพยากรณ์ฝน 24 ชม. แสดง `%` ครบทุกชั่วโมง:** แก้ `_RainForecastCard` ให้แสดงทั้งปริมาณฝน (`mm`) และโอกาสฝนตก (`0%–100%`) ครบทุกแท่งชั่วโมงพร้อมรองรับจอแคบ `375pt` / `1.35×`
  5. **คู่มือใช้แอป + คู่มืออพยพแบบ Hybrid Offline-First:** ฝังคู่มือ 2 แท็บ 100% ออฟไลน์ในแอป (`guide_screen.dart` ครบ 4 ภาษา) เพื่อให้เปิดอ่านได้แม้เน็ต/ไฟฟ้าล่มขณะน้ำท่วม พร้อมหน้าเว็บสำรอง `web/guide.html` สำหรับแชร์และพิมพ์ โดยอ้างอิงแนวทาง ปภ. และ สพฉ. 1669 เท่านั้น
  6. **ลีนโปรแกรม (Zero-Bloat):** ลบสูตรเก่า `v2/v3/v4`, ลบ 5 ไฟล์ Dart ที่ไม่ใช้งานแล้ว (`sos_request.dart`, `sos_dispatch_service.dart`, `community_report_service.dart`, `rain_forecast.dart`, `rain_forecast_service.dart`), ลบคีย์แปลภาษา ~400 บรรทัด, ลบ snapshot เก่า 11 ไฟล์ และลบโฟลเดอร์ `./build/`
  7. **ยกระดับกฎการทำงานทีม AI เป็น Charter v3.0:** อัปเกรด `AGENTS.md`, เพิ่มคลังจดจำข้อผิดพลาด `docs/lessons-learned.md` (`LL-001`–`LL-012`) และทะเบียนแหล่งอ้างอิง `docs/data-provenance.md` บังคับ Verify → Fix → Re-Verify + จัดเก็บหลักฐาน QA อิสระทุกครั้ง
- **เหตุผล:** แก้ปัญหาจุดบอดเชิงอุทกวิทยาและขอบเขตแผนที่จากเวอร์ชันก่อน สร้างความน่าเชื่อถือระดับหน่วยงานทางการ พร้อมให้ประชาชนใช้งานคู่มืออพยพได้แม้ไร้สัญญาณอินเทอร์เน็ต และทำให้โค้ดเบสลีน ปลอดภัย ตรวจสอบย้อนกลับได้ทุกตัวเลข
- **กระทบ:** `AGENTS.md`, `docs/{lessons-learned.md,data-provenance.md,decisions.md,tasks.md,qa/audit-2026-11-27-v9-formula-v5.md}`, `backend/{pipeline.py,notify_fcm.py,registry/*,tests/test_pipeline.py,output/*}`, `mobile/app/{pubspec.yaml,assets/geo/*,assets/snapshots/*,lib/**,test/**}`, `web/{guide.html,index.html}`, `mobile/preview/serve.py`, `tools/dashboard/index.html`, `.github/workflows/data-pipeline.yml`

## DEC-023 — P0–P2 Startup Production & UX Overhaul (CDN-First, CARTO Offline-Cached Basemap, Push Tap Nav, Onboarding + Family Multi-Pin, 1-Tap LINE Share Card, Offline Voice Briefing & Backtest 2567–2568 · Apple-First)
- **วันที่:** 2026-11-27 / Gate 3 Released 2026-11-28 · **สถานะ:** ✅ `ACCEPTED & UPLOADED TO TESTFLIGHT 1.0.1 (Build 11) · Independent QA v10 PASS · Android Deferred`
- **การตัดสินใจ:**
  1. **P0.1 CDN-First Mobile Architecture:** `FloodSnapshot` แปลงสถานี 14 แห่ง (`Station.fromSnapshotJson`) และศูนย์พักพิง OTA (`Shelter.fromJson`) โดยตรงจาก `latest.json` บน Supabase CDN เป็นแหล่งหลัก ลดภาระ Thundering Herd ต่อ ThaiWater API และ Fallback เป็น Direct API / Bundled Cache โดยไม่ค้างหน้า Error ว่างเปล่า
  2. **P0.2 Compliant Offline-Caching Basemap:** แทนที่ `mt1.google.com` ด้วยแผนที่ฐาน CARTO Voyager (Light) / Dark Matter (Dark) อ้างอิง OpenStreetMap ที่ถูก ToS 100% พร้อม `CachingTileProvider` แคชลงดิสก์จำกัด 500 ไทล์ (ตรวจ magic bytes + atomic write + async eviction + fallback ออฟไลน์) และลงทะเบียน `NSPrivacyAccessedAPICategoryFileTimestamp` (`C617.1`) ใน `PrivacyInfo.xcprivacy`
  3. **P0.3 Push Tap Navigation & Multi-Topic Family Sync:** เชื่อม `onMessageOpenedApp` / `getInitialMessage` / `_onNotificationTapped` เข้าตัวนำทางใน `main.dart` และรองรับ Multi-Topic FCM ตามรายการจุดครอบครัว พร้อมระบุพฤติกรรม Local Alert vs Server Push ชัดเจนในหน้าตั้งค่า
  4. **P0.4 Backend Ops Resilience:** เพิ่ม HTTPS-only Dead-Man's-Switch (`OPS_HEARTBEAT_URL` / `OPS_ALERT_WEBHOOK_URL`) + `history_7d.json` ใน `backend/pipeline.py` และจัดเก็บ `fcm_state.json` ถาวรบน Supabase Storage ใน `backend/notify_fcm.py`
  5. **P1–P2 Citizen Impact & Performance:** เพิ่ม First-Time Onboarding 15 วินาที (`onboarding_sheet.dart`), Multi-Pin Family Watchlist สูงสุด 5 จุด (`saved_place.dart` + `family_watch_strip.dart`), 1-Tap LINE Share Status Card 4 ภาษา (`share_status_sheet.dart` · 0% UGC/PII), Dynamic OTA Shelters เรียงตามระยะทางใกล้สุด, ประกาศเสียงออฟไลน์ 100% ผ่าน Native iOS `AVSpeechSynthesizer` (`voice_briefing_service.dart` + `AppDelegate.swift`), Isolate `compute()` สำหรับ GeoJSON + File-backed Snapshot Cache + Polygon Memoization, และชุดทดสอบย้อนหลังน้ำท่วมยะลา 2567–2568 (`backend/backtest_yala_2567_2568.py` · `POD=1.00 / FAR=0.00`)
- **หลักฐานตรวจรับ:** Independent QA Re-Audit v10 **`PASS`** (`docs/qa/audit-2026-11-27-v10-p0-p2-startup-upgrade.md`), `pytest 53/53`, `flutter analyze 0 issues`, `flutter test 83/83`, `plutil -lint 3/3 OK`, และบิลด์รันทดสอบจริงบน iPhone 18 Pro Simulator (`Runner.app`) เรียบร้อยแล้ว (รอ Founder ทดสอบและอนุมัติ Gate 3 ก่อน Push/Release)
- **กระทบ:** `docs/specs/spec-p0-p2-startup-upgrade.md`, `docs/qa/{audit-2026-11-27-v10-p0-p2-startup-upgrade.md,backtest-yala-2567-2568.md}`, `docs/{lessons-learned.md,data-provenance.md,decisions.md,tasks.md}`, `backend/{pipeline.py,notify_fcm.py,backtest_yala_2567_2568.py,tests/test_pipeline.py}`, `.github/workflows/data-pipeline.yml`, `mobile/app/ios/Runner/{AppDelegate.swift,PrivacyInfo.xcprivacy}`, `mobile/app/lib/**`, `mobile/app/test/{alert_engine_test.dart,p0_p2_upgrade_test.dart}`

## DEC-024 — ข้อเสนอจัดลำดับงานจากการประเมินความพร้อมภาคสนาม

- **วันที่** 2026-11-29 · **สถานะ** เสนอ Founder · Independent review ให้ `HOLD` สำหรับการพึ่งคำเตือนอัตโนมัติเป็นช่องทางหลัก
- **ข้อเสนอ** ให้ปิดประเด็นความสด ความถูกต้องของ snapshot เวลาถึงอุปกรณ์ และความชัดเจนของคำแนะนำก่อนเปิดขอบเขตฟีเจอร์รอบใหม่ ใช้หน้าสรุปพื้นที่ครอบครัวและการซ้อมสถานการณ์เป็นโจทย์นำร่องหลังได้รับอนุมัติที่เกี่ยวข้อง
- **เหตุผล** ข้อมูลทดสอบจำลองการเตือนจากค่าล้นตลิ่งเก่าได้ แม้ชุดทดสอบเดิมผ่านครบ และยังต้องมีหลักฐานหน้าจอจริงและผลภาคสนามเพื่อรับรองเวลาล่วงหน้า ตรวจสิทธิ์ CARTO tile service และ cache เพิ่มเติมสำหรับข้ออ้างเรื่องเงื่อนไขบริการใน DEC-023
- **ไฟล์อ้างอิง** [รายงานตรวจความพร้อม](qa/audit-2026-11-29-product-readiness.md), [Task board](tasks.md), [Data provenance](data-provenance.md)

## DEC-025 — Shared Supabase Hardening (P0-1 Snapshot History Retention Pruning & P0-2 Legacy UGC View Drop)
- **วันที่:** 2026-12-01 · **สถานะ:** ✅ `Gate 2 Approved by Founder · Code & Migration Ready (SQL awaiting Founder apply in Supabase SQL Editor)`
- **การตัดสินใจ:**
  1. **P0-1 — Automatic `history/` Snapshot Pruning (`backend/publish_supabase.py`):** กำหนดค่าเริ่มต้น `HISTORY_RETENTION_COUNT = 72` (เก็บย้อนหลัง 12 ชม. ที่ความถี่ 10 นาที ≈ ~24 MB สูงสุด ปลอดภัยภายใต้โควตา Shared Supabase Free Tier 1 GB ที่แชร์กับ `EV in 1`) ปรับได้ผ่าน `--keep-history` (ต้องเป็นจำนวนเต็มบวก `>= 1`) โดยใช้ Supabase Storage list pagination + batch `DELETE /storage/v1/object/{bucket}` พร้อม safety invariants: ห้ามลบ snapshot ปัจจุบันที่เพิ่งอัปโหลดเด็ดขาด, ห้ามแตะไฟล์นอก `history/` (`latest.json`, `manifest.json`, หรือ bucket อื่น), ตรวจชื่อไฟล์ด้วย regex เข้มงวด, และให้ pruning เป็น best-effort warning (`PRUNE_WARNING` บน stderr) เพื่อไม่ให้ปัญหาชั่วคราวหยุดการเผยแพร่แจ้งเตือนภัย
  2. **P0-2 — Drop Legacy `public.public_community_reports` View & Revoke Anon RPC (`supabase/migrations/0002_drop_legacy_ugc_view.sql`):** ลบวิวเก่า `public.public_community_reports` และเพิกถอนสิทธิ์ `EXECUTE` ของ `PUBLIC, anon, authenticated` บน `public.submit_community_report(...)` เพื่อให้สอดคล้องกับนโยบาย 0% UGC / `Data Not Collected` (`DEC-020`) และแก้ Supabase Security Advisor `SECURITY DEFINER` ERROR ที่บล็อก EV in 1 Beta QA บน Shared Supabase Project #2 โดยคงตาราง `public.community_reports` และฟังก์ชัน `purge_expired_reports()` ไว้โดยไม่ลบตารางใดๆ และไม่กระทบตาราง/bucket ของ `EV in 1`
- **เหตุผล:** ป้องกัน Storage เต็มใน ~2 สัปดาห์ (+48.5 MB/วัน จากการอัปโหลดทุก 10 นาทีโดยไม่ลบ) และปิด Security Advisor ERROR ข้ามแอปบน Shared Supabase Project #2
- **กระทบ:** `backend/publish_supabase.py`, `backend/tests/test_publish_supabase.py`, `supabase/migrations/0002_drop_legacy_ugc_view.sql`, `docs/tasks.md`, `docs/decisions.md`, `docs/lessons-learned.md`

## DEC-026 — ปิด 5 HIGH Life-Safety Findings (Product Readiness Audit 2026-11-29) สำหรับ Build 1.0.2 (12)
- **วันที่:** 2026-12-01 · **สถานะ:** ✅ `Gate 3 Approved & Uploaded to App Store Connect / TestFlight 1.0.2 (Build 12)` *(App Store Connect ยืนยันว่า train `1.0.1` ถูก Approve แล้ว จึงขึ้นเวอร์ชันใหม่เป็น `1.0.2+12`)*
- **การตัดสินใจ:** ปิดครบทั้ง 5 HIGH Life-Safety Findings จาก `docs/qa/audit-2026-11-29-product-readiness.md` โดยคง `formula_version = 5` และนโยบาย 0% UGC / 0% Server PII:
  1. **HIGH-1 (Telemetry Freshness & Stale Overflow):** `validate()` ปฏิเสธสถานีที่ระดับน้ำว่าง (`level_msl is None`), บล็อก `situation_level >= 5` เมื่อ `stale=True` ทั้ง Python/Dart, เลือกสถานีสดเป็น governing station, ส่งต่อ `stale` ใน `Station.fromSnapshotJson`, และงดสร้างแจ้งเตือนใหม่เมื่อ `AlertProvider` อ่านแคชออฟไลน์
  2. **HIGH-2 (CDN Integrity & Anti-Rollback):** เพิ่ม `snapshot_sha256` (raw bytes) + `snapshot_path` pointer ใน `manifest.json`, ตรวจใน `publish_supabase.py`, และให้ `SnapshotService` ตรวจ SHA-256 จริง (`sha256_util.dart`) + `schema_version == 2` + parse model + anti-rollback ก่อนเขียนแคช
  3. **HIGH-3 (Time-to-Bank Units & Dam Freshness):** ส่ง `delta_hours` เข้า `compute_alert_v5` / `AlertEngine.assessV5` / `Station.riskLevel` เพื่อคำนวณอัตรา `dH/dt` ต่อชั่วโมงจริง และเพิ่ม `is_dam_stale()` (hourly > 12h / daily > 48h) ใน `compute_dam_signal()`
  4. **HIGH-4 (FCM TTL, Partial-Failure Persistence & Post-Publish Heartbeat):** เพิ่ม `apns-expiration` + `android.ttl` (3600s) + `event_id`/`generated_at`, บันทึก cooldown state สำหรับหัวข้อที่ส่งสำเร็จก่อนคืน error เมื่อส่งสำเร็จบางส่วน, และย้าย `OPS_HEARTBEAT_URL` ไปรันหลัง publish + push ใน `.github/workflows/data-pipeline.yml`
  5. **HIGH-5 (PEA Electrical Safety & Historical Shelter Guard):** ปรับคำแนะนำไฟฟ้าระดับ 4 ครบ 4 ภาษาและคู่มือให้ระบุเงื่อนไขมือและพื้นยังแห้ง + กฟภ. 1129, จัดปุ่มโทรยืนยันเป็นปุ่มหลักใน `SheltersScreen`, และล็อกการเปิดแผนที่ศูนย์อ้างอิงประวัติ (`isHistoricalUnconfirmed`) ด้วยกล่องยืนยันเตือนให้โทรก่อนเดินทาง
- **กระทบ:** `backend/{pipeline.py,publish_supabase.py,notify_fcm.py,tests/test_life_safety_high5.py}`, `.github/workflows/data-pipeline.yml`, `mobile/app/lib/{models/station.dart,models/risk_level.dart,services/alert_engine.dart,services/sha256_util.dart,services/snapshot_service.dart,state/alert_provider.dart,l10n/app_strings.dart,screens/guide_screen.dart,screens/shelters_screen.dart}`, `mobile/app/test/life_safety_high5_test.dart`, `docs/{lessons-learned.md,decisions.md,tasks.md}`

## DEC-027 — ซ่อมแผนที่ฐาน CARTO/OSM, เอกภาพชื่ออังกฤษ `Yala Flood Alert` และปักหมุดการ์ดอำเภอ/สถานีพร้อมกฎ Life-Safety
- **วันที่:** 2026-12-01 · **สถานะ:** ✅ `Gate 3 Approved & Uploaded to App Store Connect / TestFlight 1.0.2 (Build 13)` *(QA `makubex-qa` **`GO`** · User Tester `makubex-user-tester` **`PASS`** บน iPhone 18 Pro Simulator iOS 27.2 Light & Dark · Founder อนุมัติ Gate 3 · อัปโหลด `1.0.2 (Build 13)` สำเร็จ)*
- **การตัดสินใจ:**
  1. **ซ่อมแผนที่ฐานไม่ขึ้น (`CachingTileProvider` + `AppConfig` + `HomeScreen`):** ยกเลิกการคืน PNG ใส 1×1 เมื่อโหลดไทล์พลาดใน production (`LL-019`) เปลี่ยนเป็น `throw TileLoadException` เพื่อให้ `flutter_map` ใช้ `EvictErrorTileStrategy.notVisibleRespectMargin` เคลียร์ออกจาก `ImageCache` และรีโหลดใหม่ได้; ย้ายแผนที่ฐานหลักจาก CARTO (ที่คืน `HTTP 200` ลายน้ำ `API KEY REQUIRED` — `LL-020`) เป็น **OpenStreetMap (`https://tile.openstreetmap.org/{z}/{x}/{y}.png`)** พร้อม Dark Mode GPU `ColorFiltered` `tileBuilder` ใช้แคชชุดเดียวกัน (`yala_map_tiles_v2` + ล้างแคชเก่า `yala_map_tiles_v1` อัตโนมัติ), ส่ง `User-Agent: YalaFloodAlert/1.0 (net.yala.floodapp)` ทุกคำขอ, atomic write (`flush: true`), และแก้ `CameraConstraint.contain` → `CameraConstraint.containCenter(bounds: _yalaBounds)` ป้องกัน Red Screen crash เมื่อความสูง viewport เปลี่ยน
  2. **เอกภาพชื่อภาษาอังกฤษ (`Yala Flood Alert`):** ปรับชื่ออังกฤษที่ปะปนกัน (`Yala Flood Watch` / `Yala Flood Warning`) ให้เป็น **`Yala Flood Alert`** ตรงกันทุกจุด (`AppConfig`, `AppStrings`, `pubspec.yaml`, `mobile/app/web/index.html`, `web/*.html`, `docs/launch/app-store-metadata.md`, `backend/pipeline.py` webhook) พร้อมแก้ `web/index.html` และ `web/terms.html` ให้ระบุแผนที่ฐาน OpenStreetMap/CARTO ตรงความจริง โดยคงชื่อไทย `แจ้งเตือนน้ำท่วมยะลา` และคง `packageName` (`net.yala.floodapp`), `deepLinkScheme`, FCM topics, SharedPreferences keys, และ GitHub Pages URL เดิมทั้งหมด
  3. **ปักหมุดการ์ดอำเภอ/สถานีใน `AlertsScreen` + Critical-Always-Visible Guard:** เพิ่ม `pinnedAmphoes` / `pinnedStationCodes` ใน `AlertProvider` + `LocalStore` (ลบออก 100% ใน `deleteAllUserData()` ตาม PDPA), แก้การเรียง 8 อำเภอให้เรียงตาม `level DESC`, เพิ่มปุ่มปักหมุดขนาดแตะ 44×44pt พร้อมป้ายไฮไลต์ครบ 4 ภาษา (`th`/`en`/`zh`/`ms`), และบังคับแสดง **แถบแจ้งเตือนวิกฤต (Critical Strip)** ด้านบนสุดของ `AlertsScreen` เสมอหากมีอำเภอหรือสถานีสดใดอยู่ในระดับ 4–5 เพื่อไม่ให้หมุดระดับ 1–2 บังเหตุวิกฤต
- **เหตุผล:** แก้ปัญหาแผนที่ฐานว่างค้างทั้งเซสชันเมื่อเกิด transient network error, สร้างเอกภาพชื่อแบรนด์สำหรับ App Store/เว็บ, และช่วยให้ประชาชนติดตามอำเภอ/สถานีที่ต้องการได้สะดวกโดยไม่ลดทอนความปลอดภัยระดับชีวิต
- **กระทบ:** `mobile/app/lib/{config/app_config.dart,services/caching_tile_provider.dart,services/disk_cache_io.dart,services/disk_cache_stub.dart,services/local_store.dart,state/alert_provider.dart,l10n/app_strings.dart,screens/home_screen.dart,screens/alerts_screen.dart}`, `mobile/app/{pubspec.yaml,web/index.html,test/map_branding_pin_test.dart}`, `web/{index.html,guide.html,privacy.html,terms.html}`, `docs/launch/app-store-metadata.md`, `backend/pipeline.py`, `docs/{decisions.md,lessons-learned.md,tasks.md}`

## DEC-028 — Phase A + B Overhaul (Rain Forecast Resilience, 449/449 Geo Precision, 5-Tab Architecture, Clean Map & Amphoe Detail Screen)
- **วันที่:** 2026-12-02 · **สถานะ:** ✅ `Gate 3 Approved & Uploaded to App Store Connect / TestFlight 1.0.3 (Build 14)` *(Fresh Independent QA `makubex-qa` **`GO`** · User Tester `makubex-user-tester` **`PASS`** บน iPhone 18 Pro Simulator · Push `5e7875e` ขึ้น `origin/main` · อัปโหลด `1.0.3 (Build 14)` 24.9 MB สำเร็จ `** EXPORT SUCCEEDED **`)*
- **การตัดสินใจ:**
  1. **คง `flutter_map` + OpenStreetMap (ไม่ย้ายไป Google Maps SDK):** คงแผนที่ฐาน OpenStreetMap + GPU `ColorFiltered` Dark Mode + `CachingTileProvider` (`yala_map_tiles_v2`) ที่ผ่านการพิสูจน์แล้ว (`DEC-027`, `LL-020`) เพื่อลดความซับซ้อน ค่าใช้จ่าย API key และรองรับ Offline-First 100%
  2. **โครงสร้าง 5 แท็บใหม่ (`AppShell`):** ปรับแท็บหลักเป็น **`แผนที่` · `สถานการณ์` · `สถานีน้ำ` · `ฉุกเฉิน` (Segmented: เบอร์ฉุกเฉิน / ศูนย์พักพิง) · `ตั้งค่า`** พร้อมรองรับ Deep Link `yalaflood://stations` (รวม `/sos` และ `/shelters`) และลบไฟล์เก่าที่ถูกแทนที่ (`shelters_screen.dart`, `sos_screen.dart`) ตาม Zero-Bloat Rule
  3. **P0 Rain Forecast Resilience (`backend/pipeline.py` + `alerts_screen.dart`):** เพิ่ม Open-Meteo 30-minute reuse cache (`--force-weather`), bounded carry-forward fallback (`<= 6h` Open-Meteo + `<= 3h` ThaiWater `rain_24h` พร้อม `is_cached_fallback` และ `weather_fetched_at`), คง `degraded_sources` ตามจริงและคง Primary Waterlevel Fail-Closed 100%, และคงการ์ดพยากรณ์ฝนพร้อมป้ายแจ้งสถานะแคชในแอปไม่ให้หายว่าง
  4. **แผนที่สะอาด & แม่นยำ (`HomeScreen` + Geo Registries 449/449):** ระบายสีเฉพาะพื้นที่ผลกระทบ `Lv >= 2` (ไม่ระบายสีเขียวทับ Lv 1), เพิ่มสวิตช์เปิด-ปิดชั้นความสูง DEM (`_showElevationLayer = false` เป็นค่าเริ่มต้น, กดปิดได้ทั้งปุ่มขวาบนและแถบ legend ซ้ายล่าง), รองรับ Tap-on-Polygon Drill-Down (พร้อมล้าง `_selectedCode` ก่อนไม่ให้ซูมทับในจังหวะเดียว), หมุด **ศาลากลางจังหวัดยะลา** + **ที่ว่าการอำเภอทั้ง 8 แห่ง**, แสดงสถานีวัดน้ำเป็นจุดกะทัดรัดที่มุมมองจังหวัดเพื่อไม่บังป้ายอำเภอ/ศาลากลางและแสดงป้ายชื่อเต็มเมื่อซูมเข้าอำเภอ, และโซนประมาณการหมู่บ้านครบ **449/449** (แก้ 65 หมู่บ้านหลุดตำบล, `0` self-intersections / `0` pairwise crossings) พร้อมแถบแจ้งโซนประมาณการ
  5. **หน้าเต็มอำเภอ (`AmphoeDetailScreen`) & โหมดสว่าง/มืด (`ThemeMode`):** แตะการ์ดอำเภอใน `AlertsScreen` เพื่อดูรายชื่อหมู่บ้านครบทุกหมู่บ้านแบบจัดกลุ่มตามตำบลพร้อมค้นหา (ไม่ตัดที่ 10 แห่ง) และเพิ่มตัวเลือกธีม `ตามระบบ / สว่าง / มืด` ใน `SettingsScreen` (รีเซ็ตกลับ `system` เมื่อกดลบข้อมูล PDPA)
- **เหตุผล:** แก้ปัญหาพยากรณ์ฝนหายเป็นช่วงๆ จาก Open-Meteo 429/timeout, เพิ่มความแม่นยำพิกัด 449/449 และที่ว่าการอำเภอ 8/8, ทำให้แผนที่อ่านถนน/แม่น้ำ/ป้ายอำเภอได้ชัดเจนในมุมมองจังหวัด, และจัดระเบียบ 5 แท็บให้ประชาชนเข้าถึงข้อมูลน้ำและเหตุฉุกเฉินได้เร็วขึ้น
- **กระทบ:** `backend/{pipeline.py,registry/*,tests/test_pipeline.py}`, `.github/workflows/data-pipeline.yml`, `mobile/app/assets/geo/*`, `mobile/app/lib/{config/app_config.dart,services/deep_link_service.dart,services/snapshot_service.dart,models/*,state/alert_provider.dart,l10n/app_strings.dart,widgets/station_marker.dart,widgets/flood_status_widgets.dart,widgets/family_watch_strip.dart,screens/*}`, `mobile/app/test/phase_ab_ux_map_test.dart`, `docs/{data-provenance.md,decisions.md,lessons-learned.md,tasks.md}`
