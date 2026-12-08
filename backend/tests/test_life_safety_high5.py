"""Regression tests for the 5 HIGH Life-Safety Findings (audit-2026-11-29-product-readiness.md)."""
from __future__ import annotations

import hashlib
import json
import sys
from datetime import datetime, timedelta
from pathlib import Path
from unittest.mock import MagicMock, patch

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import notify_fcm as NF  # noqa: E402
import pipeline as P  # noqa: E402
import publish_supabase as PS  # noqa: E402


# ── HIGH-1: Null-level validation, stale overflow suppression & governing station selection ──

def test_high1_validate_rejects_fresh_timestamp_with_null_level():
    stations = [
        {
            "oldcode": "PAT002",
            "name": "เมืองยะลา",
            "lat": 6.675,
            "lon": 101.286,
            "level_msl": None,
            "stale": False,
        }
    ]
    with pytest.raises(P.ValidationError):
        P.validate(stations, {"stale": 0})
    assert stations[0]["unusable_sensor"] is True


def test_high1_stale_agency_overflow_suppressed_no_push():
    res = P.compute_alert_v5(
        level_msl=None,
        previous_msl=None,
        bank_m=13.85,
        watch_m=13.30,
        critical_m=13.85,
        situation_level=5,
        stale=True,
    )
    assert res["level"] == 1
    assert res["should_push"] is False
    assert res["confidence"] == "low"
    assert "stale_agency_overflow_suppressed" in res["flags"]


def test_high1_mixed_feed_prefers_fresh_station_over_stale_overflow_and_no_push():
    now = datetime(2026, 12, 1, 14, 0, tzinfo=P.ICT)
    fresh_station = {
        "oldcode": "PAT002",
        "name": "เมืองยะลา",
        "amphoe": "เมืองยะลา",
        "lat": 6.675,
        "lon": 101.286,
        "level_msl": 12.60,
        "bank_m": 13.85,
        "remaining_to_bank_m": 1.25,
        "stale": False,
        "assessment": P.compute_alert_v5(
            level_msl=12.60,
            previous_msl=12.60,
            bank_m=13.85,
            watch_m=13.30,
            critical_m=13.85,
            situation_level=3,
            stale=False,
        ),
    }
    stale_overflow = {
        "oldcode": "AGED01",
        "name": "สถานีเก่า",
        "amphoe": "เมืองยะลา",
        "lat": 6.550,
        "lon": 101.280,
        "level_msl": 15.00,
        "bank_m": 13.85,
        "remaining_to_bank_m": -1.15,
        "stale": True,
        "assessment": P.compute_alert_v5(
            level_msl=15.00,
            previous_msl=14.90,
            bank_m=13.85,
            watch_m=13.30,
            critical_m=13.85,
            situation_level=5,
            stale=True,
        ),
    }
    P.validate([fresh_station, stale_overflow], {"stale": 1})
    _, amphoes_reg, _, _ = P.load_registry()
    summaries = P.build_amphoe_summaries(
        amphoes_reg,
        [fresh_station, stale_overflow],
        {},
        {},
        None,
        now=now,
    )
    mueang = next(a for a in summaries if a["amphoe"] == "เมืองยะลา")
    assert mueang["governing_station"] == "PAT002"
    assert mueang["fresh_water_station_count"] == 1
    assert mueang["assessment"]["level"] == 1
    assert mueang["assessment"]["should_push"] is False

    msgs = NF.build_fcm_messages({"amphoes": summaries, "generated_at": now.isoformat()}, {}, now_ts=now.timestamp())
    assert msgs == []


# ── HIGH-2: Raw snapshot SHA-256 verification in publish_supabase ────────────

def test_high2_verify_snapshot_bundle_rejects_raw_sha256_mismatch(tmp_path: Path):
    body = {
        "schema_version": 2,
        "formula_version": 5,
        "province": {"code": "95", "name": "ยะลา"},
        "amphoes": [{"amphoe": f"a{i}"} for i in range(8)],
        "stations": [],
    }
    digest = P.content_hash(body)
    payload = {**body, "generated_at": "2026-12-01T14:00:00+07:00", "content_hash": digest}
    payload_text = json.dumps(payload, ensure_ascii=False, indent=2)
    snap_name = f"snapshot-20261201-140000-{digest[:8]}.json"
    (tmp_path / snap_name).write_text(payload_text, encoding="utf-8")
    (tmp_path / "latest.json").write_text(payload_text, encoding="utf-8")

    valid_sha = hashlib.sha256(payload_text.encode("utf-8")).hexdigest()
    manifest = {
        "schema_version": 2,
        "content_hash": digest,
        "snapshot": snap_name,
        "snapshot_sha256": valid_sha,
    }
    (tmp_path / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    PS.verify_snapshot_bundle(tmp_path)

    # Tamper snapshot_sha256 -> must fail closed
    manifest["snapshot_sha256"] = "0" * 64
    (tmp_path / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    with pytest.raises(P.ValidationError, match="Raw snapshot SHA-256 mismatch"):
        PS.verify_snapshot_bundle(tmp_path)


# ── HIGH-3: Time-to-bank delta_hours cadence & Dam freshness ─────────────────

def test_high3_time_to_bank_uses_elapsed_delta_hours():
    # +0.10 m over 10 minutes (1/6 h) = 0.60 m/h -> 1.20 m to bank = 2.0 hours (projected <= 6h -> Lv 4)
    res_10m = P.compute_alert_v5(
        level_msl=12.65,
        previous_msl=12.55,
        bank_m=13.85,
        watch_m=12.50,
        critical_m=13.85,
        situation_level=3,
        stale=False,
        delta_hours=10.0 / 60.0,
    )
    assert res_10m["time_to_bank_h"] == pytest.approx(2.0, abs=0.05)
    assert res_10m["level"] == 4
    assert "projected_overflow_6h" in res_10m["flags"]

    # Same +0.10 m over 1.0 hour = 0.10 m/h -> 1.20 m to bank = 12.0 hours (projected <= 24h -> Lv 3)
    res_1h = P.compute_alert_v5(
        level_msl=12.65,
        previous_msl=12.55,
        bank_m=13.85,
        watch_m=12.50,
        critical_m=13.85,
        situation_level=3,
        stale=False,
        delta_hours=1.0,
    )
    assert res_1h["time_to_bank_h"] == pytest.approx(12.0, abs=0.05)
    assert res_1h["level"] == 3

    # Unknown cadence (delta_hours=None) -> fail-closed time_to_bank_h = None
    res_unknown = P.compute_alert_v5(
        level_msl=12.65,
        previous_msl=12.55,
        bank_m=13.85,
        watch_m=12.50,
        critical_m=13.85,
        situation_level=3,
        stale=False,
        delta_hours=None,
    )
    assert res_unknown["time_to_bank_h"] is None


def test_high3_aged_dam_signal_suppressed():
    now = datetime(2026, 12, 1, 14, 0, tzinfo=P.ICT)
    aged_dam = {
        "hourly_observed_at": "2026-11-28 08:00:00",
        "daily_observed_at": "2026-11-27",
        "storage_percent": 95.0,
        "spilled_mcm": 12.5,
        "released_daily_mcm": 25.0,
        "inflow_daily_mcm": 110.0,
    }
    assert P.is_dam_stale(aged_dam, now=now) is True
    assert P.compute_dam_signal(aged_dam, "เมืองยะลา", now=now) == (0.0, False, None, 0.0)

    # Missing or empty timestamps must ALSO fail closed
    assert P.is_dam_stale({"spilled_mcm": 10.0}, now=now) is True
    assert P.is_dam_stale({"hourly_observed_at": "", "daily_observed_at": "", "spilled_mcm": 10.0}, now=now) is True
    assert P.compute_dam_signal({"spilled_mcm": 10.0}, "เมืองยะลา", now=now) == (0.0, False, None, 0.0)

    fresh_dam = {
        **aged_dam,
        "hourly_observed_at": "2026-12-01 13:00:00",
    }
    assert P.is_dam_stale(fresh_dam, now=now) is False
    sig, spill, lead, inflow = P.compute_dam_signal(fresh_dam, "เมืองยะลา", now=now)
    assert (sig, spill, lead, inflow) == (1.0, True, "6–12 ชม.", 110.0)


# ── HIGH-4: FCM TTL / apns-expiration, partial-failure state save, post-publish heartbeat ──

def test_high4_fcm_payload_has_apns_expiration_android_ttl_and_event_meta():
    now_ts = 1796130000.0
    snapshot = {
        "generated_at": "2026-12-01T14:00:00+07:00",
        "content_hash": "abcdef1234567890",
        "amphoes": [
            {
                "amphoe": "เมืองยะลา",
                "assessment": {
                    "level": 4,
                    "should_push": True,
                    "alert_basis": "water_stage",
                    "action_th": P.LEVEL_META[4]["action_th"],
                },
            }
        ],
    }
    msgs = NF.build_fcm_messages(snapshot, {}, now_ts=now_ts)
    assert len(msgs) == 2 * len(NF.SUPPORTED_PUSH_LANGUAGES)  # (mueang_yala + all) × 4 langs
    m = msgs[0]["message"]
    assert m["apns"]["headers"]["apns-expiration"] == str(int(now_ts + NF.FCM_TTL_SECONDS))
    assert m["android"]["ttl"] == f"{NF.FCM_TTL_SECONDS}s"
    assert m["data"]["generated_at"] == "2026-12-01T14:00:00+07:00"
    assert m["data"]["event_id"].startswith("yala_flood_mueang_yala:4:abcdef123456")
    assert m["data"]["expires_at_epoch"] == str(int(now_ts + NF.FCM_TTL_SECONDS))


def test_high4_fcm_partial_failure_persists_sent_topics(tmp_path: Path, monkeypatch):
    body = {
        "schema_version": 2,
        "formula_version": 5,
        "province": {"code": "95", "name": "ยะลา"},
        "amphoes": [
            {
                "amphoe": "เมืองยะลา",
                "assessment": {"level": 4, "should_push": True, "action_th": "test"},
            },
            {
                "amphoe": "รามัน",
                "assessment": {"level": 3, "should_push": True, "action_th": "test"},
            },
            *[
                {"amphoe": name, "assessment": {"level": 1, "should_push": False, "action_th": "ok"}}
                for name in ("ยะหา", "บันนังสตา", "กรงปินัง", "เบตง", "ธารโต", "กาบัง")
            ],
        ],
        "stations": [],
    }
    digest = P.content_hash(body)
    payload = {**body, "generated_at": "2026-12-01T14:00:00+07:00", "content_hash": digest}
    (tmp_path / "latest.json").write_text(json.dumps(payload), encoding="utf-8")
    (tmp_path / "manifest.json").write_text(json.dumps({"content_hash": digest}), encoding="utf-8")
    state_file = tmp_path / "fcm_state.json"

    fake_sa = json.dumps({"project_id": "demo", "client_email": "a@b.c", "private_key": "k"})
    monkeypatch.setenv("FIREBASE_SERVICE_ACCOUNT_JSON", fake_sa)
    monkeypatch.delenv("SUPABASE_URL", raising=False)
    monkeypatch.delenv("SUPABASE_SERVICE_ROLE_KEY", raising=False)

    call_idx = {"n": 0}

    def fake_post(url, headers=None, json=None, timeout=None):
        call_idx["n"] += 1
        resp = MagicMock()
        if call_idx["n"] == 1:
            resp.raise_for_status.return_value = None
        else:
            resp.raise_for_status.side_effect = RuntimeError("FCM 503")
        return resp

    with patch.object(NF, "_mint_oauth2_access_token", return_value="tok"), patch.object(
        NF.requests, "post", side_effect=fake_post
    ):
        rc = NF.main(["--snapshot-dir", str(tmp_path), "--state-file", str(state_file)])

    assert rc == 1
    saved = json.loads(state_file.read_text(encoding="utf-8"))
    # Topic 1 (mueang_yala) succeeded and MUST be persisted so retry will not double-push it
    assert "yala_flood_mueang_yala" in saved
    assert "yala_flood_raman" not in saved


def test_high4_ping_heartbeat_reads_manifest_and_signals(tmp_path: Path, monkeypatch):
    monkeypatch.setattr(P, "OUT_DIR", tmp_path)
    (tmp_path / "manifest.json").write_text(
        json.dumps({"formula_version": 5, "count": 14, "amphoe_count": 8, "content_hash": "1234567890abcdef"}),
        encoding="utf-8",
    )
    called = {}

    def fake_ops(*, ok: bool, summary: str):
        called["ok"] = ok
        called["summary"] = summary
        return True

    with patch.object(P, "_send_ops_signal", side_effect=fake_ops):
        rc = P.main(["--ping-heartbeat"])
    assert rc == 0
    assert called["ok"] is True
    assert "PUBLISHED" in called["summary"]


# ── HIGH-5: PEA-aligned electrical safety copy ───────────────────────────────

def test_high5_level4_electrical_guidance_includes_pea_dry_safety_condition():
    action = P.LEVEL_META[4]["action_th"]
    assert "หากน้ำเริ่มเข้าพื้นที่" not in action
    assert "ก่อนน้ำเข้าถึงตัวบ้าน" in action
    assert "ห้ามสัมผัสอุปกรณ์ไฟฟ้าขณะเปียก" in action
    assert "1129" in action


def test_high5_web_guide_html_matches_pea_dry_safety_and_1129():
    guide_path = Path(__file__).resolve().parents[2] / "web" / "guide.html"
    html = guide_path.read_text(encoding="utf-8")
    assert "ตัดกระแสไฟฟ้าชั้นล่างหากน้ำเข้า" not in html
    assert "ก่อนน้ำท่วมถึงปลั๊กไฟ" not in html
    assert html.count("เฉพาะเมื่อมือและพื้นยังแห้ง") >= 2
    assert html.count("ห้ามสัมผัสอุปกรณ์ไฟฟ้าหรือคัตเอาต์ขณะเปียกหรือยืนในน้ำ") >= 2
    assert "หากน้ำท่วมถึงแล้วห้ามเข้าใกล้และโทรแจ้ง กฟภ. 1129" in html
    assert "กฟภ. สายด่วน 1129" in html


# ── Gate 2 (DEC-031): Bang Lang Dam carry-forward <= 3h & Degraded Ops Alert ─

def _mock_valid_water_row(now_ict: datetime) -> list[dict]:
    ts_str = (now_ict - timedelta(minutes=10)).strftime("%Y-%m-%d %H:%M:%S")
    return [
        {
            "id": 999,
            "waterlevel_datetime": ts_str,
            "waterlevel_msl": "11.50",
            "waterlevel_msl_previous": "11.50",
            "situation_level": 2,
            "station": {
                "tele_station_oldcode": "PAT002",
                "tele_station_name": {"th": "เมืองยะลา"},
                "tele_station_lat": 6.54,
                "tele_station_long": 101.28,
                "left_bank": 13.85,
                "right_bank": 13.85,
                "ground_level": 10.0,
                "is_key_station": True,
            },
            "geocode": {"amphoe_name": {"th": "เมืองยะลา"}, "tumbon_name": {"th": "สะเตง"}},
            "agency": {"agency_shortname": {"th": "สสน."}},
        }
    ]


def _make_prev_dam_snapshot(fetched_at: datetime, *, spillway_active: bool = True) -> dict:
    fetched_iso = fetched_at.isoformat(timespec="seconds")
    return {
        "schema_version": P.SCHEMA_VERSION,
        "formula_version": P.FORMULA_VERSION,
        "generated_at": fetched_iso,
        "banglang_dam": {
            "name_th": "เขื่อนบางลาง",
            "storage_percent": 92.5,
            "storage_mcm": 1345.0,
            "inflow_daily": 95.0,
            "release_daily": 22.0,
            "spilled_mcm": 4.5 if spillway_active else 0.0,
            "spillway_active": spillway_active,
            "hourly_observed_at": fetched_at.strftime("%Y-%m-%d %H:%M:%S"),
            "dam_fetched_at": fetched_iso,
            "stale": False,
        },
        "source_health": {
            "thaiwater_dam": {
                "status": "ok",
                "tier": "A",
                "fetched_at": fetched_iso,
                "spillway_active": spillway_active,
            },
        },
        "amphoes": [],
    }


def test_gate2_dam_carry_forward_under_3h_preserves_spillway_and_suppresses_ops_alert(
    tmp_path: Path, monkeypatch
):
    now_ict = datetime(2026, 12, 8, 14, 0, tzinfo=P.ICT)
    prev_fetched = now_ict - timedelta(hours=2)  # 120 min <= 180 min cap
    prev_path = tmp_path / "prev_dam_2h.json"
    prev_path.write_text(
        json.dumps(_make_prev_dam_snapshot(prev_fetched, spillway_active=True), ensure_ascii=False),
        encoding="utf-8",
    )

    monkeypatch.setattr(P, "OUT_DIR", tmp_path)
    monkeypatch.setattr(P, "fetch_raw", lambda: _mock_valid_water_row(now_ict))
    monkeypatch.setattr(P, "fetch_rain_raw", lambda: [])
    monkeypatch.setattr(P, "fetch_banglang_dam", lambda: (_ for _ in ()).throw(RuntimeError("dam 503")))
    monkeypatch.setattr(P, "fetch_open_meteo_weather", lambda reg, now=None: {})
    monkeypatch.setattr(P, "fetch_glofas_flood", lambda: [])
    monkeypatch.setattr(P, "fetch_station_history_7d", lambda stations, now, days=7: {})

    degraded_alerts: list[str] = []
    monkeypatch.setattr(
        P, "_send_ops_degraded_alert", lambda *, summary, alert_webhook_url=None: degraded_alerts.append(summary) or True
    )

    rc, snap = P.run_pipeline(now=now_ict, skip_ok_heartbeat=True, prev_snapshot=prev_path)
    assert rc == 0 and snap is not None
    assert "thaiwater_dam" in snap["degraded_sources"]
    dam = snap["banglang_dam"]
    assert dam is not None
    assert dam["spillway_active"] is True
    assert dam["storage_percent"] == 92.5
    assert dam["is_cached_fallback"] is True
    assert dam["dam_fetched_at"] == prev_fetched.isoformat(timespec="seconds")

    sh = snap["source_health"]["thaiwater_dam"]
    assert sh["status"] == "degraded"
    assert sh["carry_forward"] is True
    assert sh["degraded_exceeded_cap"] is False
    assert sh["cache_age_minutes"] == 120.0
    assert sh["spillway_active"] is True
    assert degraded_alerts == []


def test_gate2_dam_carry_forward_over_3h_clears_dam_and_fires_degraded_ops_alert(
    tmp_path: Path, monkeypatch
):
    now_ict = datetime(2026, 12, 8, 16, 0, tzinfo=P.ICT)
    prev_fetched = now_ict - timedelta(hours=3, minutes=15)  # 195 min > 180 min cap
    prev_path = tmp_path / "prev_dam_old.json"
    prev_path.write_text(
        json.dumps(_make_prev_dam_snapshot(prev_fetched, spillway_active=True), ensure_ascii=False),
        encoding="utf-8",
    )

    monkeypatch.setattr(P, "OUT_DIR", tmp_path)
    monkeypatch.setattr(P, "fetch_raw", lambda: _mock_valid_water_row(now_ict))
    monkeypatch.setattr(P, "fetch_rain_raw", lambda: [])
    monkeypatch.setattr(P, "fetch_banglang_dam", lambda: (_ for _ in ()).throw(RuntimeError("dam 503")))
    monkeypatch.setattr(P, "fetch_open_meteo_weather", lambda reg, now=None: {})
    monkeypatch.setattr(P, "fetch_glofas_flood", lambda: [])
    monkeypatch.setattr(P, "fetch_station_history_7d", lambda stations, now, days=7: {})
    monkeypatch.setenv("OPS_ALERT_WEBHOOK_URL", "https://ops.example.com/webhook")

    posted: list[dict] = []

    def fake_post(url, json=None, headers=None, timeout=None):
        posted.append({"url": url, "json": json})
        return MagicMock()

    with patch.object(P.requests, "post", side_effect=fake_post):
        rc, snap = P.run_pipeline(now=now_ict, skip_ok_heartbeat=True, prev_snapshot=prev_path)

    assert rc == 0 and snap is not None
    assert "thaiwater_dam" in snap["degraded_sources"]
    assert snap["banglang_dam"] is None

    sh = snap["source_health"]["thaiwater_dam"]
    assert sh["status"] == "degraded"
    assert sh["carry_forward"] is False
    assert sh["degraded_exceeded_cap"] is True
    assert sh["cache_age_minutes"] == 195.0

    assert len(posted) == 1
    assert posted[0]["url"] == "https://ops.example.com/webhook"
    assert "thaiwater_dam" in posted[0]["json"]["text"]
    assert "[DEGRADED]" in posted[0]["json"]["text"]
