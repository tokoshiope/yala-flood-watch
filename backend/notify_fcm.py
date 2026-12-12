#!/usr/bin/env python3
"""
Yala Flood Watch — Automated FCM HTTP v1 Topic Push Dispatcher.

reads verified `backend/output/latest.json` + `manifest.json` (fail-closed on hash mismatch),
identifies amphoes where `assessment.should_push == True` and `assessment.level >= 2`,
applies severity-aware anti-fatigue cooldown (Lv 2–3: 3h, Lv 4–5: 30m, immediate escalation),
and dispatches formal localized citizen-friendly push notifications (`th`, `ms`, `en`, `zh`;
zero technical formula jargon) to ASCII FCM topics matching
`mobile/app/lib/services/notification_service.dart`:
  - `th` (backward-compatible 1.0.3 base): `yala_flood_all`, `yala_flood_<amphoe_slug>`
  - `ms`/`en`/`zh`: `yala_flood_all_<lang>`, `yala_flood_<amphoe_slug>_<lang>`

Credentials:
  - Set `FIREBASE_SERVICE_ACCOUNT_JSON` env var (JSON string of Google Service Account)
    when sending real pushes via FCM HTTP v1 API.
  - Use `--dry-run` in CI/local verification without credentials.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import requests

BASE_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(BASE_DIR))
import pipeline as P  # noqa: E402

ICT = timezone(timedelta(hours=7))
COOLDOWN_SECONDS_LOW = 3 * 3600   # 3 hours for Lv 2–3 (anti-fatigue)
COOLDOWN_SECONDS_HIGH = 30 * 60   # 30 minutes for Lv 4–5 (life-safety urgency)
COOLDOWN_SECONDS = COOLDOWN_SECONDS_HIGH  # Backward-compatible export
HYSTERESIS_SECONDS = 3 * 3600     # 3 hours (research §5(ง): prevent alert flapping)

SUPPORTED_PUSH_LANGUAGES: tuple[str, ...] = ("th", "ms", "en", "zh")

TOPIC_ALL_YALA = "yala_flood_all"
AMPHOE_TOPIC_MAP: dict[str, str] = {
    "เมืองยะลา": "yala_flood_mueang_yala",
    "รามัน": "yala_flood_raman",
    "ยะหา": "yala_flood_yaha",
    "กรงปินัง": "yala_flood_krong_pinang",
    "เบตง": "yala_flood_betong",
    "บันนังสตา": "yala_flood_bannang_sata",
    "ธารโต": "yala_flood_than_to",
    "กาบัง": "yala_flood_kabang",
}

AMPHOE_LOCALIZED_NAMES: dict[str, dict[str, str]] = {
    "เมืองยะลา": {"th": "เมืองยะลา", "en": "Mueang Yala", "ms": "Mueang Yala", "zh": "也拉府直辖县"},
    "รามัน": {"th": "รามัน", "en": "Raman", "ms": "Raman", "zh": "拉曼县"},
    "ยะหา": {"th": "ยะหา", "en": "Yaha", "ms": "Yaha", "zh": "亚哈县"},
    "กรงปินัง": {"th": "กรงปินัง", "en": "Krong Pinang", "ms": "Krong Pinang", "zh": "功比南县"},
    "เบตง": {"th": "เบตง", "en": "Betong", "ms": "Betong", "zh": "勿洞县"},
    "บันนังสตา": {"th": "บันนังสตา", "en": "Bannang Sata", "ms": "Bannang Sata", "zh": "班南沙达县"},
    "ธารโต": {"th": "ธารโต", "en": "Than To", "ms": "Than To", "zh": "丹多县"},
    "กาบัง": {"th": "กาบัง", "en": "Kabang", "ms": "Kabang", "zh": "加邦县"},
}

LEVEL_TITLE_PREFIX: dict[int, str] = {
    2: "ประกาศเฝ้าระวังอุทกภัย",
    3: "ประกาศเตือนภัยอุทกภัย",
    4: "ประกาศเตือนภัยระดับสูง",
    5: "ประกาศภาวะอันตราย — อพยพด่วน",
}

LEVEL_TITLE_PREFIX_BY_LANG: dict[str, dict[int, str]] = {
    "th": LEVEL_TITLE_PREFIX,
    "en": {
        2: "Flood Watch",
        3: "Flood Warning",
        4: "High Flood Alert",
        5: "Flood Danger — Evacuate Now",
    },
    "ms": {
        2: "Waspada Banjir",
        3: "Amaran Banjir",
        4: "Amaran Banjir Tinggi",
        5: "Bahaya Banjir — Pindah Segera",
    },
    "zh": {
        2: "洪水警戒通告",
        3: "洪水预警通告",
        4: "洪水高度警报",
        5: "洪水极度危险 — 立即撤离",
    },
}

# Formal citizen action copy across 4 languages (Lv 4 preserves LL-017 PEA 1129 dry-hands/dry-floor rule)
LEVEL_ACTION_BY_LANG: dict[str, dict[int, str]] = {
    "th": {
        2: "ติดตามประกาศอย่างใกล้ชิด เตรียมสิ่งของจำเป็น ยาประจำตัว และสำรองพลังงานอุปกรณ์สื่อสาร",
        3: "ขนย้ายทรัพย์สินขึ้นที่สูง ตรวจสอบเส้นทางปลอดภัย และเตรียมแผนอพยพกลุ่มเปราะบาง",
        4: "เตรียมพร้อมอพยพทันที สับเบรกเกอร์ตัดไฟก่อนน้ำเข้าถึงตัวบ้านขณะมือและพื้นยังแห้ง ห้ามสัมผัสอุปกรณ์ไฟฟ้าขณะเปียกหรือยืนแช่น้ำ (กฟภ. 1129) และติดตามประกาศ ปภ.ยะลา (073-203559)",
        5: "อพยพทันทีไปยังศูนย์พักพิงชั่วคราวที่ปลอดภัย หากต้องการความช่วยเหลือเร่งด่วน โทร. 1784, 073-203559 หรือ 1669",
    },
    "en": {
        2: "Follow official updates closely; prepare essential supplies, medications, and backup power.",
        3: "Move valuables to higher ground, verify safe routes, and prepare evacuation for vulnerable members.",
        4: "Prepare to evacuate immediately. Switch off the main breaker BEFORE floodwater enters while hands and floor are dry; never touch electrical equipment while wet or standing in water (PEA 1129). Follow Yala DDPM (073-203559).",
        5: "Evacuate immediately to a safe shelter. For urgent rescue, call 1784, 073-203559, or 1669.",
    },
    "ms": {
        2: "Ikuti pengumuman rasmi dengan rapat; sediakan barang keperluan, ubat-ubatan dan bekalan kuasa.",
        3: "Alihkan harta benda ke tempat tinggi, semak laluan selamat dan rancang pemindahan golongan rentan.",
        4: "Bersedia berpindah segera. Matikan suis utama SEBELUM air masuk ketika tangan dan lantai masih kering; jangan sentuh peralatan elektrik ketika basah atau berdiri di dalam air (PEA 1129). Ikuti arahan DDPM Yala (073-203559).",
        5: "Berpindah segera ke pusat pemindahan selamat. Untuk bantuan kecemasan, hubungi 1784, 073-203559 atau 1669.",
    },
    "zh": {
        2: "密切关注官方通告，备好应急物资、常用药品并保持通信设备电量充足。",
        3: "将贵重物品移至高处，确认安全转移路线，做好老人与病患撤离准备。",
        4: "随时准备立即撤离。在洪水进屋前、双手与地面干燥时切断总闸；切勿在潮湿或涉水时接触电器（电力局 PEA 1129），并关注也拉防灾办 (073-203559) 通告。",
        5: "请立即撤离至安全避难中心。如需紧急救援，请拨打 1784、073-203559 或 1669。",
    },
}

EARLY_WARNING_TAG_BY_LANG: dict[str, str] = {
    "th": " (เตือนภัยล่วงหน้าจากฝน/เขื่อน)",
    "en": " (Rain/Dam Early Warning)",
    "ms": " (Amaran Awal Hujan/Empangan)",
    "zh": "（降雨/水坝提前预警）",
}


class NotifyError(RuntimeError):
    """Fail-closed error for snapshot integrity or FCM configuration issues."""


def _normalize_lang(lang: str | None) -> str:
    code = (lang or "th").strip().lower()
    return code if code in SUPPORTED_PUSH_LANGUAGES else "th"


def topic_all_for_lang(lang: str = "th") -> str:
    code = _normalize_lang(lang)
    return TOPIC_ALL_YALA if code == "th" else f"{TOPIC_ALL_YALA}_{code}"


def topic_for_amphoe(amphoe_th: str | None, lang: str = "th") -> str:
    code = _normalize_lang(lang)
    base = AMPHOE_TOPIC_MAP.get(amphoe_th, TOPIC_ALL_YALA) if amphoe_th else TOPIC_ALL_YALA
    return base if code == "th" else f"{base}_{code}"


def cooldown_seconds_for_level(level: int) -> int:
    return COOLDOWN_SECONDS_HIGH if level >= 4 else COOLDOWN_SECONDS_LOW


def _localize_amphoe(amphoe_th: str, lang: str) -> str:
    return AMPHOE_LOCALIZED_NAMES.get(amphoe_th, {}).get(lang, amphoe_th)


def _localize_lead_time(lead: str, lang: str) -> str:
    raw = lead.strip()
    if lang == "en":
        return raw.replace("ชม.", "hrs").replace("ชั่วโมง", "hours")
    if lang == "ms":
        return raw.replace("ชม.", "jam").replace("ชั่วโมง", "jam")
    if lang == "zh":
        return raw.replace("ชม.", "小时").replace("ชั่วโมง", "小时")
    return raw


def _build_localized_copy(
    *,
    lang: str,
    level: int,
    amphoe_th: str,
    basis: str,
    action_th: str | None,
    lead: str | None,
    is_provincial: bool,
) -> tuple[str, str]:
    code = _normalize_lang(lang)
    amp_loc = _localize_amphoe(amphoe_th, code)
    prefixes = LEVEL_TITLE_PREFIX_BY_LANG[code]
    prefix = prefixes.get(level, prefixes[3])
    basis_tag = EARLY_WARNING_TAG_BY_LANG[code] if basis == "rain_dam_early_warning" else ""

    if is_provincial:
        if code == "en":
            title = f"{prefix}: Yala Province (Highest: {amp_loc}){basis_tag}"
        elif code == "ms":
            title = f"{prefix}: Wilayah Yala (Tertinggi: {amp_loc}){basis_tag}"
        elif code == "zh":
            title = f"{prefix}：也拉府（最高风险：{amp_loc}）{basis_tag}"
        else:
            title = f"{prefix} จ.ยะลา (พื้นที่สูงสุด: อ.{amp_loc}){basis_tag}"
    else:
        if code == "en":
            title = f"{prefix}: {amp_loc}, Yala{basis_tag}"
        elif code == "ms":
            title = f"{prefix}: {amp_loc}, Yala{basis_tag}"
        elif code == "zh":
            title = f"{prefix}：也拉府{amp_loc}{basis_tag}"
        else:
            title = f"{prefix}: อ.{amp_loc} จ.ยะลา{basis_tag}"

    default_action = LEVEL_ACTION_BY_LANG[code].get(level) or LEVEL_ACTION_BY_LANG[code][2]
    if code == "th" and action_th:
        action = action_th
    else:
        action = default_action

    if lead:
        loc_lead = _localize_lead_time(str(lead), code)
        if code == "en":
            body = f"{action} (Estimated flood arrival: {loc_lead})"
        elif code == "ms":
            body = f"{action} (Anggaran ketibaan air: {loc_lead})"
        elif code == "zh":
            body = f"{action}（预计洪峰到达时间：{loc_lead}）"
        else:
            body = f"{action} (คาดว่ามวลน้ำจะเดินทางถึงภายใน {loc_lead})"
    else:
        body = action

    return title, body


def verify_snapshot_integrity(snapshot_dir: Path) -> dict[str, Any]:
    latest_path = snapshot_dir / "latest.json"
    manifest_path = snapshot_dir / "manifest.json"
    if not latest_path.is_file() or not manifest_path.is_file():
        raise NotifyError(f"Missing latest.json or manifest.json in {snapshot_dir}")

    payload = json.loads(latest_path.read_text(encoding="utf-8"))
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    expected_hash = manifest.get("content_hash")
    actual_hash = P.content_hash(payload)
    if not expected_hash or actual_hash != expected_hash:
        raise NotifyError(
            f"Fail-closed: content_hash mismatch ({str(actual_hash)[:12]} != {str(expected_hash)[:12]})"
        )
    if payload.get("province", {}).get("code") != "95":
        raise NotifyError("Fail-closed: snapshot province_code != 95")
    if not isinstance(payload.get("amphoes"), list) or len(payload["amphoes"]) != 8:
        raise NotifyError("Fail-closed: snapshot must contain all 8 Yala amphoes")
    return payload


def load_state_from_supabase_checked(
    *,
    supabase_url: str | None = None,
    service_key: str | None = None,
    bucket: str = "snapshots",
    object_path: str = "state/fcm_state.json",
    max_retries: int = 2,
    retry_backoff: float = 0.5,
) -> tuple[str, dict[str, Any] | None]:
    """Load durable FCM cooldown state from Supabase Storage, distinguishing 404 vs transient errors.

    Returns a tuple `(status, data)`:
      - `("ok", dict)`          — state loaded cleanly
      - `("missing", {})`       — object does not exist yet (404 / Storage 400 not_found)
      - `("unconfigured", None)`— SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY not configured
      - `("error", None)`       — transient network/5xx/parse error after retries
    """
    base = (supabase_url or os.environ.get("SUPABASE_URL", "")).strip().rstrip("/")
    key = (service_key or os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")).strip()
    if not base.startswith("https://") or not key:
        return "unconfigured", None
    url = f"{base}/storage/v1/object/{bucket}/{object_path.lstrip('/')}"
    headers = {"Authorization": f"Bearer {key}", "apikey": key}

    attempts = max(1, int(max_retries) + 1)
    for attempt in range(attempts):
        try:
            resp = requests.get(url, headers=headers, timeout=10)
            if resp.status_code == 200:
                data = resp.json()
                if isinstance(data, dict):
                    return "ok", data
                return "error", None
            if resp.status_code == 404:
                return "missing", {}
            # Supabase Storage sometimes returns HTTP 400 with {"statusCode":"404","error":"not_found"}
            if resp.status_code == 400:
                body_lower = (resp.text or "").lower()
                if "not_found" in body_lower or '"404"' in body_lower or "not found" in body_lower:
                    return "missing", {}
            if resp.status_code in (429, 500, 502, 503, 504) and attempt < attempts - 1:
                if retry_backoff > 0:
                    time.sleep(retry_backoff * (attempt + 1))
                continue
            return "error", None
        except Exception:
            if attempt < attempts - 1:
                if retry_backoff > 0:
                    time.sleep(retry_backoff * (attempt + 1))
                continue
            return "error", None
    return "error", None


def load_state_from_supabase(
    *,
    supabase_url: str | None = None,
    service_key: str | None = None,
    bucket: str = "snapshots",
    object_path: str = "state/fcm_state.json",
) -> dict[str, Any] | None:
    """Load durable FCM cooldown state from Supabase Storage (avoids GitHub cache 7-day eviction)."""
    status, data = load_state_from_supabase_checked(
        supabase_url=supabase_url,
        service_key=service_key,
        bucket=bucket,
        object_path=object_path,
    )
    return data if status == "ok" else None


def save_state_to_supabase(
    state: dict[str, Any],
    *,
    supabase_url: str | None = None,
    service_key: str | None = None,
    bucket: str = "snapshots",
    object_path: str = "state/fcm_state.json",
) -> bool:
    """Persist durable FCM cooldown state to Supabase Storage (best-effort, HTTPS-only)."""
    base = (supabase_url or os.environ.get("SUPABASE_URL", "")).strip().rstrip("/")
    key = (service_key or os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")).strip()
    if not base.startswith("https://") or not key:
        return False
    url = f"{base}/storage/v1/object/{bucket}/{object_path.lstrip('/')}"
    try:
        resp = requests.post(
            url,
            headers={
                "Authorization": f"Bearer {key}",
                "apikey": key,
                "Content-Type": "application/json; charset=utf-8",
                "Cache-Control": "no-store",
                "x-upsert": "true",
            },
            data=json.dumps(state, ensure_ascii=False, indent=2).encode("utf-8"),
            timeout=10,
        )
        return resp.status_code in (200, 201)
    except Exception:
        return False


def load_state(state_path: Path | None) -> dict[str, Any]:
    if state_path is None or not state_path.is_file():
        return {}
    try:
        data = json.loads(state_path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def save_state(state_path: Path | None, state: dict[str, Any]) -> None:
    if state_path is None:
        return
    state_path.parent.mkdir(parents=True, exist_ok=True)
    tmp = state_path.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, ensure_ascii=False, indent=2), encoding="utf-8")
    os.replace(tmp, state_path)


def should_send_topic(
    topic: str,
    level: int,
    state: dict[str, Any],
    now_ts: float,
) -> bool:
    prev = state.get(topic)
    if not isinstance(prev, dict):
        return True
    prev_level = int(prev.get("level", 0))
    prev_ts = float(prev.get("sent_at", 0.0))
    elapsed = now_ts - prev_ts
    # Once the 3-hour hysteresis window has passed, treat prior flood event as closed
    # so a historical Level 4/5 event NEVER permanently suppresses future Level 2–3 warnings.
    if elapsed >= HYSTERESIS_SECONDS:
        return True
    # Escalation bypasses cooldown immediately
    if level > prev_level:
        return True
    # Lower level within the active 3-hour hysteresis window does not re-alert
    if level < prev_level:
        return False
    return elapsed >= cooldown_seconds_for_level(level)


def reconcile_state(
    snapshot: dict[str, Any],
    state: dict[str, Any],
    sent_messages: list[dict[str, Any]],
    now_ts: float,
) -> dict[str, Any]:
    """Prune topics that returned to normal or expired (>3h), and record newly dispatched topics."""
    active_push_topics: set[str] = set()
    max_active_level = 0
    for amp in snapshot.get("amphoes", []):
        ass = amp.get("assessment") or {}
        lv = int(ass.get("level") or 1)
        if bool(ass.get("should_push")) and lv >= 2:
            amphoe_th = str(amp.get("amphoe") or "")
            for lang in SUPPORTED_PUSH_LANGUAGES:
                active_push_topics.add(topic_for_amphoe(amphoe_th, lang))
            if lv > max_active_level:
                max_active_level = lv
    if max_active_level >= 3:
        for lang in SUPPORTED_PUSH_LANGUAGES:
            active_push_topics.add(topic_all_for_lang(lang))

    next_state: dict[str, Any] = {}
    for topic, rec in state.items():
        if not isinstance(rec, dict):
            continue
        prev_ts = float(rec.get("sent_at", 0.0))
        if topic in active_push_topics and (now_ts - prev_ts) < HYSTERESIS_SECONDS:
            next_state[topic] = rec

    for msg in sent_messages:
        m = msg["message"]
        next_state[m["topic"]] = {
            "level": int(m["data"]["level"]),
            "sent_at": now_ts,
            "sent_at_ict": datetime.fromtimestamp(now_ts, tz=ICT).isoformat(),
        }
    return next_state


def build_fcm_messages(
    snapshot: dict[str, Any],
    state: dict[str, Any],
    now_ts: float | None = None,
) -> list[dict[str, Any]]:
    """Build localized citizen-friendly FCM HTTP v1 topic payloads (zero formula/score jargon)."""
    ts = now_ts if now_ts is not None else time.time()
    messages: list[dict[str, Any]] = []
    highest_amp: dict[str, Any] | None = None
    generated_at = str(snapshot.get("generated_at") or "")
    content_hash = str(snapshot.get("content_hash") or "")

    for amp in snapshot.get("amphoes", []):
        ass = amp.get("assessment") or {}
        level = int(ass.get("level") or 1)
        should_push = bool(ass.get("should_push"))
        if not should_push or level < 2:
            continue

        amphoe_th = str(amp.get("amphoe") or "")
        if highest_amp is None or level > int((highest_amp.get("assessment") or {}).get("level") or 0):
            highest_amp = amp

        basis = str(ass.get("alert_basis") or "")
        action_th = str(ass.get("action_th") or "") or None
        lead = ass.get("lead_time_hours")

        for lang in SUPPORTED_PUSH_LANGUAGES:
            topic = topic_for_amphoe(amphoe_th, lang)
            if not should_send_topic(topic, level, state, ts):
                continue
            title, body = _build_localized_copy(
                lang=lang,
                level=level,
                amphoe_th=amphoe_th,
                basis=basis,
                action_th=action_th,
                lead=str(lead) if lead else None,
                is_provincial=False,
            )
            event_id = f"{topic}:{level}:{content_hash[:12]}" if content_hash else f"{topic}:{level}:{int(ts)}"
            messages.append(
                _format_v1_payload(
                    topic=topic,
                    title=title,
                    body=body,
                    level=level,
                    amphoe=amphoe_th,
                    lang=lang,
                    now_ts=ts,
                    event_id=event_id,
                    generated_at=generated_at,
                )
            )

    # Provincial summary topic (`yala_flood_all` + `_ms`/`_en`/`_zh`) for users monitoring all 8 districts
    if highest_amp is not None:
        ass = highest_amp.get("assessment") or {}
        top_level = int(ass.get("level") or 1)
        if top_level >= 3:
            amphoe_th = str(highest_amp.get("amphoe") or "")
            basis = str(ass.get("alert_basis") or "")
            action_th = str(ass.get("action_th") or "") or None
            lead = ass.get("lead_time_hours")
            for lang in SUPPORTED_PUSH_LANGUAGES:
                topic = topic_all_for_lang(lang)
                if not should_send_topic(topic, top_level, state, ts):
                    continue
                title, body = _build_localized_copy(
                    lang=lang,
                    level=top_level,
                    amphoe_th=amphoe_th,
                    basis=basis,
                    action_th=action_th,
                    lead=str(lead) if lead else None,
                    is_provincial=True,
                )
                event_id = f"{topic}:{top_level}:{content_hash[:12]}" if content_hash else f"{topic}:{top_level}:{int(ts)}"
                messages.append(
                    _format_v1_payload(
                        topic=topic,
                        title=title,
                        body=body,
                        level=top_level,
                        amphoe=amphoe_th,
                        lang=lang,
                        now_ts=ts,
                        event_id=event_id,
                        generated_at=generated_at,
                    )
                )

    return messages


FCM_TTL_SECONDS = 3600  # 1 hour: flood alerts expire so reconnecting devices never see stale alerts


def _format_v1_payload(
    *,
    topic: str,
    title: str,
    body: str,
    level: int,
    amphoe: str,
    lang: str = "th",
    now_ts: float | None = None,
    ttl_seconds: int = FCM_TTL_SECONDS,
    event_id: str = "",
    generated_at: str = "",
) -> dict[str, Any]:
    ts = now_ts if now_ts is not None else time.time()
    ttl = max(60, int(ttl_seconds))
    apns_expiration = str(int(ts + ttl))
    return {
        "message": {
            "topic": topic,
            "notification": {
                "title": title,
                "body": body,
            },
            "data": {
                "amphoe": amphoe,
                "level": str(level),
                "lang": _normalize_lang(lang),
                "route": "/alerts",
                "event_id": event_id,
                "generated_at": generated_at,
                "expires_at_epoch": apns_expiration,
                "source": "yala_flood_pipeline",
            },
            "apns": {
                "headers": {
                    "apns-priority": "10" if level >= 3 else "5",
                    "apns-expiration": apns_expiration,
                },
                "payload": {
                    "aps": {
                        "sound": "default",
                        "interruption-level": "time-sensitive" if level >= 4 else "active",
                    }
                },
            },
            "android": {
                "ttl": f"{ttl}s",
                "priority": "high" if level >= 3 else "normal",
                "notification": {
                    "channel_id": "yala_flood_alerts",
                    "sound": "default",
                },
            },
        }
    }


def _b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _mint_oauth2_access_token(sa: dict[str, Any]) -> str:
    """Mint a short-lived Google OAuth2 Bearer token for FCM HTTP v1 using OpenSSL RS256."""
    now = int(time.time())
    header = _b64url(json.dumps({"alg": "RS256", "typ": "JWT"}, separators=(",", ":")).encode())
    claims = _b64url(
        json.dumps(
            {
                "iss": sa["client_email"],
                "scope": "https://www.googleapis.com/auth/firebase.messaging",
                "aud": sa.get("token_uri", "https://oauth2.googleapis.com/token"),
                "iat": now,
                "exp": now + 3600,
            },
            separators=(",", ":"),
        ).encode()
    )
    signing_input = f"{header}.{claims}".encode("ascii")

    with tempfile.NamedTemporaryFile("w", suffix=".pem", delete=False) as kf:
        kf.write(sa["private_key"])
        key_path = kf.name
    try:
        sig = subprocess.check_output(
            ["openssl", "dgst", "-sha256", "-sign", key_path],
            input=signing_input,
        )
    finally:
        Path(key_path).unlink(missing_ok=True)

    assertion = f"{header}.{claims}.{_b64url(sig)}"
    resp = requests.post(
        sa.get("token_uri", "https://oauth2.googleapis.com/token"),
        data={
            "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
            "assertion": assertion,
        },
        timeout=15,
    )
    resp.raise_for_status()
    return str(resp.json()["access_token"])


class PartialDispatchError(NotifyError):
    """Raised when some FCM topics succeeded and one or more topics failed."""

    def __init__(self, sent_messages: list[dict[str, Any]], failed: list[tuple[str, str]]) -> None:
        self.sent_messages = sent_messages
        self.failed = failed
        summary = "; ".join(f"{t}: {e}" for t, e in failed)
        super().__init__(f"Partial FCM dispatch failure (sent={len(sent_messages)}, failed={len(failed)}): {summary}")


def dispatch_messages(
    messages: list[dict[str, Any]],
    *,
    dry_run: bool,
    service_account_json: str | None = None,
) -> list[str]:
    sent_topics: list[str] = []
    if not messages:
        return sent_topics

    if dry_run:
        for msg in messages:
            m = msg["message"]
            sent_topics.append(m["topic"])
        return sent_topics

    if not service_account_json:
        raise NotifyError("FIREBASE_SERVICE_ACCOUNT_JSON is required when not using --dry-run")

    sa = json.loads(service_account_json)
    project_id = sa.get("project_id")
    if not project_id:
        raise NotifyError("Service account JSON missing project_id")

    token = _mint_oauth2_access_token(sa)
    url = f"https://fcm.googleapis.com/v1/projects/{project_id}/messages:send"
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json; charset=UTF-8",
    }

    sent_messages: list[dict[str, Any]] = []
    failed: list[tuple[str, str]] = []
    for msg in messages:
        topic = str(msg["message"]["topic"])
        try:
            resp = requests.post(url, headers=headers, json=msg, timeout=15)
            resp.raise_for_status()
            sent_topics.append(topic)
            sent_messages.append(msg)
        except Exception as exc:
            failed.append((topic, str(exc)))

    if failed:
        raise PartialDispatchError(sent_messages, failed)

    return sent_topics


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Yala Flood Watch FCM HTTP v1 Topic Notifier")
    parser.add_argument("--snapshot-dir", default="backend/output", help="Directory containing latest.json & manifest.json")
    parser.add_argument("--state-file", default="", help="Optional JSON state file for 30-minute cooldown")
    parser.add_argument("--dry-run", action="store_true", help="Validate snapshot & build messages without calling FCM")
    args = parser.parse_args(argv)

    snapshot_dir = Path(args.snapshot_dir)
    state_path = Path(args.state_file) if args.state_file else None
    now_ts = time.time()

    try:
        snapshot = verify_snapshot_integrity(snapshot_dir)
        remote_state_read_failed = False
        if args.dry_run:
            state = load_state(state_path)
        else:
            remote_status, remote_state = load_state_from_supabase_checked()
            if remote_status == "ok" and remote_state is not None:
                state = remote_state
            elif remote_status == "error":
                remote_state_read_failed = True
                print(
                    "FCM_STATE_READ_WARNING: transient Supabase state read error after retries; "
                    "will not overwrite remote cooldown state",
                    file=sys.stderr,
                )
                state = load_state(state_path)
            else:
                state = load_state(state_path)
        messages = build_fcm_messages(snapshot, state, now_ts=now_ts)
        try:
            sent = dispatch_messages(
                messages,
                dry_run=args.dry_run,
                service_account_json=os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON"),
            )
        except PartialDispatchError as partial_exc:
            # Persist cooldown state for topics that DID succeed so they are never double-pushed on retry
            if not args.dry_run and partial_exc.sent_messages:
                next_state = reconcile_state(snapshot, state, partial_exc.sent_messages, now_ts)
                save_state(state_path, next_state)
                if not remote_state_read_failed and next_state != state:
                    save_state_to_supabase(next_state)
            print(f"FCM_NOTIFY_PARTIAL_ERROR: {partial_exc}", file=sys.stderr)
            return 1
        if not args.dry_run:
            next_state = reconcile_state(snapshot, state, messages if sent else [], now_ts)
            if next_state != state:
                save_state(state_path, next_state)
                if not remote_state_read_failed:
                    save_state_to_supabase(next_state)
        mode = "FCM_DRY_RUN_OK" if args.dry_run else "FCM_SENT_OK"
        print(f"{mode} count={len(sent)} topics={sent}")
        return 0
    except Exception as exc:
        print(f"FCM_NOTIFY_ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
