# Independent QA Audit — `apps/yala-flood` P0 Shared Supabase Hardening (`P0-1` + `P0-2`)

- **Date:** 2026-12-01
- **Auditor:** `makubex-qa` (Independent Read-Only Context)
- **Scope:** `P0-1` (`backend/publish_supabase.py` + `backend/tests/test_publish_supabase.py`), `P0-2` (`supabase/migrations/0002_drop_legacy_ugc_view.sql`), `DEC-025`, `LL-018`
- **Repo / Branch / Base Commit:** `apps/yala-flood` · `main` · `9191723`
- **Verdict:** **`GO`** *(for code, migration SQL, and local verification; live Supabase execution & post-deploy check remain pending)*

## Verification Evidence (Verbatim Local Test Outputs)
- `cd apps/yala-flood && backend/.venv/bin/pytest -q backend/tests` → **67 passed, 1 warning in 1.20s** (exit `0`)
- `cd apps/yala-flood && backend/.venv/bin/pytest -v backend/tests/test_publish_supabase.py` → **14 passed, 1 warning in 0.11s** (exit `0`)
- `cd apps/yala-flood && backend/.venv/bin/python backend/publish_supabase.py --snapshot-dir backend/output --dry-run` → `DRY_RUN_OK bucket=snapshots hash=1accf19148c7 stations=14 amphoes=8 keep_history=72 files=['history/snapshot-20261127-182750-1accf191.json', 'latest.json', 'manifest.json']` (exit `0`)
- Active reference scan (`mobile/` & `backend/`): **0 active runtime references** to `public_community_reports` or `submit_community_report`.

## Safety & Contract Checks
- Storage List & Delete API contract matches `apps/ev-in-1/pipeline/publish_supabase.py` 100%.
- `SAFE_HISTORY_SNAPSHOT_RE` matches `pipeline.py:1764-1765` exact output format.
- `prune_snapshot_history()` cannot touch `latest.json`, `manifest.json`, current snapshot, or `ev-snapshots`.
- `0002_drop_legacy_ugc_view.sql` is idempotent and leaves `public.community_reports`, `purge_expired_reports()`, and all `EV in 1` tables/buckets untouched.

## Findings
- **BLOCKER:** 0 · **HIGH:** 0 · **MEDIUM:** 0
- **LOW (Non-blocking):**
  1. `LOW-1`: `verify_snapshot_bundle()` fallback `snap_path = latest_path` could upload `history/latest.json` if invoked manually on an incomplete artifact directory (not triggered in normal CI; consider strict fail-closed in a future hardening pass).
  2. `LOW-2`: `_list_history_objects()` pagination loop has no `max_pages` cap (matches EV in 1 pattern; consider `max_pages = 500` in a future pass).
