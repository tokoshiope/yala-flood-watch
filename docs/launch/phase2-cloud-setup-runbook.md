# Phase 2 Cloud Bridge & iOS TestFlight Setup Runbook

คู่มือสรุปคำสั่งสำหรับเชื่อมต่อ **Supabase Free Tier CDN + GitHub Pages + Xcode/TestFlight** ที่ต้นทุน **฿0/เดือน** *(ขั้นตอนละเอียดสำหรับ Founder ดู [`founder-action-guide.md`](founder-action-guide.md))*

---

## 1. Supabase Free Tier & Migrations (Shared Project #2 Guardrail)
1. สร้างโปรเจกต์ที่ [supabase.com](https://supabase.com) (Region: **Southeast Asia — Singapore**) → รันใน **SQL Editor**:
   - `supabase/migrations/0001_initial_yala_flood_schema.sql` (bucket `snapshots` public read-only + schema)
   - `supabase/migrations/0002_drop_legacy_ugc_view.sql` (ลบ `public_community_reports` view + revoke anon `submit_community_report` · 0% UGC · 0 Security Advisor ERRORS)
   - **คำเตือน:** ห้ามรัน `supabase db reset` และห้ามลบ bucket/ตารางของ `EV in 1` บน Shared Project #2
2. เพิ่ม GitHub Secrets: `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` (*server-side เท่านั้น*), และ `FIREBASE_SERVICE_ACCOUNT_JSON`

## 2. GitHub Actions & Legal Web
- **Settings → Pages → Source: GitHub Actions** → รัน `deploy-legal-web-pages` (ได้ URL `privacy.html`, `terms.html`, `guide.html`)
- รัน `yala-flood-data-pipeline` (`workflow_dispatch`) เพื่อทดสอบอัปโหลด snapshot + Retention Pruning (`keep_history=72`)

## 3. Build Flutter iOS เชื่อม Supabase CDN จริง
```bash
export PATH="/Users/tokyo/flutter-sdk/bin:$PATH"
cd "/Users/tokyo/Documents/Makubex/apps/yala-flood/mobile/app"

flutter build ios --release \
  --dart-define=YALA_SNAPSHOT_CDN_BASE=https://<your-project>.supabase.co/storage/v1/object/public/snapshots
```
- เปิด `mobile/app/ios/Runner.xcworkspace` ใน Xcode → ตั้ง Team & Bundle ID `net.yala.floodapp` → **Product → Archive → Distribute App → TestFlight** (หลังผ่าน Gate 3 Sign-Off)

## 4. รายการรอยืนยันจากทางราชการ (Zero-Hallucination Checklist)
- [ ] ยืนยันพิกัดหน้าประตูศูนย์พักพิง 5 แห่งในเทศบาลนครยะลา + รายชื่อ/พิกัดอีก 7 อำเภอกับ ปภ.ยะลา (`073-203559`)
- [ ] ยืนยันเบอร์ตรงที่ว่าการอำเภอ/ปภ.ท้องถิ่นอีก 7 อำเภอใน `backend/registry/contacts.yaml`
- [x] ตั้งค่า `GoogleService-Info.plist` + APNs Key + `FIREBASE_SERVICE_ACCOUNT_JSON` สำหรับ FCM Topic รายอำเภอ (`yala_flood_<amphoe>`)
