# Spec: P0–P2 Startup Production & User-Impact Overhaul (`v1.0.1 Build 11` / `DEC-023`)

- **Date:** 2026-11-27 · **Status:** **Implemented & QA v10 `PASS`** (Uploaded TestFlight `1.0.1 Build 11`; basemap later migrated from CARTO → OpenStreetMap in `DEC-027` / `LL-020`)
- **Scope:** Yala Province (`province_code=95`), 100% Free, 0% UGC, `Data Not Collected`, `formula_version = 5` unchanged

---

## Deliverables Implemented

### P0 — Reliability, Compliance & Ops
1. **CDN-First Mobile Architecture (`Station.fromSnapshotJson`, `AlertProvider.refresh`):** Hydrate both 5-source amphoe forecasts and all 14 stations primarily from verified Supabase CDN `latest.json` + `manifest.json` (eliminating thundering herd against ThaiWater); fallback to Direct API only if unconfigured/unreachable/stale (`> 45 min`); never show blank error when cache/bundled snapshot exists.
2. **Offline-Caching Basemap (`AppConfig`, `CachingTileProvider`):** Replaced undocumented `mt1.google.com` scraping with 500-tile disk-cached `CachingTileProvider` (magic-byte validation, atomic writes, async eviction, `C617.1` in `PrivacyInfo.xcprivacy`, wiped by PDPA delete). *(Note: CARTO tiles were subsequently replaced by OpenStreetMap + GPU Dark Mode in `DEC-027` after `HTTP 200 API KEY REQUIRED`, `LL-020`.)*
3. **Push Tap Navigation & Multi-Topic Family Sync (`NotificationService`, `main.dart`, `AppShell`):** Wired `onMessageOpenedApp` / `getInitialMessage()` / `_onNotificationTapped` to `/alerts` or `/station`; multi-topic FCM across up to 5 watched family amphoes; clear Local vs Server Push explanation in `SettingsScreen`.
4. **Backend Ops Resilience (`pipeline.py`, `notify_fcm.py`, `data-pipeline.yml`):** HTTPS-only `OPS_HEARTBEAT_URL` & `OPS_ALERT_WEBHOOK_URL`, durable `state/fcm_state.json` on Supabase Storage, and compact `history_7d.json`.

### P1 — High-Impact UX & Performance
5. **15-Second Onboarding (`OnboardingSheet`):** Skippable 2-step flow (Language → Home Amphoe) creating `"บ้านของฉัน"` and subscribing its FCM topic.
6. **Home & Family Watchlist (`SavedPlace`, `FamilyWatchStrip`):** Up to 5 local-only saved places with Lv 1–5 badge, Lead Time, Zone A/B/C, 1-tap Fly-To, Voice Briefing, Share Card, and confirmation dialog on delete.
7. **Dynamic OTA Shelters (`Shelter.fromJson`):** Hydrate from `snapshot.shelters` (fallback offline `kYalaShelters`) sorted nearest-first.
8. **1-Tap Share Status Card (`ShareStatusSheet`):** Localized 4-language summary for LINE Share (`#00883A` WCAG AA) & Clipboard Copy (0% UGC/PII).
9. **Performance:** Isolate `compute()` for GeoJSON (~890 KB across 6 files), file-backed snapshot cache (moving 329 KB off `NSUserDefaults`), and memoized `HomeScreen` polygons.

### P2 — Accessibility & Validation
10. **100% Offline Voice Briefing (`VoiceBriefingService` + iOS `AVSpeechSynthesizer`):** Zero-dependency `MethodChannel` (`net.yala.floodapp/speech`) reading calm guidance in `th-TH`, `ms-MY`, `en-US`, `zh-CN`.
11. **Historical Flood Backtest Harness (`backend/backtest_yala_2567_2568.py`):** Deterministic Nov 2567/2568 replay (`POD=1.00 / FAR=0.00 / CSI=1.00` — [`../qa/backtest-yala-2567-2568.md`](../qa/backtest-yala-2567-2568.md)).

### Deferred (External Accounts / Gate 3)
- Apple Critical Alerts Entitlement · Android Google Play Release (deferred by Founder) · External Production Scheduler (Cloudflare Workers / Cloud Run).
