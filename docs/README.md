# Yala Flood Alert — สารบัญเอกสาร (Documentation Index)

เอกสารทั้งหมดของ **แจ้งเตือนน้ำท่วมยะลา (`Yala Flood Alert`)** จัดหมวดหมู่ตามบทบาทเพื่อให้ค้นหาและตรวจสอบย้อนกลับได้รวดเร็ว

## 1. เอกสารปฏิบัติการหลัก (Living Files — อัปเดตต่อเนื่อง)
- [`../AGENTS.md`](../AGENTS.md) — Charter ระดับแอป v3.1 (Life-Safety Guardrails, Gates 1–3, Verify-Fix-Reverify)
- [`data-provenance.md`](data-provenance.md) — ทะเบียนแหล่งที่มา 5 แหล่งข้อมูล, เกณฑ์อุทกวิทยา, พิกัด, ขอบเขต, เบอร์ฉุกเฉิน และสถานะยืนยันศูนย์พักพิง
- [`tasks.md`](tasks.md) — Living Task Board (สถานะ Phase 0–Phase A+B, TestFlight `1.0.3+14`, งานที่รอ Founder)
- [`decisions.md`](decisions.md) — Living Decision Log (`DEC-001`–`DEC-028`)
- [`lessons-learned.md`](lessons-learned.md) — Error Memory & Regression Guardrails (`LL-001`–`LL-022`)

## 2. เอกสารฐาน & งานวิจัย (Baseline & Research)
- [`01-business-model-and-prd.md`](01-business-model-and-prd.md) — โมเดลสาธารณประโยชน์, บริบทภัย พ.ย. 2568, Personas, KPI, ความเสี่ยง
- [`02-data-discovery-report.md`](02-data-discovery-report.md) — แหล่งข้อมูลจริง 5 แหล่ง, ตาราง 14 สถานีวัดระดับน้ำ, หมู่บ้านเสี่ยง 10 ปี และ Fail-Closed
- [`03-system-architecture.md`](03-system-architecture.md) — สถาปัตยกรรม 10-min Pipeline → Supabase CDN → FCM → Flutter Offline-First & PDPA
- [`04-core-methodology.md`](04-core-methodology.md) — สูตร **`formula_version = 5`** (Layer 1 Water-Stage/Early Warning + Layer 2 Zone A/B/C + Parity Test Vectors)
- [`วิจัยระบบเตือนภัยน้ำท่วมยะลา-กรอบข้อมูลและเกณฑ์คำนวณ.md`](วิจัยระบบเตือนภัยน้ำท่วมยะลา-กรอบข้อมูลและเกณฑ์คำนวณ.md) — งานวิจัยเหตุการณ์ พ.ย. 2567–2568 (§2.1–2.2 อ้างอิงตรงโดย `backend/backtest_yala_2567_2568.py`)

## 3. สเปกฟีเจอร์ (Feature Specs)
- [`specs/README.md`](specs/README.md) — แม่แบบและสารบัญ Specs ทั้งหมด (`formula_version = 5` ล่าสุด: [`specs/spec-unified-impact-early-warning-v5.md`](specs/spec-unified-impact-early-warning-v5.md), [`specs/spec-p0-p2-startup-upgrade.md`](specs/spec-p0-p2-startup-upgrade.md))

## 4. คู่มือปล่อยแอปและประสานหน่วยงาน (`launch/`)
- [`launch/app-store-metadata.md`](launch/app-store-metadata.md) — App Store Connect Metadata, Privacy Label (`Data Not Collected`), App Review Notes (6 ข้อ)
- [`launch/founder-action-guide.md`](launch/founder-action-guide.md) — คู่มือ 6 ขั้นตอนสำหรับ Founder (GitHub, Supabase, Firebase/APNs, Xcode/TestFlight, App Store, ปภ.ยะลา)
- [`launch/phase2-cloud-setup-runbook.md`](launch/phase2-cloud-setup-runbook.md) — Runbook ตั้งค่า Supabase CDN, Migrations (`0001`/`0002`), Release Build
- [`launch/ddpm-yala-verification-letter.md`](launch/ddpm-yala-verification-letter.md) — หนังสือ/ข้อความขอความอนุเคราะห์ยืนยันศูนย์พักพิงและเบอร์ตรง 7 อำเภอจาก ปภ.ยะลา

## 5. รายงานตรวจสอบ QA & Backtest (`qa/`)
- [`qa/audit-2026-12-02-phase-ab-overhaul.md`](qa/audit-2026-12-02-phase-ab-overhaul.md) — ล่าสุด: Phase A+B Overhaul (`1.0.3+14`, `makubex-qa` **`GO`** + `makubex-user-tester` **`PASS`**)
- [`qa/audit-2026-12-01-high5-life-safety.md`](qa/audit-2026-12-01-high5-life-safety.md) — ปิด 5 HIGH Life-Safety Findings (`1.0.2+12`, **`GO`** / **`PASS`**)
- [`qa/audit-2026-12-01-p0-shared-supabase-hardening.md`](qa/audit-2026-12-01-p0-shared-supabase-hardening.md) — P0 Shared Supabase Hardening (`HISTORY_RETENTION_COUNT=72` + `0002` migration, **`GO`**)
- [`qa/backtest-yala-2567-2568.md`](qa/backtest-yala-2567-2568.md) — Historical Flood Replay Backtest 2567–2568 (`formula_version = 5`, `POD=1.00 / FAR=0.00 / CSI=1.00`)
- [`qa/archive-audit-history.md`](qa/archive-audit-history.md) — รวมประวัติ QA Audit รอบก่อนหน้าทั้ง 11 ฉบับ (`2026-11-23` ถึง `2026-11-29` รวม Product Readiness 5 HIGH)

## 6. เอกสารเก็บถาวร (`archive/`)
- [`archive/PRD-yala-flood-app.md`](archive/PRD-yala-flood-app.md) — สรุป PRD ฉบับเริ่มต้น (23 พ.ย. 2568 · ถูกแทนที่ด้วย `01`–`04` และ `DEC-010`–`DEC-028`)
