# แจ้งเตือนน้ำท่วมยะลา (`Yala Flood Alert`) — Flutter iOS-First App

แอป Flutter iOS-First (`net.yala.floodapp` · `1.0.3+14`) แจ้งเตือนภัยน้ำท่วมล่วงหน้าเฉพาะจังหวัดยะลา (`province_code=95`, 8 อำเภอ, 58 ตำบล, 449 หมู่บ้าน) · ฟรี 100% · **0% UGC · `Data Not Collected`** · 4 ภาษา (`th/en/zh/ms`)

## สถาปัตยกรรมหลัก
- **CDN-First + Offline-First:** อ่าน `manifest.json` → ตรวจ raw-byte FIPS 180-4 SHA-256 (`sha256_util.dart`) + `schema_version == 2` + `province_code == "95"` + anti-rollback ก่อนลงไฟล์แคช (Fallback: Direct ThaiWater API / Bundled offline asset)
- **แผนที่ฐาน & ภูมิประเทศ:** `flutter_map` + OpenStreetMap (`https://tile.openstreetmap.org/{z}/{x}/{y}.png`, `User-Agent: YalaFloodAlert/1.0 (net.yala.floodapp)`) + GPU `ColorFiltered` Dark Mode + `CachingTileProvider` (`yala_map_tiles_v2`, 500 tiles) + ขอบเขตเว้าโค้ง GeoThai (8 อำเภอ/58 ตำบล) + โซนประมาณการ 449/449 หมู่บ้าน + สวิตช์ DEM Zone A/B/C
- **5 แท็บหลัก (`AppShell`):** `แผนที่` · `สถานการณ์` (การ์ดพยากรณ์ฝน + ปักหมุดอำเภอ + Critical Strip Lv 4–5 + `AmphoeDetailScreen` ครบทุกหมู่บ้าน) · `สถานีน้ำ` (14 สถานี + กราฟ 7 วัน + ระยะเหลือถึงตลิ่ง) · `ฉุกเฉิน` (Segmented: เบอร์ฉุกเฉินยืนยันแล้ว / ศูนย์พักพิงพร้อมกล่องเตือนศูนย์ประวัติ) · `ตั้งค่า` (4 ภาษา, ธีม `system/light/dark`, โหมดตัวอักษรใหญ่, คู่มือออฟไลน์, ลบข้อมูล PDPA)
- **ความสามารถเพิ่มเติม:** Family Watchlist 5 จุด (ในเครื่อง), 1-Tap LINE Share Card (0% PII), Offline Voice Briefing (`AVSpeechSynthesizer` 4 ภาษา), Multi-Topic FCM Push + Deep Link (`yalaflood://stations`, `/alerts`, `/sos`, `/shelters`, `/station/<code>`)

## โครงสร้าง `lib/`
- `config/app_config.dart` — ค่าคงที่ `province_code=95`, Yala bbox, `formulaVersion=5`, เกณฑ์ `PAT002`/`FOP045`, เบอร์ฉุกเฉินยืนยันแล้ว
- `models/` — `station`, `alert`, `alert_settings`, `risk_level`, `flood_snapshot`, `saved_place`, `shelter`, `yala_geo`
- `services/` — `snapshot_service`, `sha256_util`, `thai_water_service`, `alert_engine` (`assessV5` 100% Python parity), `caching_tile_provider`, `disk_cache_{io,stub}`, `local_store`, `notification_service`, `voice_briefing_service`, `deep_link_service`
- `state/alert_provider.dart` — State กลาง (`Provider`), Zone A/B/C exposure matrix, Isolate `compute()` GeoJSON parsing
- `screens/` — `app_shell`, `home_screen`, `alerts_screen`, `amphoe_detail_screen`, `stations_screen`, `station_detail_screen`, `emergency_screen`, `guide_screen`, `settings_screen`
- `widgets/` — `station_marker`, `risk_badge`, `flood_status_widgets`, `family_watch_strip`, `onboarding_sheet`, `share_status_sheet`

## คำสั่งทดสอบและ Build (จาก `apps/yala-flood/mobile/app/`)

```bash
export PATH="/Users/tokyo/flutter-sdk/bin:$PATH"
flutter pub get
flutter analyze --no-pub     # 0 issues
flutter test --no-pub        # +120 All tests passed (incl. 375pt @ 1.35x Light & Dark)
open ios/Runner.xcworkspace  # Xcode Build / Archive / TestFlight
```

*หมายเหตุ: Android release track ถูกชะลอไว้ตามคำสั่ง Founder จนกว่าฝั่ง Apple App Store จะเรียบร้อย*
