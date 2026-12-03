# Spec: Data Pipeline & Station Registry (Phase 1 Baseline · `P1-01`)

- **Date:** 2026-11-23 · **Status:** Gate 1+2 Approved & Implemented (later expanded to 5 sources & `formula_version = 5` in `DEC-011`, `DEC-022`, `DEC-026`)

## Scope & Acceptance Criteria (All Verified `[x]`)
- **Goal:** Fetch ThaiWater (`province_code=95`) → normalize → validate (**fail-closed**) → atomic snapshot JSON + SHA-256 `manifest.json`, backed by separate YAML registries (`stations`, `contacts`, `shelters`) at ฿0 cost on GitHub Actions.
- **AC-1:** Fetch ≥ 14 Yala stations with name/level/bank/situation/datetime.
- **AC-2 (Fail-Closed):** On API outage, empty payload, or all stations stale → `exit(1)` and NEVER overwrite valid snapshot.
- **AC-3:** Deterministic SHA-256 `content_hash` in `manifest.json` (later strengthened with raw-byte `snapshot_sha256` in `DEC-026`).
- **AC-4:** Retain stations with null `situation_level` or `bank = 0` with explicit flags (`situation=null`, `bank=null`).
- **AC-5:** Unit tests covering parse, validate pass/fail, stale, deterministic hash, registry merge, and edge cases (outage, corrupt JSON, 0 records, zero coords).
- **Files:** `backend/pipeline.py`, `backend/registry/*.yaml`, `backend/tests/`, `.github/workflows/data-pipeline.yml`.
