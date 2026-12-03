# คู่มือขั้นตอนสำหรับ Founder (ส่วนที่ต้องดำเนินการด้วยตนเอง)

> **แอป:** แจ้งเตือนน้ำท่วมยะลา (`Yala Flood Alert`) · **Bundle ID:** `net.yala.floodapp` · **ต้นทุน:** ฿0/เดือน (GitHub Free + Supabase Free + Firebase Spark + 5 Public APIs) · คงที่เฉพาะ Apple Developer Program (\$99/ปี)

---

## ขั้นตอนที่ 1 — GitHub & Legal Web Pages (PDPA / Terms)
1. สร้าง Repo บน [github.com/new](https://github.com/new) (เลือก **Public** เพื่อใช้ GitHub Pages ฟรี) แล้ว Push โค้ด:
   ```bash
   cd "/Users/tokyo/Documents/Makubex/apps/yala-flood"
   git remote add origin https://github.com/<ชื่อผู้ใช้ของคุณ>/yala-flood-watch.git
   git push -u origin main
   ```
2. เปิด **Settings → Pages → Source: `GitHub Actions`** → รัน workflow **`deploy-legal-web-pages`** เพื่อรับ URL สาธารณะ:
   - `https://<user>.github.io/yala-flood-watch/` (`privacy.html`, `terms.html`, `guide.html`)

## ขั้นตอนที่ 2 — Supabase Free Tier CDN & GitHub Secrets
1. สร้างโปรเจกต์ที่ [supabase.com](https://supabase.com) (Region: **`Southeast Asia (Singapore)`**, Free) → รัน SQL ใน **SQL Editor**:
   - `supabase/migrations/0001_initial_yala_flood_schema.sql` (bucket `snapshots` read-only + schema)
   - `supabase/migrations/0002_drop_legacy_ugc_view.sql` (ลบ legacy UGC view + revoke anon RPC ตามนโยบาย 0% UGC / Shared Project #2)
2. คัดลอก **Project URL** (`SUPABASE_URL`) และ **service_role secret key** (`SUPABASE_SERVICE_ROLE_KEY`, *ห้ามใส่ในแอปมือถือ!*) ไปเพิ่มที่ **GitHub → Settings → Secrets → Actions**
3. รัน workflow **`yala-flood-data-pipeline`** → ตรวจ `https://<project-ref>.supabase.co/storage/v1/object/public/snapshots/latest.json` (อัปเดตอัตโนมัติ **ทุก 10 นาที ตลอด 24 ชม.** พร้อม Retention Pruning 72 รอบ)

## ขั้นตอนที่ 3 — Firebase + APNs สำหรับ Push Notification รายอำเภอ
1. สมัคร Apple Developer Program (\$99/ปี) → สร้าง **APNs Auth Key (`.p8`)** ที่ **Certificates, Identifiers & Profiles → Keys** (เก็บไฟล์ `.p8`, **Key ID**, **Team ID**)
2. สร้างโปรเจกต์บน [console.firebase.google.com](https://console.firebase.google.com) (Spark ฟรี) → **Add app → iOS (`net.yala.floodapp`)**:
   - วาง **`GoogleService-Info.plist`** ที่ `/Users/tokyo/Documents/Makubex/apps/yala-flood/mobile/app/ios/Runner/GoogleService-Info.plist`
   - อัปโหลด **`.p8`** + Key ID + Team ID ที่ **Project Settings → Cloud Messaging → Apple app configuration**
3. สร้าง Service Account Private Key (`.json`) → ใส่ใน GitHub Secret ชื่อ **`FIREBASE_SERVICE_ACCOUNT_JSON`** เพื่อส่ง Push รายอำเภอ (`yala_flood_<amphoe>`, `yala_flood_all`)

## ขั้นตอนที่ 4 — Xcode Signing, Preflight & TestFlight
1. เปิด Xcode:
   ```bash
   open "/Users/tokyo/Documents/Makubex/apps/yala-flood/mobile/app/ios/Runner.xcworkspace"
   ```
2. **Runner → Signing & Capabilities:** ติ๊ก **Automatically manage signing**, เลือก Team, ตั้ง Bundle ID `net.yala.floodapp`, เปิด **Push Notifications** + **Background Modes → Remote notifications**, ตรวจว่า `PrivacyInfo.xcprivacy` และ `GoogleService-Info.plist` อยู่ใน Target `Runner`
3. รัน Preflight + Build Release IPA:
   ```bash
   cd "/Users/tokyo/Documents/Makubex/apps/yala-flood/mobile/app"
   chmod +x scripts/release_preflight.sh
   ./scripts/release_preflight.sh "https://<project-ref>.supabase.co/storage/v1/object/public/snapshots"
   ```
4. ทดสอบบน iPhone จริงผ่าน TestFlight: แผนที่ 3 ระดับ (อำเภอ→ตำบล→หมู่บ้าน), สวิตช์ DEM, เสียง/Notification, 4 ภาษา, โหมดตัวอักษรใหญ่, โหมดเครื่องบิน (Offline + โทร 1784), ลิงก์ Google Maps/LINE/FB

## ขั้นตอนที่ 5 — Apple App Store Connect
1. เข้า [appstoreconnect.apple.com](https://appstoreconnect.apple.com) → ใช้ข้อความ/Privacy Label (`Data Not Collected`)/Review Notes จาก [`app-store-metadata.md`](app-store-metadata.md)
2. อัปโหลดภาพหน้าจอ (6.3"/6.9" iPhone + 13" iPad), เลือก Build จาก TestFlight ที่ผ่าน Gate 3, ตั้งราคา **Free (\$0)** → กด **Add for Review**

## ขั้นตอนที่ 6 — ประสานยืนยันข้อมูลทางการกับ ปภ.ยะลา
- ส่งข้อความจาก [`ddpm-yala-verification-letter.md`](ddpm-yala-verification-letter.md) ไปที่ **ปภ.ยะลา** (`073-203559` / LINE `@1784DDPM`) และ **ปภ.เทศบาลนครยะลา** (`073-212345` / LINE `@yalacity`) เพื่อยืนยันพิกัดศูนย์พักพิง 8 อำเภอและเบอร์ตรง 7 อำเภอรอบนอก (เมื่ออัปเดต `backend/registry/shelters.yaml` และ `contacts.yaml` แอปจะรับข้อมูลใหม่ผ่าน CDN ได้ทันที)
