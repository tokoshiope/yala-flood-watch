# Yala Flood Alert — Archived Independent QA Audit History (2026-11-23 – 2026-11-29)

> Consolidated archive of all 11 historical Independent QA Audits (`v1`–`v10` + `2026-11-29 Product Readiness`), preserving every audit date, scope, severity count, key finding (especially the 5 HIGH Life-Safety findings), fix, exact test metric, and `HOLD`/`PASS`/`GO` verdict.
> **Active QA & Backtest Reports:** [`audit-2026-12-02-phase-ab-overhaul.md`](audit-2026-12-02-phase-ab-overhaul.md) · [`audit-2026-12-01-high5-life-safety.md`](audit-2026-12-01-high5-life-safety.md) · [`audit-2026-12-01-p0-shared-supabase-hardening.md`](audit-2026-12-01-p0-shared-supabase-hardening.md) · [`backtest-yala-2567-2568.md`](backtest-yala-2567-2568.md)

---

## Summary Timeline (11 Consolidated Audits)

| Date | Audit / Version | Scope | Initial Verdict & Counts | Final Verdict | Key Test Metrics |
|---|---|---|---|---|---|
| **2026-11-23** | v1 Pipeline + Alert Engine | Phase 1 ThaiWater pipeline + prototype Flutter app | `HOLD` (2B · 5H · 7M · 9L) | Remediated in v2 | `pytest 8/8`, `flutter analyze 0`, `flutter test 30/30` |
| **2026-11-24** | v2 Multi-Source + Formula v2 | 5-source pipeline, `formula_version = 2`, iOS prototype | `HOLD` (2B · 3H · 5M · 3L) | `FIXED` (all resolved) | `pytest 23/23`, `flutter analyze 0`, `flutter test 43/43` |
| **2026-11-24** | v3 Pre-Release / Gate 3 (`0.4.0+4`) | iOS assets, `PrivacyInfo.xcprivacy`, FCM topics, CDN | `HOLD` (0B · 3H · 3M · 3L) | **`PASS`** (0B/0H/0M/1L) | `pytest 28/28`, `flutter analyze 0`, `flutter test 45/45` |
| **2026-11-24** | v4 Pre-TestFlight Hardening (`0.4.0+4`) | iOS APNs token wait, lean startup, client security, IPA | `HOLD` (0B · 1H · 2M · 5L) | **`PASS`** (0B/0H/0M/3L) | `pytest 28/28`, `flutter analyze 0`, `flutter test 50/50`, `plutil 5/5 OK` |
| **2026-11-24** | v5 Formula v3 + UX v4 (`0.5.0+5`) | Research-calibrated v3, Dark Mode, curved GIS, DEM, 4 lang | `HOLD` (0B · 0H · 5M · 4L) | **`PASS`** (0B/0H/0M/2L) | `pytest 42/42`, `flutter analyze 0`, `flutter test 66/66` |
| **2026-11-24** | v6 Option C SOS & Tier C (`1.0.0+7`) | Smart SOS Dispatch + anonymous Tier C reports *(later retired)* | `HOLD` (0B · 2H · 3M · 6L) | **`PASS`** (0B/0H/0M/0L) | `pytest 47/47`, `flutter analyze 0`, `flutter test 77/77`, `plutil OK` |
| **2026-11-26** | v7 App Store Polish (`1.0.1+8`) | Icon Option 2, 0% UGC / `Data Not Collected`, rain chart, 7d graph | `HOLD` (0B · 2H · 3M · 2L) | **`PASS`** (0B/0H/0M/0L) | `pytest 51/51`, `flutter analyze 0`, `flutter test 84/84`, `plutil OK` |
| **2026-11-27** | v8 Formula v4 (`1.0.1+9`) | Water-Stage Primary, ThaiWater `situation_level` 1–5 fix | `HOLD` (1B · 0H · 4M · 4L) | **`PASS`** (0B/0H/0M/0L) | `pytest 67/67`, `flutter analyze 0`, `flutter test 99/99` |
| **2026-11-27** | v9 Formula v5 + 6 Refinements (`1.0.1+10`) | Unified v5 (Layer 1+2 Zone A/B/C), GeoThai boundaries, offline guides | `HOLD` (0B · 0H · 4M · 5L) | **`PASS`** (0B/0H/0M/0L) | `pytest 50/50`, `flutter analyze 0`, `flutter test 72/72`, `plutil 3/3 OK` |
| **2026-11-27** | v10 P0–P2 Startup Upgrade (`1.0.1+11`) | CDN-first, tile cache, Family Watchlist, LINE share, Voice, Backtest | `HOLD` (0B · 2H · 5M · 6L) | **`PASS`** (0B/0H/0M) | `pytest 53/53`, `flutter analyze 0`, `flutter test 83/83`, `Backtest POD=1.00 FAR=0.00` |
| **2026-11-29** | **Product Readiness & Life-Safety Audit** | End-to-end alerting readiness on checkout `9191723` (`1.0.1+11`) | **`HOLD`** (**5 HIGH** · **4 MEDIUM**) | Closed in `DEC-026` (`1.0.2+12`) | `pytest 53`, `flutter analyze 0`, `flutter test +83`, live probes confirmed 5 HIGH |

---

## 2026-11-23 — Audit v1: Data Pipeline + Alert Engine (`HOLD`)
- **Scope:** `backend/pipeline.py`, `backend/registry/*`, `alert_engine.dart`, CI workflow (baseline `formula_version = 1`).
- **Metrics:** `pytest 8 passed`, `flutter analyze 0`, `flutter test 30 passed`, live ThaiWater matched 14/14 registry stations.
- **Severity:** **2 BLOCKER, 5 HIGH, 7 MEDIUM, 9 LOW** (`HOLD`).
- **Key Findings & Fixes:**
  - `B-1`: Naive `datetime.now()` UTC vs ICT caused 6h50m-old data to look fresh on GitHub Actions → fixed with ICT-aware timestamps + UTC freeze tests.
  - `B-2`: Non-atomic `write_text` + 1-second timestamp collision + missing workflow `concurrency:` → fixed with `*.tmp` + `os.replace()` + `concurrency` group.
  - `H-1..H-5`: Prototype lacked formula scoring/5 levels/hysteresis/cooldown, `showFloodAlert` never called, missing PDPA consent/delete, simulated SOS button wording, missing `ios/`/`android/`/`web/` folders → resolved across Phase 1.5–3.
  - `M-1..M-7` & `L-1..L-9`: Missing registry bank fallback, shelter mismatch, `generated_at` inside `content_hash`, `1677` placeholder (`LL-001`), network-dependent test, missing CI pytest, missing `result=="OK"` retry → resolved in v2.

## 2026-11-24 — Audit v2: Multi-Source & `formula_version = 2` (`HOLD` → `FIXED`)
- **Scope:** 5-source `pipeline.py`, `formula_version = 2`, `mobile/app/lib/`, `Info.plist`, `mobile/preview/`.
- **Severity:** **2 BLOCKER, 3 HIGH, 5 MEDIUM, 3 LOW** → all resolved (`pytest 23/23`, `flutter analyze 0`, `flutter test 43/43`, live 5/5 sources `degraded_sources=[]`).
- **Key Findings & Fixes:**
  - `BLOCKER-1`: Python vs Dart rounding drift (`39.95 → 39.9 vs 40.0`) → unified `math.floor(v*scale + 0.5 + 1e-9)/scale` + `TV2-10`.
  - `BLOCKER-2`: `AlertProvider.activeAlerts` passed `_alerts` causing 30m cooldown to hide Lv 4/5 alerts (false green banner) → passed `const <AlertItem>[]` + regression test.
  - `HIGH-1..3`: Added `clearAmphoe`/`clearTumbon` to `AlertSettings.copyWith`; fixed DOM XSS in `mobile/preview/index.html` (`data-amphoe` + `esc()` + `rel="noopener noreferrer"`); clarified Phase 1.5 scope.
  - `MEDIUM-1..5` & `LOW-1..3`: Stripped volatile `age_minutes`/`latency_ms` from `content_hash`, added `unusable_sensor`, added 191 police button, added `age_min < -15` future guard, cleared in-memory SOS state on PDPA wipe.

## 2026-11-24 — Audit v3: Pre-Release / Gate 3 (`0.4.0+4`, `HOLD` → **`PASS`**)
- **Severity:** Initial `HOLD` (0B · 3H · 3M · 3L) → Final **`PASS`** (0B · 0H · 0M · 1 informational LOW).
- **Metrics:** `pytest 28/28`, `flutter analyze 0`, `flutter test 45/45`, `DRY_RUN_OK`, `FCM_DRY_RUN_OK`, `plutil -lint 3/3 OK`.
- **Resolved (8/8):** `HIGH-1` linked `PrivacyInfo.xcprivacy` in `project.pbxproj`; `HIGH-2` added 2h hysteresis decay & `actions/cache@v4` for `fcm_state.json`; `HIGH-3` added `dataResetVersion` preventing `_phoneController` wipe before GPS consent; `MEDIUM-1` fail-closed `manifest.json` `content_hash` verification + local cache; `MEDIUM-2` aligned Bundle ID `net.yala.floodapp` (`0.4.0+4`); `MEDIUM-3` FCM topic resync on PDPA wipe; `LOW-1` escaped village tooltip; `LOW-2` created `public_community_reports` view omitting `device_hash`.

## 2026-11-24 — Audit v4: Pre-TestFlight Lean & Stability Hardening (`0.4.0+4`, `HOLD` → **`PASS`**)
- **Severity:** Initial `HOLD` (0B · 1H · 2M · 5L) → Final **`PASS`** (0B · 0H · 0M · 3 post-launch LOW).
- **Metrics:** `pytest 28/28`, `flutter analyze 0`, `flutter test 50/50`, `plutil -lint 5/5 OK`, Release IPA `24.0 MB` (`aps-environment=production`).
- **Resolved:** `HIGH-1` rebuilt fresh IPA after hardening edits; `MEDIUM-1` moved `_pushConfigured = true` after 6s APNs token wait; `MEDIUM-2` added `is! num`/`isNaN`/`catch (_)` fail-closed guards; `LOW-1/2` trailing-slash normalization + explicit `utf8.decode(response.bodyBytes)`.

## 2026-11-24 — Audit v5: `formula_version = 3` + UX v4 (`0.5.0+5`, `HOLD` → **`PASS`**)
- **Severity:** Initial `HOLD` (0B · 0H · 5M · 4L) → Final **`PASS`** (0B · 0H · 0M · 2 informational LOW).
- **Metrics:** `pytest 42/42`, `flutter analyze 0`, `flutter test 66/66`, `formula_version=3 degraded=0`.
- **Resolved:** `MEDIUM-1` wired `rain_degraded` sensor-gap fallback into `normalize()`; `MEDIUM-2` ran `assessV3()` before `leftBank` pre-filter so `X.77` `39.70m < 40.30m` works; `MEDIUM-3` WCAG AA Dark Mode colors & `0xFF111827` ink on yellow badges; `MEDIUM-4` eliminated 4 dynamic Thai strings in non-Thai locales; `MEDIUM-5` `.isFinite` guards; `LOW-1/2` lazy-loaded new GIS assets in `refresh()`.

## 2026-11-24 — Audit v6: Option C SOS & Tier C (`1.0.0+7`, `HOLD` → **`PASS`**)
- **Severity:** Initial `HOLD` (0B · 2H · 3M · 6L) → Final **`PASS`** (0B · 0H · 0M · 0L).
- **Metrics:** `pytest 47/47`, `flutter analyze 0`, `flutter test 77/77`, `plutil -lint OK`, `DRY_RUN_OK`, `FCM_DRY_RUN_OK`.
- **Resolved:** `HIGH-1` sticky confirmation banner inside `_SosDispatchSheet`; `HIGH-2` WCAG AA contrast for LINE (`#04783A`) & Dark SOS icon (`#FF8A80`); `MEDIUM-1` `https://` enforcement before sending `SUPABASE_SERVICE_ROLE_KEY`; `MEDIUM-2` district-matched GPS check + `ValueKey`; `MEDIUM-3` synced `web/privacy.html` & `OtherUserContent`; `LOW-1..6` surrogate-safe truncation, SHA-256 vectors, amphoe whitelist. *(Note: SOS Messaging & Tier C UGC were subsequently retired in `DEC-020`.)*

## 2026-11-26 — Audit v7: App Store Polish & 0% UGC (`1.0.1+8`, `HOLD` → **`PASS`**)
- **Severity:** Initial `HOLD` (0B · 2H · 3M · 2L) → Final **`PASS`** (0B · 0H · 0M · 0L).
- **Metrics:** `pytest 51/51`, Live pipeline `v3 degraded=0` (14/14 7d history), `flutter analyze 0`, `flutter test 84/84`, `plutil -lint OK`, 15/15 RGB No-Alpha AppIcons.
- **Resolved:** `HIGH-1/2` eliminated `RenderFlex` overflow at `375pt @ 1.35×` on `_RainForecastCard`, `_AlertTile`, and `_ChartCard` (`Wrap`/`FittedBox`); `MEDIUM-1` light-rain text contrast `#0369A1` (5.7:1); `MEDIUM-2` aligned `PrivacyInfo.xcprivacy` to `NSPrivacyCollectedDataTypes = []` (`Data Not Collected`); `MEDIUM-3` removed stale "SOS" wording in `zh`/`ms`; `LOW-1/2` bank line scale guard & `'พพภ'`/`'พพภ.'` cadence matching.

## 2026-11-27 — Audit v8: `formula_version = 4` Water-Stage Primary (`1.0.1+9`, `HOLD` → **`PASS`**)
- **Severity:** Initial `HOLD` (1B · 0H · 4M · 4L) → Final **`PASS`** (0B · 0H · 0M · 0L).
- **Metrics:** `pytest 67/67`, `flutter analyze 0`, `flutter test 99/99`, `formula_version=4` SHA-256 `f1813715...`.
- **Resolved:** `BLOCKER-1` `normalize()` dropped ThaiWater `situation_level == 5` (`1 <= sit_raw <= 4` → fixed to `1 <= sit_raw <= 5`); `MEDIUM-1` capped rain escalation at Lv 3; `MEDIUM-2` preserved 3h hysteresis when `shouldPush == false`; `MEDIUM-3` added rain/dam tag & lead time to `yala_flood_all`; `MEDIUM-4` synced `manifest.json` to v4 archive; `LOW-1..4` `criticalLevel` chart plot, `<= 0.05` steady band, clamped Settings dropdowns, full `TV4-1..14` score parity.

## 2026-11-27 — Audit v9: `formula_version = 5` & 6 Founder Refinements (`1.0.1+10`, `HOLD` → **`PASS`**)
- **Severity:** Round 1 `HOLD` (0B · 0H · 4M · 5L) → Round 2 **`PASS`** (0B · 0H · 0M · 2 LOW also resolved post-audit).
- **Metrics:** Live pipeline `OK v5 stations=14 rain_gauges=86 amphoes=8 max_level=1 degraded=0 hash=1accf19148c7`, `pytest 50/50`, `DRY_RUN_OK`, `FCM_DRY_RUN_OK`, `YAML_OK` (5 files), `plutil 3/3 OK`, `flutter analyze 0`, `flutter test +72`.
- **Resolved (`LL-012`):** `MEDIUM-1` forwarded `exposureZone`/`relHeightM` in `_DrillListStrip`; `MEDIUM-2` localized `GuideScreen` quick-call buttons in 4 languages; `MEDIUM-3` guarded `FOP045` (`datum_unverified: true`) hiding `25.128 m` bank in getters & UI; `MEDIUM-4` synced `docs/data-provenance.md` to `GeoThai/boundaries`; `LOW-1..5` + `NEW-LOW-1/2` pruned dead methods, upgraded `yala_village_zones.geojson` to 6-decimal precision (`0` self-intersections, `0` intra-tambon crossings), rounded `timeToBankH`, added `station.hasBank` guard in `_LevelTrendPainter`.

## 2026-11-27 — Audit v10: P0–P2 Startup Production Overhaul (`1.0.1+11`, `HOLD` → **`PASS`**)
- **Severity:** Round 1 `HOLD` (0B · 2H · 5M · 6L) → Round 2 **`PASS`** (0B · 0H · 0M).
- **Metrics:** `pytest 53/53`, `BACKTEST_PASS v5 total=9 POD=1.00 FAR=0.00 CSI=1.00`, `DRY_RUN_OK`, `FCM_DRY_RUN_OK`, `YAML_OK`, `plutil 3/3 OK`, `flutter analyze 0`, `flutter test 83/83`, static l10n audit `DICT_KEYS=205 MISSING=0 THAI_LEAKS=0`, iOS Simulator `Runner.app` built & verified.
- **Resolved (`LL-013`):** `H-1` fixed missing `'banglang_dam'`/`exposure_zone_label` keys & localized `leadTimeHours` in Share/Voice; `H-2` unsubscribed FCM topics before wiping store in `deleteAllUserData()`; `M-1` deferred push nav registration via `addPostFrameCallback`; `M-2` fixed `AVSpeechSynthesizer` `activeUtterance` race & `.duckOthers` deactivation; `M-3` moved `BT-2567-02` (`X.77`) to Than To & added `provenance_tier`; `M-4` added magic-byte check, atomic writes, corrupt-file eviction & async throttled eviction to `CachingTileProvider`; `M-5` LINE button `#00883A` (4.58:1) & confirmation dialog in `FamilyWatchStrip`; `LOW-1..4` isolated ops webhooks, polygon memo key, `C617.1`.

---

## 2026-11-29 — Product Readiness & Life-Safety Audit (`HIGH-1..5` · `HOLD` → Closed in `DEC-026`)

- **Reference:** Checkout `9191723`, TestFlight `1.0.1 (11)` · **Verdict for primary automated public alerting:** **`HOLD`** (**5 HIGH** + **4 MEDIUM**).
- **Product Guidance:** Urgent citizen path should follow WMO *Early Warnings for All* sequence: **Area → Status → Observation Time → Action → Official Verification Channel**.

### 5 HIGH Life-Safety Findings (All Closed in `DEC-026` / Build `1.0.2+12` · Verified `GO` in [`audit-2026-12-01-high5-life-safety.md`](audit-2026-12-01-high5-life-safety.md))
1. **HIGH-1 (Telemetry Freshness & Stale Overflow — `LL-014`):** `pipeline.py:803–808,975–991,1479–1498` accepted fresh-timestamp stations with `level_msl=None` and let stale `situation_level=5` emit Lv 5 push; `alert_provider.dart:934–979` re-evaluated offline caches; `station.dart:200–228` dropped `stale`.
   - *Host Probes Confirmed:* `VALIDATE_ACCEPTED_ONLY_NULL_LEVEL_WITH_FRESH_TIMESTAMP`; `AGENCY_OVERFLOW stale=True level=5 confidence=low push=True`; `MIXED_FEED accepted; governing=aged; level=5; push_topics=['yala_flood_mueang_yala', 'yala_flood_all']`.
2. **HIGH-2 (CDN Integrity & Anti-Rollback — `LL-015`):** `snapshot_service.dart:130–135,185–211` compared metadata hash strings and cached before model parsing/freshness checks while `publish_supabase.py:103–107,124–125` uploaded `latest.json` and `manifest.json` separately.
3. **HIGH-3 (Time-to-Bank Units & Dam Freshness — `LL-016`):** `pipeline.py:66,617–636,683–721` divided margin by raw `dH` without sample-interval scaling (`delta_hours`), and `compute_dam_signal()` omitted staleness checks (`AGED_DAM_SIGNAL (1.0, True, '6–12 ชม.', 0.0)`).
4. **HIGH-4 (FCM TTL, Partial-Failure State & Post-Publish Heartbeat — `LL-015`):** `notify_fcm.py:304–331,413–416,437–445` omitted APNs/Android expiration TTL and risked losing cooldown state on partial topic failure; `pipeline.py:1804–1812` pinged `OPS_HEARTBEAT_URL` before publish/push.
5. **HIGH-5 (Electrical Safety Copy & Historical Shelters — `LL-017`):** `pipeline.py:87–92` Lv 4 electrical-cutoff push lacked dry-hands safety conditions ([PEA guidance](https://www.pea.co.th/news/corporate-news/2475)); `shelters_screen.dart:151–169,385–435` offered direct map routing for historical unconfirmed shelters; entrance GPS confirmation pending ปภ.ยะลา.

### 4 MEDIUM Findings (Tracked in `tasks.md` / Closed in `DEC-027`–`DEC-028`)
1. **MEDIUM-1 (Area Summary & Pin Precision):** Map-first layout and amphoe-centroid pins showing zone badges risked implying house-level precision; Zone C family strip hid amphoe-level advisory (`alert_provider.dart:779–791`) → prototype simple family area summary & usability drills.
2. **MEDIUM-2 (Cross-Channel Parity):** `share_status_sheet.dart` used aggregate timestamp without expiry, `notify_fcm.py` pushed Thai-only, and amphoe push tap dropped district arg → align Area/Status/Time/Source across LINE, Voice, Push.
3. **MEDIUM-3 (Backtest & Approximate Village Zones):** Clearly label 9-scenario replay provenance and approximate Voronoi village zones (closed in `DEC-028` / `data-provenance.md`) while requesting 10-min raw historical series from RID/EGAT/HII.
4. **MEDIUM-4 (Basemap Tile Terms & Doc Alignment):** Verify CARTO tile ToS/quota (resolved by migrating to OpenStreetMap in `DEC-027` / `LL-020`) and align docs with 0% UGC `DEC-020` (completed in doc overhaul).

### Verbatim Baseline Commands (2026-11-29)
- `pytest -q backend/tests`: `53 passed, 1 warning` · `publish_supabase.py --dry-run`: `DRY_RUN_OK hash=1accf19148c7` · `notify_fcm.py --dry-run`: `FCM_DRY_RUN_OK count=0` · `backtest_yala_2567_2568.py`: `BACKTEST_PASS v5 total=9 POD=1.00 FAR=0.00 CSI=1.00` · `flutter analyze --no-pub`: `No issues found!` · `flutter test --no-pub`: `+83: All tests passed!`.
