# Spec: Yala Flood Alert `v1.0.4` — Performance, Localized Anti-Fatigue Push & Simplicity UX Overhaul (Batch 1–3)

- **Status:** Gate 1 Approved by Founder (`2026-12-08`, following public App Store release of `1.0.3 (14)`)
- **Tier:** **Tier L** (touches Life-Safety FCM push cooldown/localization + core UX navigation)
- **Guardrails Preserved:** `formula_version = 5` unchanged · 100% Free / 0% UGC / `Data Not Collected` · Yala-only (`province_code = "95"`, 8 amphoes / 58 tambons / 449 villages) · 4 languages (`th`, `en`, `zh`, `ms`) · Shared Supabase Project #2 (never touch EV in 1 / never run `supabase db reset`).

---

## Batch 1: Performance, Shared Supabase Egress & >2h Stale-Data Safety Banner

1. **Manifest Hash Short-Circuit (`snapshot_service.dart`):**
   - After fetching `manifest.json` (~1.3 KB) and verifying `schema_version == 2`, compare `content_hash` (and `snapshot_sha256` if cached) against the local valid cached snapshot.
   - If identical, **skip downloading the ~329 KB snapshot JSON** and return the verified cached snapshot immediately (saving ~70–80% cellular data & Shared Supabase 5 GB/mo egress).
   - Offload `sha256Hex` + `utf8.decode` + `jsonDecode` of remote snapshot bytes to a background isolate via `compute(...)`.
   - Combine `loadYalaBoundaries()` and `loadProvinceOffice()` into a single asset read (`loadYalaAmphoesAndOffice()`) to avoid reading `yala_amphoes.geojson` twice on startup.
2. **Lazy GeoJSON Loading (`alert_provider.dart`):**
   - Cold-start `hydrate()` loads only `yala_amphoes.geojson` + `provinceOffice` (53 KB instead of ~857 KB).
   - Subdistricts (`125 KB`), villages (`186 KB`), village zones (`294 KB`), elevation zones (`179 KB`), and DEM grid (`20 KB`) load lazily on first drill-down, DEM toggle, pin-drop, or `AmphoeDetailScreen` open, with in-flight future deduplication.
3. **>2h Stale-Data Safety Banner (`home_screen.dart`, `alerts_screen.dart`, `app_strings.dart`):**
   - Whenever the active snapshot's `generatedAt` is older than **2 hours** (120 minutes), display a prominent, high-contrast amber/red banner in all 4 languages (`th`, `en`, `zh`, `ms`): e.g. *"ข้อมูลเก่ากว่า X ชม. — โปรดติดตามประกาศ ปภ.ยะลา (1784 / 073-203559) ประกอบ"*.
   - Must pass WCAG AA in Light & Dark Mode and `375×812 @ 1.35×` text scale with 0 overflow.

---

## Batch 2: Localized Push (`th`/`ms`/`en`/`zh`) & Anti-Fatigue Cooldown

1. **Backward-Compatible Localized FCM Topics (`backend/notify_fcm.py` & `notification_service.dart`):**
   - **100% backward-compatible with `1.0.3`:** Thai (`th`) continues using existing base topics (`yala_flood_all`, `yala_flood_<slug>`).
   - Non-Thai languages (`ms`, `en`, `zh`) use suffixed ASCII topics (`yala_flood_all_<lang>`, `yala_flood_<slug>_<lang>`).
   - `NotificationService.topicForAmphoe(amphoeTh, languageCode: ...)` and `topicsForAmphoes(..., languageCode: ...)` sync automatically when the user changes language in Onboarding or Settings (`AlertProvider.setLanguage()`).
   - `notify_fcm.py` builds formal, concise, citizen-friendly localized payloads for `th`, `ms`, `en`, `zh` (zero formula jargon; preserves `LL-017` PEA dry-hands electrical safety copy for Lv 4 in all 4 languages).
2. **Severity-Aware Anti-Fatigue Cooldown (`backend/notify_fcm.py`):**
   - **Escalation (`level > prev_level`):** ALWAYS fires immediately (0 delay).
   - **Same-level cooldown:**
     - `Lv 2–3`: `COOLDOWN_SECONDS_LOW = 3 * 3600` (3 hours) — prevents alert fatigue so citizens do not mute notifications before a crisis.
     - `Lv 4–5`: `COOLDOWN_SECONDS_HIGH = 30 * 60` (30 minutes) — preserves life-safety urgency.
   - **Hysteresis (`HYSTERESIS_SECONDS = 3 * 3600`):** Lower levels within 3 hours do not re-alert; after 3 hours the event window resets cleanly.
   - Preserve `FCM_TTL_SECONDS = 3600`, `apns-expiration`, `event_id`, fail-closed hash verification, and partial-failure state persistence.

---

## Batch 3: Simplicity UX Overhaul (4-Tab + Calm Map) & Offline/Network Resilience

1. **4-Tab Navigation (`app_shell.dart`, `alerts_screen.dart`, `deep_link_service.dart`, `main.dart`):**
   - Merge `สถานีน้ำ` (`StationsScreen`) into `สถานการณ์` (`AlertsScreen`) via a top `SegmentedButton` (`สถานการณ์อำเภอ` | `สถานีน้ำ 14 แห่ง`), reducing bottom navigation from 5 tabs to **4 clear tabs**: `แผนที่ · สถานการณ์ · ฉุกเฉิน · ตั้งค่า`.
   - Preserve `yalaflood://stations` deep link (switches to Tab 2 `สถานการณ์` with `Stations` segment selected).
   - Optimize `AppShell` with `context.select` to avoid full-shell rebuilds on unrelated `AlertProvider` notifications.
2. **Home Map Chrome Diet (`home_screen.dart`):**
   - Consolidate top map clutter into a single calm **"สถานะพื้นที่ฉัน" (My Area Status)** summary card showing the user's selected amphoe (or provincial max), color risk badge, 1-line citizen action, and compact expandable chips for Bang Lang Dam & Family Watchlist — answering *"Is my area safe?"* in 2 seconds.
   - Keep `CriticalAlertStrip` / >2h Stale Banner unobstructed, plus existing GPS/Pin, DEM toggle (off by default), 449/449 village drill-down, Share, and Voice Briefing.
3. **Offline Vector Map Resilience & Anti-Thundering-Herd (`caching_tile_provider.dart`, `home_screen.dart`, `alert_provider.dart`):**
   - Keep `tile.openstreetmap.org` as primary tile source (`LL-020`).
   - Add polite **HTTP 429 rate-limit backoff** in `CachingTileProvider` so congested flood traffic never hammers OSM servers.
   - Render a clean, legible **offline vector map fallback** (neutral canvas + Yala 8-amphoe curved GeoJSON polygons + Provincial Hall + 8 District Offices + 14 stations) so the map remains 100% usable even with zero tile connectivity.
   - Add jittered backoff / rate-limit guard in `AlertProvider.refresh()` before falling back from CDN timeout to direct ThaiWater API.

---

## Acceptance Criteria & Verification

- **Backend:** `pytest -q backend/tests` (100% pass, including new tests for localized `ms/en/zh/th` FCM topics & severity-aware cooldown), `publish_supabase.py --dry-run`, `notify_fcm.py --dry-run`.
- **Flutter:** `flutter analyze` (0 issues), `flutter test` (100% pass, including new unit/widget tests for hash short-circuit, lazy GeoJSON, >2h stale banner in 4 languages, 4-tab shell + `yalaflood://stations`, calm My Area card, 429 backoff, and `375×812 @ 1.35×` Light & Dark).
- **Independent QA (`makubex-qa`) `GO` + Human-Like User Tester (`makubex-user-tester`) `PASS`** before Gate 3 / TestFlight build `1.0.4 (15)`.
