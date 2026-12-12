import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yala_flood_app/l10n/app_strings.dart';
import 'package:yala_flood_app/models/alert_settings.dart';
import 'package:yala_flood_app/models/flood_snapshot.dart';
import 'package:yala_flood_app/models/risk_level.dart';
import 'package:yala_flood_app/models/station.dart';
import 'package:yala_flood_app/screens/guide_screen.dart';
import 'package:yala_flood_app/screens/emergency_screen.dart';
import 'package:yala_flood_app/screens/station_detail_screen.dart';
import 'package:yala_flood_app/services/alert_engine.dart';
import 'package:yala_flood_app/services/sha256_util.dart';
import 'package:yala_flood_app/services/snapshot_service.dart';
import 'package:yala_flood_app/services/thai_water_service.dart';
import 'package:yala_flood_app/state/alert_provider.dart';

Map<String, dynamic> _buildValidSnapshot({
  required String generatedAt,
  required String contentHash,
  bool stationStale = false,
  int situationLevel = 3,
}) {
  final amphoes = [
    for (final name in [
      'เมืองยะลา',
      'เบตง',
      'บันนังสตา',
      'ธารโต',
      'ยะหา',
      'รามัน',
      'กาบัง',
      'กรงปินัง',
    ])
      {
        'amphoe': name,
        'basin': 'ลุ่มน้ำปัตตานี',
        'assessment': {
          'level': 1,
          'score': 0.0,
          'label_th': 'ปกติ',
          'action_th': 'ติดตามปกติ',
        },
        'rain': {'max_rain_1h_mm': 0.0, 'max_rain_24h_mm': 0.0},
        'weather_forecast': {'forecast_24h_mm': 0.0, 'forecast_72h_mm': 0.0},
      },
  ];
  return {
    'schema_version': 2,
    'formula_version': 5,
    'generated_at': generatedAt,
    'content_hash': contentHash,
    'province': {'code': '95', 'name': 'ยะลา'},
    'amphoes': amphoes,
    'stations': [
      {
        'id': 1,
        'oldcode': 'PAT002',
        'name': 'เมืองยะลา',
        'amphoe': 'เมืองยะลา',
        'lat': 6.675,
        'lon': 101.286,
        'level_msl': 12.60,
        'previous_msl': 12.60,
        'bank_m': 13.85,
        'situation_level': situationLevel,
        'observed_at': '2026-12-01 13:50',
        'stale': stationStale,
        'delta_hours': 1.0,
      },
    ],
  };
}

class _AlwaysFailThaiWaterService extends ThaiWaterService {
  @override
  Future<StationFetchResult> fetch({bool forceRefresh = false}) async {
    throw ThaiWaterException(messageTh: 'offline');
  }
}

void main() {
  group('HIGH-1: Stale overflow suppression & offline cached non-re-evaluation', () {
    test('Station.fromSnapshotJson propagates stale flag and suppresses danger riskLevel', () {
      final st = Station.fromSnapshotJson({
        'id': 1,
        'oldcode': 'AGED01',
        'name': 'สถานีเก่า',
        'amphoe': 'เมืองยะลา',
        'lat': 6.675,
        'lon': 101.286,
        'level_msl': 15.0,
        'bank_m': 13.85,
        'situation_level': 5,
        'observed_at': '2026-11-28 10:00',
        'stale': true,
      });
      expect(st.isStale(), isTrue);
      expect(st.riskLevel, RiskLevel.unknown);
    });

    test('AlertEngine.assessV5 and evaluate suppress stale situation_level=5', () {
      const engine = AlertEngine();
      final res = engine.assessV5(
        levelMsl: 15.0,
        previousMsl: 14.9,
        bankM: 13.85,
        watchM: 13.30,
        criticalM: 13.85,
        situationLevel: 5,
        stale: true,
      );
      expect(res.level, AlertLevel.normal);
      expect(res.shouldPush, isFalse);
      expect(res.confidence, 'low');
      expect(res.flags, contains('stale_agency_overflow_suppressed'));

      final staleStation = Station.fromSnapshotJson({
        'id': 1,
        'oldcode': 'AGED01',
        'name': 'สถานีเก่า',
        'amphoe': 'เมืองยะลา',
        'lat': 6.675,
        'lon': 101.286,
        'level_msl': 15.0,
        'bank_m': 13.85,
        'situation_level': 5,
        'stale': true,
      });
      final alerts = engine.evaluate(stations: [staleStation]);
      expect(alerts, isEmpty);

      // Direct ThaiWater fallback station (staleFromSnapshot == null) with >60 min old datetime
      // MUST NOT fall through to baseRisk and emit a stale Danger alert!
      final now = DateTime.utc(2026, 12, 1, 7, 0); // 14:00 ICT
      final directStale = Station(
        id: 2,
        code: 'PAT002',
        nameTh: 'เมืองยะลา',
        amphoeTh: 'เมืองยะลา',
        waterLevelMsl: 15.0,
        leftBank: 13.85,
        situationLevel: 5,
        datetime: '2026-12-01 11:00', // 3 hours old
      );
      expect(directStale.isStale(now: now), isTrue);
      expect(engine.evaluate(stations: [directStale], now: now), isEmpty);

      // Cached snapshot station with staleFromSnapshot == false MUST still become stale when wall-clock ages!
      final agedCached = Station.fromSnapshotJson({
        'id': 3,
        'oldcode': 'PAT002',
        'name': 'เมืองยะลา',
        'amphoe': 'เมืองยะลา',
        'level_msl': 15.0,
        'bank_m': 13.85,
        'situation_level': 5,
        'observed_at': '2026-11-29 14:00',
        'stale': false,
      });
      expect(agedCached.isStale(now: now), isTrue);
      expect(engine.evaluate(stations: [agedCached], now: now), isEmpty);
    });

    test('AlertProvider does NOT synthesize new alerts when falling back to cached snapshot or updating settings offline', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cachedSnap = _buildValidSnapshot(
        generatedAt: '2026-11-28T10:00:00+07:00',
        contentHash: 'abc123',
        stationStale: false,
        situationLevel: 5,
      );
      await prefs.setString('yala_flood_snapshot_v1', jsonEncode(cachedSnap));

      final mockClient = MockClient((_) async => http.Response('offline', 503));
      final snapService = SnapshotService(
        client: mockClient,
        preferences: prefs,
        cdnBaseUrlOverride: 'https://cdn.example.com/snapshots',
        useDiskCache: false,
      );

      final provider = AlertProvider(
        waterService: _AlwaysFailThaiWaterService(),
        snapshotService: snapService,
      );
      await provider.refresh();
      expect(provider.source, WaterSource.cache);
      expect(provider.alerts, isEmpty);

      // Updating settings while offline must ALSO not synthesize phantom alerts
      provider.updateSettings(const AlertSettings(languageCode: 'en'));
      expect(provider.alerts, isEmpty);
    });
  });

  group('HIGH-2: Pure-Dart SHA-256 & Manifest-pointer validate-before-cache', () {
    test('sha256Hex matches NIST FIPS 180-4 test vectors', () {
      expect(
        sha256Hex(utf8.encode('')),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256Hex(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        sha256Hex(utf8.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('SnapshotService fetches immutable pointer, verifies real SHA-256, and blocks tampering & rollback', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final newerSnap = _buildValidSnapshot(
        generatedAt: '2026-12-01T14:00:00+07:00',
        contentHash: 'hash_new_1234',
      );
      final newerText = jsonEncode(newerSnap);
      final newerBytes = utf8.encode(newerText);
      final newerSha = sha256Hex(newerBytes);
      final pointerPath = 'history/snapshot-20261201-140000-abcdef12.json';

      var fetchedPointer = false;
      final okClient = MockClient((req) async {
        if (req.url.path.endsWith('/manifest.json')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'schema_version': 2,
                'content_hash': 'hash_new_1234',
                'snapshot_sha256': newerSha,
                'snapshot_path': pointerPath,
              }),
            ),
            200,
          );
        }
        if (req.url.path.endsWith('/$pointerPath')) {
          fetchedPointer = true;
          return http.Response.bytes(newerBytes, 200);
        }
        return http.Response('not found', 404);
      });

      final service = SnapshotService(
        client: okClient,
        preferences: prefs,
        cdnBaseUrlOverride: 'https://cdn.example.com/snapshots',
        useDiskCache: false,
      );
      final snap = await service.fetchRemoteSnapshot();
      expect(snap, isNotNull);
      expect(fetchedPointer, isTrue);

      // Tampered bytes (snapshot_sha256 mismatch) -> must return null and NOT overwrite cache
      final tamperedClient = MockClient((req) async {
        if (req.url.path.endsWith('/manifest.json')) {
          return http.Response(
            jsonEncode({
              'schema_version': 2,
              'content_hash': 'hash_new_1234',
              'snapshot_sha256': '0' * 64,
              'snapshot_path': pointerPath,
            }),
            200,
          );
        }
        return http.Response(newerText, 200);
      });
      final tamperedService = SnapshotService(
        client: tamperedClient,
        preferences: prefs,
        cdnBaseUrlOverride: 'https://cdn.example.com/snapshots',
        useDiskCache: false,
      );
      expect(await tamperedService.fetchRemoteSnapshot(), isNull);

      // Anti-rollback: older snapshot must be rejected when newer snapshot is cached
      final olderSnap = _buildValidSnapshot(
        generatedAt: '2026-12-01T13:00:00+07:00',
        contentHash: 'hash_old_0000',
      );
      final olderText = jsonEncode(olderSnap);
      final olderBytes = utf8.encode(olderText);
      final olderSha = sha256Hex(olderBytes);
      final rollbackClient = MockClient((req) async {
        if (req.url.path.endsWith('/manifest.json')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'schema_version': 2,
                'content_hash': 'hash_old_0000',
                'snapshot_sha256': olderSha,
                'snapshot_path': 'history/snapshot-20261201-130000-00000000.json',
              }),
            ),
            200,
          );
        }
        return http.Response.bytes(olderBytes, 200);
      });
      final rollbackService = SnapshotService(
        client: rollbackClient,
        preferences: prefs,
        cdnBaseUrlOverride: 'https://cdn.example.com/snapshots',
        useDiskCache: false,
      );
      expect(await rollbackService.fetchRemoteSnapshot(), isNull);
    });

    test('Gate 2 (DEC-031): rejects missing/wrong-type schema_version and empty CDN snapshot_sha256', () async {
      final validSnap = _buildValidSnapshot(
        generatedAt: '2026-12-08T14:00:00+07:00',
        contentHash: 'hash_strict_v2',
      );
      expect(SnapshotService.isValidYalaSnapshot(validSnap), isTrue);

      // Missing schema_version must be rejected
      final missingSchema = Map<String, dynamic>.from(validSnap)..remove('schema_version');
      expect(SnapshotService.isValidYalaSnapshot(missingSchema), isFalse);

      // Wrong-type schema_version (string "2") must be rejected
      final stringSchema = Map<String, dynamic>.from(validSnap)..['schema_version'] = '2';
      expect(SnapshotService.isValidYalaSnapshot(stringSchema), isFalse);

      // CDN v2 manifest with empty snapshot_sha256 must be rejected fail-closed
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final snapBytes = utf8.encode(jsonEncode(validSnap));
      var snapshotFetches = 0;
      final emptyShaClient = MockClient((req) async {
        if (req.url.path.endsWith('/manifest.json')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'schema_version': 2,
                'content_hash': 'hash_strict_v2',
                'snapshot_sha256': '',
                'snapshot_path': 'history/snapshot-20261208-140000-abcdef12.json',
              }),
            ),
            200,
          );
        }
        snapshotFetches++;
        return http.Response.bytes(snapBytes, 200);
      });
      final service = SnapshotService(
        client: emptyShaClient,
        preferences: prefs,
        cdnBaseUrlOverride: 'https://cdn.example.com/snapshots',
        useDiskCache: false,
      );
      expect(await service.fetchRemoteSnapshot(), isNull);
      expect(snapshotFetches, 0);
    });
  });

  group('HIGH-3: Time-to-bank deltaHours cadence parity', () {
    test('assessV5 scales dH by deltaHours (10-min vs 1-hr vs unknown)', () {
      const engine = AlertEngine();
      final res10m = engine.assessV5(
        levelMsl: 12.65,
        previousMsl: 12.55,
        bankM: 13.85,
        watchM: 12.50,
        criticalM: 13.85,
        situationLevel: 3,
        stale: false,
        deltaHours: 10.0 / 60.0,
      );
      expect(res10m.timeToBankH, closeTo(2.0, 0.05));
      expect(res10m.level, AlertLevel.high);

      final res1h = engine.assessV5(
        levelMsl: 12.65,
        previousMsl: 12.55,
        bankM: 13.85,
        watchM: 12.50,
        criticalM: 13.85,
        situationLevel: 3,
        stale: false,
        deltaHours: 1.0,
      );
      expect(res1h.timeToBankH, closeTo(12.0, 0.05));
      expect(res1h.level, AlertLevel.warning);

      final resUnknown = engine.assessV5(
        levelMsl: 12.65,
        previousMsl: 12.55,
        bankM: 13.85,
        watchM: 12.50,
        criticalM: 13.85,
        situationLevel: 3,
        stale: false,
        deltaHours: null,
      );
      expect(resUnknown.timeToBankH, isNull);
    });
  });

  group('HIGH-5: PEA electrical safety copy & Historical shelter navigation guard', () {
    test('Level 4 electrical guidance includes dry-hands condition across all 4 languages', () {
      expect(AlertLevel.high.guidanceTh, isNot(contains('หากน้ำเริ่มเข้าพื้นที่')));
      expect(AlertLevel.high.guidanceTh, contains('ก่อนน้ำเข้าถึงตัวบ้าน'));
      expect(AlertLevel.high.guidanceTh, contains('1129'));

      final thaiCharRe = RegExp(r'[\u0E00-\u0E7F]');
      for (final lang in const ['th', 'en', 'zh', 'ms']) {
        final s = AppStrings(lang);
        final act = s.alertLevelAction(4);
        expect(act, contains('1129'));
        final staleGuid = s.stationGuidance(RiskLevel.unknown, 'เมืองยะลา');
        expect(staleGuid, contains('073-203559'));
        expect(staleGuid, isNot(equals(s.alertLevelAction(1))));
        if (lang != 'th') {
          expect(thaiCharRe.hasMatch(act), isFalse, reason: 'Thai leaked in $lang');
          expect(thaiCharRe.hasMatch(staleGuid), isFalse, reason: 'Thai leaked in staleGuidance $lang');
        }
      }
    });

    testWidgets('GuideScreen Evacuation tab includes PEA 1129 in all 4 languages', (tester) async {
      for (final lang in const ['th', 'en', 'zh', 'ms']) {
        final provider = AlertProvider(waterService: _AlwaysFailThaiWaterService());
        provider.updateSettings(AlertSettings(languageCode: lang));
        await tester.pumpWidget(
          ChangeNotifierProvider<AlertProvider>.value(
            value: provider,
            child: const MaterialApp(home: GuideScreen(initialTab: 1)),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('1129'),
          findsAtLeastNWidgets(1),
          reason: 'GuideScreen missing PEA 1129 in $lang',
        );
      }
    });

    for (final brightness in [Brightness.light, Brightness.dark]) {
      testWidgets(
        'SheltersScreen guards historical shelter map with confirmation dialog at 375x812 1.35x (${brightness.name})',
        (tester) async {
          tester.view.physicalSize = const Size(375, 812);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() => tester.view.resetPhysicalSize());

          final provider = AlertProvider(waterService: _AlwaysFailThaiWaterService());
          await tester.pumpWidget(
            ChangeNotifierProvider<AlertProvider>.value(
              value: provider,
              child: MaterialApp(
                theme: ThemeData(brightness: brightness, useMaterial3: true),
                builder: (ctx, child) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(
                    textScaler: const TextScaler.linear(1.35),
                  ),
                  child: child!,
                ),
                home: const EmergencyScreen(
                  initialSegment: EmergencySegment.shelters,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Scroll down to an isHistoricalUnconfirmed shelter card
          final refBtn = find.text('ดูตำแหน่งอ้างอิง');
          await tester.scrollUntilVisible(
            refBtn,
            300,
            scrollable: find.byType(Scrollable).last,
          );
          await tester.pumpAndSettle();

          expect(refBtn, findsAtLeastNWidgets(1));
          await tester.tap(refBtn.first);
          await tester.pumpAndSettle();

          expect(find.text('สถานที่อ้างอิงเดิม — รอยืนยันเปิดรับ'), findsOneWidget);
          expect(find.textContaining('โทรยืนยันก่อนเดินทาง'), findsOneWidget);
          expect(find.textContaining('073-203559'), findsAtLeastNWidgets(1));
          expect(find.text('เปิดแผนที่อ้างอิง'), findsOneWidget);
        },
      );
    }

    testWidgets(
      'StationDetailScreen renders stale badge & neutral guidance (no Level 5 danger) for aged overflow station',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final cachedSnap = _buildValidSnapshot(
          generatedAt: '2026-11-28T10:00:00+07:00',
          contentHash: 'aged_overflow_hash',
          stationStale: false,
          situationLevel: 5,
        );
        (cachedSnap['stations'] as List)[0]['level_msl'] = 15.0;
        (cachedSnap['stations'] as List)[0]['remaining_to_bank_m'] = -1.15;
        (cachedSnap['stations'] as List)[0]['observed_at'] = '2026-11-28 10:00';
        await prefs.setString('yala_flood_snapshot_v1', jsonEncode(cachedSnap));

        final snapService = SnapshotService(
          client: MockClient((_) async => http.Response('offline', 503)),
          preferences: prefs,
          cdnBaseUrlOverride: 'https://cdn.example.com/snapshots',
          useDiskCache: false,
        );
        final provider = AlertProvider(
          waterService: _AlwaysFailThaiWaterService(),
          snapshotService: snapService,
        );
        await tester.runAsync(() => provider.refresh());

        await tester.pumpWidget(
          ChangeNotifierProvider<AlertProvider>.value(
            value: provider,
            child: const MaterialApp(home: StationDetailScreen(stationCode: 'PAT002')),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('ข้อมูลเก่า (>1 ชม.)'), findsOneWidget);
        expect(find.text('อันตราย'), findsNothing);
        // Scroll down to _GuidanceCard
        final guidanceFinder = find.textContaining('ไม่สามารถประเมินสถานะล่าสุดได้');
        await tester.scrollUntilVisible(
          guidanceFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(guidanceFinder, findsOneWidget);
        expect(find.textContaining('อพยพทันทีไปยังศูนย์พักพิงชั่วคราว'), findsNothing);
      },
    );
  });

  group('Phase 2 P0-LifeSafety: Station fail-closed staleness & direct-fallback amphoe parity', () {
    test('Station.isStale fails closed on null/empty datetime and riskLevelAt suppresses stale danger', () {
      const noTime = Station(
        id: 10,
        code: 'PAT002',
        nameTh: 'เมืองยะลา',
        amphoeTh: 'เมืองยะลา',
        waterLevelMsl: 15.0,
        leftBank: 13.85,
        situationLevel: 5,
        datetime: null,
      );
      expect(noTime.isStale(), isTrue);
      expect(noTime.riskLevel, RiskLevel.unknown);

      const emptyTime = Station(
        id: 11,
        code: 'PAT002',
        nameTh: 'เมืองยะลา',
        amphoeTh: 'เมืองยะลา',
        waterLevelMsl: 15.0,
        leftBank: 13.85,
        situationLevel: 5,
        datetime: '   ',
      );
      expect(emptyTime.isStale(), isTrue);
      expect(emptyTime.riskLevel, RiskLevel.unknown);

      // Direct fallback station (staleFromSnapshot == null) with >60 min old datetime -> unknown
      final now = DateTime.utc(2026, 12, 11, 7, 0); // 14:00 ICT
      const agedDirect = Station(
        id: 12,
        code: 'PAT002',
        nameTh: 'เมืองยะลา',
        amphoeTh: 'เมืองยะลา',
        waterLevelMsl: 15.0,
        leftBank: 13.85,
        situationLevel: 5,
        datetime: '2026-12-11 11:00', // 3h old
      );
      expect(agedDirect.isStale(now: now), isTrue);
      expect(agedDirect.riskLevelAt(now: now), RiskLevel.unknown);

      // Fresh direct fallback station at `now` -> danger (Lv 5)
      const freshDirect = Station(
        id: 13,
        code: 'PAT002',
        nameTh: 'เมืองยะลา',
        amphoeTh: 'เมืองยะลา',
        waterLevelMsl: 15.0,
        leftBank: 13.85,
        situationLevel: 5,
        datetime: '2026-12-11 13:50', // 10m old
      );
      expect(freshDirect.isStale(now: now), isFalse);
      expect(freshDirect.riskLevelAt(now: now), RiskLevel.danger);
    });

    test('AlertProvider direct ThaiWater fallback bypasses stale _snapshot.amphoes in amphoeAlertLevel', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      // Seed an aged Lv 1 cached snapshot in prefs
      final staleSnap = _buildValidSnapshot(
        generatedAt: '2026-12-10T08:00:00+07:00',
        contentHash: 'stale_lv1_hash',
        stationStale: false,
        situationLevel: 3,
      );
      await prefs.setString('yala_flood_snapshot_v2', jsonEncode(staleSnap));

      // CDN fails -> direct ThaiWater API returns a live Lv 5 flood in เมืองยะลา
      final now = DateTime.utc(2026, 12, 11, 7, 0); // 14:00 ICT
      final liveFloodStation = Station(
        id: 20,
        code: 'PAT002',
        nameTh: 'เมืองยะลา',
        amphoeTh: 'เมืองยะลา',
        lat: 6.675,
        lng: 101.286,
        waterLevelMsl: 14.50, // > 13.85 bank -> Lv 5 danger
        waterLevelMslPrev: 14.10,
        leftBank: 13.85,
        situationLevel: 5,
        datetime: '2026-12-11 13:50',
      );
      final liveService = _StaticThaiWaterService(
        StationFetchResult(
          stations: [liveFloodStation],
          source: WaterSource.network,
          updatedAt: now,
        ),
      );
      final snapService = SnapshotService(
        client: MockClient((_) async => http.Response('cdn down', 503)),
        preferences: prefs,
        cdnBaseUrlOverride: 'https://cdn.example.com/snapshots',
        useDiskCache: false,
      );
      final provider = AlertProvider(
        waterService: liveService,
        snapshotService: snapService,
        clock: () => now,
      );

      await provider.refresh();

      expect(provider.isDirectFallbackActive, isTrue);
      expect(provider.source, WaterSource.network);
      expect(provider.noticeTh, isNotNull);
      // Must reflect live Lv 5 flood from direct ThaiWater, NOT stale Lv 1 snapshot!
      expect(provider.amphoeAlertLevel('เมืองยะลา'), AlertLevel.danger);
    });
  });

  group('Phase 3 Tier L: Multi-Signal Local Alert Parity (Dam / Heavy Rain / Kabang 0-gauge)', () {
    test('AlertEngine.evaluate fires local alert on Bang Lang Dam spillway release with normal river level', () {
      const engine = AlertEngine();
      final now = DateTime.utc(2026, 12, 11, 7, 0); // 14:00 ICT
      const normalStation = Station(
        id: 30,
        code: 'PAT002',
        nameTh: 'เมืองยะลา',
        amphoeTh: 'เมืองยะลา',
        waterLevelMsl: 12.60, // normal (< 13.30 watch)
        waterLevelMslPrev: 12.60,
        leftBank: 13.85,
        situationLevel: 3,
        datetime: '2026-12-11 13:50',
      );
      final damSnap = FloodSnapshot(
        formulaVersion: 5,
        generatedAtIso: '2026-12-11T13:55:00+07:00',
        contentHash: 'dam_spillway_hash',
        rainGaugeCount: 87,
        bangLangDam: const BangLangDamStatus(
          storagePercent: 92.0,
          storageMcm: 1338.0,
          releasedDailyMcm: 28.0,
          inflowDailyMcm: 95.0,
          spilledMcm: 4.5,
          spillwayActive: true,
          observedAt: '2026-12-11 13:00',
          stale: false,
        ),
        amphoes: const [
          AmphoeForecastSummary(
            amphoeTh: 'เมืองยะลา',
            basinTh: 'ลุ่มน้ำปัตตานี',
            level: 4,
            score: 48.0,
            labelTh: 'เตือนภัยสูง',
            actionTh: 'เตรียมพร้อมอพยพทันที',
            rain1hMaxMm: 5.0,
            rain24hMaxMm: 20.0,
            forecast24hMm: 15.0,
            forecast72hMm: 30.0,
            hourlyNext24h: [],
            shouldPush: true,
            waterStationCount: 2,
            leadTimeHours: '6–12 ชม.',
          ),
        ],
        stations: const [normalStation],
      );

      final alerts = engine.evaluate(
        stations: const [normalStation],
        snapshot: damSnap,
        now: now,
      );
      expect(alerts, isNotEmpty);
      expect(alerts.first.amphoeTh, 'เมืองยะลา');
      expect(alerts.first.level, RiskLevel.high);
      expect(alerts.first.pushed, isTrue);
      expect(alerts.first.leadTimeHours, '6–12 ชม.');
    });

    test('AlertEngine.evaluate fires local alert for 0-gauge amphoe (อ.กาบัง) on heavy flash-flood rain', () {
      const engine = AlertEngine();
      final now = DateTime.utc(2026, 12, 11, 7, 0); // 14:00 ICT
      final kabangSnap = FloodSnapshot(
        formulaVersion: 5,
        generatedAtIso: '2026-12-11T13:55:00+07:00',
        contentHash: 'kabang_rain_hash',
        rainGaugeCount: 87,
        amphoes: const [
          AmphoeForecastSummary(
            amphoeTh: 'กาบัง',
            basinTh: 'ลุ่มน้ำสายบุรี',
            level: 3,
            score: 36.0,
            labelTh: 'เตือนภัย',
            actionTh: 'ขนย้ายทรัพย์สินขึ้นที่สูง',
            rain1hMaxMm: 55.0,
            rain24hMaxMm: 140.0,
            rain72hMm: 210.0,
            api7dMm: 110.0,
            forecast6hMm: 30.0,
            forecast24hMm: 70.0,
            forecast72hMm: 120.0,
            hourlyNext24h: [],
            shouldPush: true,
            waterStationCount: 0,
          ),
        ],
        stations: const [],
      );

      final alerts = engine.evaluate(
        stations: const [],
        snapshot: kabangSnap,
        now: now,
      );
      expect(alerts, hasLength(1));
      expect(alerts.first.stationCode, 'AMPHOE_กาบัง');
      expect(alerts.first.amphoeTh, 'กาบัง');
      expect(alerts.first.level, RiskLevel.warning);
      expect(alerts.first.pushed, isTrue);
    });
  });
}

class _StaticThaiWaterService extends ThaiWaterService {
  _StaticThaiWaterService(this._result);
  final StationFetchResult _result;

  @override
  Future<StationFetchResult> fetch({bool forceRefresh = false}) async => _result;
}
