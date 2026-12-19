# Yala Flood Alert — Living Lessons Learned & Error Registry (`LL-001`–`LL-025`)

> **Mandatory Rule (`AGENTS.md §1 & §3`):** Scan relevant entries BEFORE modifying formulas, registries, GeoJSON, basemaps, or UI. Append `LL-XXX` after every bug or QA finding with root cause, fix, and permanent regression test.

---

## `LL-001` — Misidentified Emergency Number (`1677` vs `1784`) · *2026-11-24 · Contacts*
- **Symptom/Cause:** Prototype labeled `1677` as DDPM; in reality `1677` is Ruamduay Chuaykan (volunteer) while official DDPM is **`1784`** (plus `073-203559` ปภ.ยะลา, `073-212345` เทศบาลนครยะลา).
- **Fix & Guardrail:** Corrected all registries/app/web (`DEC-013`), separated `1677` as volunteer, HTTP 200 verified LINE/FB links; enforced by `test_contacts_registry_has_verified_1784_and_yala_ddpm` + `docs/data-provenance.md`.

## `LL-002` — ThaiWater `situation_level` 1–5 Scale Misinterpretation · *2026-11-27 · Alert Engine*
- **Symptom/Cause:** Formulas `v1`–`v3` treated `situation_level` as 1–4 flood alerts (`3=Warning`). ThaiWater API v3 defines a **1–5 capacity scale**: `1=น้อยวิกฤต (≤10%)`, `2=น้อย (10–30%)`, `3=ปกติ (30–70%)`, `4=มาก (70–100%)`, `5=ล้นตลิ่ง (>100%)`, causing dry-day false alarms.
- **Fix & Guardrail:** Mapped `1–3=Normal`, `4=Lv 2 fallback ONLY for unbanked/unverified stations`, `5=Confirmed Overflow` (`DEC-021`); guarded by Python↔Dart parity test vectors.

## `LL-003` — `PAT002` Controlled Weir Pool Dry-Day Lv 2 False Watch · *2026-11-27 · Thresholds*
- **Symptom/Cause:** `PAT002` `watch_m = 12.35 m` sat below its normal controlled weir pool (`12.43–13.00 m MSL`), keeping Mueang Yala in chronic Lv 2 on dry days.
- **Fix & Guardrail:** Calibrated `PAT002` to `watch_m = 13.30 m` (`mid = 13.575`, `high = 13.7125`, `critical_m = 13.85`) in v5; always verify weir stations against 7-day dry baseline before setting `watch_m`.

## `LL-004` — `FOP045` Datum Mismatch (`level 5.79 m` vs `bank 25.128 m`) · *2026-11-27 · Station Datum*
- **Symptom/Cause:** `FOP045` (สะพานกรงปินัง) reports `level ~ 5.79` vs `ground = 5.95` and `left_bank = 25.128` (`19.3 m` gap — mixed local/MSL datum), suppressing alerts if `bank - level` is trusted blindly.
- **Fix & Guardrail:** Flagged `datum_unverified: true` (`stations.yaml` & `AppConfig.unverifiedDatumStations`): bypass bank-margin suppression, evaluate via `dH/dt`/`sit==5`/rain/dam, set `confidence = "medium"`, and audit `0 < bank - ground < 15 m` for alluvial gauges.

## `LL-005` — Amphoe vs Subdistrict Boundary Mismatch (Than To `+32.56%` / Betong `-18.69%`) · *2026-11-27 · GeoJSON*
- **Symptom/Cause:** Mixing GADM level-2 amphoes with GADM level-3 subdistricts (`ต.แม่หวาด 950403`) created a `+32.56% / -18.69%` overlap between Than To and Betong.
- **Fix & Guardrail:** Adopted `GeoThai/boundaries` (DOPA-aligned, 6,075 vertices across 58 tambons, `0.00000%` amphoe-vs-subdistrict discrepancy); enforced by automated `area_err < 0.1%` & zero-overlap topology test.

## `LL-006` — Coarse Raster Village Zones Creating Stair-Steps · *2026-11-27 · Village GeoJSON*
- **Symptom/Cause:** Rasterized Voronoi cells produced grid stair-steps and `-6.15%` to `+1.78%` mismatches against curved tambon outlines.
- **Fix & Guardrail:** Replaced with exact concave-safe vector polygon Voronoi clipped to curved GeoThai tambons with shared internal edges (`0.00%` overlap/gap); enforced by automated `sum(village_area)/tambon_area == 1.000 ± 0.001` test.

## `LL-007` — `%` Rain Probability Hidden on Rainy Hours · *2026-11-27 · Flutter UI*
- **Symptom/Cause:** `_RainForecastCard` hid `%` rain probability whenever `mm >= 0.1` or `probPct < 25`.
- **Fix & Guardrail:** Render dedicated `%` row (`0%–100%`) alongside `mm` on every hour bar with `FittedBox`; enforced by `375×812 @ 1.35×` widget regression test.

## `LL-008` — iOS Dark Mode Contrast & `375pt / 1.35×` Overflow · *2026-11-24 / 26 · Flutter UI*
- **Symptom/Cause:** Light-only colors failed WCAG AA in Dark Mode, and fixed `Row` layouts overflowed on 375pt screens with `largeTextMode = true` (`1.35×`).
- **Fix & Guardrail:** Brightness-aware `colorFor(brightness)`, `Wrap`/`FittedBox`/`Expanded`, high-contrast map pills (`#0F172A`/`#FFFFFF`); every modified screen MUST have a `Size(375, 812)` @ `1.35×` Light & Dark widget test.

## `LL-009` — Apple Guideline 2.1 Privacy / UGC Alignment · *2026-11-26 · App Store Compliance*
- **Symptom/Cause:** Leftover UGC/SOS code, `sms` scheme, or mismatched `PrivacyInfo.xcprivacy` risked Apple Guideline 2.1 rejection.
- **Fix & Guardrail:** Removed SOS/UGC (`DEC-020`), aligned `PrivacyInfo.xcprivacy` to `NSPrivacyCollectedDataTypes = []` (`Data Not Collected`), pruned dead Dart files while keeping PDPA key cleanup; always delete dead models/services/strings in the same commit + `grep` check.

## `LL-010` — GitHub Actions `secrets.*` in `if:` & Pages Artifact Race · *2026-11-24 · CI/CD*
- **Symptom/Cause:** `secrets.*` inside job/step `if:` caused 0s parse failures; single-job Pages upload+deploy raced.
- **Fix & Guardrail:** Pass secrets via `env:` + `$GITHUB_OUTPUT`, split `build` → `deploy` in `deploy-pages.yml`; validate workflows with `yaml.safe_load` before commit.

## `LL-011` — Backswamp Elevation Paradox & River Slope Trap · *2026-11-27 · Terrain Exposure*
- **Symptom/Cause:** Comparing raw village MSL directly to one amphoe gauge falsely alarmed Sateng backswamp (`14–18 m`) on normal days and misclassified mountain valleys.
- **Fix & Guardrail:** Implemented 3-Zone Local Terrain Exposure (`Zone A/B/C`) via near-bank anchoring (`<= 5 km`) + tambon valley-floor `rel_height_m` multiplied by Layer 1 Basin Level (Basin Lv 1 always renders green); enforced by parity tests.

## `LL-012` — QA v9 Pre-Release Catches (Zone Parity, Guide L10n, Unverified Bank, 5-Decimal Sliver) · *2026-11-27 · UI / GeoJSON*
- **Symptom/Cause:** `_DrillListStrip` omitted `exposureZone`/`relHeightM`; `GuideScreen` hardcoded Thai hotline labels; `FOP045` still exposed `25.128 m` bank in getters/UI; 5-decimal GeoJSON rounding flipped a narrow sliver in `สะเตงนอก / บ้านปรามะ` (1 self-intersection); stale doc citations.
- **Fix & Guardrail:** Forwarded `exposureZone`/`relHeightM`, added 4-language `_quickCallLabel()`, guarded `criticalLevel`/`watchLevel`/`hasBank` on `isDatumUnverified`, upgraded GeoJSON to 6 decimals (`0` self-intersections/crossings), synced docs; added regression tests in `test_pipeline.py`, `sos_and_community_test.dart`, and `v1_0_1_improvements_test.dart`.

## `LL-013` — QA v10 P0–P2 Catches (Share Keys, PDPA Re-Subscribe, Speech Race, Backtest & Tile Guard) · *2026-11-27 · UI / iOS / Backend*
- **Symptom/Cause:** `share_status_sheet.dart` used nonexistent l10n keys and unlocalized Thai `leadTimeHours`; `deleteAllUserData()` re-subscribed FCM topics; `main.dart` registered push nav before `navigatorKey` mounted; `AppDelegate.swift` had `AVSpeechSynthesizer` `didCancel` race and never deactivated `.duckOthers`; `backtest` placed `X.77` in Bannang Sata instead of Than To; `CachingTileProvider` lacked magic-byte/atomic/async-eviction guards; LINE button contrast `#06C755` (2.25:1); unconfirmed long-press delete in `FamilyWatchStrip`.
- **Fix & Guardrail:** Fixed all l10n keys + `formatLeadTime()` + `#00883A` contrast + remove confirmation dialog; switched PDPA wipe to `syncTopics(pushEnabled: false)` before store wipe; deferred push nav via `addPostFrameCallback`; added `activeUtterance` guard + audio session deactivation; added magic-byte/atomic/async eviction + `C617.1`; fixed `X.77` (Than To) + `provenance_tier`; locked via `test/p0_p2_upgrade_test.dart`.

## `LL-014` — Telemetry Freshness, Null-Level & Stale Overflow (`HIGH-1`) · *2026-11-29 (Fixed 2026-12-01)*
- **Symptom/Cause:** Fresh timestamps let `level_msl=None` pass `validate()`; stale `situation_level >= 5` still triggered Lv 5 Push; `Station.fromSnapshotJson` dropped `stale`; `AlertProvider` re-evaluated offline caches.
- **Fix & Guardrail:** `validate()` rejects `level_msl is None`; `compute_alert_v5`/`assessV5` suppress `sit >= 5` when `stale=True` (`stale_agency_overflow_suppressed`); `build_amphoe_summaries` prefers fresh stations; `AlertProvider.refresh` evaluates/notifies ONLY on `WaterSource.network`; locked via `test_life_safety_high5.py` & `life_safety_high5_test.dart`.

## `LL-015` — CDN Raw-Byte Integrity, Anti-Rollback, FCM TTL & Heartbeat Ordering (`HIGH-2`, `HIGH-4`) · *2026-11-29 (Fixed 2026-12-01)*
- **Symptom/Cause:** Client checked metadata hash strings and cached before model/rollback validation; `latest.json`/`manifest.json` updated asynchronously; FCM omitted expiration TTL and lost partial-failure state; `OPS_HEARTBEAT_URL` fired before publish/push.
- **Fix & Guardrail:** Added `snapshot_sha256` (raw bytes) + `snapshot_path` pointer in `manifest.json`; pure-Dart FIPS 180-4 `sha256_util.dart` + `schema_version == 2` + parse + anti-rollback before disk cache; FCM `apns-expiration` + `android.ttl` (3600s) + `event_id` + partial-failure state persistence; moved `OPS_HEARTBEAT_URL` post-publish/push (`--skip-ok-heartbeat`/`--ping-heartbeat`); locked via `test_life_safety_high5.py` & `life_safety_high5_test.dart`.

## `LL-016` — `delta_hours` Time-to-Bank Units & Dam Staleness (`HIGH-3`) · *2026-11-29 (Fixed 2026-12-01)*
- **Symptom/Cause:** `time_to_bank_h` divided margin by raw `dH` without sample-interval scaling (`delta_hours`); `compute_dam_signal()` trusted aged dam readings.
- **Fix & Guardrail:** Scaled `dh_per_h = dh / delta_hours` (fail-closed `time_to_bank_h = None` if cadence unknown) and added `is_dam_stale()` (hourly > 12h / daily > 48h, empty timestamp fail-closed); locked via `test_life_safety_high5.py` & `life_safety_high5_test.dart`.

## `LL-017` — PEA Electrical Safety Copy & Historical Shelter Call-First Guard (`HIGH-5`) · *2026-11-29 (Fixed 2026-12-01)*
- **Symptom/Cause:** Lv 4 electrical cutoff copy lacked dry-hands/dry-floor safety condition; unconfirmed historical shelters still offered direct map navigation without confirmation.
- **Fix & Guardrail:** Updated Lv 4 copy across Push/UI/`guide_screen.dart` in 4 languages per PEA (`กฟภ. 1129`, dry hands/floor only, never touch electrical gear while wet/standing in water); promoted Call-first CTA + confirmation dialog for `isHistoricalUnconfirmed` shelters; locked via `test_life_safety_high5.py` & `life_safety_high5_test.dart`. *(Audit provenance: [`qa/archive-audit-history.md`](qa/archive-audit-history.md#2026-11-29--product-readiness--life-safety-audit-high-15))*

## `LL-018` — Unbounded `history/` Snapshot Growth & Legacy UGC View on Shared Supabase #2 · *2026-12-01 · Shared Supabase*
- **Symptom/Cause:** Uploading ~337 KB snapshots every 10 min (+48.5 MB/day) without pruning risked filling 1 GB Free Tier in ~2 weeks; leftover `public.public_community_reports` view triggered Supabase Security Advisor `SECURITY DEFINER` ERROR blocking EV in 1 Beta QA.
- **Fix & Guardrail:** Added `prune_snapshot_history(HISTORY_RETENTION_COUNT=72)` (~24 MB max, `SAFE_HISTORY_SNAPSHOT_RE`, current-snapshot protection, non-fatal `PRUNE_WARNING`) + idempotent `0002_drop_legacy_ugc_view.sql` (0 Advisor ERRORS); locked via 14 tests in `test_publish_supabase.py`.

## `LL-019` — `CachingTileProvider` 1×1 PNG Cache Poisoning & `_AmphoeStatusCard` Overflow · *2026-12-01 · Basemap / UI*
- **Symptom/Cause:** Returning a 1×1 transparent PNG on tile failure caused Flutter's `ImageCache` to cache blank tiles permanently; unconstrained village row overflowed at `375×812 @ 1.35×`.
- **Fix & Guardrail:** Throw `TileLoadException` in prod + `EvictErrorTileStrategy.notVisibleRespectMargin` + `User-Agent: YalaFloodAlert/1.0 (net.yala.floodapp)` + atomic `flush: true` + `Expanded(child: Wrap(...))`; locked via 12 tests in `test/map_branding_pin_test.dart`.

## `LL-020` — CARTO `HTTP 200 API KEY REQUIRED` Watermark & `CameraConstraint.contain` Crash · *2026-12-01 · Basemap / Camera*
- **Symptom/Cause:** Live iOS Simulator QA caught `cartocdn.com` returning `HTTP 200` + 2 KB PNG watermark (bypassing HTTP & magic-byte checks, poisoning `yala_map_tiles_v1`), and `CameraConstraint.contain` crashing when dynamic banners changed map height.
- **Fix & Guardrail:** Switched primary basemap to **OpenStreetMap** (`tile.openstreetmap.org`) with GPU `ColorFiltered` Dark Mode + cache migration `yala_map_tiles_v2` (auto-purging `v1`), changed to `CameraConstraint.containCenter`, enforced OSM-only URL in tests (`map_branding_pin_test.dart`, `p0_p2_upgrade_test.dart`), and always run live iOS Simulator QA before release.

## `LL-021` — Blank Rain Forecast (Open-Meteo 429/Timeout) & 65 Out-of-Tambon Villages · *2026-12-02 · Pipeline / Geo*
- **Symptom/Cause:** 144 Open-Meteo calls/day without cache/carry-forward intermittently blanked rain charts; 65 out-of-tambon DOPA village points dropped 5 Voronoi zones (`444/449`) and 3 amphoe pins sat outside seat tambons.
- **Fix & Guardrail:** Added 30m Open-Meteo reuse cache (`--force-weather`) + bounded carry-forward (`<=6h` Open-Meteo trimming past hours, `<=3h` ThaiWater rain, `is_cached_fallback`, keeping `degraded_sources` & Primary Fail-Closed); verified Provincial Hall + 8/8 District Offices, projected 65 villages inside own tambon (`449/449`), rebuilt exact concave-safe curved Voronoi (`max_area_err=0.000298%`, `0` self-intersections/crossings), synced `mobile/app/assets/geo/`; locked via 6 tests in `test_pipeline.py`.

## `LL-022` — Phase A+B QA & User Tester Catches (`yalaflood://stations`, Marker Occlusion, DEM Close, Tap Order, Copy) · *2026-12-02 · Deep Links / Map UX*
- **Symptom/Cause:** `yalaflood://stations` was missing in `DeepLinkService.parse()`; full `138×60` station pills occluded Provincial Hall & 3 amphoe labels at province zoom; bottom-left DEM legend chip had no close tap; map tap dismissed `_selectedCode` AND drilled down in one tap; Thai `onboarding_banner_sub` (83 chars) clipped mid-word (`บ้านคุ...`).
- **Fix & Guardrail:** Registered `deepLinkHostStations = 'stations'` (`'/stations'`); added compact `28×28` `StationMarker(showLabel: false)` beneath `areaMarkers` at province view (full labels on amphoe drill-down); made `_ElevationLegendChip` tappable (`Key('dem_legend_close')`) with `×`; early-returned after dismissing `_selectedCode` on map tap; tightened `onboarding_banner_sub` to `'เลือกอำเภอของคุณเพื่อรับแจ้งเตือนและดูสถานะได้ทันที'`; locked via `test/phase_ab_ux_map_test.dart`.

## `LL-023` — `v1.0.4` Lazy GeoJSON Pin/Family Zone Regression, Hidden Onboarding & Fake-Async Isolate Deadlock · *2026-12-08 · Performance / UX / Testing*
- **Symptom/Cause:** (1) Deferring `yala_subdistricts.geojson`, `yala_dem_grid.json`, and `yala_villages.json` from cold-start `hydrate()` caused restored `_pinnedCoords` and expanded `FamilyWatchStrip` cards to evaluate with `elevationMsl == null` and fallback to `Zone A` (`LL-011` regression); (2) collapsing `FamilyWatchStrip` behind `_familyExpanded = false` hid the 15s onboarding prompt from first-time users (including `ms` Malay speakers); (3) calling `compute()` from lazy loaders triggered inside fake-async `testWidgets` deadlocked tests; (4) `_MyAreaStatusCard` clipped district names at `375pt @ 1.35×` and used a `28×28pt` voice button.
- **Fix & Guardrail:** Added non-blocking `_triggerLazyGeoForActiveRiskAndPins()` after `hydrate()`/`refresh()` and on `onToggleFamily` expand; auto-mounted `FamilyWatchStrip` whenever `!provider.onboardingDone && provider.savedPlaces.isEmpty`; routed `SnapshotService._runCompute` through `compute()` in prod and direct execution under `FLUTTER_TEST`; stacked `_MyAreaStatusCard` eyebrow above `focus.label` (`maxLines: 2`) with `>=44×44pt` voice button + drill-down loading indicator; locked via `test/v1_0_4_batch123_test.dart`.

## `LL-024` — `web/guide.html` Missed `HIGH-5` PEA Electrical Safety Wording & `DEC-029` Duplicate ID · *2026-12-08 · Life-Safety Web / Docs*
- **Symptom/Cause:** Consistency audit found `web/guide.html` (Lv 4 & Phase 2 bullets) still carried pre-`HIGH-5` wording ("ตัดกระแสไฟฟ้าชั้นล่างหากน้ำเข้า" / "ก่อนน้ำท่วมถึงปลั๊กไฟ") without the PEA dry-hands/dry-floor rule or PEA `1129` reference because `LL-017` regression tests only covered backend Push and Flutter app copy; `docs/decisions.md` also had duplicate `DEC-029` IDs and `docs/launch/app-store-metadata.md` still cited `1.0.3` / 5 tabs.
- **Fix & Guardrail:** Updated `web/guide.html` (emergency banner, Lv 4, Phase 2, and References) to match `guide_screen.dart` & PEA `1129` rule, deduplicated `DEC-029`/`DEC-030`, synced `app-store-metadata.md` to `1.0.4` / 4 tabs, and added the Single Source of Truth Release & Build Status table in `docs/tasks.md` marking `1.0.4 (15)` (`3b9ff37`) `HOLD`. Any future life-safety copy update MUST verify `web/guide.html` alongside Flutter/backend and verify the deployed GitHub Pages URL after deploy.

## `LL-025` — Supabase Storage Transient HTTP 520 Failing `yala-flood-data-pipeline` Without Retry · *2026-12-20 · Backend / CDN Publish*
- **Symptom/Cause:** 4 GitHub Actions cron runs (`#503`, `#582`, `#1667`, `#1764`) failed in 0.3–1.4s with `PUBLISH_FAIL_CLOSED: Supabase upload failed (520)` on `history/snapshot-*.json` or `latest.json` because `_upload_object()` in `backend/publish_supabase.py` called `requests.post()` once with zero retry logic against transient Cloudflare `520`–`524` / `5xx` / `429` or network errors.
- **Fix & Guardrail:** Added bounded exponential backoff retry (`UPLOAD_MAX_RETRIES = 4`, sleeps `1s, 2s, 4s`, capped at `8s`, honoring numeric `Retry-After` when present) to `_upload_object()` for HTTP `429`, `500 <= status < 600`, and `requests.RequestException`, while failing fast (1 attempt) on non-retryable `4xx` (`400/401/403/404/409/422`) and preserving strict Fail-Closed (`P.ValidationError` on exhaustion so `manifest.json` is never uploaded after a failed `history/` or `latest.json` upload) and `x-upsert: true`; locked via 6 regression tests in `backend/tests/test_publish_supabase.py`.
