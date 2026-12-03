# [SUPERSEDED FORMULA BY v4/v5] Spec: Early Warning v3 & UX v4 (`DEC-018`)

- **Date:** 2026-11-24 · **Status:** Implemented (`0.5.0+5`, QA v5 `PASS`) · **Formula Superseded by:** [`spec-unified-impact-early-warning-v5.md`](spec-unified-impact-early-warning-v5.md)
- **Research Reference:** [`../วิจัยระบบเตือนภัยน้ำท่วมยะลา-กรอบข้อมูลและเกณฑ์คำนวณ.md`](../วิจัยระบบเตือนภัยน้ำท่วมยะลา-กรอบข้อมูลและเกณฑ์คำนวณ.md)

---

## 1. Research-Calibrated Upgrades Introduced in v3 (Retained in v5)
- **Station Thresholds (สทภ.8 2568):** `X.40A` (`watch=15.50, crit=16.50`), `X.77` (`watch=38.00, crit=39.70`), `X.273` (`watch=15.00, crit=16.50`) + Physical Bank-Overflow Override (closing the Nov 2568 gap where ชป. gauges had `situation_level=null`).
- **Multi-Window Rain & Soil Wetness:** `R1/R24/R72` (`R = clamp(max(r1/60, r24/150, r72/260), 0, 1)`) + `API_7d = Σ_{i=0..6} P_{t-i}·exp(-i/4.0)` (`A = clamp(api_7d/180, 0, 1)`) from Open-Meteo `past_days=7` — capturing Nov 2568 3-day urban rain (`333.8 mm` Mueang Yala / `216.4 mm` Raman while Bang Lang sat at `57%`).
- **Urban Pluvial & Dam Inflow & GloFAS:** Urban Pluvial Override (Mueang Yala/Raman/Yaha: `r1>=45` or `r24>=140` or `r72>=240` with `A>=0.50` / `f6>=30` / `r1>=55`), Bang Lang `inflow_daily >= 50 / 90 MCM` (Nov 2567 peak `130.98 MCM/d`), GloFAS bonus (`ratio>=2.0 → +0.15`, `>=3.0 → +0.25`), `rain_sensor_gap` fallback (<25 km / Open-Meteo), and **3-hour Hysteresis** (§5(ง)).

## 2. Historical Formula v3 Weights & Overrides
- `Score = clamp(round_half_up_1(100 * (0.38W + 0.22R + 0.10A + 0.12F + 0.10D + 0.08C)), 0, 100)`
- Piecewise `W` (`base_low = watch - 1.5`, `0→0.55→1.0` + `+0.15/+0.08` rise bonus), `F = clamp(max(f6/50, f24/110, f72/200) + glofas_bonus, 0, 1)`, `D` (`spilled>0→1.0`, `storage>=85%|rel>=20|inflow>=90→0.75`, `75%|12|50→0.45`, `>=60%→0..0.35`).
- Overrides: Agency floor `1..4`, Bank overflow (`>=crit+0.50 → Lv5`, `>=crit → Lv4`, `>=watch & dH>=0.15 → Lv3`), Flash Flood (`+1` each up to `+2`), Urban Pluvial (`Lv3`), Dam Spillway (`Lv3`).

## 3. UX v4 Deliverables (Implemented)
1. **iOS Dark Mode Contrast:** Theme-aware map pills (`#0F172A`/`#FFFFFF`) & brightness-adjusted colors across all screens.
2. **Curved GIS Boundaries:** High-res curved 8 amphoes / 58 subdistricts + curved village zones (later upgraded to `GeoThai/boundaries` + exact 449/449 Voronoi in `DEC-022`/`DEC-028`).
3. **Real Station Names:** Localized human names (`บ้านปายอยือนิ`, `บ้านท่าสาป`, `บ้านหัวสะพาน`) instead of raw codes.
4. **Alert Level 1–5 Guide in Settings** + **Copernicus DEM 1,607-cell Elevation Layer** + **PDPA GPS & Manual Map Pin** elevation comparison + **Full 4-Language Localization (`th/en/zh/ms`)**.
