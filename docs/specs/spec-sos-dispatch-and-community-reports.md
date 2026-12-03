# [RETIRED BY DEC-020] Spec: Option C — Smart SOS Dispatch & Tier C Community Reports (`1.0.0+7`)

- **Decision Ref:** `DEC-019` (Gate 2 Approved 2026-11-24 · QA v6 `PASS`) · **Retired:** `DEC-020` (2026-11-26) & `DEC-025` (2026-12-01) to achieve **0% UGC / `Data Not Collected`**
- **Scope:** Yala Province (`province_code="95"`, `lat 5.5–7.2`, `lon 100.5–101.9`)

## Summary of Historical Design (Preserved for Audit Trail)
1. **Smart SOS Dispatch (Zero-Server PII):** Built localized emergency messages (type, GPS ±accuracy, Google Maps link, offline amphoe/tambon/DEM MSL vs river level, ICT timestamp) for `%20`-encoded iOS SMS (`sms:?body=`), LINE Share, 1-tap copy + `@1784DDPM`/`@yalacity`, and direct calls (`1784`/`073-203559`/`1669`) with local-only history.
2. **Tier C Community Reports (Anonymous Supabase RPC):** Connected to `submit_community_report` & `public_community_reports` (1 report / `device_hash` / 60m, ~110m 3-decimal coord rounding, SHA-256 salted `device_hash`, 90-day `expires_at` purge, `trust_score >= 3` pipeline feed).
3. **Retirement (`DEC-020` & `DEC-025`):** Removed all SOS messaging/UGC UI & dead Dart files (`sos_request.dart`, `sos_dispatch_service.dart`, `community_report_service.dart`), set `PrivacyInfo.xcprivacy` = `Data Not Collected`, dropped `public.public_community_reports` view and revoked anon `submit_community_report` execute via `supabase/migrations/0002_drop_legacy_ugc_view.sql` while keeping PDPA key cleanup for upgrades.
