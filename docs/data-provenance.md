# Yala Flood Alert — Data Provenance & Source Attribution Ledger

> **Mandatory Rule (`AGENTS.md §1 & §4.1`):** Every dataset, hydrological threshold, geographic boundary, elevation value, emergency phone number, shelter, and citizen safety instruction **MUST** trace to an authoritative entry below. Any unverified datum, coordinate, or phone number MUST carry an explicit flag (`verified` / `pending_ddpm_verify` / `datum_unverified` / `is_historical_unconfirmed`) and MUST NEVER be fabricated.

*Last verified: 2026-12-02*

---

## 1. Live Telemetry & Scientific Forecast Feeds (5 Public Zero-Key Sources)

| # | Dataset | Authoritative Agency / Provider | Endpoint / Reference | Cadence | License / Terms | Status |
|---:|---|---|---|---|---|---|
| 1 | **Water Level Telemetry (14 Yala Stations)** | HII (สสน. / ThaiWater API v3: สสน., กฟผ., ชป., พพภ.) | `https://api-v3.thaiwater.net/api/v1/thaiwater30/public/waterlevel?province_code=95` | 10 min (สสน./พพภ.) · 60 min (กฟผ./ชป.) | Thai Public Open Water Data | `verified` (Fail-Closed Primary) |
| 2 | **7-Day Water Level Graph History** | ThaiWater API v3 (`waterlevel_graph`) | `https://api-v3.thaiwater.net/api/v1/thaiwater30/public/waterlevel_graph` | 10 / 60 min | Thai Public Open Water Data | `verified` |
| 3 | **Real-Time 24h Rainfall (87 Yala Gauges, all 8 Amphoes incl. Kabang)** | ThaiWater API v3 (`rain_24h`) | `https://api-v3.thaiwater.net/api/v1/thaiwater30/public/rain_24h?province_code=95` | 10–60 min | Thai Public Open Water Data | `verified` |
| 4 | **Bang Lang Dam Storage, Inflow, Release & Spillway** | ThaiWater API v3 (`analyst/dam` — EGAT hourly + RID daily) | `https://api-v3.thaiwater.net/api/v1/thaiwater30/analyst/dam` | Hourly (EGAT) / Daily (RID) | Thai Public Open Water Data | `verified` |
| 5 | **72h Hourly Rainfall Forecast & 7-Day Antecedent Rainfall (`API_7d`)** | Open-Meteo Weather Forecast API (ECMWF / GFS / ICON) | `https://api.open-meteo.com/v1/forecast` | Hourly | CC BY 4.0 | `verified` |
| 6 | **7-Day River Discharge Forecast (Pattani & Sai Buri Rivers)** | Open-Meteo Flood API — Copernicus GloFAS v4 | `https://flood-api.open-meteo.com/v1/flood` | Daily | CC BY 4.0 | `verified` |

---

## 2. Hydrological Thresholds & Alert Criteria (`formula_version = 5`)

| Parameter / Station | Value | Authoritative Provenance | Status |
|---|---|---|---|
| `X.40A` บ้านท่าสาป (อ.เมืองยะลา) | `watch_m = 15.50`, `critical_m = 16.50` m MSL | สทภ.8 / ชป. เกณฑ์เตือนภัยระดับน้ำ ปี 2568 (`docs/วิจัยระบบเตือนภัยน้ำท่วมยะลา-กรอบข้อมูลและเกณฑ์คำนวณ.md`) | `verified` |
| `X.77` บ้านหัวสะพาน (อ.ธารโต) | `watch_m = 38.00`, `critical_m = 39.70` m MSL | สทภ.8 / ชป. เกณฑ์เตือนภัยระดับน้ำ ปี 2568 | `verified` |
| `X.273` บ้านปายอยือนิ (อ.รามัน) | `watch_m = 15.00`, `critical_m = 16.50` m MSL | ThaiWater bank (`16.50 m`) + `1.50 m` freeboard watch calibration | `verified` |
| `PAT002` เมืองยะลา (หน้าเขื่อนทดน้ำปัตตานี ต.ตาเซะ) | `watch_m = 13.30`, `critical_m = 13.85` m MSL | ThaiWater bank (`13.85 m`) + calibrated above controlled weir normal pool (`12.43–13.00 m MSL`, live 7d telemetry Nov 2026) | `verified` (`DEC-022`) |
| `FOP045` สะพานกรงปินัง (อ.กรงปินัง) | `left_bank = 25.128`, `ground = 5.95`, live `level ~ 5.79` | ThaiWater API v3 (`พพภ.`) — suspected local-vs-MSL datum gap (`19.3 m`) | **`datum_unverified: true`** (bypass bank-margin suppression until พพภ./สสน. confirms) |
| Other Banked Stations (`PAT001`, `BLGTD01–04`, `BLGTU02`, `MOU454`) | `critical_m = left_bank_m` (ThaiWater), `watch_m` = 1.5–2.0 m below bank | ThaiWater API v3 `station.left_bank` | `verified` |
| ThaiWater `situation_level` 1–5 Scale | `1=น้อยวิกฤต (≤10%)`, `2=น้อย (10–30%)`, `3=ปกติ (30–70%)`, `4=มาก (70–100%)`, `5=ล้นตลิ่ง (>100%)` | สสน. / ThaiWater30 API docs & live response inspection (`DEC-021`) | `verified` |
| Bang Lang Dam Downstream Travel Time | บันนังสตา `2–4 ชม.`, กรงปินัง `4–6 ชม.`, เมืองยะลา `6–12 ชม.` | รายงานอุทกภัยลุ่มน้ำปัตตานี 2567–2568 & กฟผ. (`docs/วิจัยระบบเตือนภัยน้ำท่วมยะลา-กรอบข้อมูลและเกณฑ์คำนวณ.md`) | `verified` |
| Nov 2024 / Nov 2025 Rainfall & Inflow Benchmarks | Urban 72h rain `300+ mm` (Nov 2025: `333.8 mm`), Bang Lang inflow `>= 90 MCM/day` (Nov 2024 peak: `130.98 MCM/day`) | `docs/วิจัยระบบเตือนภัยน้ำท่วมยะลา-กรอบข้อมูลและเกณฑ์คำนวณ.md` | `verified` |
| Hysteresis, Cooldown & Steady Band | Hysteresis `3 hours`, Push Cooldown `30 minutes`, Steady Band `±0.05 m`, Dam Stale `12h` (hourly) / `48h` (daily) | `docs/วิจัยระบบเตือนภัยน้ำท่วมยะลา-กรอบข้อมูลและเกณฑ์คำนวณ.md §5(ง)` + `DEC-021`/`DEC-022`/`DEC-026` | `verified` |

---

## 3. Geographic Boundaries, Coordinates & Elevation (`backend/registry/` & `mobile/app/assets/geo/`)

| File | Coverage | Authoritative Source | License | Quality / Topology Guarantee |
|---|---|---|---|---|
| `yala_subdistricts.geojson` | 58 Subdistricts (`950101`–`950802`, `province_code=95`) | GeoThai/boundaries (`subdistricts.geojson` — DOPA-aligned, 6,075 curved vertices) | Open Data (GeoThai / DOPA) | Exact shared arcs, `0` self-intersections, `0` pairwise crossings |
| `yala_amphoes.geojson` & `amphoes.yaml` | 8 Amphoes + Yala Provincial Hall (`ศาลากลางจังหวัดยะลา`, `6.5413, 101.2803`) + 8 District Offices: เมืองยะลา `6.5416, 101.2810`, รามัน `6.4795, 101.4241`, ยะหา `6.4757, 101.1354`, บันนังสตา `6.2654, 101.2644`, กรงปินัง `6.4044, 101.2692`, เบตง `5.7745, 101.0724`, ธารโต `6.1674, 101.1815`, กาบัง `6.4259, 101.0218` | GeoThai/boundaries (`districts.geojson` — DOPA-aligned) + DOPA / OSM verified `office_lat`, `office_lon`, `office_name_th` | Open Data (GeoThai / DOPA / ODbL) | `0.00000%` area discrepancy vs 58 subdistricts, `0` self-intersections, **8/8 (100%)** offices strictly inside own amphoe & seat tambon |
| `yala_villages.json` | 449 Villages / Communities | DOPA (`open-admin-data`) + Copernicus DEM GLO-90 MSL + Zone A/B/C; 65 raw out-of-tambon points projected inward inside own tambon (zero collisions, preserving `elevation_msl`/`exposure_zone`/`rel_height_m`) | Open Data + CC BY 4.0 | Strictly inside Yala bbox (`lat 5.5–7.2`, `lon 100.5–101.9`) & **449/449 (100%)** inside own tambon |
| `yala_village_zones.geojson` | **449/449** approximate village zones inside all 58 tambons | **โซนประมาณการพื้นที่หมู่บ้าน (อ้างอิงพิกัดกรมการปกครอง) ตัดตามแนวเขต 58 ตำบลจริง (ไม่ใช่แนวเขตหมู่บ้านทางการตามกฎหมาย)** — Exact concave-safe planar half-plane Voronoi (6-decimal precision, `LL-012`, `LL-021`) | Derived (non-legal approximation) | `100%` 1-to-1 (**449/449**), `<= 0.0003%` max area discrepancy (threshold `<= 0.1%`), `0` self-intersections, `0` pairwise crossings |
| `yala_dem_grid.json` & `yala_elevation_zones.geojson` | 1,607 DEM cells clipped to Yala | Copernicus DEM GLO-90 via Open-Meteo Elevation API | CC BY 4.0 | Tagged `exposure_zone` (`A`/`B`/`C`) for Unified Matrix map coloring |
| **Basemap Tiles (`CachingTileProvider`)** | Yala Light & Dark tiles (GPU `ColorFiltered` Dark Mode `tileBuilder`, cache `yala_map_tiles_v2`, 500-tile cap) | OpenStreetMap (`https://tile.openstreetmap.org/{z}/{x}/{y}.png`) · `User-Agent: YalaFloodAlert/1.0 (net.yala.floodapp)` (`LL-020`) | ODbL (`© OpenStreetMap contributors`) | Replaced CARTO (`HTTP 200 API KEY REQUIRED`, `LL-020`) & `mt1.google.com`; magic-byte validation, atomic `flush: true`, `TileLoadException` eviction |

---

## 4. Emergency Contacts, Shelters & Safety Guidelines (Zero-Hallucination Policy)

| Category | Entries | Authoritative Source | Status |
|---|---|---|---|
| **Primary & Local Emergency Hotlines** | `1784` (ปภ. + LINE `@1784DDPM`), `073-203559` (ปภ.ยะลา), `073-212345` (ปภ.เทศบาลนครยะลา + LINE `@yalacity`), `1669` (สพฉ.), `199` (ดับเพลิง/สาธารณภัย), `191` (ตำรวจ), `073-228934` (รพ.ยะลา), `073-340141` (มทบ.46), `1677` (ร่วมด้วยช่วยกัน — อาสาสมัคร), `1129` (กฟภ. ไฟฟ้า) | Official Thai agency publications; LINE/Facebook URLs live-checked HTTP 200 (`DEC-013`, `DEC-015`, `DEC-026`) | `verified` |
| **Other 7 Amphoe Direct Phones** | รามัน, ยะหา, กรงปินัง, เบตง, บันนังสตา, ธารโต, กาบัง | Pending official letter from ปภ.ยะลา ([`launch/ddpm-yala-verification-letter.md`](launch/ddpm-yala-verification-letter.md)) | **`pending_ddpm_verify`** (displays `073-203559` ปภ.ยะลา instead of guessing) |
| **Evacuation Shelters (City — 5 sites)** | TK Park ยะลา, รร.เทศบาล 2, รร.เทศบาล 3, มัสยิดกลาง จ.ยะลา, วัดนิโรธสังฆาราม | กรมประชาสัมพันธ์ / เทศบาลนครยะลา / onab.go.th | `verified` (site identity; call-before-travel & entrance GPS pending ปภ.ยะลา) |
| **Evacuation Shelters (Outer 7 Amphoes — 7 sites)** | วัดรังสิตาวาส (รามัน) + 6 amphoe municipal/district halls | แผนเผชิญเหตุอุทกภัย จ.ยะลา & รายงานอุทกภัย 2567–2568 | **`is_historical_unconfirmed: true`** (explicit badge + call-first confirmation dialog) |
| **Evacuation & Electrical Safety Guide (`guide_screen.dart` & `web/guide.html`)** | 72h kit, electrical cutoff (มือและพื้นยังแห้ง ห้ามสัมผัสอุปกรณ์ไฟฟ้าขณะเปียก/แช่น้ำ · กฟภ. 1129), flash-flood avoidance, vulnerable groups, hygiene | คู่มืออุทกภัย ปภ., สธ./สพฉ. 1669, และ [คำแนะนำ กฟภ. (PEA)](https://www.pea.co.th/news/corporate-news/2475) (`DEC-026`) | `verified` (zero invented numbers; pending formal agency wording review) |

### หมายเหตุจากการทบทวน (2026-11-29 / 2026-12-01)
- **OpenStreetMap Basemap (`LL-020`):** ยกเลิก CARTO ตั้งแต่ 2026-12-01 หลังพบ `HTTP 200 API KEY REQUIRED` เปลี่ยนเป็น OSM (`yala_map_tiles_v2`, 500 tiles) พร้อมเครดิต `© OpenStreetMap contributors`
- **ศูนย์พักพิง:** สถานะ `verified` ของ 5 แห่งในเมืองอ้างถึงตัวสถานที่ การเปิดรับตามเหตุและพิกัดหน้าประตูอยู่ในรายการขอยืนยันตาม [หนังสือขอข้อมูล ปภ.ยะลา](launch/ddpm-yala-verification-letter.md#ตารางตรวจสอบและกรอกข้อมูลยืนยัน-8-อำเภอ-จยะลา)
- **ข้อความไฟฟ้าใน Push/UI ระดับ 4:** ปรับตาม [คำแนะนำ PEA](https://www.pea.co.th/news/corporate-news/2475) ครบ 4 ภาษาและคู่มือแล้ว (`DEC-026` HIGH-5) และคงรายการขอ ปภ.ยะลา/หน่วยงานทบทวนถ้อยคำเพิ่มเติม
