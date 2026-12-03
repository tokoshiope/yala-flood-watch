# Spec: `v1.0.1+8` — Apple Guideline 2.1 Compliance & 6-Point UX/Telemetry Upgrade (`DEC-020`)

- **Date:** 2026-11-26 · **Status:** **Implemented, QA v7 `PASS`, App Store `1.0.1` Approved**
- **Scope:** Yala Province (`province_code="95"`, 8 amphoes, 58 subdistricts, 449 villages) · 100% Free · **0% UGC · 0% Server PII · `Data Not Collected`**

## Deliverables & Verification Criteria (All Passed)
1. **App Icon Option 2:** Full-bleed `1024×1024` No-Alpha RGB PNG (15 iOS AppIcon sizes, `design/app-icon-1024.png`, `web/icon-512.png`).
2. **Emergency Contacts Only (0% UGC / `Data Not Collected`):** Removed all SOS messaging & Community Report forms; retained Life-Safety Disclaimer + verified Phone/LINE/Facebook channels; aligned `Info.plist`, `PrivacyInfo.xcprivacy` (`NSPrivacyCollectedDataTypes = []`), `web/privacy.html`, and `docs/launch/app-store-metadata.md` (6-item Apple Guideline 2.1 notes).
3. **iOS Weather-Style Hourly Rain Bar Chart:** Horizontally scrollable 24h vertical columns with Y-axis mm grid, probability badges, WCAG AA Light/Dark contrast, and 375pt/1.35× safety.
4. **Hero Remaining-to-Bank + 7-Day Interactive History + 10-Min Cron:** Hero `remainingToBank` metric, verified sensor cadences (`สสน.`/`พพภ` 10m, `กฟผ.`/`ชป.` 60m), GitHub Actions cron upgraded `*/15` → **`*/10`** (`max-age=120s`), compact offline `history_7d` + live `waterlevel_graph` (`24h`/`3d`/`7d` interactive chart).
5. **Village/Subdistrict Clarity:** Surfaced `watch_areas` across amphoe cards, alerts, and station detail screens.
6. **Shelter Call Button with Phone Number:** Direct formatted numbers (`กดโทร 073-212345`, `กดโทร 073-203559`) across 4 languages with `FittedBox`.
- **Verified Gate 3 Metrics:** `pytest 51/51`, Live pipeline `degraded=0` (14/14 7d history), `flutter analyze 0 issues`, `flutter test 84/84`, `plutil -lint OK`, 15/15 RGB No-Alpha icons, QA v7 **`PASS`**.
