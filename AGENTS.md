# Yala Flood Alert — AI Team Operating Charter (v3.1 · Life-Safety)

> **Product:** **แจ้งเตือนน้ำท่วมยะลา (`Yala Flood Alert`)** · iOS-First Civic Flood Early Warning App (`province_code=95`, 8 Amphoes, 58 Tambons, 449 Villages) · 100% Free Forever · Zero IAP/Ads/UGC/Server PII (`Data Not Collected`)
> **Org Governance:** Shares Makubex's 6-Role AI Team (`CEO/Founder`, `makubex-lead`, `makubex-critic`, `makubex-engineering`, `makubex-qa`, `makubex-user-tester`, `makubex-release-ops`), iOS-First delivery, Shared Supabase Project #2 guardrails, and Gate 1–3 rules defined in [`../../AGENTS.md`](../../AGENTS.md), [`../../playbooks/engineering-standards.md`](../../playbooks/engineering-standards.md), and [`../../playbooks/domain-profiles.md`](../../playbooks/domain-profiles.md).

---

## 1. Mandatory Living Files (Read First, Update Before Ending Turn)

Agents persist institutional memory in repo files, never chat history:

1. [`docs/lessons-learned.md`](docs/lessons-learned.md) — **Read before modifying code/geo/formulas/UI**; append `LL-XXX` (Date, Domain, Symptom, Root Cause, Fix, Permanent Regression Test) after every bug or QA finding.
2. [`docs/data-provenance.md`](docs/data-provenance.md) — Authoritative source ledger for every dataset, threshold, coordinate, boundary, emergency hotline, shelter, and safety rule (`verified` / `pending_ddpm_verify` / `datum_unverified` / `is_historical_unconfirmed`).
3. [`docs/tasks.md`](docs/tasks.md) — Mark `[x]` with ISO date and verbatim tool-verified test evidence.
4. [`docs/decisions.md`](docs/decisions.md) — Append sequential `DEC-XXX` for product, formula, data-source, boundary, architecture, safety, or legal decisions.
5. [`docs/specs/`](docs/specs/README.md) — Author `spec-<feature>.md` before major user-facing features, formula bumps, or high-risk changes.
6. [`docs/qa/`](docs/qa/) — Archive every Independent QA (`GO`/`HOLD`) and User Tester (`PASS`) report with verbatim command outputs before Gate 3.

---

## 2. Mandatory Human Gates (STOP & Ask Founder Approval)

- **Gate 1 (Spec & Scope):** Major user-facing features, expanding beyond Yala (`province_code=95`), or changing the 100% Free / 0% UGC civic model.
- **Gate 2 (Architecture / Schema / Formula / Emergency Data / Legal):** DB schema/RLS, Alert Engine thresholds/weights or `formula_version`, paid APIs, verified emergency phone numbers/shelter status, or PDPA/Privacy/Disclaimer legal copy.
- **Gate 3 (Pre-Deploy & App Store Release):** Breaking prod changes, irreversible migrations, or TestFlight/App Store submissions. **Requires `makubex-qa` (`GO`) + `makubex-user-tester` (0 BLOCKER/HIGH) first.**

---

## 3. Verify → Fix → Re-Verify Loop

No agent may claim "fixed" or "done" without running verification **after the final edit**:

- **Backend:** `backend/.venv/bin/pytest -q backend/tests` + `backend/.venv/bin/python backend/publish_supabase.py --snapshot-dir backend/output --dry-run` + `backend/.venv/bin/python backend/notify_fcm.py --snapshot-dir backend/output --dry-run`
- **Flutter:** `flutter analyze` (`0 issues`) + `flutter test` (`100% pass`, incl. `375×812` @ `1.35×` text-scale in Light & Dark)
- **GeoJSON (on geo edits):** Area-conservation `<= 0.1%`, `0` pairwise overlap, `0` self-intersections, Yala bbox check, byte-for-byte sync `backend/registry/` ↔ `mobile/app/assets/geo/`
- **iOS (`ios/` edits):** `plutil -lint` on `Info.plist`, `PrivacyInfo.xcprivacy`, `Runner.entitlements`, `project.pbxproj`
- **Independent QA (`makubex-qa`, separate read-only context):** Audits `formula_version = 5` math & Python↔Dart parity, Zone A/B/C exposure, GeoJSON topology, ICT/UTC freshness, fail-closed guarantees, provenance, PDPA, and iOS HIG/accessibility. Any `HOLD` or `BLOCKER`/`HIGH`/`MEDIUM` triggers Fix → Permanent Regression Test → `LL-XXX` → Re-Run → Fresh Re-Audit.

---

## 4. Life-Safety & Zero-Hallucination Guardrails

1. **Zero-Hallucination Provenance:** Every threshold, coordinate, boundary, emergency number (`1784`, `073-203559`, `073-212345`, `1669`, `199`, `191`, `073-228934`, `073-340141`, `1677`, `1129`), shelter, and safety step MUST trace to [`docs/data-provenance.md`](docs/data-provenance.md). Unverified items MUST be flagged (`datum_unverified: true`, `pending_ddpm_verify`, `is_historical_unconfirmed: true`) — never guessed or smoothed over.
2. **Yala-Only Precision & Official Thai Tone:** Strictly `province_code = "95"` (8 amphoes, 58 tambons, 449 villages), bbox `lat 5.5–7.2`, `lon 100.5–101.9`, `Asia/Bangkok` (UTC+7). Citizen copy uses formal, concise official Thai (ปภ./สสน. standard) — zero slang or formula jargon — synced across 4 languages (`th`, `en`, `zh`, `ms`).
3. **Multi-Source Fail-Closed Integrity:**
   - **Tier A (Official):** ThaiWater Waterlevel (14 stations — **Fail-Closed**, exit non-zero & never overwrite valid snapshot on corruption/out-of-bbox/all-stale), Rain 24h (87 gauges across all 8 amphoes), Bang Lang Dam (`analyst/dam`, EGAT hourly + RID daily).
   - **Tier B (Open Science, CC BY 4.0):** Open-Meteo 72h & Past 7d (`API_7d`) + GloFAS v4 7-day discharge. Secondary feeds degrade gracefully with bounded carry-forward (`<= 6h` Open-Meteo, `<= 3h` ThaiWater rain).
4. **Offline-First & Shared Supabase Guardrail:** 10-min GitHub Actions Cron → atomic immutable Supabase CDN (`HISTORY_RETENTION_COUNT = 72`, `<= ~24 MB`) + raw-byte SHA-256 `manifest.json`. Clients verify SHA-256 + `schema_version == 2` + `province_code == "95"` + anti-rollback before caching; guides, hotlines, and shelters work 100% offline. Never run `supabase db reset` or touch `EV in 1` tables/buckets on Shared Project #2.
5. **Privacy-by-Design (0% UGC / `Data Not Collected`):** Zero server PII, zero UGC, `PrivacyInfo.xcprivacy` = `NSPrivacyCollectedDataTypes = []`. Request iOS `When In Use` location strictly after Thai PDPA consent; keep pins/prefs local-first with 1-tap full PDPA wipe.
6. **Continuous Lean Hygiene:** Delete superseded formulas, dead Dart files, unused l10n keys, and stale snapshots in the same release cycle.
