import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yala_flood_app/config/app_config.dart';
import 'package:yala_flood_app/services/local_store.dart';
import 'package:yala_flood_app/services/notification_service.dart';
import 'package:yala_flood_app/services/sha256_util.dart';
import 'package:yala_flood_app/services/snapshot_service.dart';

Map<String, dynamic> _validSnapshotMap({
  String hash = 'abc123def456',
  double stationLat = 6.54,
  double stationLon = 101.28,
}) {
  return {
    'schema_version': 2,
    'formula_version': 2,
    'generated_at': '2026-12-01T14:00:00+07:00',
    'province': {'code': '95', 'name': 'ยะลา', 'name_en': 'Yala'},
    'content_hash': hash,
    'amphoes': [
      for (final amp in AppConfig.riskAmphoeTh)
        {
          'amphoe': amp,
          'assessment': {'level': 1, 'score': 10.0, 'should_push': false},
        },
    ],
    'stations': [
      {
        'code': 'PAT002',
        'name': 'สะพานท่าสาป',
        'lat': stationLat,
        'lon': stationLon,
      },
    ],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Security & Fail-Closed Hardening', () {
    test('SnapshotService ปฏิเสธพิกัดนอกเขตจังหวัดยะลาแบบ Fail-Closed', () {
      expect(
        SnapshotService.isValidYalaSnapshot(_validSnapshotMap()),
        isTrue,
      );
      expect(
        SnapshotService.isValidYalaSnapshot(
          _validSnapshotMap(stationLat: 13.75, stationLon: 100.50),
        ),
        isFalse,
      );
      expect(
        SnapshotService.isValidYalaSnapshot(
          _validSnapshotMap(stationLat: 6.54, stationLon: 99.10),
        ),
        isFalse,
      );
      // Malformed string coordinate must fail closed (return false, never throw TypeError)
      final badTypeMap = _validSnapshotMap();
      (badTypeMap['stations'] as List).first['lat'] = '6.54';
      expect(SnapshotService.isValidYalaSnapshot(badTypeMap), isFalse);
    });

    test('SnapshotService ปฏิเสธ CDN ที่ไม่ใช่ HTTPS (http://) ไม่เรียกเครือข่าย', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var networkCalls = 0;
      final client = MockClient((request) async {
        networkCalls++;
        return http.Response('{}', 200);
      });
      final service = SnapshotService(
        client: client,
        preferences: prefs,
        cdnBaseUrlOverride: 'http://insecure.example.com/snapshots',
      );
      final snap = await service.loadSnapshot();
      expect(networkCalls, 0);
      expect(snap, isNotNull); // falls back cleanly to bundled offline snapshot
      service.close();
    });

    test('SnapshotService ตรวจ manifest.json + latest.json แบบขนานและ Fail-Closed เมื่อแฮชไม่ตรง', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final validBody = jsonEncode(_validSnapshotMap(hash: 'goodhash999'));
      final validSha = sha256Hex(utf8.encode(validBody));
      final badManifest = jsonEncode({
        'schema_version': 2,
        'content_hash': 'tampered_hash',
        'snapshot_sha256': validSha,
      });
      final goodManifest = jsonEncode({
        'schema_version': 2,
        'content_hash': 'goodhash999',
        'snapshot_sha256': validSha,
      });

      // Case 1: hash mismatch → fail-closed (does not overwrite cache)
      final tamperedClient = MockClient((request) async {
        final body = request.url.path.endsWith('manifest.json')
            ? badManifest
            : validBody;
        return http.Response.bytes(
          utf8.encode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final tamperedSvc = SnapshotService(
        client: tamperedClient,
        preferences: prefs,
        cdnBaseUrlOverride: 'https://cdn.example.com/snapshots',
      );
      await tamperedSvc.loadSnapshot();
      expect(prefs.getString(AppConfig.cacheSnapshotKey), isNull);
      tamperedSvc.close();

      // Case 2: hash matches → accepted & cached
      final okClient = MockClient((request) async {
        final body = request.url.path.endsWith('manifest.json')
            ? goodManifest
            : validBody;
        return http.Response.bytes(
          utf8.encode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final okSvc = SnapshotService(
        client: okClient,
        preferences: prefs,
        cdnBaseUrlOverride: 'https://cdn.example.com/snapshots',
      );
      final snap = await okSvc.loadSnapshot();
      expect(snap, isNotNull);
      expect(snap!.sourceLabel, 'Supabase CDN (5 Sources)');
      expect(prefs.getString(AppConfig.cacheSnapshotKey), isNotNull);
      okSvc.close();
    });

    test('LocalStore.deleteAllUserData ลบข้อมูลส่วนบุคคล PDPA ครบทุกคีย์รวม Topic ที่บันทึกไว้', () async {
      SharedPreferences.setMockInitialValues({
        AppConfig.alertsPrefsKey: '[]',
        AppConfig.settingsPrefsKey: '{}',
        AppConfig.sosLogPrefsKey: '[]',
        AppConfig.gpsConsentPrefsKey: true,
        AppConfig.subscribedTopicPrefsKey: 'yala_flood_mueang_yala',
        AppConfig.pinnedLocationPrefsKey: '{"lat":6.54,"lng":101.28,"isGps":true}',
        AppConfig.communityDeviceSaltKey: '0123456789abcdef0123456789abcdef0123456789abcdef',
        AppConfig.communityLastReportAtKey: '2026-11-24T12:00:00Z',
      });
      final prefs = await SharedPreferences.getInstance();
      final store = LocalStore(prefs);

      await store.deleteAllUserData();

      expect(prefs.getString(AppConfig.alertsPrefsKey), isNull);
      expect(prefs.getString(AppConfig.settingsPrefsKey), isNull);
      expect(prefs.getString(AppConfig.sosLogPrefsKey), isNull);
      expect(prefs.getBool(AppConfig.gpsConsentPrefsKey), isNull);
      expect(prefs.getString(AppConfig.subscribedTopicPrefsKey), isNull);
      expect(prefs.getString(AppConfig.pinnedLocationPrefsKey), isNull);
      expect(prefs.getString(AppConfig.communityDeviceSaltKey), isNull);
      expect(prefs.getString(AppConfig.communityLastReportAtKey), isNull);
    });

    test('NotificationService มี FCM Topic ASCII ครบทั้ง 8 อำเภอของยะลา', () {
      final validFcmPattern = RegExp(r'^[a-zA-Z0-9\-_.~%]+$');
      expect(NotificationService.topicForAmphoe(null), 'yala_flood_all');
      for (final amphoe in AppConfig.riskAmphoeTh) {
        final topic = NotificationService.topicForAmphoe(amphoe);
        expect(topic, isNot('yala_flood_all'));
        expect(validFcmPattern.hasMatch(topic), isTrue);
      }
    });
  });
}
