"""Unit & regression tests for Supabase Storage snapshot history retention pruning."""
from __future__ import annotations

import json
import sys
from datetime import datetime
from pathlib import Path

import pytest
import requests

BACKEND_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND_DIR))

import pipeline as P  # noqa: E402
import publish_supabase as PUB  # noqa: E402


class _FakeResponse:
    def __init__(self, status_code: int, payload=None, text: str = "", headers: dict | None = None):
        self.status_code = status_code
        self._payload = payload
        self.text = text if text else (json.dumps(payload) if payload is not None else "")
        self.headers = headers or {}

    def json(self):
        return self._payload


def _snap_name(minute_idx: int, day: str = "20261201") -> str:
    hh = (minute_idx // 6) % 24
    mm = (minute_idx % 6) * 10
    return f"snapshot-{day}-{hh:02d}{mm:02d}00-{minute_idx:08x}.json"


def _make_valid_bundle(tmp_path: Path, snap_filename: str = "snapshot-20261201-120000-abcdef12.json") -> Path:
    fixed = datetime(2026, 12, 1, 12, 0, tzinfo=P.ICT)
    reg, amps, contacts, shelters = P.load_registry()
    rows = [
        {
            "waterlevel_datetime": fixed.strftime("%Y-%m-%d %H:%M:%S"),
            "waterlevel_msl": "11.50",
            "situation_level": 3,
            "station": {
                "tele_station_oldcode": "PAT002",
                "tele_station_name": {"th": "หน้าเขื่อนทดน้ำปัตตานี"},
                "tele_station_lat": 6.55,
                "tele_station_long": 101.28,
                "left_bank": 14.0,
                "right_bank": 14.0,
                "ground_level": 9.0,
            },
            "geocode": {"amphoe_name": {"th": "เมืองยะลา"}, "tumbon_name": {"th": "ตาเซะ"}},
            "agency": {"agency_shortname": {"th": "สสน."}},
        }
    ]
    st, _ = P.normalize(rows, reg, now=fixed)
    amp_sum = P.build_amphoe_summaries(amps, st, {}, {}, None)
    body = P.build_snapshot(st, contacts, shelters, amphoes=amp_sum)
    digest = P.content_hash(body)
    payload = {**body, "generated_at": fixed.isoformat(), "content_hash": digest}
    raw = json.dumps(payload, ensure_ascii=False)
    (tmp_path / "latest.json").write_text(raw, encoding="utf-8")
    (tmp_path / snap_filename).write_text(raw, encoding="utf-8")
    (tmp_path / "manifest.json").write_text(
        json.dumps(
            {
                "content_hash": digest,
                "snapshot": snap_filename,
                "count": len(st),
                "amphoe_count": 8,
            },
            ensure_ascii=False,
        ),
        encoding="utf-8",
    )
    return tmp_path


def test_prune_keeps_newest_n_and_preserves_current_snapshot_out_of_order(monkeypatch):
    # 5 snapshots total; current snapshot is older than the lexicographically newest 3
    names = [
        "snapshot-20261201-000000-00000001.json",
        "snapshot-20261201-001000-00000002.json",  # current (older than top 3)
        "snapshot-20261201-002000-00000003.json",
        "snapshot-20261201-003000-00000004.json",
        "snapshot-20261201-004000-00000005.json",
    ]
    current = names[1]
    deleted_calls: list[tuple[str, dict]] = []

    def fake_post(url, headers=None, json=None, timeout=None):
        assert url == "https://example.supabase.co/storage/v1/object/list/snapshots"
        assert json["prefix"] == "history"
        return _FakeResponse(200, [{"name": n} for n in names] + [{"name": ".emptyFolderPlaceholder"}])

    def fake_delete(url, headers=None, json=None, timeout=None):
        deleted_calls.append((url, json))
        return _FakeResponse(200, [])

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.requests, "delete", fake_delete)

    report = PUB.prune_snapshot_history(
        supabase_url="https://example.supabase.co",
        service_key="service-role-key",
        bucket="snapshots",
        current_snapshot_name=current,
        keep_count=3,
        dry_run=False,
    )

    # Current snapshot MUST be preserved alongside the 2 newest (names[4], names[3])
    assert f"history/{current}" in report["retained"]
    assert len(report["retained"]) == 3
    assert report["retained"] == [
        f"history/{names[1]}",
        f"history/{names[3]}",
        f"history/{names[4]}",
    ]
    assert report["deleted"] == [
        f"history/{names[0]}",
        f"history/{names[2]}",
    ]
    assert len(deleted_calls) == 1
    assert deleted_calls[0][0] == "https://example.supabase.co/storage/v1/object/snapshots"
    assert deleted_calls[0][1] == {"prefixes": [f"history/{names[0]}", f"history/{names[2]}"]}


def test_prune_paginates_list_and_batches_delete(monkeypatch):
    # 125 snapshots (> 100 list page size), keep 72 -> 53 deleted in batches of 20 (monkeypatched)
    all_names = [_snap_name(i) for i in range(125)]
    current = all_names[-1]
    list_offsets: list[int] = []
    delete_batches: list[list[str]] = []

    monkeypatch.setattr(PUB, "STORAGE_REMOVE_BATCH_SIZE", 20)

    def fake_post(url, headers=None, json=None, timeout=None):
        offset = json["offset"]
        limit = json["limit"]
        list_offsets.append(offset)
        page = [{"name": n} for n in all_names[offset : offset + limit]]
        return _FakeResponse(200, page)

    def fake_delete(url, headers=None, json=None, timeout=None):
        delete_batches.append(list(json["prefixes"]))
        return _FakeResponse(200, [])

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.requests, "delete", fake_delete)

    report = PUB.prune_snapshot_history(
        supabase_url="https://example.supabase.co",
        service_key="service-role-key",
        bucket="snapshots",
        current_snapshot_name=current,
        keep_count=72,
    )

    assert list_offsets == [0, 100]
    assert len(report["retained"]) == 72
    assert len(report["deleted"]) == 53
    assert [len(b) for b in delete_batches] == [20, 20, 13]
    assert all(p.startswith("history/snapshot-") and p.endswith(".json") for p in report["deleted"])
    assert f"history/{current}" not in report["deleted"]


@pytest.mark.parametrize(
    "bad_name",
    [
        "../latest.json",
        "../../ev-snapshots/v1/manifest.json",
        "latest.json",
        "manifest.json",
        "history/snapshot-20261201-000000-00000001.json",
        "nested/snapshot-20261201-000000-00000001.json",
        "notes.txt",
        "snapshot-bad.json",
        "",
    ],
)
def test_prune_rejects_unsafe_or_non_snapshot_paths_without_deleting(monkeypatch, bad_name):
    delete_called = {"count": 0}

    def fake_post(url, headers=None, json=None, timeout=None):
        return _FakeResponse(
            200,
            [
                {"name": "snapshot-20261201-000000-00000001.json"},
                {"name": "snapshot-20261201-001000-00000002.json"},
                {"name": bad_name},
            ],
        )

    def fake_delete(*args, **kwargs):
        delete_called["count"] += 1
        return _FakeResponse(200, [])

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.requests, "delete", fake_delete)

    with pytest.raises(ValueError):
        PUB.prune_snapshot_history(
            supabase_url="https://example.supabase.co",
            service_key="service-role-key",
            bucket="snapshots",
            current_snapshot_name="snapshot-20261201-001000-00000002.json",
            keep_count=1,
        )

    assert delete_called["count"] == 0


def test_prune_dry_run_skips_delete_and_cli_validates_keep_history(monkeypatch, tmp_path, capsys):
    delete_called = {"count": 0}

    def fake_post(url, headers=None, json=None, timeout=None):
        return _FakeResponse(
            200,
            [
                {"name": "snapshot-20261201-000000-00000001.json"},
                {"name": "snapshot-20261201-001000-00000002.json"},
                {"name": "snapshot-20261201-002000-00000003.json"},
            ],
        )

    def fake_delete(*args, **kwargs):
        delete_called["count"] += 1
        return _FakeResponse(200, [])

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.requests, "delete", fake_delete)

    report = PUB.prune_snapshot_history(
        supabase_url="https://example.supabase.co",
        service_key="service-role-key",
        bucket="snapshots",
        current_snapshot_name="snapshot-20261201-002000-00000003.json",
        keep_count=1,
        dry_run=True,
    )
    assert report["dry_run"] is True
    assert len(report["deleted"]) == 2
    assert delete_called["count"] == 0

    # CLI --dry-run with valid and invalid --keep-history
    bundle_dir = _make_valid_bundle(tmp_path)
    rc_ok = PUB.main(["--snapshot-dir", str(bundle_dir), "--keep-history", "48", "--dry-run"])
    out_ok = capsys.readouterr().out
    assert rc_ok == 0
    assert "DRY_RUN_OK" in out_ok
    assert "keep_history=48" in out_ok

    rc_bad = PUB.main(["--snapshot-dir", str(bundle_dir), "--keep-history", "0", "--dry-run"])
    err_bad = capsys.readouterr().err
    assert rc_bad == 1
    assert "PUBLISH_FAIL_CLOSED" in err_bad


def test_publish_logs_non_fatal_warning_when_prune_http_fails(monkeypatch, tmp_path, capsys):
    bundle_dir = _make_valid_bundle(tmp_path)
    uploaded_urls: list[str] = []

    def fake_post(url, headers=None, data=None, json=None, timeout=None):
        if "/storage/v1/object/list/" in url:
            return _FakeResponse(503, text="upstream storage timeout")
        if "/rest/v1/rpc/purge_expired_reports" in url:
            return _FakeResponse(200, 0)
        uploaded_urls.append(url)
        return _FakeResponse(200, {"Key": "ok"})

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_SERVICE_ROLE_KEY", "service-role-key")

    rc = PUB.publish(bundle_dir, bucket="snapshots", dry_run=False, keep_history=72)
    captured = capsys.readouterr()

    assert rc == 0
    assert len(uploaded_urls) == 3
    assert uploaded_urls[0].endswith("/snapshots/history/snapshot-20261201-120000-abcdef12.json")
    assert uploaded_urls[1].endswith("/snapshots/latest.json")
    assert uploaded_urls[2].endswith("/snapshots/manifest.json")
    assert "PRUNE_WARNING" in captured.err
    assert "503" in captured.err
    assert "PUBLISHED_OK" in captured.out
    assert "prune_warning=1" in captured.out


def test_publish_emits_ops_webhook_warning_when_prune_raises(monkeypatch, tmp_path, capsys):
    bundle_dir = _make_valid_bundle(tmp_path)
    webhook_calls: list[tuple[str, dict]] = []

    def fake_post(url, headers=None, data=None, json=None, timeout=None):
        if url == "https://hooks.example.com/ops-alert":
            webhook_calls.append((url, json or {}))
            return _FakeResponse(200, {"ok": True})
        if "/rest/v1/rpc/purge_expired_reports" in url:
            return _FakeResponse(200, 0)
        return _FakeResponse(200, {"Key": "ok"})

    def boom_prune(**kwargs):
        raise RuntimeError("simulated prune outage")

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.P.requests, "post", fake_post)
    monkeypatch.setattr(PUB, "prune_snapshot_history", boom_prune)
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_SERVICE_ROLE_KEY", "service-role-key")
    monkeypatch.setenv("OPS_ALERT_WEBHOOK_URL", "https://hooks.example.com/ops-alert")

    rc = PUB.publish(bundle_dir, bucket="snapshots", dry_run=False, keep_history=72)
    captured = capsys.readouterr()

    assert rc == 0
    assert "PRUNE_WARNING" in captured.err
    assert "PUBLISHED_OK" in captured.out
    assert len(webhook_calls) == 1
    assert "PRUNE_WARNING" in webhook_calls[0][1].get("text", "")
    assert "simulated prune outage" in webhook_calls[0][1].get("text", "")


def test_migration_0002_drops_legacy_ugc_view_safely():
    sql_path = BACKEND_DIR.parent / "supabase" / "migrations" / "0002_drop_legacy_ugc_view.sql"
    sql = sql_path.read_text(encoding="utf-8")
    assert "DROP VIEW IF EXISTS public.public_community_reports;" in sql
    assert "REVOKE EXECUTE ON FUNCTION public.submit_community_report(" in sql
    assert "FROM PUBLIC, anon, authenticated;" in sql
    assert "DROP TABLE" not in sql.upper()
    assert "ev-snapshots" not in sql.lower() or "zero impact on ev in 1" in sql.lower()


def test_migration_0003_security_advisor_hardening_is_yala_only_and_pins_pg_temp():
    sql_path = BACKEND_DIR.parent / "supabase" / "migrations" / "0003_security_advisor_hardening.sql"
    sql = sql_path.read_text(encoding="utf-8")
    assert "SET search_path = public, pg_temp;" in sql
    assert "ALTER FUNCTION public.submit_community_report(" in sql
    assert "ALTER FUNCTION public.purge_expired_reports()" in sql
    assert "REVOKE ALL ON TABLE public.community_reports FROM PUBLIC, anon, authenticated;" in sql
    assert "DROP TABLE" not in sql.upper()
    assert "station_reports" not in sql.lower()
    assert "handoff_events" not in sql.lower()
    assert "ev-snapshots" not in sql.lower()


def test_upload_object_retries_on_http_520_and_succeeds(monkeypatch, tmp_path):
    target = tmp_path / "latest.json"
    target.write_text('{"ok": true}', encoding="utf-8")
    responses = [
        _FakeResponse(520, text="Cloudflare Origin Error"),
        _FakeResponse(520, text="Cloudflare Origin Error"),
        _FakeResponse(200, {"Key": "snapshots/latest.json"}),
    ]
    calls: list[dict] = []
    sleeps: list[float] = []

    def fake_post(url, headers=None, data=None, timeout=None):
        calls.append({"url": url, "headers": dict(headers or {}), "data": data, "timeout": timeout})
        return responses.pop(0)

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.time, "sleep", sleeps.append)

    PUB._upload_object(
        supabase_url="https://example.supabase.co",
        service_key="service-role-key",
        bucket="snapshots",
        object_path="latest.json",
        file_path=target,
        cache_control="public, max-age=120",
    )

    assert len(calls) == 3
    assert sleeps == [1, 2]
    assert all(c["headers"].get("x-upsert") == "true" for c in calls)


def test_upload_object_honors_numeric_retry_after_capped(monkeypatch, tmp_path):
    target = tmp_path / "latest.json"
    target.write_text('{"ok": true}', encoding="utf-8")
    responses = [
        _FakeResponse(429, text="rate limited", headers={"Retry-After": "3"}),
        _FakeResponse(503, text="unavailable", headers={"Retry-After": "60"}),
        _FakeResponse(201, {"Key": "snapshots/latest.json"}),
    ]
    sleeps: list[float] = []

    def fake_post(url, headers=None, data=None, timeout=None):
        return responses.pop(0)

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.time, "sleep", sleeps.append)

    PUB._upload_object(
        supabase_url="https://example.supabase.co",
        service_key="service-role-key",
        bucket="snapshots",
        object_path="latest.json",
        file_path=target,
        cache_control="public, max-age=120",
    )

    assert sleeps == [3.0, 8.0]


def test_publish_fail_closed_when_http_520_exhausted_never_uploads_manifest(monkeypatch, tmp_path, capsys):
    bundle_dir = _make_valid_bundle(tmp_path)
    attempted_urls: list[str] = []
    sleeps: list[float] = []

    def fake_post(url, headers=None, data=None, json=None, timeout=None):
        attempted_urls.append(url)
        if url.endswith("/snapshots/latest.json"):
            return _FakeResponse(520, text="<html>520: Web server is returning an unknown error</html>")
        return _FakeResponse(200, {"Key": "ok"})

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.time, "sleep", sleeps.append)
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_SERVICE_ROLE_KEY", "service-role-key")

    rc = PUB.publish(bundle_dir, bucket="snapshots", dry_run=False, keep_history=72)
    captured = capsys.readouterr()

    assert rc == 1
    assert "PUBLISH_FAIL_CLOSED" in captured.err
    assert "520" in captured.err
    assert sleeps == [1, 2, 4]
    latest_attempts = [u for u in attempted_urls if u.endswith("/snapshots/latest.json")]
    assert len(latest_attempts) == 4
    assert not any(u.endswith("/snapshots/manifest.json") for u in attempted_urls)


def test_upload_object_fails_fast_on_non_retryable_403(monkeypatch, tmp_path):
    target = tmp_path / "latest.json"
    target.write_text('{"ok": true}', encoding="utf-8")
    attempts = {"count": 0}
    sleeps: list[float] = []

    def fake_post(url, headers=None, data=None, timeout=None):
        attempts["count"] += 1
        return _FakeResponse(403, text="Forbidden")

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.time, "sleep", sleeps.append)

    with pytest.raises(P.ValidationError, match=r"Supabase upload failed \(403\)"):
        PUB._upload_object(
            supabase_url="https://example.supabase.co",
            service_key="service-role-key",
            bucket="snapshots",
            object_path="latest.json",
            file_path=target,
            cache_control="public, max-age=120",
        )

    assert attempts["count"] == 1
    assert sleeps == []


def test_upload_object_retries_on_timeout_and_connection_error_then_succeeds(monkeypatch, tmp_path):
    target = tmp_path / "latest.json"
    target.write_text('{"ok": true}', encoding="utf-8")
    events: list[object] = [
        requests.Timeout("read timed out"),
        requests.ConnectionError("connection reset by peer"),
        _FakeResponse(200, {"Key": "snapshots/latest.json"}),
    ]
    sleeps: list[float] = []

    def fake_post(url, headers=None, data=None, timeout=None):
        item = events.pop(0)
        if isinstance(item, Exception):
            raise item
        return item

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.time, "sleep", sleeps.append)

    PUB._upload_object(
        supabase_url="https://example.supabase.co",
        service_key="service-role-key",
        bucket="snapshots",
        object_path="latest.json",
        file_path=target,
        cache_control="public, max-age=120",
    )

    assert sleeps == [1, 2]
    assert events == []


def test_upload_object_network_error_exhausted_raises_validation_error(monkeypatch, tmp_path):
    target = tmp_path / "latest.json"
    target.write_text('{"ok": true}', encoding="utf-8")
    attempts = {"count": 0}
    sleeps: list[float] = []

    def fake_post(url, headers=None, data=None, timeout=None):
        attempts["count"] += 1
        raise requests.Timeout("timed out")

    monkeypatch.setattr(PUB.requests, "post", fake_post)
    monkeypatch.setattr(PUB.time, "sleep", sleeps.append)

    with pytest.raises(P.ValidationError, match=r"Supabase upload failed.*latest\.json"):
        PUB._upload_object(
            supabase_url="https://example.supabase.co",
            service_key="service-role-key",
            bucket="snapshots",
            object_path="latest.json",
            file_path=target,
            cache_control="public, max-age=120",
        )

    assert attempts["count"] == 4
    assert sleeps == [1, 2, 4]
