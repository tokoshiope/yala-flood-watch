# [SUPERSEDED BY v5] Spec: Water-Stage Primary Alert Engine (`formula_version = 4`)

- **Date:** 2026-11-27 · **Status:** Gate 2 Approved (`DEC-021`) · QA v8 `PASS` · **Superseded by:** [`spec-unified-impact-early-warning-v5.md`](spec-unified-impact-early-warning-v5.md) (`formula_version = 5`)

---

## 1. Key Design Decisions Preserved into v5
1. **Physical Water-Stage 5 Levels:** `watch = watch_m` (fallback `crit - 1.5`), `crit = critical_m ?? bank_m`, `mid = (watch + crit) / 2`, `high = (mid + crit) / 2`, `steady_band = ±0.05 m`, `dH = round(H - H_prev, 4)`:
   - **Lv 1 ปกติ (`#2E7D32`):** `H < watch`
   - **Lv 2 เฝ้าระวัง (`#F9A825`):** `watch <= H < mid` & `dH < +0.15`
   - **Lv 3 เตือนภัย (`#EF6C00`):** `mid <= H < high` or (`watch <= H < mid` & `dH >= +0.15`)
   - **Lv 4 เตือนภัยสูง (`#E53935`):** `high <= H < crit` or (`mid <= H < high` & `dH >= +0.30`)
   - **Lv 5 อันตราย (`#B71C1C`):** `H >= crit`
2. **ThaiWater `situation_level` 1–5 Scale Fix (`LL-002`):** `1=น้อยวิกฤต (≤10%)`, `2=น้อย (10–30%)`, `3=ปกติ (30–70%)` → never flood alert; `4=มาก (70–100%)` → Lv 2 fallback ONLY for unbanked gauges; `5=ล้นตลิ่ง (>100%)` → confirmed Lv 5.
3. **Option 1 Non-Water Early Warning (v4 capped at Lv 3; v5 raised severe cap to Lv 4):** Dam Spillway (`spilled>0` → Lv 3; `D>=0.75` → Lv 2), Urban Pluvial (`rain_1h>=45` / `24h>=140` / `72h>=240` & `A>=0.50` / `f6>=30` / `rain_1h>=55` → Lv 3), Flash Flood (`R>=0.65 & (A>=0.50|F>=0.50|C>=0.60)` or `R>=0.85` → Lv 3; `R>=0.65|C>=0.60|(A>=0.70 & R>=0.45)` → Lv 2), labeled `alert_basis = "rain_dam_early_warning"`.
4. **Diagnostic Score & Hysteresis:** `raw = 0.50W + 0.18R + 0.08A + 0.10F + 0.08D + 0.06C` (`W=0` below `watch`, `0.35–0.60–0.80–1.00` piecewise + `+0.10/+0.05` rise bonus) for ranking only; **3h Hysteresis** & **30m Cooldown**.

---

## 2. Historical Parity Test Vectors (`TV4-1`–`TV4-12`)

| ID | Scenario | Inputs | Water Lv | Final Lv | Basis | Push |
|---|---|---|---:|---:|---|:-:|
| `TV4-1` | Below watch + `sit=3` | `BLGTD03` `w=15.80, c=17.29, H=12.59, prev=12.64, sit=3` | 1 | **1** | `monitoring` | ❌ |
| `TV4-2` | Below watch + `sit=4` | `PAT001` `w=36.80, c=38.678, H=36.01, prev=36.00, sit=4` | 1 | **1** | `monitoring` | ❌ |
| `TV4-3` | At watch + sideway | `PAT002` `w=12.35, c=13.85, H=12.43, prev=12.43, sit=4` | 2 | **2** | `water_stage` | ✅ |
| `TV4-4` | At watch + rapid rise | `X.40A` `w=15.50, c=16.50, H=15.70, prev=15.50` | 3 | **3** | `water_stage` | ✅ |
| `TV4-5` | At midpoint + rising | `X.40A` `w=15.50, c=16.50, H=16.05, prev=15.95` | 3 | **3** | `water_stage` | ✅ |
| `TV4-6` | Near bank (`high<=H<crit`) | `X.40A` `w=15.50, c=16.50, H=16.35, prev=16.30` | 4 | **4** | `water_stage` | ✅ |
| `TV4-7` | Over bank (`sit=None`) | `X.40A` `w=15.50, c=16.50, H=16.52, prev=16.40` | 5 | **5** | `water_stage` | ✅ |
| `TV4-8` | RID8 `X.77` critical (`39.70<40.30`) | `X.77` `w=38.00, c=39.70, bank=40.30, H=39.75, prev=39.60` | 5 | **5** | `water_stage` | ✅ |
| `TV4-9` | Urban Pluvial (capped Lv 3) | Mueang `H=14.20, r24=155, r72=333.8, api7d=120` | 1 | **3** | `rain_dam_early_warning` | ✅ |
| `TV4-10` | Bang Lang Spillway (capped Lv 3) | `H=13.50, D=1.0, spillway=True` | 1 | **3** | `rain_dam_early_warning` | ✅ |
| `TV4-11` | Kabang 0-gauge flash rain | `no_gauge, is_flash, r1h=51, api7d=110, f24=72` | 1 | **3** | `rain_dam_early_warning` | ✅ |
| `TV4-12` | `sit==5` unbanked overflow | `H=None, bank=None, sit=5` | 1 | **5** | `agency_overflow` | ✅ |
