# Feature Specs — สารบัญและแม่แบบ

ก่อนพัฒนาฟีเจอร์หลักหรือปรับสูตรเตือนภัย **ต้อง**มี `spec-<feature>.md` ในโฟลเดอร์นี้ (`AGENTS.md §1`) และต้องผ่าน Independent QA (`makubex-qa`) หากกระทบ Alert Engine, Push หรือ Life-Safety

## สารบัญ Specs

| ไฟล์ | สถานะ | ขอบเขตหลัก |
|---|---|---|
| [`spec-unified-impact-early-warning-v5.md`](spec-unified-impact-early-warning-v5.md) | **Active (`DEC-022` / `DEC-026`)** | สูตรปัจจุบัน **`formula_version = 5`** (Layer 1 Water-Stage + Early Warning ≤ Lv 4, Layer 2 Zone A/B/C Matrix, `PAT002=13.30`, `FOP045 datum_unverified`) |
| [`spec-p0-p2-startup-upgrade.md`](spec-p0-p2-startup-upgrade.md) | **Implemented (`DEC-023`)** | CDN-First, Offline Tile Cache (ต่อมาย้ายเป็น OSM `DEC-027`), Multi-Topic Push Nav, Ops Heartbeat, Onboarding 15s, Family Watchlist, LINE Share, Voice Briefing, Backtest 2567–2568 |
| [`spec-v1-0-1-appstore-polish.md`](spec-v1-0-1-appstore-polish.md) | **Implemented (`DEC-020`)** | 0% UGC / `Data Not Collected`, Icon Option 2, กราฟฝนแท่ง, ระยะถึงตลิ่ง + กราฟ 7 วัน + Cron 10 นาที, Guideline 2.1 |
| [`spec-water-stage-alert-v4.md`](spec-water-stage-alert-v4.md) | *Superseded by v5 (`DEC-021`)* | `formula_version = 4` Water-Stage Primary + แก้สเกล `situation_level` 1–5 + Test Vectors `TV4-1..12` |
| [`spec-sos-dispatch-and-community-reports.md`](spec-sos-dispatch-and-community-reports.md) | *Retired by `DEC-020` (`DEC-019`)* | ประวัติ Option C Smart SOS & Tier C Community Reports (ถูกตัดออกเพื่อให้เป็น 0% UGC) |
| [`spec-early-warning-v3-and-ux-v4.md`](spec-early-warning-v3-and-ux-v4.md) | *Superseded by v4/v5 (`DEC-018`)* | `formula_version = 3` (Research-Calibrated) + UX v4 (Dark Mode, Curved GIS, DEM, GPS/Pin, 4 ภาษา) |
| [`spec-multisource-early-warning-v2.md`](spec-multisource-early-warning-v2.md) | *Superseded by v3–v5 (`DEC-012`)* | `formula_version = 2` (เชื่อม 5 แหล่งจริง + เขื่อนบางลาง 6–12 ชม. + `TV2-1..9`) |
| [`spec-data-pipeline.md`](spec-data-pipeline.md) | *Implemented Baseline (`P1-01`)* | Phase 1 Fail-Closed Data Pipeline & Dynamic Registry |

## แม่แบบสเปกมาตรฐาน
```markdown
# Spec: [ชื่อฟีเจอร์]
- **Task ID / Decision:** [ID] · **วันที่:** YYYY-MM-DD · **สถานะ:** Draft | Gate 1 Approved | Implemented | QA GO
## 1. ปัญหาและเป้าหมาย  ## 2. ขอบเขต (In/Out-of-Scope)  ## 3. Acceptance Criteria  ## 4. ผลกระทบ Gate 2  ## 5. แผนทดสอบ QA
```
*(PRD ตั้งต้นเก็บถาวรที่ [`../archive/PRD-yala-flood-app.md`](../archive/PRD-yala-flood-app.md))*
