# Backend — 5-Source Fail-Closed Early Warning Pipeline (`formula_version = 5`)

ดึงข้อมูลสด 5 แหล่ง (ThaiWater Waterlevel 14 สถานี + 7d graph, Rain 24h 87 สถานี, เขื่อนบางลาง, Open-Meteo 72h/Past 7d, GloFAS v4 7d) สำหรับ จ.ยะลา (`province_code=95`) → normalize → validate (**Fail-Closed**) → คำนวณ **`formula_version = 5`** (`schema_version = 2`) → เขียน atomic snapshot + raw-byte SHA-256 `manifest.json` → อัปโหลด Supabase CDN (พร้อม Retention Pruning) + ส่ง FCM Topic Push

## คำสั่งหลัก (รันจาก `apps/yala-flood/`)

```bash
python3 -m venv backend/.venv && backend/.venv/bin/pip install -r backend/requirements.txt
backend/.venv/bin/pytest -q backend/tests                                             # 83 passed
backend/.venv/bin/python backend/backtest_yala_2567_2568.py                           # POD=1.00 FAR=0.00
backend/.venv/bin/python backend/pipeline.py --sync-mobile-asset                      # Live 5-source run
backend/.venv/bin/python backend/publish_supabase.py --snapshot-dir backend/output --dry-run
backend/.venv/bin/python backend/notify_fcm.py --snapshot-dir backend/output --dry-run
```

## ไฟล์สำคัญ
- `pipeline.py` — 5-Source fetch, Open-Meteo 30m cache + carry-forward (`<= 6h` Weather, `<= 3h` Rain), `is_dam_stale` (12h/48h), `compute_alert_v5` (`delta_hours`), fail-closed `validate()` (reject null `level_msl` / all-stale / out-of-bbox → `exit 1`), atomic write + SHA-256 `manifest.json` (`snapshot_sha256`, `snapshot_path`)
- `publish_supabase.py` — Atomic Supabase Storage uploader + `prune_snapshot_history()` (`HISTORY_RETENTION_COUNT = 72` ≈ 12h / ~24 MB max, `SAFE_HISTORY_SNAPSHOT_RE` guard, non-fatal warning)
- `notify_fcm.py` — FCM topic dispatcher (`yala_flood_all` + 8 amphoes), 30m Cooldown, 3h Hysteresis, `apns-expiration` + `android.ttl` (3600s), durable `fcm_state.json` + partial-failure state save
- `backtest_yala_2567_2568.py` — Reproducible Nov 2567/2568 historical flood replay (`docs/qa/backtest-yala-2567-2568.md`)
- `registry/` — `stations.yaml` (14), `amphoes.yaml` (8 + ศาลากลาง + 8 ที่ว่าการอำเภอ), `contacts.yaml` (verified), `shelters.yaml` (12), `yala_{amphoes,subdistricts,village_zones,elevation_zones}.geojson`, `yala_villages.json` (449/449), `yala_dem_grid.json`
- `tests/` — `test_pipeline.py`, `test_life_safety_high5.py`, `test_publish_supabase.py` (83 tests)
- `.github/workflows/data-pipeline.yml` — Cron ทุก 10 นาที (`*/10 * * * *`) + concurrency group + post-publish `OPS_HEARTBEAT_URL`

ดูสูตรและเกณฑ์เต็มใน [`../docs/04-core-methodology.md`](../docs/04-core-methodology.md) และ [`../docs/data-provenance.md`](../docs/data-provenance.md)
