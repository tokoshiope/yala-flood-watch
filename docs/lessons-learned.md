# Yala Flood Watch — Living Lessons Learned & Error Registry

> **Mandatory Rule (`AGENTS.md §2 & §4.2`):** Before modifying code, registries, GeoJSON boundaries, formulas, or UI in any domain below, agents **MUST** scan this file so the AI team never repeats a historical mistake. Every defect found by the Founder, CI, or Independent QA **MUST** be appended here with root cause, permanent guardrail/regression test, and evidence link.

---

## LL-001 — Misidentified Emergency Number (`1677` vs `1784`)
- **Date:** 2026-11-24 · **Domain:** Emergency Contacts (`backend/registry/contacts.yaml`, `AppConfig`)
- **Mistake:** Early prototype listed `1677` as DDPM (กรม ปภ.). In reality, `1677` is Ruamduay Chuaykan (ร่วมด้วยช่วยกัน — volunteer foundation), while Thailand's official DDPM hotline is **`1784`** (plus `073-203559` ปภ.ยะลา and `073-212345` เทศบาลนครยะลา).
- **Fix:** Corrected all registries, app config, and legal web pages (`DEC-013`), separated `1677` explicitly as volunteer, and verified official LINE/Facebook URLs via HTTP 200.
- **Permanent Guardrail:** Every emergency number MUST cite an authoritative source in `docs/data-provenance.md` and pass `test_contacts_registry_has_verified_1784_and_yala_ddpm` in `backend/tests/test_pipeline.py`.

## LL-002 — ThaiWater `situation_level` 1–5 Scale Misinterpretation
- **Date:** 2026-11-27 · **Domain:** Alert Engine (`backend/pipeline.py`, `alert_engine.dart`, `risk_level.dart`, `station.dart`)
- **Mistake:** Early formulas (`v1`–`v3`) treated ThaiWater `situation_level` as a 1–4 flood-alert scale where `3 = Warning` and `4 = Danger`. In ThaiWater API v3 (สสน.), `situation_level` is a **1–5 water-capacity scale**: `1 = น้อยวิกฤต (≤10%)`, `2 = น้อย (10–30%)`, `3 = ปกติ (30–70%)`, `4 = มาก (70–100%)`, `5 = ล้นตลิ่ง (>100%)`. Treating `sit=3` as Warning or `sit=4` as Danger triggered chronic false alarms on normal dry days.
- **Fix:** Fixed scale mapping across Python & Dart (`DEC-021`): `1–3 = Normal`, `4 = Watch fallback ONLY for unbanked/unverified stations`, `5 = Confirmed Overflow (Lv 5)`.
- **Permanent Guardrail:** Parity test vectors verify `sit=3` stays Lv 1 and `sit=4` below `watch_m` does NOT trigger Lv 3–5.

## LL-003 — `PAT002` Controlled Weir Pool Causing Dry-Day Lv 2 False Watch
- **Date:** 2026-11-27 · **Domain:** Station Thresholds (`backend/registry/stations.yaml`, `AppConfig`)
- **Mistake:** `PAT002` (หน้าเขื่อนทดน้ำปัตตานี ต.ตาเซะ) had `watch_m = 12.35 m`, whereas its normal controlled irrigation pool sits at `12.43–13.00 m MSL`, keeping Mueang Yala permanently in Lv 2 Watch on sunny days.
- **Fix:** Calibrated `PAT002` `watch_m` to **`13.30 m`** (`mid = 13.575`, `high = 13.7125`, `critical_m = 13.85`) in `formula_version = 5` (`spec-unified-impact-early-warning-v5.md`).
- **Permanent Guardrail:** Whenever setting `watch_m` for a controlled weir/barrage station, verify against 7-day dry-season baseline water levels before committing.

## LL-004 — `FOP045` Datum Mismatch (`level 5.79 m` vs `bank 25.128 m`)
- **Date:** 2026-11-27 · **Domain:** Station Datum Calibration (`stations.yaml`, `pipeline.py`, `alert_engine.dart`, `station.dart`)
- **Mistake:** Station `FOP045` (สะพานกรงปินัง) reports `waterlevel_msl ~ 5.79` against `ground_level = 5.95` and `left_bank = 25.128` (a `19.3 m` gap likely caused by mixed local staff-gauge datum vs MSL bank datum). Using `bank - level` blindly suppressed real flood risk.
- **Fix:** Flagged `datum_unverified: true` in `stations.yaml` and `AppConfig.unverifiedDatumStations`. When `datum_unverified=True`, bypass `bank - level` suppression, evaluate via `dH/dt`, `situation_level == 5`, and rain/dam signals, and set `confidence = "medium"`.
- **Permanent Guardrail:** Audit `bank - level` sanity (`0 < bank - ground < 15 m` for alluvial gauges) for every new station; flag anomalies explicitly instead of silently trusting them.

## LL-005 — Amphoe vs Subdistrict Boundary Mismatch (Than To `+32.56%` / Betong `-18.69%`)
- **Date:** 2026-11-27 · **Domain:** GeoJSON Boundaries (`yala_amphoes.geojson`, `yala_subdistricts.geojson`)
- **Mistake:** `yala_amphoes.geojson` came from GADM level-2 while `yala_subdistricts.geojson` came from GADM level-3 where `ต.แม่หวาด (950403)` is rightly in อ.ธารโต, causing a `+32.56% / -18.69%` boundary overlap/misalignment between อ.ธารโต and อ.เบตง. Independent polygon simplification also created sliver overlaps between adjacent tambons.
- **Fix:** Sourced high-resolution topologically aligned administrative boundaries (`GeoThai/boundaries`, DOPA-aligned, 6,075 vertices across 58 tambons) where `yala_amphoes.geojson` matches the exact sum of its 58 constituent tambons (`0.00000%` area discrepancy, `100%` shared boundary arcs).
- **Permanent Guardrail:** Automated topology validator checks `abs(sum(sub_area) - amp_area) / amp_area < 0.001` for all 8 amphoes and zero pairwise overlap before any GeoJSON commit.

## LL-006 — Coarse Raster Village Zones Creating Stair-Steps & Tambon Misalignment
- **Date:** 2026-11-27 · **Domain:** Village Zone Boundaries (`yala_village_zones.geojson`)
- **Mistake:** `yala_village_zones.geojson` was generated by rasterizing Voronoi cells onto a coarse lat/lon grid and contouring them. This produced chunky horizontal/vertical stair-steps AND left `-6.15%` to `+1.78%` mismatches/overlaps against the curved tambon outline (`02-map-village-elevation.png`).
- **Fix:** Replaced raster contouring with **exact vector polygon clipping** against the exact curved tambon polygon plus **shared curved internal dividers** (each shared edge between Village A and Village B uses the exact same smooth curve, reversed for the neighbor). Result: `0.00%` overlap, `0.00%` gap, `100.00%` exact alignment with the outer tambon boundary.
- **Permanent Guardrail:** Automated geometry audit verifies `sum(village_zone_area) / tambon_area == 1.000 ± 0.001` across all 58 tambons and zero horizontal/vertical grid stair-steps.

## LL-007 — `%` Rain Probability Hidden on Rainy Hours in Forecast Chart
- **Date:** 2026-11-27 · **Domain:** Flutter UI (`mobile/app/lib/screens/alerts_screen.dart`)
- **Mistake:** `_RainForecastCard` used `pt.mm >= 0.1 ? mm : (pt.probPct >= 25 ? '%' : '')`, hiding `%` rain probability whenever rain `>= 0.1 mm` or `< 25%` (`02-iphone-rain-forecast.png`).
- **Fix:** Rendered a dedicated `%` rain probability row for **every single hour bar (0%–100%)** alongside the `mm` bar value, with sufficient vertical clearance and `FittedBox` scaling for 375pt screens and 1.35× large text.
- **Permanent Guardrail:** Widget regression test asserts every visible hour bar renders its `%` label without RenderFlex overflow at `375×812` and `textScaler = 1.35`.

## LL-008 — iOS Dark Mode Contrast & 375pt / 1.35× Large-Text Overflow
- **Date:** 2026-11-24 / 2026-11-26 · **Domain:** Flutter UI (`home_screen.dart`, `alerts_screen.dart`, `sos_screen.dart`, `shelters_screen.dart`)
- **Mistake:** Light-mode-only colors failed WCAG AA contrast in iOS Dark Mode, and fixed `Row` layouts overflowed on 375pt iPhones with `largeTextMode = true` (`1.35×`).
- **Fix:** Standardized brightness-aware colors (`colorFor(brightness)`), `Wrap` / `FittedBox` / `Expanded` layouts, and high-contrast map pills (`#0F172A` / `#FFFFFF`).
- **Permanent Guardrail:** Every new/modified Flutter screen MUST have a widget test rendered at `Size(375, 812)` with `TextScaler.linear(1.35)` in both Light and Dark themes.

## LL-009 — Apple Guideline 2.1 Privacy / UGC Alignment
- **Date:** 2026-11-26 · **Domain:** iOS App Store Compliance (`PrivacyInfo.xcprivacy`, `Info.plist`, `sos_screen.dart`)
- **Mistake:** Leaving unused UGC / SOS dispatch code, `sms` URL scheme, or mismatched privacy declarations risked Apple Guideline 2.1 / App Privacy rejection.
- **Fix:** Removed SOS dispatch & UGC (`DEC-020`), aligned `PrivacyInfo.xcprivacy` to `NSPrivacyCollectedDataTypes = []` ("Data Not Collected"), and pruned all dead SOS/UGC Dart files (`sos_request.dart`, `sos_dispatch_service.dart`, `community_report_service.dart`) while preserving PDPA key cleanup on upgrade.
- **Permanent Guardrail:** Whenever a feature is removed from UI, delete its dead models/services/strings in the same commit and run `grep` verification.

## LL-010 — GitHub Actions YAML `secrets.*` in Job `if:` & Pages Artifact Race
- **Date:** 2026-11-24 · **Domain:** CI/CD (`.github/workflows/data-pipeline.yml`, `deploy-pages.yml`)
- **Mistake:** Referencing `secrets.*` inside step/job expressions caused 0-second workflow parse errors; uploading & deploying GitHub Pages in one job caused intermittent artifact race failures.
- **Fix:** Pass secrets via `env:` + `$GITHUB_OUTPUT` and split `build` → `deploy` jobs in `deploy-pages.yml`.
- **Permanent Guardrail:** Validate all workflow YAML changes with `python3 -c "import yaml; yaml.safe_load(...)"` before commit.

## LL-011 — Backswamp Elevation Paradox & River Slope Trap
- **Date:** 2026-11-27 · **Domain:** Terrain Exposure (`alert_provider.dart`, `yala_villages.json`)
- **Mistake:** Comparing raw village MSL elevation directly to a single amphoe reference river gauge (`elev - refWater <= 0.5 / 2.5 m`) falsely alarmed Sateng backswamp villages (`14–18 m`) on normal days while misclassifying upstream mountain valleys.
- **Fix:** Implemented **3-Zone Local Terrain Exposure (`Zone A / B / C`)** using near-bank anchoring (`<= 5 km` of verified riverine station) + tambon valley-floor relative elevation, multiplied by Basin Hazard Level (Layer 1) so Basin Level 1 ALWAYS renders calm green across all terrain (`spec-unified-impact-early-warning-v5.md`).
- **Permanent Guardrail:** Parity & unit tests verify Basin Lv 1 → all zones Lv 1, Basin Lv 5 → Zone A Lv 5, Zone B Lv 4 (escalating to 5 only if overflow depth reaches Zone B), Zone C Lv 1 + formal advisory note.

## LL-012 — QA v9 Pre-Release Audit Catches (Drill-Strip Zone Parity, Guide L10n Leakage, Unverified Bank UI Guard & 5-Decimal Rounding Sliver)
- **Date:** 2026-11-27 · **Domain:** Flutter UI (`home_screen.dart`, `guide_screen.dart`, `station.dart`, `station_detail_screen.dart`, `alerts_screen.dart`), GeoJSON (`yala_village_zones.geojson`), Docs (`docs/data-provenance.md`)
- **Mistake:** Independent QA Round 1 (`audit-2026-11-27-v9-formula-v5.md`) caught 4 MEDIUM + 1 geometry LOW defects:
  1. `_DrillListStrip` in `home_screen.dart` called `elevationFloodLevel()` without forwarding `exposureZone` / `relHeightM`, leaving drill-down chips on legacy fallback while the map/sheet used Zone A/B/C.
  2. `GuideScreen` quick-call hotline buttons hardcoded Thai labels (`ปภ. 1784`, `ปภ.ยะลา`, `สพฉ. 1669`) across `en`/`zh`/`ms` locales.
  3. `Station.criticalLevel` / `watchLevel` still returned `bankLevel` (`25.128 m`) when `isDatumUnverified == true` (`FOP045`), and `station_detail_screen.dart` / `alerts_screen.dart` displayed `bankLevel` without checking `station.hasBank`.
  4. Rounding `yala_village_zones.geojson` to `dec=5` (~1.1 m grid) flipped two nearly parallel vertices on a narrow grazing sliver in `สะเตงนอก / บ้านปรามะ`, creating 1 self-intersecting ring.
  5. `docs/data-provenance.md` and `docs/lessons-learned.md` still cited draft OSM/GADM source names and older section numbers after switching to `GeoThai/boundaries`.
- **Fix:** Forwarded `exposureZone` & `relHeightM` in `_DrillListStrip`; added 4-language `_quickCallLabel()` in `guide_screen.dart`; guarded `criticalLevel`/`watchLevel` with `if (isDatumUnverified) return null;` and UI bank lines with `station.hasBank`; upgraded `yala_village_zones.geojson` rounding to `dec=6` (11 cm precision) + sliver filter (`>= 1e-9`) yielding `0` self-intersections and `0` pairwise crossings across all 468 rings; synchronized `docs/data-provenance.md` and `docs/lessons-learned.md`.
- **Permanent Guardrail:** Added automated regression tests in `backend/tests/test_pipeline.py` (zero self-intersections & zero intra-tambon edge crossings across all GeoJSON rings), `mobile/app/test/sos_and_community_test.dart` (zero Thai characters on `GuideScreen` in `en`/`zh`/`ms`), and `mobile/app/test/v1_0_1_improvements_test.dart` (`FOP045` hiding unverified `25.13 m` bank in UI + explicit `exposureZone` propagation).

## LL-013 — QA v10 P0–P2 Pre-Release Catches (Share Card Missing Keys, PDPA Re-Subscribe Trap, iOS Speech Race, Backtest Provenance & Tile Magic-Byte Guard)
- **Date:** 2026-11-27 · **Domain:** Flutter UI (`share_status_sheet.dart`, `family_watch_strip.dart`, `main.dart`, `alert_provider.dart`, `caching_tile_provider.dart`), iOS Native (`AppDelegate.swift`, `PrivacyInfo.xcprivacy`), Backend (`backtest_yala_2567_2568.py`, `pipeline.py`)
- **Mistake:** Independent QA Round 1 caught 2 HIGH + 5 MEDIUM defects before MacBook demo:
  1. `share_status_sheet.dart` referenced nonexistent l10n keys `'banglang_dam'` (real key `'dam_title'`) and `'exposure_zone_label'`, hardcoded Thai level/emergency text, and passed unlocalized Thai `leadTimeHours` into `en`/`zh`/`ms` Share & TTS strings.
  2. `AlertProvider.deleteAllUserData()` reset `_settings = const AlertSettings()` (`pushEnabled: true`) and called `_syncNotificationTopics()`, which would re-subscribe FCM & re-write topic keys into `SharedPreferences` on real devices right after PDPA wipe.
  3. `main.dart` registered the push navigation callback in `initState()` before `MaterialApp` mounted `navigatorKey`, risking dropped cold-start push taps; `AppDelegate.swift` had an `AVSpeechSynthesizer` `didCancel` race and never deactivated `.duckOthers` audio session.
  4. `backtest_yala_2567_2568.py` placed `X.77` in Bannang Sata instead of Than To (`bank_m=40.30, critical_m=39.70`) and blurred observed milestone peaks with reconstructed/synthetic auxiliary inputs.
  5. `CachingTileProvider` lacked PNG/JPEG/WebP magic-byte validation, atomic writes, decode try/catch, and ran synchronous `listSync()` on every tile write; `share_status_sheet.dart` used `#06C755` (2.25:1 contrast with white text); `FamilyWatchStrip` deleted on unconfirmed long-press.
- **Fix:** Added all 4-language keys + `formatLeadTime()` + `zoneBadgeText()`, updated LINE button to WCAG AA `#00883A`, added remove confirmation & comfortable touch targets in `FamilyWatchStrip`; switched `deleteAllUserData()` to `syncTopics(pushEnabled: false)` + `_stationHistory7d.clear()`; deferred push nav registration via `addPostFrameCallback` + cleanup in `dispose()`; added `activeUtterance` guard + `setActive(false, options: .notifyOthersOnDeactivation)` in `AppDelegate.swift`; added magic-byte check, atomic write, guarded decode, async throttled eviction, and `C617.1` in `PrivacyInfo.xcprivacy`; corrected `X.77` & tagged explicit `provenance_tier` in `backtest_yala_2567_2568.py`.
- **Permanent Guardrail:** Added regression tests in `mobile/app/test/p0_p2_upgrade_test.dart` verifying zero raw l10n keys & zero Thai characters in `en`/`zh`/`ms` Share & Voice briefing strings (including `leadTime: '6–12 ชม.'`), `isValidTileImageBytes` rejecting captive-portal HTML, and full PDPA wipe of `savedPlaces`/`onboardingDone`/`subscribedTopicsPrefsKey`.

## LL-014 — ความสดของข้อมูลและแหล่งที่ใช้สร้างคำเตือน

- **Date / Domain** 2026-11-29 (Fixed 2026-12-01) · Primary telemetry, mobile fallback, shared alert freshness
- **Symptom and root cause** เวลาสดทำให้สถานีที่ระดับน้ำว่างผ่านตัวตรวจได้ ข้อมูลล้นตลิ่งเก่ายังเข้าการประเมินและส่ง Push ได้ แอปประเมินคำเตือนอีกครั้งหลังโหลดแคช และเวลาอัปเดตรวมในข้อความแชร์อาจมาจากข้อมูลคนละชุด
- **Fix applied (2026-12-01):** `validate()` ปฏิเสธสถานีที่ `level_msl is None` ไม่ให้นับเป็น `usable_count`; `compute_alert_v5` (Python) และ `AlertEngine.assessV5` (Dart) บล็อก `situation_level >= 5` เมื่อ `stale=True` (`stale_agency_overflow_suppressed`); `build_amphoe_summaries` เลือกสถานีที่สดและมีค่าก่อนสถานีเก่า; `Station.fromSnapshotJson` ส่งต่อ `stale` (`staleFromSnapshot` + `isStale()`); และ `AlertProvider.refresh` ประเมิน/ส่งแจ้งเตือนในเครื่องเฉพาะเมื่อ `_source == WaterSource.network`
- **Permanent guardrail:** `backend/tests/test_life_safety_high5.py` (HIGH-1) และ `mobile/app/test/life_safety_high5_test.dart` (HIGH-1)

## LL-015 — ความสมบูรณ์และลำดับเวลาระหว่าง publish กับ Push

- **Date / Domain** 2026-11-29 (Fixed 2026-12-01) · CDN integrity, FCM delivery, operational monitoring
- **Symptom and root cause** client เทียบแฮชในเอกสารสองไฟล์และเขียนแคชก่อนตรวจโมเดลกับอายุ ทั้งสองไฟล์เปลี่ยนคนละจังหวะ Payload เตือนไม่กำกับเวลาหมดอายุ การส่งสำเร็จบางส่วนอาจยังไม่ทันบันทึก และ heartbeat ต้นทางเกิดก่อนส่งถึงปลายทาง
- **Fix applied (2026-12-01):** เพิ่ม `snapshot_sha256` (raw bytes) และ `snapshot_path` (`history/snapshot-...json`) ใน `manifest.json` + ตรวจใน `publish_supabase.py`; `SnapshotService` ใช้ pure-Dart FIPS 180-4 `sha256Hex` ดึงไฟล์จาก `manifest.json` pointer, ตรวจ SHA-256 bytes, `schema_version == 2`, แปลงโมเดล และกัน rollback ก่อนเขียนแคช; `notify_fcm.py` ใส่ `apns-expiration` + `android.ttl` (3600s) + `event_id`/`generated_at` และบันทึก cooldown state สำหรับหัวข้อที่ส่งสำเร็จก่อนคืน exit 1 เมื่อส่งสำเร็จบางส่วน; ย้าย `OPS_HEARTBEAT_URL` ไปรันหลัง publish/push สำเร็จใน `.github/workflows/data-pipeline.yml` (`--skip-ok-heartbeat` + `--ping-heartbeat`)
- **Permanent guardrail:** `backend/tests/test_life_safety_high5.py` (HIGH-2, HIGH-4) และ `mobile/app/test/life_safety_high5_test.dart` (HIGH-2)

## LL-016 — หน่วยและอายุของหลักฐานที่ใช้คาดเวลาล่วงหน้า

- **Date / Domain** 2026-11-29 (Fixed 2026-12-01) · Formula v5, time-to-bank, dam signals
- **Symptom and root cause** คำนวณเวลาถึงตลิ่งจากผลต่างระดับน้ำโดยไม่ยืนยันช่วงเวลาระหว่างคู่ตัวอย่าง ฟังก์ชันสัญญาณเขื่อนใช้ค่าที่ได้รับโดยไม่ตรวจอายุผลวัด
- **Fix applied (2026-12-01):** เพิ่ม `delta_hours` (Python `compute_alert_v5` + Dart `AlertEngine.assessV5` & `Station.riskLevel`) คำนวณ `dh_per_h = dh / delta_hours` จากช่วงเวลาจริงหรือความถี่หน่วยงาน (และ fail-closed `time_to_bank_h = None` เมื่อไม่ทราบ cadence); เพิ่ม `is_dam_stale()` (hourly > 12h / daily > 48h) ใน `compute_dam_signal()` เพื่อไม่ให้ข้อมูลเขื่อนเก่ากระตุ้นเตือนภัย
- **Permanent guardrail:** `backend/tests/test_life_safety_high5.py` (HIGH-3) และ `mobile/app/test/life_safety_high5_test.dart` (HIGH-3)

## LL-017 — ความละเอียดและนัยของข้อความเตือนและศูนย์พักพิง

- **Date / Domain** 2026-11-29 (HIGH-5 Fixed 2026-12-01) · Emergency guidance, accessibility, family watch
- **Symptom and root cause** คำแนะนำเรื่องไฟฟ้าใน Push ขาดเงื่อนไขความปลอดภัย หน้าศูนย์ยังให้กดนำทางเมื่อสถานะเป็นข้อมูลอดีต หมุดจากใจกลางอำเภอแสดงโซนเหมือนข้อมูลเฉพาะจุด และแถบครอบครัวไม่แสดงคำแนะนำแยกจากสถานะโซน C เส้นทางเปิด Push รายอำเภอทิ้งอาร์กิวเมนต์อำเภอและข้อความ Push ใช้ภาษาไทยทุก locale
- **Fix applied (2026-12-01 — HIGH-5):** ปรับข้อความไฟฟ้าระดับ 4 ทุกช่องทาง (`pipeline.py`, `risk_level.dart`, `alert_engine.dart`, `app_strings.dart` 4 ภาษา, `guide_screen.dart`) ให้ตรงแนวทาง กฟภ. (ตัดเบรกเกอร์ก่อนน้ำเข้าถึงตัวบ้านขณะมือและพื้นยังแห้ง ห้ามสัมผัสอุปกรณ์ไฟฟ้าขณะเปียกหรือยืนแช่น้ำ · กฟภ. 1129); ปรับ `shelters_screen.dart` ให้ปุ่ม "โทรยืนยัน" เป็นปุ่มหลัก และล็อกปุ่ม "ดูตำแหน่งอ้างอิง" ของศูนย์อ้างอิงประวัติ (`isHistoricalUnconfirmed`) ด้วยกล่องยืนยันเตือนให้โทรก่อนเดินทาง (ผ่าน 375×812 / 1.35× Light & Dark)
- **Permanent guardrail:** `backend/tests/test_life_safety_high5.py` (HIGH-5) และ `mobile/app/test/life_safety_high5_test.dart` (HIGH-5)

หลักฐานของ LL-014 ถึง LL-017 อยู่ใน [รายงานตรวจความพร้อม 2026-11-29](qa/audit-2026-11-29-product-readiness.md)

## LL-018 — Unbounded `history/` Snapshot Growth & Legacy UGC View on Shared Supabase Project #2
- **Date:** 2026-12-01 · **Domain:** Shared Supabase CDN & Security (`backend/publish_supabase.py`, `supabase/migrations/0002_drop_legacy_ugc_view.sql`)
- **Mistake / Symptom:** `backend/publish_supabase.py` uploaded immutable `history/snapshot-*.json` (~337 KB) every 10 minutes (+48.5 MB/day) with zero retention pruning, threatening to exhaust the 1 GB Free Tier on Shared Supabase Project #2 (shared with `EV in 1`) within ~2 weeks. In addition, after removing UGC in `DEC-020`, the unused `public.public_community_reports` view and anon `submit_community_report` execute grant were left behind, triggering a Supabase Security Advisor `SECURITY DEFINER` view ERROR that blocked `EV in 1` Beta QA.
- **Root Cause:** Snapshot publishing lacked automated lifecycle retention enforcement (`playbooks/engineering-standards.md §4`), and retiring UGC in the client (`DEC-020`) did not include a follow-up Gate 2 SQL migration to drop the obsolete DB view and revoke anon RPC access.
- **Fix Applied:** Added `prune_snapshot_history()` to `backend/publish_supabase.py` (`HISTORY_RETENTION_COUNT = 72`, `--keep-history`, paginated list + batched `DELETE`, strict `SAFE_HISTORY_SNAPSHOT_RE` path validation, current-snapshot preservation, non-fatal `PRUNE_WARNING` on transient HTTP errors) and authored idempotent Gate 2 migration `supabase/migrations/0002_drop_legacy_ugc_view.sql` (`DROP VIEW IF EXISTS public.public_community_reports` + `REVOKE EXECUTE ON FUNCTION public.submit_community_report(...) FROM PUBLIC, anon, authenticated`).
- **Permanent Guardrail / Regression Test:** Added 14 unit & safety regression tests in `backend/tests/test_publish_supabase.py` covering newest-N retention with out-of-order current-snapshot preservation, pagination & batch deletion, strict rejection of `..`/non-`history/`/non-snapshot names with zero deletes, `--dry-run` & invalid `--keep-history` fail-closed validation, non-fatal HTTP warning during `publish()`, and migration SQL invariants.

## LL-019 — `CachingTileProvider` Poisoning Flutter `ImageCache` with 1×1 Transparent PNG + `_AmphoeStatusCard` 375pt/1.35× Village Row Overflow
- **Date:** 2026-12-01 · **Domain:** Map Basemap Tiles & Responsive UI (`caching_tile_provider.dart`, `disk_cache_io.dart`, `home_screen.dart`, `alerts_screen.dart`)
- **Mistake / Symptom:** When a CARTO basemap tile request failed (403/429/timeout/offline), `_DiskCachedTileImage._loadAsync()` returned `_kTransparentTilePng` (a valid 1×1 PNG). Flutter's `ImageCache` treated it as a successful image decode and cached the blank 1×1 tile in RAM for the entire session, leaving the map basemap permanently blank even after connectivity recovered. In addition, `CachingTileProvider` used a single hardcoded `a.basemaps.cartocdn.com` subdomain without a compliant `User-Agent` header or OSM fallback, and `_AmphoeStatusCard`'s watch-area village `Row` had an unconstrained `Text(elevationMarginText)` that overflowed horizontally at `375×812` with `TextScaler.linear(1.35)`.
- **Root Cause:** Returning a valid fallback image inside an `ImageProvider` prevents `flutter_map`'s `evictErrorTileStrategy` from recognizing and evicting failed tiles; custom `TileProvider` subclasses do not automatically inherit `TileLayer.userAgentPackageName`.
- **Fix Applied:** Replaced transparent PNG fallback in production with `throw TileLoadException` (preserving safe test-only fallback behind `isFlutterTestEnv && allowTestTransparentFallback`), added CARTO multi-subdomain (`a–d`) + automatic OSM fallback (`https://tile.openstreetmap.org/{z}/{x}/{y}.png`) + mandatory `User-Agent: YalaFloodAlert/1.0 (net.yala.floodapp)` header, enabled `EvictErrorTileStrategy.notVisibleRespectMargin` on `TileLayer`, hardened `disk_cache_io.dart` with `flush: true` atomic writes + `.tmp` cleanup, and wrapped `_AmphoeStatusCard`'s village name + elevation margin inside `Expanded(child: Wrap(...))`.
- **Permanent Guardrail / Regression Test:** Added 12 unit & widget tests in `mobile/app/test/map_branding_pin_test.dart` covering `TileLoadException` on failure, CARTO→OSM automatic fallback with `User-Agent` verification, HTML captive-portal rejection, real atomic disk-cache write/offline read-back, `Yala Flood Alert` branding parity, `AlertsScreen` pinning + Critical Strip Lv 4–5 guard + PDPA wipe, and `Size(375, 812)` @ `TextScaler.linear(1.35)` in both Light and Dark themes (0 RenderFlex overflow).

## LL-020 — CARTO `HTTP 200 API KEY REQUIRED` Watermark & `FlutterMap` `CameraConstraint.contain` Assertion Crash
- **Date:** 2026-12-01 · **Domain:** Map Basemap & Camera Constraints (`app_config.dart`, `caching_tile_provider.dart`, `home_screen.dart`, `share_status_sheet.dart`)
- **Mistake / Symptom:** Live iOS Simulator testing (`makubex-user-tester`, iPhone 18 Pro) caught two `BLOCKER` defects that unit tests with mock HTTP could not observe:
  1. `a–d.basemaps.cartocdn.com` returned **`HTTP 200` + a valid 2 KB PNG watermark** (`"API KEY REQUIRED — carto.com/basemaps/apikey"`), bypassing both HTTP status and PNG magic-byte checks and poisoning the on-disk cache (`yala_map_tiles_v1`).
  2. `home_screen.dart` used `CameraConstraint.contain(bounds: _yalaBounds)` (which requires all 4 viewport corners to stay strictly inside `_yalaBounds`). When viewport height changed dynamically (Bang Lang Dam banner / FamilyWatchStrip appearing on 402×874pt at zoom 9.0), `flutter_map` threw `Failed assertion: 'newOptions.cameraConstraint.constrain(newCamera) == newCamera'`, causing a Red Screen / duplicated map render.
- **Root Cause:** Depending on a third-party basemap tile host that silently serves `HTTP 200` watermark PNGs instead of `401/403`, and using strict 4-corner `CameraConstraint.contain` on a dynamic-height map container whose initial zoom can exceed narrow bounds.
- **Fix Applied:** Switched primary basemap to OpenStreetMap (`https://tile.openstreetmap.org/{z}/{x}/{y}.png`) with GPU `ColorFiltered` Dark Mode `tileBuilder` (shared Light/Dark cache, zero CARTO dependency), bumped `CachingTileProvider.defaultCacheSubdir` to `yala_map_tiles_v2` with automatic async purge of legacy `yala_map_tiles_v1`, changed `CameraConstraint.contain` → `CameraConstraint.containCenter(bounds: _yalaBounds)`, added 4-language SnackBar feedback on pin/unpin in `AlertsScreen`, bumped `AppConfig.appVersion` to `'1.0.2'`, and deduplicated `placeLabel · amphoe` in `share_status_sheet.dart`.
- **Permanent Guardrail / Regression Test:** Updated `test/p0_p2_upgrade_test.dart`, `test/alert_engine_test.dart`, and `test/map_branding_pin_test.dart` to enforce `tile.openstreetmap.org` primary URL (forbidding `cartocdn.com` and `mt1.google.com`), `yala_map_tiles_v2` cache migration, `AppConfig.appVersion == '1.0.2'`, and pin/unpin SnackBar feedback. Always run live iOS Simulator visual QA (`makubex-user-tester`) before release to catch live third-party tile/camera regressions.

## LL-021 — Intermittent Blank Rain Forecast (Open-Meteo 429/Timeout) & 65 Out-of-Tambon Village Coordinates Dropping 5 Voronoi Zones
- **Date:** 2026-12-02 · **Domain:** Secondary Pipeline Resilience (`backend/pipeline.py`) & Geo Registries (`amphoes.yaml`, `yala_amphoes.geojson`, `yala_villages.json`, `yala_village_zones.geojson`)
- **Mistake / Symptom:** (1) `pipeline.py` queried Open-Meteo every 10 minutes (144 calls/day) with no reuse cache and zero carry-forward on transient 429/timeout, causing `hourly_next_24h` and ThaiWater `rain_24h` to intermittently drop to blank on the mobile rain forecast chart. (2) 65 DOPA village coordinates fell outside their GeoThai curved tambon polygons, causing 5 villages (`95010907`, `95020503`, `95060106`, `95070208`, `95070211`) to lose their Voronoi cells completely (`444/449`), while 3 amphoe pin coordinates fell outside their administrative seat tambons.
- **Root Cause:** Secondary feeds degraded straight to empty placeholders instead of bounded time-capped carry-forward; upstream DOPA village centroids were not projected into the DOPA/GeoThai tambon polygons before Voronoi clipping.
- **Fix Applied:** Added 30-minute Open-Meteo reuse cache (`--force-weather` override) and bounded carry-forward fallback (`<= 6h` Open-Meteo with past-hour trimming & `forecast_6h_mm`/`forecast_24h_mm` recomputation; `<= 3h` ThaiWater `rain_24h`) with explicit `is_cached_fallback`, `weather_fetched_at`/`rain_fetched_at`, and preserved `degraded_sources` & Primary Waterlevel fail-closed guarantees. Updated `amphoes.yaml` & `yala_amphoes.geojson` with verified Yala Provincial Hall (`6.5413, 101.2803`) + 8 Amphoe District Offices (`8/8` inside own amphoe & seat tambon), projected all 65 out-of-tambon villages safely inside their own tambon (`449/449`), rebuilt `yala_village_zones.geojson` to `449/449` with exact concave-safe curved vector Voronoi (`max area err = 0.000298%`, `0` self-intersections, `0` pairwise crossings) and explicit approximate-zone provenance, and synced `mobile/app/assets/geo/`.
- **Permanent Guardrail / Regression Test:** Added 6 automated tests in `backend/tests/test_pipeline.py` covering `< 6h` / `> 6h` Open-Meteo carry-forward, `< 3h` / `> 3h` ThaiWater rain carry-forward, 30m Open-Meteo reuse cache + `--force-weather`, `8/8` district offices + Provincial Hall containment, `449/449` village-in-tambon & village-in-own-zone 1-to-1 containment, `<= 0.1%` area conservation across all 58 tambons, and byte-for-byte `backend/registry/` ↔ `mobile/app/assets/geo/` parity.

## LL-022 — Phase A+B QA & User Tester Catches (`yalaflood://stations` Deep Link, Province-View Station Label Occlusion, DEM Legend Close Toggle, Tap-Dismiss Order & Onboarding Copy)
- **Date:** 2026-12-02 · **Domain:** Deep Links (`app_config.dart`, `deep_link_service.dart`), Map UX (`home_screen.dart`, `station_marker.dart`), Copy (`app_strings.dart`), Docs (`data-provenance.md`, `decisions.md`)
- **Mistake / Symptom:** Independent QA (`HOLD`: 1 MEDIUM, 2 LOW) and Human-Like User Tester (`PASS`: 2 MEDIUM, 2 LOW) caught 5 UX/routing/doc issues after the Phase A+B 5-tab overhaul:
  1. `main.dart` added route `'/stations'` for the new `StationsScreen` tab, but `AppConfig` & `DeepLinkService.parse()` did not register host `'stations'`, causing `yalaflood://stations` to fall through to `'/'`.
  2. At province view (zoom 9.0, `_drillAmphoe == null`), full `138×60` `StationMarker` pills rendered on top of `areaMarkers`, visually occluding the Yala Provincial Hall marker and 3 amphoe labels.
  3. Tapping the bottom-left `"พื้นที่ลุ่มต่ำ (DEM)"` chip turned DEM on and swapped it to a non-interactive `_ElevationLegendChip`, forcing users to hunt for the top-right terrain FAB to turn DEM back off.
  4. Tapping the map while `_selectedCode != null` cleared `_selectedCode` AND fell through to polygon drill-down in the same tap.
  5. Thai `onboarding_banner_sub` was 83 characters long and clipped mid-word (`บ้านคุ...`) on 375pt–402pt iPhones; `docs/data-provenance.md` still cited CARTO basemaps instead of OpenStreetMap (`LL-020`).
- **Root Cause:** Adding a new screen route without updating `DeepLinkService` host switch; reusing amphoe-zoom marker sizing/layering at province zoom; replacing a toggle chip with a static legend without a close affordance; missing early `return` after dismissing station selection on map tap.
- **Fix Applied:** Added `AppConfig.deepLinkHostStations = 'stations'` and `DeepLinkService.parse` case `'/stations'`; added `StationMarker(showLabel: ...)` so province view renders compact `28×28` tappable station dots beneath `areaMarkers` (keeping Provincial Hall and all 8 amphoe pills unobstructed) while amphoe drill-down restores full station name labels; converted `_ElevationLegendChip` into an interactive `InkWell(key: Key('dem_legend_close'))` with a visible `×` icon to toggle DEM off in place; added `if (_selectedCode != null) { setState(() => _selectedCode = null); return; }` in `MapOptions.onTap`; tightened Thai `onboarding_banner_sub` to `'เลือกอำเภอของคุณเพื่อรับแจ้งเตือนและดูสถานะได้ทันที'`; synced `docs/data-provenance.md` (OpenStreetMap + `LL-020`) and `docs/decisions.md` (`DEC-028`).
- **Permanent Guardrail / Regression Test:** Added regression tests in `mobile/app/test/phase_ab_ux_map_test.dart` covering `DeepLinkService.parse` for `yalaflood://stations` / `/sos` / `/shelters` / `/station/<code>`, province-view compact station markers + amphoe-view full labels + station-selection tap-dismiss guard before drill-down, DEM open via `Key('dem_layer_toggle')` and close via `Key('dem_legend_close')`, and concise Thai `onboarding_banner_sub` length check.
