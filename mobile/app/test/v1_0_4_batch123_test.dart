import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yala_flood_app/config/app_config.dart';
import 'package:yala_flood_app/l10n/app_strings.dart';
import 'package:yala_flood_app/main.dart';
import 'package:yala_flood_app/screens/alerts_screen.dart';
import 'package:yala_flood_app/screens/app_shell.dart';
import 'package:yala_flood_app/screens/home_screen.dart';
import 'package:yala_flood_app/screens/stations_screen.dart';
import 'package:yala_flood_app/services/caching_tile_provider.dart';
import 'package:yala_flood_app/services/deep_link_service.dart';
import 'package:yala_flood_app/services/local_store.dart';
import 'package:yala_flood_app/services/notification_service.dart';
import 'package:yala_flood_app/services/sha256_util.dart';
import 'package:yala_flood_app/services/snapshot_service.dart';
import 'package:yala_flood_app/services/thai_water_service.dart';
import 'package:yala_flood_app/state/alert_provider.dart';
import 'package:yala_flood_app/widgets/family_watch_strip.dart';

Map<String, dynamic> _buildSnapshotPayload({
  required DateTime generatedAt,
  String contentHash = 'abc1234567890def',
}) {
  final bkk = generatedAt.toUtc().add(const Duration(hours: 7));
  final dtStr =
      '${bkk.year.toString().padLeft(4, '0')}-${bkk.month.toString().padLeft(2, '0')}-${bkk.day.toString().padLeft(2, '0')} '
      '${bkk.hour.toString().padLeft(2, '0')}:${bkk.minute.toString().padLeft(2, '0')}';

  return <String, dynamic>{
    'schema_version': 2,
    'formula_version': 5,
    'generated_at': generatedAt.toUtc().toIso8601String(),
    'content_hash': contentHash,
    'province': {'code': '95', 'name_th': 'ยะลา', 'name_en': 'Yala'},
    'banglang_dam': {
      'storage_percent': 62.5,
      'storage_mcm': 908.0,
      'released_daily_mcm': 4.2,
      'spillway_active': false,
      'status': 'normal',
    },
    'amphoes': [
      for (final amp in AppConfig.riskAmphoeTh)
        {
          'amphoe': amp,
          'basin': 'ลุ่มน้ำปัตตานี',
          'rain': {
            'max_rain_1h_mm': 0.5,
            'max_rain_24h_mm': 5.0,
          },
          'weather_forecast': {
            'forecast_6h_mm': 2.0,
            'forecast_24h_mm': 8.0,
            'forecast_72h_mm': 16.0,
            'hourly_next_24h': [
              {'time': '2026-12-08T10:00', 'mm': 1.2, 'prob': 40},
              {'time': '2026-12-08T11:00', 'mm': 2.4, 'prob': 60},
            ],
          },
          'assessment': {
            'level': 1,
            'score': 5.0,
            'label_th': 'ปกติ',
            'action_th': 'ติดตามข่าวสารตามปกติ',
          },
          'watch_areas': const <Map<String, dynamic>>[],
        },
    ],
    'stations': [
      {
        'id': 1,
        'oldcode': 'X.40A',
        'name': 'สะพานท่าสาป',
        'amphoe': 'เมืองยะลา',
        'tumbon': 'ท่าสาป',
        'lat': 6.548,
        'lon': 101.258,
        'level_msl': 12.5,
        'bank_msl': 16.3,
        'ground_msl': 9.0,
        'situation_level': 3,
        'datetime': dtStr,
        'stale': false,
      },
      {
        'id': 2,
        'oldcode': 'X.273',
        'name': 'บ้านปายอยือนิ',
        'amphoe': 'เมืองยะลา',
        'tumbon': 'ยะลา',
        'lat': 6.525,
        'lon': 101.242,
        'level_msl': 10.2,
        'bank_msl': 15.0,
        'ground_msl': 8.0,
        'situation_level': 3,
        'datetime': dtStr,
        'stale': false,
      },
    ],
  };
}

Future<AlertProvider> _buildProvider({
  required DateTime generatedAt,
  DateTime? clockNow,
  String languageCode = 'th',
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();
  final snapMap = _buildSnapshotPayload(generatedAt: generatedAt);
  final snapRaw = jsonEncode(snapMap);
  final snapBytes = Uint8List.fromList(utf8.encode(snapRaw));
  final snapSha = sha256Hex(snapBytes);
  final manifestRaw = jsonEncode(<String, dynamic>{
    'schema_version': 2,
    'content_hash': snapMap['content_hash'],
    'snapshot_sha256': snapSha,
    'snapshot_path': 'history/snapshot-20261208-080000-abc12345.json',
  });

  final cdnClient = MockClient((req) async {
    if (req.url.path.endsWith('manifest.json')) {
      return http.Response.bytes(utf8.encode(manifestRaw), 200);
    }
    return http.Response.bytes(snapBytes, 200);
  });

  final waterClient = MockClient((req) async => http.Response('offline', 503));
  final store = LocalStore(prefs);
  final snapshotService = SnapshotService(
    client: cdnClient,
    preferences: prefs,
    cdnBaseUrlOverride: 'https://cdn.yala.test',
    useDiskCache: false,
  );
  final provider = AlertProvider(
    waterService: ThaiWaterService(client: waterClient, preferences: prefs),
    localStorage: store,
    snapshotService: snapshotService,
    clock: () => clockNow ?? DateTime.now(),
  );
  await provider.hydrate();
  if (languageCode != 'th') {
    await provider.setLanguage(languageCode);
  }
  return provider;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Batch 1 — Manifest Hash Short-Circuit & Single-Read Amphoes', () {
    test('fetchRemoteSnapshot skips ~329 KB snapshot download when manifest hash matches cache', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final snapMap = _buildSnapshotPayload(
        generatedAt: DateTime.now().subtract(const Duration(minutes: 5)),
        contentHash: 'deadbeef12345678',
      );
      final snapRaw = jsonEncode(snapMap);
      final snapBytes = Uint8List.fromList(utf8.encode(snapRaw));
      final snapSha = sha256Hex(snapBytes);
      final manifestRaw = jsonEncode(<String, dynamic>{
        'schema_version': 2,
        'content_hash': 'deadbeef12345678',
        'snapshot_sha256': snapSha,
        'snapshot_path': 'history/snapshot-20261208-080000-deadbeef.json',
      });

      int manifestHits = 0;
      int snapshotHits = 0;
      final client = MockClient((req) async {
        if (req.url.path.endsWith('manifest.json')) {
          manifestHits++;
          return http.Response.bytes(utf8.encode(manifestRaw), 200);
        }
        snapshotHits++;
        return http.Response.bytes(snapBytes, 200);
      });

      final service = SnapshotService(
        client: client,
        preferences: prefs,
        cdnBaseUrlOverride: 'https://cdn.yala.test',
        useDiskCache: false,
      );

      // First fetch: downloads manifest + snapshot (1 + 1)
      final first = await service.fetchRemoteSnapshot();
      expect(first, isNotNull);
      expect(first!.sourceLabel, 'Supabase CDN (5 Sources)');
      expect(manifestHits, 1);
      expect(snapshotHits, 1);

      // Second fetch with identical manifest hash: 0 snapshot GETs!
      final second = await service.fetchRemoteSnapshot();
      expect(second, isNotNull);
      expect(second!.sourceLabel, 'Supabase CDN (5 Sources)');
      expect(second.contentHash, 'deadbeef12345678');
      expect(manifestHits, 2);
      expect(snapshotHits, 1);
    });

    test('loadYalaAmphoesAndOffice reads yala_amphoes.geojson once and returns 8 amphoes + province office', () async {
      final service = SnapshotService(useDiskCache: false);
      final res = await service.loadYalaAmphoesAndOffice();
      expect(res.boundaries.length, 8);
      expect(res.provinceOffice, isNotNull);
      expect(res.provinceOffice!.nameTh, contains('ศาลากลาง'));
    });
  });

  group('Batch 1 — Lazy GeoJSON Loading', () {
    test('hydrate loads only 8 amphoes + office; lazy loaders populate subdistricts/villages/DEM on demand', () async {
      final now = DateTime.utc(2026, 12, 8, 9, 0);
      final provider = await _buildProvider(
        generatedAt: now.subtract(const Duration(minutes: 10)),
        clockNow: now,
      );
      addTearDown(provider.dispose);

      // Cold start: ONLY 8 amphoes + province office
      expect(provider.boundaries.length, 8);
      expect(provider.subdistricts, isEmpty);
      expect(provider.villages, isEmpty);
      expect(provider.villageZones, isEmpty);
      expect(provider.elevationZones, isEmpty);
      expect(provider.demGrid, isNull);

      // Deduplicated concurrent lazy loads
      await Future.wait<void>([
        provider.ensureSubdistrictsLoaded(),
        provider.ensureSubdistrictsLoaded(),
        provider.ensureVillagesAndZonesLoaded(),
        provider.ensureVillagesAndZonesLoaded(),
        provider.ensureElevationZonesLoaded(),
        provider.ensureDemGridLoaded(),
      ]);

      expect(provider.subdistricts.length, 58);
      expect(provider.villages.length, 449);
      expect(provider.villageZones, isNotEmpty);
      expect(provider.elevationZones, isNotEmpty);
      expect(provider.demGrid, isNotNull);
    });
  });

  group('Batch 1 — >2h Stale-Data Safety Banner (4 Languages)', () {
    test('isSnapshotAged is false when <=2h and true when >2h', () async {
      final now = DateTime.utc(2026, 12, 8, 12, 0);
      final freshProvider = await _buildProvider(
        generatedAt: now.subtract(const Duration(minutes: 40)),
        clockNow: now,
      );
      addTearDown(freshProvider.dispose);
      expect(freshProvider.isSnapshotAged, isFalse);

      final agedProvider = await _buildProvider(
        generatedAt: now.subtract(const Duration(hours: 3, minutes: 15)),
        clockNow: now,
      );
      addTearDown(agedProvider.dispose);
      expect(agedProvider.isSnapshotAged, isTrue);
      expect(agedProvider.snapshotAge!.inHours, 3);
    });

    for (final entry in <String, String>{
      'th': 'ข้อมูลเก่ากว่า 3 ชม.',
      'en': 'Data older than 3 hrs',
      'zh': '数据已超过 3 小时未更新',
      'ms': 'Data melebihi 3 jam tidak dikemas kini',
    }.entries) {
      testWidgets('StaleDataSafetyBanner renders in HomeScreen & AlertsScreen (${entry.key})', (tester) async {
        final now = DateTime.utc(2026, 12, 8, 12, 0);
        final provider = (await tester.runAsync(
          () => _buildProvider(
            generatedAt: now.subtract(const Duration(hours: 3, minutes: 10)),
            clockNow: now,
            languageCode: entry.key,
          ),
        ))!;
        addTearDown(provider.dispose);

        for (final screen in const <Widget>[HomeScreen(), AlertsScreen()]) {
          await tester.pumpWidget(
            ChangeNotifierProvider<AlertProvider>.value(
              value: provider,
              child: MaterialApp(home: screen),
            ),
          );
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.byKey(const Key('stale_data_safety_banner')), findsOneWidget);
          expect(find.textContaining(entry.value), findsOneWidget);
          expect(find.textContaining('1784 / 073-203559'), findsOneWidget);
        }
      });
    }
  });

  group('Batch 2 — Localized FCM Topics (th/ms/en/zh) & Language Switch', () {
    test('topicForAmphoe and topicsForAmphoes keep th base and append _ms/_en/_zh', () {
      expect(
        NotificationService.topicForAmphoe('เมืองยะลา', languageCode: 'th'),
        'yala_flood_mueang_yala',
      );
      expect(
        NotificationService.topicForAmphoe(null, languageCode: 'th'),
        'yala_flood_all',
      );
      expect(
        NotificationService.topicForAmphoe('เมืองยะลา', languageCode: 'ms'),
        'yala_flood_mueang_yala_ms',
      );
      expect(
        NotificationService.topicForAmphoe('เมืองยะลา', languageCode: 'en'),
        'yala_flood_mueang_yala_en',
      );
      expect(
        NotificationService.topicForAmphoe('เมืองยะลา', languageCode: 'zh'),
        'yala_flood_mueang_yala_zh',
      );
      expect(
        NotificationService.topicForAmphoe(null, languageCode: 'ms'),
        'yala_flood_all_ms',
      );
      // Unsupported language falls back to base topic
      expect(
        NotificationService.topicForAmphoe('เบตง', languageCode: 'fr'),
        'yala_flood_betong',
      );

      final multiMs = NotificationService.topicsForAmphoes(
        primaryAmphoeTh: 'เมืองยะลา',
        extraAmphoes: const ['เบตง', 'รามัน'],
        languageCode: 'ms',
      );
      expect(
        multiMs,
        equals(<String>{
          'yala_flood_mueang_yala_ms',
          'yala_flood_betong_ms',
          'yala_flood_raman_ms',
        }),
      );
    });

    test('AlertProvider.setLanguage re-syncs localized desiredTopics and PDPA wipe disables push', () async {
      final now = DateTime.utc(2026, 12, 8, 9, 0);
      final provider = await _buildProvider(
        generatedAt: now.subtract(const Duration(minutes: 10)),
        clockNow: now,
      );
      addTearDown(provider.dispose);

      await provider.completeOnboarding(
        languageCode: 'th',
        homeAmphoeTh: 'เมืองยะลา',
      );
      expect(
        NotificationService.instance.desiredTopics,
        contains('yala_flood_mueang_yala'),
      );

      await provider.setLanguage('ms');
      expect(
        NotificationService.instance.desiredTopics,
        contains('yala_flood_mueang_yala_ms'),
      );

      await provider.setLanguage('en');
      expect(
        NotificationService.instance.desiredTopics,
        contains('yala_flood_mueang_yala_en'),
      );

      // LL-013: PDPA wipe must disable push (never re-subscribe)
      await provider.deleteAllUserData();
      expect(NotificationService.instance.desiredPushEnabled, isFalse);
    });
  });

  group('Batch 3 — 4-Tab AppShell, AlertsScreen Segments, Deep Link & Calm Map', () {
    testWidgets('4-tab AppShell + AlertsScreen segment toggle + yalaflood://stations deep link', (tester) async {
      final now = DateTime.utc(2026, 12, 8, 9, 0);
      final provider = (await tester.runAsync(
        () => _buildProvider(
          generatedAt: now.subtract(const Duration(minutes: 10)),
          clockNow: now,
        ),
      ))!;
      addTearDown(provider.dispose);

      // Deep link parse check
      final parsed = DeepLinkService.parse(Uri.parse('yalaflood://stations'));
      expect(parsed, isNotNull);
      expect(parsed!.route, '/stations');

      // Mock app_links platform channels so YalaFloodApp.dispose() never throws MissingPluginException
      const messagesChannel = MethodChannel('com.llfbandit.app_links/messages');
      const eventsChannel = MethodChannel('com.llfbandit.app_links/events');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(messagesChannel, (_) async => null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(eventsChannel, (_) async => null);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(messagesChannel, null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(eventsChannel, null);
      });

      // Launch full YalaFloodApp and navigate to /stations
      await tester.pumpWidget(YalaFloodApp(provider: provider));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(NavigationDestination), findsNWidgets(4));

      navigatorKey.currentState!.pushNamed('/stations');
      await tester.pumpAndSettle();

      // Opens Tab 1 (สถานการณ์) with StationsScreen embedded and no duplicate AppBar
      expect(find.byType(AppShell), findsWidgets);
      expect(find.byKey(const Key('status_segment_control')), findsOneWidget);
      expect(find.byType(StationsScreen), findsOneWidget);
      expect(find.text('สถานีวัดระดับน้ำ'), findsOneWidget);
      expect(find.text('เหลือถึงตลิ่ง'), findsWidgets);

      // Toggle back to Districts segment
      await tester.tap(find.text('สถานการณ์อำเภอ'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(StationsScreen), findsNothing);
      expect(find.textContaining('พยากรณ์ฝน'), findsWidgets);
    });

    testWidgets('First-time user (onboardingDone == false) sees FamilyWatchStrip onboarding banner immediately on launch', (tester) async {
      final now = DateTime.utc(2026, 12, 8, 9, 0);
      final provider = (await tester.runAsync(
        () => _buildProvider(
          generatedAt: now.subtract(const Duration(minutes: 10)),
          clockNow: now,
          languageCode: 'ms',
        ),
      ))!;
      addTearDown(provider.dispose);

      expect(provider.onboardingDone, isFalse);
      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      // First-time user MUST see onboarding prompt without having to expand Family drawer
      expect(find.byType(FamilyWatchStrip), findsOneWidget);
      expect(
        find.text(const AppStrings('ms').get('onboarding_banner_title')),
        findsOneWidget,
      );
    });

    testWidgets('Calm My Area Status card expands Dam & Family drawers cleanly and voice button >= 44x44pt', (tester) async {
      final now = DateTime.utc(2026, 12, 8, 9, 0);
      final provider = (await tester.runAsync(
        () => _buildProvider(
          generatedAt: now.subtract(const Duration(minutes: 10)),
          clockNow: now,
        ),
      ))!;
      addTearDown(provider.dispose);
      // Returning user who completed onboarding sees collapsed Family drawer by default
      await tester.runAsync(() => provider.completeOnboarding(languageCode: 'th'));

      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('my_area_status_card')), findsOneWidget);
      expect(find.text('สถานะพื้นที่ฉัน'), findsOneWidget);
      expect(find.byType(FamilyWatchStrip), findsNothing);

      // Voice button satisfies iOS HIG >= 44x44pt tap target
      final voiceSize = tester.getSize(find.byKey(const Key('my_area_voice_btn')));
      expect(voiceSize.width, greaterThanOrEqualTo(44.0));
      expect(voiceSize.height, greaterThanOrEqualTo(44.0));

      // Expand Dam drawer
      await tester.tap(find.byKey(const Key('toggle_dam_drawer')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('62.5%'), findsOneWidget);

      // Expand Family drawer
      await tester.tap(find.byKey(const Key('toggle_family_drawer')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(FamilyWatchStrip), findsOneWidget);
    });

    test('Cold-start hydrate with restored pinned location & saved places resolves DEM elevation & tambon accurately (LL-011)', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = LocalStore(prefs);
      await store.savePinnedLocation(6.5415, 101.2812, isGps: false);
      await store.saveOnboardingDone(true);

      final now = DateTime.utc(2026, 12, 8, 9, 0);
      final snapMap = _buildSnapshotPayload(
        generatedAt: now.subtract(const Duration(minutes: 10)),
      );
      final snapBytes = Uint8List.fromList(utf8.encode(jsonEncode(snapMap)));
      final manifestRaw = jsonEncode(<String, dynamic>{
        'schema_version': 2,
        'content_hash': snapMap['content_hash'],
        'snapshot_sha256': sha256Hex(snapBytes),
        'snapshot_path': 'history/snapshot-20261208-085000-abc12345.json',
      });
      final cdnClient = MockClient((req) async {
        if (req.url.path.endsWith('manifest.json')) {
          return http.Response.bytes(utf8.encode(manifestRaw), 200);
        }
        return http.Response.bytes(snapBytes, 200);
      });

      final provider = AlertProvider(
        waterService: ThaiWaterService(
          client: MockClient((_) async => http.Response('offline', 503)),
          preferences: prefs,
        ),
        localStorage: store,
        snapshotService: SnapshotService(
          client: cdnClient,
          preferences: prefs,
          cdnBaseUrlOverride: 'https://cdn.yala.test',
          useDiskCache: false,
        ),
        clock: () => now,
      );
      addTearDown(provider.dispose);

      await provider.hydrate();
      // Allow non-blocking lazy loaders triggered by restored pin to complete
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final assessment = provider.userPinAssessment;
      expect(assessment, isNotNull);
      expect(assessment!.amphoeTh, 'เมืองยะลา');
      expect(assessment.tumbonTh, isNotNull);
      expect(assessment.elevationMsl, isNotNull);
    });

    for (final brightness in const [Brightness.light, Brightness.dark]) {
      testWidgets('375x812 @ 1.35x ${brightness.name} with aged banner + Calm Map + 4-tab AlertsScreen has 0 overflow', (tester) async {
        tester.view.physicalSize = const ui.Size(375, 812);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.utc(2026, 12, 8, 12, 0);
        final provider = (await tester.runAsync(
          () => _buildProvider(
            generatedAt: now.subtract(const Duration(hours: 4)),
            clockNow: now,
          ),
        ))!;
        addTearDown(provider.dispose);

        final errors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          errors.add(details.exceptionAsString());
        };
        addTearDown(() => FlutterError.onError = prevOnError);

        Widget wrap(Widget home) => ChangeNotifierProvider<AlertProvider>.value(
              value: provider,
              child: MaterialApp(
                theme: ThemeData(brightness: brightness, useMaterial3: true),
                builder: (ctx, child) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(
                    textScaler: const TextScaler.linear(1.35),
                  ),
                  child: child!,
                ),
                home: home,
              ),
            );

        for (final screen in const <Widget>[
          AppShell(initialIndex: 0),
          AppShell(initialIndex: 1, initialStatusSegment: StatusSegment.districts),
          AppShell(initialIndex: 1, initialStatusSegment: StatusSegment.stations),
        ]) {
          await tester.pumpWidget(wrap(screen));
          await tester.pump(const Duration(milliseconds: 300));
        }

        expect(
          errors,
          isEmpty,
          reason: 'Layout overflow errors in ${brightness.name} @ 375x812 1.35x:\n${errors.join('\n')}',
        );
      });
    }
  });

  group('Batch 3 — OSM 429 Backoff & Anti-Thundering-Herd', () {
    testWidgets('CachingTileProvider honors HTTP 429 Retry-After backoff without hammering OSM', (tester) async {
      var now = DateTime.utc(2026, 12, 8, 10, 0, 0);
      var httpCalls = 0;
      final client = MockClient((req) async {
        httpCalls++;
        return http.Response(
          'Too Many Requests',
          429,
          headers: const {'retry-after': '90'},
        );
      });

      final provider = CachingTileProvider(
        client: client,
        clock: () => now,
        allowTestTransparentFallback: false,
      );
      addTearDown(provider.dispose);

      final layer = TileLayer(urlTemplate: AppConfig.osmTileUrl);

      Future<void> triggerTile(int x) async {
        final img = provider.getImage(TileCoordinates(x, 100, 10), layer);
        final stream = img.resolve(ImageConfiguration.empty);
        Object? caught;
        late ImageStreamListener listener;
        listener = ImageStreamListener(
          (_, _) => stream.removeListener(listener),
          onError: (err, _) {
            caught = err;
            stream.removeListener(listener);
          },
        );
        stream.addListener(listener);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        expect(caught, isA<TileLoadException>());
      }

      // First tile gets HTTP 429 -> activates 90s backoff
      await triggerTile(1);
      expect(httpCalls, 1);
      expect(provider.isRateLimited, isTrue);

      // Second & third tiles during backoff make 0 HTTP calls!
      await triggerTile(2);
      await triggerTile(3);
      expect(httpCalls, 1);

      // Advance clock past 90s -> backoff expires and requests resume
      now = now.add(const Duration(seconds: 95));
      expect(provider.isRateLimited, isFalse);
      await triggerTile(4);
      expect(httpCalls, 2);
    });

    test('AlertProvider.refresh applies bounded backoff before hammering direct ThaiWater API', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 8, 10, 0, 0);
      var waterApiHits = 0;

      final waterClient = MockClient((req) async {
        waterApiHits++;
        return http.Response('Service Unavailable', 503);
      });
      final cdnClient = MockClient((req) async => http.Response('CDN down', 503));

      final provider = AlertProvider(
        waterService: ThaiWaterService(client: waterClient, preferences: prefs),
        localStorage: LocalStore(prefs),
        snapshotService: SnapshotService(
          client: cdnClient,
          preferences: prefs,
          cdnBaseUrlOverride: 'https://cdn.yala.test',
          useDiskCache: false,
        ),
        clock: () => now,
      );
      addTearDown(provider.dispose);

      // Hydrate loads bundled snapshot, then refresh fails CDN + direct API -> activates backoff
      // (ThaiWaterService internally retries up to 3 attempts per failed fetch call)
      await provider.hydrate();
      final hitsAfterFirst = waterApiHits;
      expect(hitsAfterFirst, greaterThanOrEqualTo(1));
      expect(provider.directFallbackBackoffUntil, isNotNull);
      expect(provider.stations, isNotEmpty);

      // Immediate non-forced refresh skips hammering direct ThaiWater API (0 additional calls)
      await provider.refresh();
      expect(waterApiHits, hitsAfterFirst);

      // After backoff expires, direct ThaiWater fallback is attempted again
      now = now.add(const Duration(seconds: 130));
      await provider.refresh();
      expect(waterApiHits, greaterThan(hitsAfterFirst));
    });
  });

  group('Batch 1–3 — All New L10n Keys Exist in 4 Languages', () {
    test('new v1.0.4 keys are non-empty across th, en, zh, ms', () {
      const keys = <String>[
        'stale_data_banner_title',
        'stale_data_banner_body',
        'status_seg_districts',
        'status_seg_stations',
        'my_area_status_title',
        'province_overview_label',
        'family_chip_short',
      ];
      for (final lang in const ['th', 'en', 'zh', 'ms']) {
        final s = AppStrings(lang);
        for (final k in keys) {
          final val = s.get(k);
          expect(val, isNot(equals(k)), reason: 'Missing $k for $lang');
          expect(val.trim(), isNotEmpty);
        }
      }
    });
  });
}
