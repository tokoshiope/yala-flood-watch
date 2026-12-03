# [SUPERSEDED BY v3–v5] Spec: Multi-Source Early Warning (`formula_version = 2`) & iOS Prototype

- **Task ID:** `P1.5-01` · **Date:** 2026-11-24 · **Status:** Gate 1+2 Approved (`DEC-009`..`DEC-013`) · QA v2 `PASS` ([`../qa/archive-audit-history.md`](../qa/archive-audit-history.md)) · **Superseded by:** [`spec-unified-impact-early-warning-v5.md`](spec-unified-impact-early-warning-v5.md)

---

## 1. 5 Live Public Data Sources (0 API Key) & Failure Policy
1. **ThaiWater Waterlevel (`province_code=95`, 14 stations):** **Primary Fail-Closed** — retry 2× (900ms), verify `result=="OK"`, deduplicate `oldcode`, registry `left_bank_m` fallback; outage/empty/all-stale (`> 60 min`) → `exit(1)`.
2. **ThaiWater Rain 24h (`province_code=95`, 87 gauges across 8 amphoes incl. Kabang):** High — Haversine station match + amphoe summary; outage → `degraded_sources: ["thaiwater_rain_24h"]`.
3. **ThaiWater Analyst Dam (`analyst/dam`, Bang Lang):** High — merge EGAT hourly + RID daily; outage → `degraded_sources: ["thaiwater_dam"]`.
4. **Open-Meteo Weather (8 amphoes, `CC BY 4.0`):** Standard — `forecast_6h/24h/72h`, `max_prob_24h`; outage → `degraded_sources: ["open_meteo_weather"]`.
5. **Open-Meteo Flood / GloFAS v4 (2 checkpoints, `CC BY 4.0`):** Advisory — 7d river discharge at X.40A (Pattani) & X.273 (Sai Buri); outage → `degraded_sources: ["open_meteo_flood"]`.

## 2. Historical `formula_version = 2` Math (Python ↔ Dart Parity)
- `Score = clamp(round_half_up_1(100 * (0.45W + 0.22R + 0.13F + 0.10D + 0.10C)), 0, 100)` → Lv 1 (`0–19.9`), Lv 2 (`20–39.9`), Lv 3 (`40–59.9`), Lv 4 (`60–79.9`), Lv 5 (`80–100`)
- `W = clamp((H - H_normal)/(H_bank - H_normal) + rise_bonus, 0, 1)` (`dH>=0.30 → +0.15`, `>=0.15 → +0.08`; bootstrap `H_bank - 2.0`), `R = clamp(max(r1/60, r24/150), 0, 1)`, `F = clamp(f24/120, 0, 1)`, `D` (downstream Bannang Sata 2–4h, Krong Pinang 4–6h, Mueang Yala 6–12h: `spilled>0 → 1.0 + Lv3`, `>=85%|>=20 → 0.75`, `>=75%|>=12 → 0.45`, `>=60% → 0..0.35`), `C = clamp(reports_60m/5, 0, 1)`.
- Overrides: Agency floor `1..4`, Flash Flood (`+1` each for `R>=0.70`, `C>=0.60`, `dH>=0.30`, max `+2`, cap Lv 5), Dam Spillway (`>= Lv 3`), Push Gate ("no rain-only push" except no-gauge flash flood Kabang when `R>=0.80 & F>=0.50`), Hysteresis 2h, Cooldown 30m.

## 3. Historical Parity Test Vectors (`TV2-1`–`TV2-9`)

| ID | Scenario | W | dH | R | F | D | C | sit | flash | spill | Score | Level | Push |
|---|---|---:|---:|---:|---:|---:|---:|---:|:--:|:--:|---:|---:|:--:|
| `TV2-1` | Normal | 0.10 | 0 | 0.10 | 0.10 | 0 | 0 | 1 | No | No | **8.0** | **1** | ❌ |
| `TV2-2` | At bank | 1.00 | 0 | 0 | 0 | 0 | 0 | 3 | No | No | **45.0** | **3** | ✅ |
| `TV2-3` | Max all signals | 1.00 | 0.35 | 1.00 | 1.00 | 1.00 | 1.00 | 4 | Yes | Yes | **100.0** | **5** | ✅ |
| `TV2-4` | Rain-only | 0 | 0 | 0.90 | 0.30 | 0 | 0 | — | No | No | **23.7** | **2** | ❌ |
| `TV2-5` | Bang Lang spillway | 0.20 | 0 | 0.20 | 0.20 | 1.00 | 0 | 1 | No | Yes | **26.0** | **3** | ✅ |
| `TV2-6` | Kabang 0-gauge flash | 0 | 0 | 0.85 | 0.60 | 0 | 0 | — | Yes | No | **26.5** | **3** | ✅ |
| `TV2-7` | Flash rain + community | 0 | 0 | 0.75 | 0 | 0 | 0.60 | — | Yes | No | **22.5** | **4** | ✅ |
| `TV2-8` | Rapid rise `dH=0.35` | 0.65 | 0.35 | 0 | 0 | 0 | 0 | 2 | Yes | No | **29.3** | **3** | ✅ |
| `TV2-9` | Unbanked `sit=4` | 1.00 | 0 | 0 | 0 | 0 | 0 | 4 | No | No | **45.0** | **4** | ✅ |

- **Acceptance Criteria (`AC-1`–`AC-6`):** All verified `[x]` in `DEC-011`..`DEC-013` and QA v2 (`pytest 23/23`, `flutter test 43/43`, verified contacts `1784`/`073-203559`/`073-212345`/`1669`/`199`/`191`/`1677`).
