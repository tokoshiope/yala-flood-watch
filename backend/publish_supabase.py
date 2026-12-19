#!/usr/bin/env python3
"""Yala Flood Watch — Atomic Immutable Supabase Storage CDN Publisher (Phase 2).

Upload order (fail-closed, zero torn reads):
  1. Verify local latest.json SHA-256 matches manifest.json content_hash.
  2. Upload immutable history/snapshot-<ts>-<hash>.json  (Cache-Control: max-age=31536000, immutable)
  3. Upload latest.json                                  (Cache-Control: max-age=120)
  4. Upload manifest.json LAST                           (Cache-Control: max-age=60)
  5. Best-effort prune old history/ snapshots (default keep 72 = 12h at 10-min cadence).

Usage:
  python backend/publish_supabase.py --snapshot-dir backend/output --dry-run
  SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... python backend/publish_supabase.py --snapshot-dir backend/output
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import re
import sys
import time
import urllib.parse
from pathlib import Path

import requests

BASE_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(BASE_DIR))
import pipeline as P  # noqa: E402

HISTORY_PREFIX = "history"
HISTORY_RETENTION_COUNT = 72  # 12 hours of 10-min snapshots (~24 MB max on Shared Supabase)
STORAGE_LIST_PAGE_SIZE = 100
STORAGE_REMOVE_BATCH_SIZE = 1000
UPLOAD_MAX_RETRIES = 4
UPLOAD_BACKOFF_CAP_SECONDS = 8.0

SAFE_BUCKET_RE = re.compile(r"^[a-z0-9][a-z0-9_-]{1,62}$")
SAFE_HISTORY_SNAPSHOT_RE = re.compile(r"^snapshot-\d{8}-\d{6}-[a-f0-9]{8,64}\.json$")


def verify_snapshot_bundle(snapshot_dir: Path) -> tuple[dict, Path, Path, Path]:
    manifest_path = snapshot_dir / "manifest.json"
    latest_path = snapshot_dir / "latest.json"
    if not manifest_path.exists() or not latest_path.exists():
        raise P.ValidationError(f"Missing manifest.json or latest.json in {snapshot_dir}")

    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    latest = json.loads(latest_path.read_text(encoding="utf-8"))

    expected_hash = manifest.get("content_hash")
    actual_hash = P.content_hash(latest)
    if not expected_hash or actual_hash != expected_hash:
        raise P.ValidationError(
            f"SHA-256 mismatch (fail-closed): manifest={expected_hash!r} actual={actual_hash!r}"
        )

    snap_name = manifest.get("snapshot")
    snap_path = snapshot_dir / snap_name if snap_name else latest_path
    if not snap_path.exists():
        snap_path = latest_path

    expected_raw_sha256 = manifest.get("snapshot_sha256")
    if expected_raw_sha256:
        actual_raw_sha256 = hashlib.sha256(snap_path.read_bytes()).hexdigest()
        if actual_raw_sha256 != expected_raw_sha256:
            raise P.ValidationError(
                f"Raw snapshot SHA-256 mismatch (fail-closed): manifest={expected_raw_sha256!r} actual={actual_raw_sha256!r}"
            )

    if latest.get("province", {}).get("code") != "95":
        raise P.ValidationError("Snapshot province_code != 95 (Yala-only guardrail)")
    if len(latest.get("amphoes", [])) != 8:
        raise P.ValidationError("Snapshot must cover all 8 amphoes of Yala")

    return manifest, snap_path, latest_path, manifest_path


def _is_retryable_status(status_code: int) -> bool:
    """Retry on HTTP 429 and 5xx (including Cloudflare 520-524); fail fast on other 4xx."""
    return status_code == 429 or 500 <= status_code < 600


def _retry_delay_seconds(attempt: int, retry_after: str | None = None) -> float:
    """Exponential backoff (1s, 2s, 4s, capped at 8s), honoring numeric Retry-After when present."""
    if retry_after is not None:
        try:
            parsed = float(str(retry_after).strip())
            if math.isfinite(parsed) and parsed >= 0:
                return min(parsed, UPLOAD_BACKOFF_CAP_SECONDS)
        except (TypeError, ValueError):
            pass
    return min(float(2 ** (attempt - 1)), UPLOAD_BACKOFF_CAP_SECONDS)


def _upload_object(
    supabase_url: str,
    service_key: str,
    bucket: str,
    object_path: str,
    file_path: Path,
    cache_control: str,
    max_retries: int = UPLOAD_MAX_RETRIES,
) -> None:
    url = f"{supabase_url.rstrip('/')}/storage/v1/object/{bucket}/{object_path.lstrip('/')}"
    headers = {
        "Authorization": f"Bearer {service_key}",
        "apikey": service_key,
        "Content-Type": "application/json; charset=utf-8",
        "Cache-Control": cache_control,
        "x-upsert": "true",
    }
    payload = file_path.read_bytes()
    attempts = max(1, int(max_retries))

    for attempt in range(1, attempts + 1):
        try:
            resp = requests.post(url, headers=headers, data=payload, timeout=20)
        except requests.RequestException as exc:
            if attempt < attempts:
                time.sleep(_retry_delay_seconds(attempt))
                continue
            raise P.ValidationError(
                f"Supabase upload failed (network error) for {object_path}: {exc}"
            ) from exc

        if resp.status_code in (200, 201):
            return

        if _is_retryable_status(resp.status_code) and attempt < attempts:
            resp_headers = getattr(resp, "headers", None) or {}
            retry_after = resp_headers.get("Retry-After")
            if retry_after is None:
                retry_after = resp_headers.get("retry-after")
            time.sleep(_retry_delay_seconds(attempt, retry_after))
            continue

        raise P.ValidationError(
            f"Supabase upload failed ({resp.status_code}) for {object_path}: {resp.text[:200]}"
        )


def _purge_expired_reports(supabase_url: str, service_key: str) -> int | None:
    """Invoke PDPA 90-day retention RPC `purge_expired_reports` (best-effort, non-fatal)."""
    base = supabase_url.strip().rstrip("/")
    if not base.startswith("https://"):
        return None
    url = f"{base}/rest/v1/rpc/purge_expired_reports"
    headers = {
        "Authorization": f"Bearer {service_key}",
        "apikey": service_key,
        "Content-Type": "application/json",
    }
    try:
        resp = requests.post(url, headers=headers, json={}, timeout=10)
        if resp.status_code == 200:
            val = resp.json()
            return int(val) if isinstance(val, int) and not isinstance(val, bool) else 0
    except Exception:
        return None
    return None


def _validate_history_snapshot_name(name: str) -> str:
    """Validate a single object name listed under `history/` and return its safe `history/<name>` path."""
    if not isinstance(name, str) or not name:
        raise ValueError(f"Invalid empty history object name: {name!r}")
    if ".." in name or "/" in name or "\\" in name:
        raise ValueError(f"Unsafe path segment in history object name: {name!r}")
    if not SAFE_HISTORY_SNAPSHOT_RE.fullmatch(name):
        raise ValueError(f"Non-snapshot object under {HISTORY_PREFIX}/: {name!r}")
    object_path = f"{HISTORY_PREFIX}/{name}"
    if not object_path.startswith(f"{HISTORY_PREFIX}/") or object_path.count("/") != 1:
        raise ValueError(f"Object escaped {HISTORY_PREFIX}/ prefix: {object_path!r}")
    return object_path


def _list_history_objects(
    supabase_url: str,
    service_key: str,
    bucket: str,
) -> list[dict]:
    """List objects under `history/` via Supabase Storage API with pagination."""
    base = supabase_url.strip().rstrip("/")
    if not base.startswith("https://"):
        raise ValueError("SUPABASE_URL must use https://")
    if not SAFE_BUCKET_RE.fullmatch(bucket):
        raise ValueError(f"Invalid Supabase bucket name: {bucket!r}")

    quoted_bucket = urllib.parse.quote(bucket, safe="")
    url = f"{base}/storage/v1/object/list/{quoted_bucket}"
    headers = {
        "Authorization": f"Bearer {service_key}",
        "apikey": service_key,
        "Content-Type": "application/json",
    }

    items: list[dict] = []
    offset = 0
    while True:
        payload = {
            "prefix": HISTORY_PREFIX,
            "limit": STORAGE_LIST_PAGE_SIZE,
            "offset": offset,
            "sortBy": {"column": "name", "order": "asc"},
        }
        resp = requests.post(url, headers=headers, json=payload, timeout=20)
        if resp.status_code != 200:
            raise RuntimeError(
                f"Supabase Storage list failed ({resp.status_code}) for {bucket}/{HISTORY_PREFIX}: {resp.text[:200]}"
            )
        page = resp.json()
        if not isinstance(page, list) or any(not isinstance(row, dict) for row in page):
            raise ValueError(f"Unexpected Storage listing response for {bucket}/{HISTORY_PREFIX}")
        items.extend(page)
        if len(page) < STORAGE_LIST_PAGE_SIZE:
            return items
        offset += STORAGE_LIST_PAGE_SIZE


def prune_snapshot_history(
    supabase_url: str,
    service_key: str,
    bucket: str,
    current_snapshot_name: str,
    keep_count: int = HISTORY_RETENTION_COUNT,
    dry_run: bool = False,
) -> dict:
    """Keep the newest `keep_count` snapshots under `history/` and batch-delete older ones.

    Safety invariants:
      - NEVER deletes `history/{current_snapshot_name}` (even if sort order differs).
      - NEVER touches any path outside `history/` (never deletes `latest.json`, `manifest.json`, etc.).
      - Strictly validates every object name before issuing any DELETE request.
    """
    base = supabase_url.strip().rstrip("/")
    if not base.startswith("https://"):
        raise ValueError("SUPABASE_URL must use https://")
    if not service_key.strip():
        raise ValueError("SUPABASE_SERVICE_ROLE_KEY is required")
    if not SAFE_BUCKET_RE.fullmatch(bucket):
        raise ValueError(f"Invalid Supabase bucket name: {bucket!r}")
    if not isinstance(keep_count, int) or isinstance(keep_count, bool) or keep_count < 1:
        raise ValueError(f"keep_count must be a positive integer >= 1, got {keep_count!r}")
    if (
        not isinstance(current_snapshot_name, str)
        or not current_snapshot_name
        or ".." in current_snapshot_name
        or "/" in current_snapshot_name
        or "\\" in current_snapshot_name
    ):
        raise ValueError(f"Unsafe current_snapshot_name: {current_snapshot_name!r}")

    listed = _list_history_objects(base, service_key, bucket)
    snapshot_names: list[str] = []
    for item in listed:
        name = item.get("name")
        if name == ".emptyFolderPlaceholder":
            continue
        _validate_history_snapshot_name(name)
        snapshot_names.append(name)

    unique_names = sorted(set(snapshot_names), reverse=True)
    newest = unique_names[:keep_count]
    keep = set(newest)
    if current_snapshot_name in unique_names and current_snapshot_name not in keep:
        if newest:
            keep.remove(newest[-1])
        keep.add(current_snapshot_name)

    to_delete_names = sorted(n for n in unique_names if n not in keep and n != current_snapshot_name)
    delete_paths: list[str] = []
    for name in to_delete_names:
        obj_path = _validate_history_snapshot_name(name)
        if obj_path == f"{HISTORY_PREFIX}/{current_snapshot_name}":
            continue
        delete_paths.append(obj_path)

    if delete_paths and not dry_run:
        quoted_bucket = urllib.parse.quote(bucket, safe="")
        url = f"{base}/storage/v1/object/{quoted_bucket}"
        headers = {
            "Authorization": f"Bearer {service_key}",
            "apikey": service_key,
            "Content-Type": "application/json",
        }
        for offset in range(0, len(delete_paths), STORAGE_REMOVE_BATCH_SIZE):
            batch = delete_paths[offset : offset + STORAGE_REMOVE_BATCH_SIZE]
            resp = requests.delete(url, headers=headers, json={"prefixes": batch}, timeout=20)
            if resp.status_code not in (200, 201, 204):
                raise RuntimeError(
                    f"Supabase Storage delete failed ({resp.status_code}) for {bucket}: {resp.text[:200]}"
                )

    return {
        "bucket": bucket,
        "current_snapshot": current_snapshot_name,
        "keep_count": keep_count,
        "retained": sorted(f"{HISTORY_PREFIX}/{n}" for n in keep),
        "deleted": delete_paths,
        "dry_run": dry_run,
    }


def publish(
    snapshot_dir: Path,
    bucket: str = "snapshots",
    dry_run: bool = False,
    keep_history: int = HISTORY_RETENTION_COUNT,
) -> int:
    try:
        if not isinstance(keep_history, int) or isinstance(keep_history, bool) or keep_history < 1:
            raise P.ValidationError(f"keep_history must be a positive integer >= 1, got {keep_history!r}")
        if not SAFE_BUCKET_RE.fullmatch(bucket):
            raise P.ValidationError(f"Invalid Supabase bucket name: {bucket!r}")

        manifest, snap_path, latest_path, manifest_path = verify_snapshot_bundle(snapshot_dir)
        uploads = [
            (f"{HISTORY_PREFIX}/{snap_path.name}", snap_path, "public, max-age=31536000, immutable"),
            ("latest.json", latest_path, "public, max-age=120, stale-while-revalidate=300"),
            ("manifest.json", manifest_path, "public, max-age=60"),
        ]
        if dry_run:
            print(
                f"DRY_RUN_OK bucket={bucket} hash={manifest['content_hash'][:12]} "
                f"stations={manifest.get('count')} amphoes={manifest.get('amphoe_count')} "
                f"keep_history={keep_history} files={[u[0] for u in uploads]}"
            )
            return 0

        supabase_url = os.environ.get("SUPABASE_URL", "").strip()
        service_key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "").strip()
        if not supabase_url or not service_key:
            print("PUBLISH_SKIPPED: SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY not set", file=sys.stderr)
            return 1
        if not supabase_url.startswith("https://"):
            raise P.ValidationError("SUPABASE_URL must use https://")

        for obj_path, fpath, cc in uploads:
            _upload_object(supabase_url, service_key, bucket, obj_path, fpath, cc)

        prune_note = ""
        try:
            prune_report = prune_snapshot_history(
                supabase_url=supabase_url,
                service_key=service_key,
                bucket=bucket,
                current_snapshot_name=snap_path.name,
                keep_count=keep_history,
                dry_run=False,
            )
            prune_note = (
                f" pruned_history={len(prune_report['deleted'])}"
                f" retained_history={len(prune_report['retained'])}"
            )
        except Exception as prune_exc:
            prune_err_msg = (
                f"PRUNE_WARNING bucket={bucket} keep_history={keep_history} error={prune_exc}"
            )
            print(prune_err_msg, file=sys.stderr)
            P._send_ops_degraded_alert(summary=prune_err_msg)
            prune_note = " prune_warning=1"

        purged = _purge_expired_reports(supabase_url, service_key)
        purge_note = f" purged_expired_reports={purged}" if purged is not None else ""
        print(
            f"PUBLISHED_OK bucket={bucket} hash={manifest['content_hash'][:12]} "
            f"files={len(uploads)}{prune_note}{purge_note}"
        )
        return 0
    except Exception as e:
        print(f"PUBLISH_FAIL_CLOSED: {e}", file=sys.stderr)
        return 1


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Atomic Supabase Storage CDN Publisher")
    parser.add_argument("--snapshot-dir", default=str(BASE_DIR / "output"))
    parser.add_argument("--bucket", default="snapshots")
    parser.add_argument("--keep-history", type=int, default=HISTORY_RETENTION_COUNT)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv if argv is not None else sys.argv[1:])
    return publish(
        Path(args.snapshot_dir),
        bucket=args.bucket,
        dry_run=args.dry_run,
        keep_history=args.keep_history,
    )


if __name__ == "__main__":
    raise SystemExit(main())
