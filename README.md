# แจ้งเตือนน้ำท่วมยะลา (Yala Flood Alert)

> **iOS-First Civic Flood Early Warning App — เฉพาะจังหวัดยะลา (8 อำเภอ · 58 ตำบล · 449 หมู่บ้าน · `province_code=95`)**
> ฟรี 100% ตลอดชีพ · ไม่มีโฆษณา/IAP · **0% UGC · `Data Not Collected`** · เชื่อมต่อ 5 แหล่งข้อมูลจริงฟรี (0 API Key) · สูตร **`formula_version = 5`** (`schema_version = 2`) · แผนที่ OpenStreetMap ออฟไลน์ + โซนความเสี่ยงภูมิประเทศ A/B/C (Copernicus DEM) + ประเมินเวลาน้ำเดินทางจากเขื่อนบางลาง 2–12 ชม.

> **คำชี้แจงด้านความปลอดภัย (Life-Safety Disclaimer):** ระบบสนับสนุนการเฝ้าระวังอิสระ **ไม่ใช่ช่องทางแจ้งเหตุกู้ภัยหลักของทางราชการ** หากประสบเหตุฉุกเฉินกรุณาโทร **1784** (ปภ.), **073-203559** (ปภ.ยะลา), **073-212345** (ปภ.เทศบาลนครยะลา) หรือ **1669** (สพฉ.) ทันที

---

## ข้อมูลหลักที่ยืนยันแล้ว (Locked Architecture & Guardrails)

| หัวข้อ | สถานะปัจจุบัน | อ้างอิง |
|---|---|---|
| **ขอบเขต & แบรนด์** | **แจ้งเตือนน้ำท่วมยะลา (`Yala Flood Alert`)** · เฉพาะ จ.ยะลา 8 อำเภอ (`lat 5.5–7.2`, `lon 100.5–101.9`) · `Asia/Bangkok (UTC+7)` · 4 ภาษา (`th/en/zh/ms`) | `DEC-001`, `DEC-027` |
| **โมเดล & ความเป็นส่วนตัว** | ฟรี 100% · **0% UGC** · **0% Server PII** · `PrivacyInfo.xcprivacy` = **`Data Not Collected`** · ปุ่มลบข้อมูลทั้งหมดในเครื่อง (PDPA) | `DEC-002`, `DEC-020` |
| **แพลตฟอร์ม & แผนที่** | Flutter iOS-First (`net.yala.floodapp`, 5 แท็บ: แผนที่/สถานการณ์/สถานีน้ำ/ฉุกเฉิน/ตั้งค่า) · OpenStreetMap + GPU Dark Mode + `CachingTileProvider` (`yala_map_tiles_v2`) · GeoThai 8 อำเภอ/58 ตำบล + โซนประมาณการ 449/449 หมู่บ้าน | `DEC-010`, `DEC-027`, `DEC-028` |
| **สูตรเตือนภัย** | **`formula_version = 5`** (Unified Impact-Based: Layer 1 Water-Stage + `dH/dt` (`delta_hours`) + Rain/Dam Early Warning ≤ Lv 4 + Layer 2 Zone A/B/C Terrain Matrix · Hysteresis 3h · Cooldown 30m · 100% Python↔Dart Parity) | `DEC-022`, `DEC-026` |
| **โครงสร้างพื้นฐาน (฿0/ด.)** | GitHub Actions Cron ทุก 10 นาที → Supabase CDN (`snapshots`, Retention Pruning 72 รอบ / ~24 MB, แชร์ Project #2 กับ EV in 1) + Raw-byte SHA-256 `manifest.json` + FCM Topic รายอำเภอ (TTL 3600s) | `DEC-023`, `DEC-025`, `DEC-026` |
| **เบอร์ฉุกเฉินยืนยันแล้ว** | **1784** (ปภ. / `@1784DDPM`), **073-203559** (ปภ.ยะลา), **073-212345** (เทศบาลนครยะลา / `@yalacity`), **1669** (สพฉ.), **199** (ดับเพลิง), **191** (ตำรวจ), **073-228934** (รพ.ยะลา), **073-340141** (มทบ.46), **1677** (ร่วมด้วยช่วยกัน — อาสาสมัคร), **1129** (กฟภ.) | `DEC-013`, `DEC-026` |

---

## แหล่งข้อมูลจริง 5 แหล่ง (Zero API Key)

| Tier | แหล่งข้อมูล | ขอบเขต จ.ยะลา | บทบาทใน `formula_version = 5` |
|---|---|---|---|
| **Tier A (Official)** | **ThaiWater Waterlevel** + `waterlevel_graph` | **14 สถานี** (สสน./พพภ. 10 นาที · กฟผ./ชป. 60 นาที) | **Fail-Closed Primary:** Water-Stage (`watch_m/mid/high/critical_m`), `dH/dt` (`delta_hours`), `situation_level` (1–5), กราฟย้อนหลัง 7 วัน |
| **Tier A (Official)** | **ThaiWater Rain 24h** | **87 สถานีฝน ครบ 8 อำเภอ** (รวม อ.กาบัง 4 สถานี) | ฝนจริง `R1/R24/R72` + Flash Flood / Urban Pluvial Early Warning (Carry-forward `<= 3h`) |
| **Tier A (Official)** | **ThaiWater Analyst Dam** (เขื่อนบางลาง) | กฟผ. รายชั่วโมง + ชป. รายวัน | ความจุ %, ไหลเข้า, ระบาย, Spillway → เตือนท้ายเขื่อนล่วงหน้า **2–12 ชม.** (`is_dam_stale` 12h/48h) |
| **Tier B (CC BY 4.0)** | **Open-Meteo Weather Forecast** | พยากรณ์ฝน 24–72 ชม. + ย้อนหลัง 7 วัน (`API_7d`) | พยากรณ์ฝน + ความชื้นดินสะสม (Cache reuse 30m + Carry-forward `<= 6h`) |
| **Tier B (CC BY 4.0)** | **Open-Meteo Flood / GloFAS v4** | แม่น้ำปัตตานี (`X.40A`) & สายบุรี (`X.273`) | พยากรณ์ปริมาณน้ำท่า (`m³/s`) ล่วงหน้า 7 วัน |

---

## โครงสร้างโปรเจกต์ (`apps/yala-flood/`)

```text
apps/yala-flood/
├── AGENTS.md                        # Charter ระดับแอป v3.1 (Life-Safety + Living Files + Gates)
├── backend/
│   ├── pipeline.py                  # 5-Source Fail-Closed Pipeline (formula_version=5, schema_version=2)
│   ├── publish_supabase.py          # Atomic CDN Publisher + Retention Pruning (keep_history=72)
│   ├── notify_fcm.py                # FCM Topic Notifier (30m Cooldown, 3h Hysteresis, 3600s TTL)
│   ├── backtest_yala_2567_2568.py   # Historical Flood Replay Backtest (POD=1.00 / FAR=0.00 / CSI=1.00)
│   ├── registry/                    # stations, amphoes, contacts, shelters, yala_*.geojson, DEM grid
│   └── tests/                       # pytest suite (83 tests: pipeline, parity, high5, publish/prune)
├── mobile/
│   ├── app/                         # Flutter iOS-First App (lib/, ios/, assets/geo/, assets/snapshots/, test/)
│   └── preview/                     # Interactive Web Simulator (serve.py + index.html)
├── supabase/migrations/             # 0001 initial schema + 0002 drop legacy UGC view (Live Verified)
├── web/                             # GitHub Pages (index, guide, privacy PDPA, terms)
├── tools/dashboard/                 # Provincial Operations Dashboard
├── docs/                            # สารบัญเอกสารทั้งหมดใน docs/README.md
└── .github/workflows/               # data-pipeline.yml (10m cron), ci.yml, deploy-pages.yml
```

---

## คำสั่งทดสอบและรัน (Quickstart)

```bash
# 1) Backend Pipeline & Tests (from apps/yala-flood/)
python3 -m venv backend/.venv && backend/.venv/bin/pip install -r backend/requirements.txt
backend/.venv/bin/pytest -q backend/tests                                        # 83 passed
backend/.venv/bin/python backend/backtest_yala_2567_2568.py                      # POD=1.00 FAR=0.00
backend/.venv/bin/python backend/pipeline.py --sync-mobile-asset                 # Live 5-source snapshot
backend/.venv/bin/python backend/publish_supabase.py --snapshot-dir backend/output --dry-run
backend/.venv/bin/python backend/notify_fcm.py --snapshot-dir backend/output --dry-run

# 2) Flutter iOS-First App
export PATH="/Users/tokyo/flutter-sdk/bin:$PATH"
cd mobile/app && flutter pub get && flutter analyze && flutter test              # 0 issues, 120 passed
open ios/Runner.xcworkspace                                                      # Xcode Build / TestFlight

# 3) Interactive Preview Simulator (optional)
backend/.venv/bin/python mobile/preview/serve.py                                 # http://127.0.0.1:8785/
```

---

## สถานะและแผนงาน (Roadmap)

- [x] **Phase 0–3:** เอกสารฐาน `01–04`, 5-Source Pipeline, Flutter iOS-First Core, Supabase CDN + Legal Web, FCM Push, และ App Store `1.0.1` Approved
- [x] **Phase 4 (`formula_version = 5` + 5 HIGH Life-Safety + Shared Supabase P0):** ปิด 5 HIGH findings (`DEC-026`), Snapshot Retention Pruning 72 รอบ + Drop Legacy UGC View (`DEC-025`, 0 Security Advisor ERRORS), OSM Basemap + Brand Unification (`DEC-027`) → TestFlight `1.0.2 (12–13)`
- [x] **Phase A+B (`1.0.3 Build 14`):** Rain Forecast Resilience (30m cache + 6h/3h carry-forward), ศาลากลาง + 8 ที่ว่าการอำเภอ + โซนประมาณการ 449/449, โครงสร้าง 5 แท็บ + แผนที่สะอาด + `AmphoeDetailScreen` + `ThemeMode` (`DEC-028`) → TestFlight **`1.0.3 (Build 14)` Uploaded** (2026-12-02)
- [ ] **ถัดไป (Waiting Founder):** ส่งอัปเดต App Store Connect + ประสานยืนยันศูนย์พักพิง/เบอร์ตรง 7 อำเภอกับ ปภ.ยะลา ([`docs/launch/ddpm-yala-verification-letter.md`](docs/launch/ddpm-yala-verification-letter.md)) · Android Track ชะลอไว้จนกว่า iOS จะเรียบร้อย

ดูสารบัญเอกสารทั้งหมดที่ [`docs/README.md`](docs/README.md) · แผนงาน [`docs/tasks.md`](docs/tasks.md) · แหล่งอ้างอิง [`docs/data-provenance.md`](docs/data-provenance.md)
