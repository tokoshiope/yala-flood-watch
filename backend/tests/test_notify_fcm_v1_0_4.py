"""Regression tests for Yala Flood Alert v1.0.4 Batch 2:
- Backward-compatible localized FCM topics (`th`, `ms`, `en`, `zh`)
- Formal localized push copy across 4 languages (incl. LL-017 PEA 1129 Lv 4 safety)
- Severity-aware anti-fatigue cooldown (Lv 2–3: 3h, Lv 4–5: 30m, immediate escalation)
- Localized state reconciliation & fail-closed integrity preservation
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import notify_fcm as NF  # noqa: E402
import pipeline as P  # noqa: E402


# ── 1. Backward-Compatible Localized Topic Naming ────────────────────────────


def test_supported_push_languages_and_backward_compatible_topics():
    assert NF.SUPPORTED_PUSH_LANGUAGES == ("th", "ms", "en", "zh")

    # Thai MUST stay on base topics for 100% 1.0.3 backward compatibility
    assert NF.topic_all_for_lang() == "yala_flood_all"
    assert NF.topic_all_for_lang("th") == "yala_flood_all"
    assert NF.topic_for_amphoe("เมืองยะลา") == "yala_flood_mueang_yala"
    assert NF.topic_for_amphoe("เมืองยะลา", "th") == "yala_flood_mueang_yala"
    assert NF.topic_for_amphoe(None, "th") == "yala_flood_all"

    # Non-Thai languages append _<lang>
    for lang in ("ms", "en", "zh"):
        assert NF.topic_all_for_lang(lang) == f"yala_flood_all_{lang}"
        assert NF.topic_for_amphoe("เมืองยะลา", lang) == f"yala_flood_mueang_yala_{lang}"
        assert NF.topic_for_amphoe("เบตง", lang) == f"yala_flood_betong_{lang}"
        assert NF.topic_for_amphoe(None, lang) == f"yala_flood_all_{lang}"

    # Unknown language falls back safely to Thai base topic
    assert NF.topic_all_for_lang("fr") == "yala_flood_all"
    assert NF.topic_for_amphoe("รามัน", "xx") == "yala_flood_raman"

    # Every generated topic across all 8 amphoes × 4 languages is valid ASCII
    for lang in NF.SUPPORTED_PUSH_LANGUAGES:
        all_t = NF.topic_all_for_lang(lang)
        assert all_t.isascii() and " " not in all_t and ":" not in all_t
        for amp_th in NF.AMPHOE_TOPIC_MAP:
            t = NF.topic_for_amphoe(amp_th, lang)
            assert t.isascii() and " " not in t and ":" not in t


# ── 2. Localized Push Payloads (th / ms / en / zh) & LL-017 PEA 1129 ────────


def test_localized_push_payloads_all_four_languages_with_early_warning_and_lead_time():
    now_ts = 1_796_200_000.0
    snap = {
        "generated_at": "2026-12-08T10:00:00+07:00",
        "content_hash": "fedcba9876543210",
        "province": {"code": "95", "name": "ยะลา"},
        "amphoes": [
            {
                "amphoe": "เมืองยะลา",
                "assessment": {
                    "level": 3,
                    "score": 55.2,
                    "should_push": True,
                    "alert_basis": "rain_dam_early_warning",
                    "action_th": P.LEVEL_META[3]["action_th"],
                    "lead_time_hours": "6–12 ชม.",
                },
            }
        ],
    }

    msgs = NF.build_fcm_messages(snap, {}, now_ts=now_ts)
    # 1 amphoe × 4 langs + 1 provincial summary (Lv >= 3) × 4 langs = 8 messages
    assert len(msgs) == 8
    by_topic = {m["message"]["topic"]: m["message"] for m in msgs}

    expected_topics = {
        "yala_flood_mueang_yala",
        "yala_flood_mueang_yala_ms",
        "yala_flood_mueang_yala_en",
        "yala_flood_mueang_yala_zh",
        "yala_flood_all",
        "yala_flood_all_ms",
        "yala_flood_all_en",
        "yala_flood_all_zh",
    }
    assert set(by_topic.keys()) == expected_topics

    # Verify localized amphoe names, early-warning tags, lead time, and data metadata
    assert "อ.เมืองยะลา" in by_topic["yala_flood_mueang_yala"]["notification"]["title"]
    assert "เตือนภัยล่วงหน้าจากฝน/เขื่อน" in by_topic["yala_flood_mueang_yala"]["notification"]["title"]
    assert "6–12 ชม." in by_topic["yala_flood_mueang_yala"]["notification"]["body"]

    assert "Mueang Yala" in by_topic["yala_flood_mueang_yala_en"]["notification"]["title"]
    assert "Rain/Dam Early Warning" in by_topic["yala_flood_mueang_yala_en"]["notification"]["title"]
    assert "6–12 hrs" in by_topic["yala_flood_mueang_yala_en"]["notification"]["body"]

    assert "Mueang Yala" in by_topic["yala_flood_mueang_yala_ms"]["notification"]["title"]
    assert "Amaran Awal Hujan/Empangan" in by_topic["yala_flood_mueang_yala_ms"]["notification"]["title"]
    assert "6–12 jam" in by_topic["yala_flood_mueang_yala_ms"]["notification"]["body"]

    assert "也拉府直辖县" in by_topic["yala_flood_mueang_yala_zh"]["notification"]["title"]
    assert "降雨/水坝提前预警" in by_topic["yala_flood_mueang_yala_zh"]["notification"]["title"]
    assert "6–12 小时" in by_topic["yala_flood_mueang_yala_zh"]["notification"]["body"]

    # Provincial summary also localized in all 4 languages
    assert "Yala Province" in by_topic["yala_flood_all_en"]["notification"]["title"]
    assert "Wilayah Yala" in by_topic["yala_flood_all_ms"]["notification"]["title"]
    assert "也拉府" in by_topic["yala_flood_all_zh"]["notification"]["title"]

    # Zero formula/score jargon + required data & TTL fields on every message
    for topic, m in by_topic.items():
        text = m["notification"]["title"] + " " + m["notification"]["body"]
        assert "formula" not in text.lower()
        assert "55.2" not in text
        expected_lang = topic.rsplit("_", 1)[-1] if topic.endswith(("_ms", "_en", "_zh")) else "th"
        assert m["data"]["lang"] == expected_lang
        assert m["data"]["level"] == "3"
        assert m["data"]["amphoe"] == "เมืองยะลา"
        assert m["data"]["route"] == "/alerts"
        assert m["data"]["generated_at"] == "2026-12-08T10:00:00+07:00"
        assert m["data"]["event_id"].startswith(f"{topic}:3:fedcba987654")
        assert m["data"]["source"]
        assert m["apns"]["headers"]["apns-expiration"] == str(int(now_ts + NF.FCM_TTL_SECONDS))
        assert m["android"]["ttl"] == f"{NF.FCM_TTL_SECONDS}s"


def test_ll017_level4_electrical_safety_pea_1129_present_in_all_four_languages():
    snap = {
        "generated_at": "2026-12-08T10:00:00+07:00",
        "content_hash": "1122334455667788",
        "province": {"code": "95", "name": "ยะลา"},
        "amphoes": [
            {
                "amphoe": "รามัน",
                "assessment": {
                    "level": 4,
                    "should_push": True,
                    "alert_basis": "water_stage",
                    "action_th": P.LEVEL_META[4]["action_th"],
                },
            }
        ],
    }
    msgs = NF.build_fcm_messages(snap, {}, now_ts=1_796_200_000.0)
    by_topic = {m["message"]["topic"]: m["message"] for m in msgs}

    # Thai: dry-hands/dry-floor + 1129
    th_body = by_topic["yala_flood_raman"]["notification"]["body"]
    assert "1129" in th_body
    assert "ก่อนน้ำเข้าถึงตัวบ้าน" in th_body
    assert "ห้ามสัมผัสอุปกรณ์ไฟฟ้าขณะเปียก" in th_body

    # English: dry hands/floor + BEFORE floodwater enters + PEA 1129
    en_body = by_topic["yala_flood_raman_en"]["notification"]["body"]
    assert "1129" in en_body
    assert "dry" in en_body.lower()
    assert "before" in en_body.lower()

    # Malay: kering + SEBELUM + PEA 1129
    ms_body = by_topic["yala_flood_raman_ms"]["notification"]["body"]
    assert "1129" in ms_body
    assert "kering" in ms_body.lower()
    assert "sebelum" in ms_body.lower()

    # Chinese: 干燥 + 进屋前 + 1129
    zh_body = by_topic["yala_flood_raman_zh"]["notification"]["body"]
    assert "1129" in zh_body
    assert "干燥" in zh_body
    assert "进屋前" in zh_body


# ── 3. Severity-Aware Anti-Fatigue Cooldown & Hysteresis ─────────────────────


def test_severity_aware_cooldown_constants_and_same_level_windows():
    assert NF.COOLDOWN_SECONDS_LOW == 3 * 3600
    assert NF.COOLDOWN_SECONDS_HIGH == 30 * 60
    assert NF.COOLDOWN_SECONDS == NF.COOLDOWN_SECONDS_HIGH
    assert NF.HYSTERESIS_SECONDS == 3 * 3600

    t0 = 1_796_200_000.0

    # Lv 2 and Lv 3 same-level: suppressed for full 3 hours (anti-fatigue)
    for lv in (2, 3):
        state = {"yala_flood_mueang_yala": {"level": lv, "sent_at": t0}}
        assert NF.should_send_topic("yala_flood_mueang_yala", lv, state, t0 + 30 * 60) is False
        assert NF.should_send_topic("yala_flood_mueang_yala", lv, state, t0 + 2 * 3600) is False
        assert NF.should_send_topic("yala_flood_mueang_yala", lv, state, t0 + 3 * 3600 - 1) is False
        assert NF.should_send_topic("yala_flood_mueang_yala", lv, state, t0 + 3 * 3600) is True

    # Lv 4 and Lv 5 same-level: 30-minute life-safety cooldown
    for lv in (4, 5):
        state = {"yala_flood_mueang_yala": {"level": lv, "sent_at": t0}}
        assert NF.should_send_topic("yala_flood_mueang_yala", lv, state, t0 + 29 * 60) is False
        assert NF.should_send_topic("yala_flood_mueang_yala", lv, state, t0 + 30 * 60) is True


def test_immediate_escalation_and_lower_level_hysteresis():
    t0 = 1_796_200_000.0

    # Escalation ALWAYS bypasses cooldown immediately (even 1 minute later)
    for prev_lv, next_lv in ((2, 3), (3, 4), (4, 5), (2, 5)):
        state = {"yala_flood_yaha_en": {"level": prev_lv, "sent_at": t0}}
        assert NF.should_send_topic("yala_flood_yaha_en", next_lv, state, t0 + 60) is True

    # Lower level within 3h hysteresis window MUST NOT re-alert
    state_lv4 = {"yala_flood_yaha_ms": {"level": 4, "sent_at": t0}}
    assert NF.should_send_topic("yala_flood_yaha_ms", 3, state_lv4, t0 + 60 * 60) is False
    assert NF.should_send_topic("yala_flood_yaha_ms", 2, state_lv4, t0 + 2 * 3600) is False

    # After 3h hysteresis window expires, prior Lv 4/5 event closes cleanly -> new Lv 2–3 sends
    assert NF.should_send_topic("yala_flood_yaha_ms", 3, state_lv4, t0 + NF.HYSTERESIS_SECONDS) is True
    assert NF.should_send_topic("yala_flood_yaha_ms", 2, state_lv4, t0 + NF.HYSTERESIS_SECONDS + 1) is True


# ── 4. Localized State Reconciliation & Fail-Closed Preservation ─────────────


def test_reconcile_state_tracks_and_prunes_localized_topics():
    t0 = 1_796_200_000.0
    active_snap = {
        "province": {"code": "95", "name": "ยะลา"},
        "amphoes": [
            {
                "amphoe": "เบตง",
                "assessment": {"level": 3, "should_push": True, "action_th": "เตือนภัย"},
            }
        ],
    }
    msgs = NF.build_fcm_messages(active_snap, {}, now_ts=t0)
    state = NF.reconcile_state(active_snap, {}, msgs, now_ts=t0)
    assert len(state) == 8  # 4 betong + 4 all

    # Still active 45 min later -> all 8 localized topics retained in state
    retained = NF.reconcile_state(active_snap, state, [], now_ts=t0 + 45 * 60)
    assert set(retained.keys()) == set(state.keys())

    # Returns to Level 1 (normal) -> all 8 localized topics pruned cleanly
    normal_snap = {
        "province": {"code": "95", "name": "ยะลา"},
        "amphoes": [
            {
                "amphoe": "เบตง",
                "assessment": {"level": 1, "should_push": False, "action_th": "ปกติ"},
            }
        ],
    }
    pruned = NF.reconcile_state(normal_snap, retained, [], now_ts=t0 + 50 * 60)
    assert pruned == {}


def test_verify_snapshot_integrity_fail_closed_guards(tmp_path: Path):
    base_body = {
        "schema_version": 2,
        "formula_version": 5,
        "province": {"code": "95", "name": "ยะลา"},
        "amphoes": [{"amphoe": a, "assessment": {"level": 1, "should_push": False}} for a in NF.AMPHOE_TOPIC_MAP],
        "stations": [],
    }

    # Wrong province_code -> fail-closed
    bad_prov = {**base_body, "province": {"code": "94", "name": "ปัตตานี"}}
    h_prov = P.content_hash(bad_prov)
    (tmp_path / "latest.json").write_text(json.dumps(bad_prov), encoding="utf-8")
    (tmp_path / "manifest.json").write_text(json.dumps({"content_hash": h_prov}), encoding="utf-8")
    with pytest.raises(NF.NotifyError, match="province_code"):
        NF.verify_snapshot_integrity(tmp_path)

    # Fewer than 8 amphoes -> fail-closed
    bad_amp = {**base_body, "amphoes": base_body["amphoes"][:7]}
    h_amp = P.content_hash(bad_amp)
    (tmp_path / "latest.json").write_text(json.dumps(bad_amp), encoding="utf-8")
    (tmp_path / "manifest.json").write_text(json.dumps({"content_hash": h_amp}), encoding="utf-8")
    with pytest.raises(NF.NotifyError, match="8 Yala amphoes"):
        NF.verify_snapshot_integrity(tmp_path)


# ── 5. Durable Remote State Read Resilience & No-Op Write Skipping ──────────


def test_load_state_from_supabase_distinguishes_404_vs_transient_error_and_retries(monkeypatch):
    class _Resp:
        def __init__(self, status_code: int, payload=None, text: str = ""):
            self.status_code = status_code
            self._payload = payload
            self.text = text

        def json(self):
            return self._payload

    # 1) 404 -> ("missing", {}) without retrying
    calls = []
    monkeypatch.setattr(NF.requests, "get", lambda url, **kw: (calls.append(url), _Resp(404))[1])
    status, data = NF.load_state_from_supabase_checked(
        supabase_url="https://example.supabase.co",
        service_key="test-key",
        max_retries=2,
        retry_backoff=0,
    )
    assert status == "missing" and data == {}
    assert len(calls) == 1

    # 2) Transient 503 then 200 -> retries and succeeds
    seq = iter([_Resp(503), _Resp(200, {"yala_flood_all": {"level": 3, "sent_at": 100.0}})])
    calls.clear()
    monkeypatch.setattr(NF.requests, "get", lambda url, **kw: (calls.append(url), next(seq))[1])
    status, data = NF.load_state_from_supabase_checked(
        supabase_url="https://example.supabase.co",
        service_key="test-key",
        max_retries=2,
        retry_backoff=0,
    )
    assert status == "ok" and "yala_flood_all" in data
    assert len(calls) == 2

    # 3) Persistent 503 -> exhausts retries (3 attempts) and returns ("error", None)
    calls.clear()
    monkeypatch.setattr(NF.requests, "get", lambda url, **kw: (calls.append(url), _Resp(503))[1])
    status, data = NF.load_state_from_supabase_checked(
        supabase_url="https://example.supabase.co",
        service_key="test-key",
        max_retries=2,
        retry_backoff=0,
    )
    assert status == "error" and data is None
    assert len(calls) == 3


def test_main_skips_remote_save_on_unchanged_state_and_on_transient_read_error(tmp_path: Path, monkeypatch):
    body = {
        "schema_version": 2,
        "formula_version": 5,
        "province": {"code": "95", "name": "ยะลา"},
        "amphoes": [{"amphoe": a, "assessment": {"level": 1, "should_push": False}} for a in NF.AMPHOE_TOPIC_MAP],
        "stations": [],
    }
    h = P.content_hash(body)
    (tmp_path / "latest.json").write_text(json.dumps(body), encoding="utf-8")
    (tmp_path / "manifest.json").write_text(json.dumps({"content_hash": h}), encoding="utf-8")

    saves = []
    monkeypatch.setattr(NF, "save_state_to_supabase", lambda st, **kw: (saves.append(st), True)[1])

    # Dry day with unchanged empty state -> 0 remote writes
    monkeypatch.setattr(NF, "load_state_from_supabase_checked", lambda **kw: ("ok", {}))
    rc = NF.main(["--snapshot-dir", str(tmp_path)])
    assert rc == 0
    assert saves == []

    # Transient remote read error -> never overwrites remote cooldown state
    monkeypatch.setattr(NF, "load_state_from_supabase_checked", lambda **kw: ("error", None))
    rc = NF.main(["--snapshot-dir", str(tmp_path)])
    assert rc == 0
    assert saves == []
