import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yala_flood_app/config/app_config.dart';
import 'package:yala_flood_app/l10n/app_strings.dart';
import 'package:yala_flood_app/screens/alerts_screen.dart';
import 'package:yala_flood_app/screens/stations_screen.dart';
import 'package:yala_flood_app/services/caching_tile_provider.dart';
import 'package:yala_flood_app/services/local_store.dart';
import 'package:yala_flood_app/services/sha256_util.dart';
import 'package:yala_flood_app/services/snapshot_service.dart';
import 'package:yala_flood_app/services/thai_water_service.dart';
import 'package:yala_flood_app/state/alert_provider.dart';

/// Minimal valid 1x1 red PNG for testing tile decoding and disk caching.
final Uint8List _kValidTestPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53, 0xDE, 0x00, 0x00, 0x00,
  0x0C, 0x49, 0x44, 0x41, 0x54, 0x08, 0xD7, 0x63, 0xF8, 0xCF, 0xC0, 0x00,
  0x00, 0x03, 0x01, 0x01, 0x00, 0x18, 0xDD, 0x8D, 0xB0, 0x00, 0x00, 0x00,
  0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

Future<ImageInfo> _resolveImage(ImageProvider provider) {
  final completer = Completer<ImageInfo>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (ImageInfo info, bool _) {
      stream.removeListener(listener);
      if (!completer.isCompleted) completer.complete(info);
    },
    onError: (Object error, StackTrace? stack) {
      stream.removeListener(listener);
      if (!completer.isCompleted) completer.completeError(error, stack);
    },
  );
  stream.addListener(listener);
  return completer.future;
}

TileLayer _buildOsmTileLayer(CachingTileProvider provider, {bool isDark = false}) {
  return TileLayer(
    urlTemplate: AppConfig.mapTileUrl(isDark: isDark),
    tileProvider: provider,
    userAgentPackageName: AppConfig.packageName,
    evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
  );
}

Map<String, dynamic> _buildCustomSnapshotJson({
  required List<Map<String, dynamic>> amphoes,
  required List<Map<String, dynamic>> stations,
}) {
  return {
    'schema_version': 2,
    'formula_version': 5,
    'generated_at': DateTime.now().toUtc().toIso8601String(),
    'content_hash': 'test_hash_pin_v1',
    'province': {'code': '95', 'name': 'ยะลา'},
    'amphoes': amphoes,
    'stations': stations,
  };
}

Future<AlertProvider> _createTestProvider({
  required Map<String, dynamic> snapshotJson,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final rawText = jsonEncode(snapshotJson);
  final rawBytes = utf8.encode(rawText);
  final sha = sha256Hex(rawBytes);
  final hash = snapshotJson['content_hash'].toString();
  final cdnClient = MockClient((req) async {
    if (req.url.path.endsWith('/manifest.json')) {
      return http.Response(
        jsonEncode({
          'schema_version': 2,
          'content_hash': hash,
          'snapshot_sha256': sha,
        }),
        200,
      );
    }
    return http.Response.bytes(
      rawBytes,
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
  final waterClient = MockClient((_) async => http.Response('{}', 500));

  final provider = AlertProvider(
    waterService: ThaiWaterService(client: waterClient, preferences: prefs),
    localStorage: LocalStore(prefs),
    snapshotService: SnapshotService(
      client: cdnClient,
      preferences: prefs,
      cdnBaseUrlOverride: 'https://cdn.example.com/snapshots',
      useDiskCache: false,
    ),
  );
  await provider.hydrate();
  return provider;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Task 1 (P0) — CachingTileProvider (No Transparent RAM Poisoning + Fallback + Disk Cache)', () {
    const testSubdir = 'yala_map_tiles_unit_test_v1';

    setUp(() {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    });

    tearDown(() async {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      await CachingTileProvider.clearDiskCache(cacheSubdir: testSubdir);
    });

    test('throws TileLoadException when primary OSM (and optional fallback) fail (never returns fake transparent tile)', () async {
      final requestedUrls = <String>[];
      final seenUserAgents = <String?>[];
      final client = MockClient((req) async {
        requestedUrls.add(req.url.toString());
        seenUserAgents.add(req.headers['User-Agent']);
        return http.Response('Forbidden', 403);
      });

      final provider = CachingTileProvider(
        cacheSubdir: testSubdir,
        fallbackUrlTemplate: 'https://mirror.example.org/{z}/{x}/{y}.png',
        client: client,
        allowTestTransparentFallback: false,
      );
      addTearDown(provider.dispose);

      final layer = _buildOsmTileLayer(provider);
      final imageProvider = provider.getImage(const TileCoordinates(799, 495, 10), layer);

      await expectLater(
        _resolveImage(imageProvider),
        throwsA(isA<TileLoadException>()),
      );

      expect(requestedUrls.length, 2);
      expect(requestedUrls[0], 'https://tile.openstreetmap.org/10/799/495.png');
      expect(requestedUrls[1], 'https://mirror.example.org/10/799/495.png');
      expect(seenUserAgents, everyElement(AppConfig.tileUserAgent));
    });

    test('falls back automatically to configured fallback URL when primary returns 403/500', () async {
      final requestedUrls = <String>[];
      final client = MockClient((req) async {
        requestedUrls.add(req.url.toString());
        expect(req.headers['User-Agent'], AppConfig.tileUserAgent);
        if (req.url.host.contains('openstreetmap.org')) {
          return http.Response('Rate limited', 500);
        }
        if (req.url.host.contains('mirror.example.org')) {
          return http.Response.bytes(_kValidTestPng, 200);
        }
        return http.Response('Not found', 404);
      });

      final provider = CachingTileProvider(
        cacheSubdir: testSubdir,
        fallbackUrlTemplate: 'https://mirror.example.org/{z}/{x}/{y}.png',
        client: client,
        allowTestTransparentFallback: false,
      );
      addTearDown(provider.dispose);

      final layer = _buildOsmTileLayer(provider);
      final imageProvider = provider.getImage(const TileCoordinates(799, 495, 10), layer);

      final info = await _resolveImage(imageProvider);
      expect(info.image.width, 1);
      expect(info.image.height, 1);
      expect(requestedUrls.length, 2);
      expect(requestedUrls[0], 'https://tile.openstreetmap.org/10/799/495.png');
      expect(requestedUrls[1], 'https://mirror.example.org/10/799/495.png');
    });

    test('rejects HTML captive-portal 200 responses via magic-byte guard', () async {
      final htmlBytes = Uint8List.fromList(
        utf8.encode('<!doctype html><html><body>Captive Portal Login</body></html>'),
      );
      expect(isValidTileImageBytes(htmlBytes), isFalse);

      final client = MockClient((req) async {
        return http.Response.bytes(htmlBytes, 200);
      });

      final provider = CachingTileProvider(
        cacheSubdir: testSubdir,
        client: client,
        allowTestTransparentFallback: false,
      );
      addTearDown(provider.dispose);

      final layer = _buildOsmTileLayer(provider);
      final imageProvider = provider.getImage(const TileCoordinates(800, 496, 10), layer);

      await expectLater(
        _resolveImage(imageProvider),
        throwsA(isA<TileLoadException>()),
      );
    });

    test('caches valid OSM tile atomically to disk and reads back offline without network calls (shared Light & Dark)', () async {
      var networkCalls = 0;
      final onlineClient = MockClient((req) async {
        networkCalls++;
        return http.Response.bytes(_kValidTestPng, 200);
      });

      final onlineProvider = CachingTileProvider(
        cacheSubdir: testSubdir,
        client: onlineClient,
        allowTestTransparentFallback: false,
        enableDiskCacheInTest: true,
      );
      addTearDown(onlineProvider.dispose);

      final layer = _buildOsmTileLayer(onlineProvider);
      const coords = TileCoordinates(801, 497, 10);

      // First fetch hits network and writes to disk
      final firstInfo = await _resolveImage(onlineProvider.getImage(coords, layer));
      expect(firstInfo.image.width, 1);
      expect(networkCalls, 1);

      // Second fetch with a completely offline client (even in Dark Mode) reads from shared disk cache
      var offlineNetworkCalls = 0;
      final offlineClient = MockClient((_) async {
        offlineNetworkCalls++;
        return http.Response('Offline', 503);
      });
      final offlineProvider = CachingTileProvider(
        cacheSubdir: testSubdir,
        client: offlineClient,
        allowTestTransparentFallback: false,
        enableDiskCacheInTest: true,
      );
      addTearDown(offlineProvider.dispose);

      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      final offlineDarkLayer = _buildOsmTileLayer(offlineProvider, isDark: true);
      final cachedInfo = await _resolveImage(offlineProvider.getImage(coords, offlineDarkLayer));
      expect(cachedInfo.image.width, 1);
      expect(offlineNetworkCalls, 0);
    });

    test('AppConfig uses OpenStreetMap primary tiles, cache v2 subdir, and appVersion synced with pubspec.yaml', () {
      expect(AppConfig.mapTileUrl(isDark: false), 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
      expect(AppConfig.mapTileUrl(isDark: true), 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
      expect(AppConfig.mapTileAttribution, '© OpenStreetMap contributors · Yala 8 Districts');
      expect(AppConfig.tileUserAgent, 'YalaFloodAlert/1.0 (net.yala.floodapp)');
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)', multiLine: true).firstMatch(pubspec);
      expect(match, isNotNull);
      expect(AppConfig.appVersion, match!.group(1));
      expect(CachingTileProvider.defaultCacheSubdir, 'yala_map_tiles_v2');
      expect(CachingTileProvider.legacyCacheSubdir, 'yala_map_tiles_v1');
    });
  });

  group('Task 2 (P1) — Unified English App Name (Yala Flood Alert)', () {
    test('AppConfig and AppStrings use Yala Flood Alert while preserving Thai name and identifiers', () {
      expect(AppConfig.appName, 'แจ้งเตือนน้ำท่วมยะลา');
      expect(AppConfig.appNameEn, 'Yala Flood Alert');
      expect(AppConfig.packageName, 'net.yala.floodapp');
      expect(AppConfig.deepLinkScheme, 'yalaflood');
      expect(
        AppConfig.webGuideUrl,
        'https://tokoshiope.github.io/yala-flood-watch/guide.html',
      );

      const en = AppStrings('en');
      expect(en.get('app_title'), 'Yala Flood Alert');
      expect(en.get('onboarding_sheet_title'), 'Welcome to Yala Flood Alert');
      expect(
        en.voiceBriefingText(placeLabel: 'Home', amphoeTh: 'เมืองยะลา', level: 1),
        startsWith('Yala Flood Alert update for Home'),
      );
    });

    test('app_strings.dart has zero lingering Yala Flood Watch or Yala Flood Warning strings', () {
      final source = File('lib/l10n/app_strings.dart').readAsStringSync();
      expect(source, isNot(contains('Yala Flood Watch')));
      expect(source, isNot(contains('Yala Flood Warning')));
    });

    test('all new Task 3 l10n keys exist in all 4 languages (th, en, zh, ms)', () {
      const keys = [
        'critical_strip_title',
        'critical_strip_hint',
        'pin_card_tooltip',
        'unpin_card_tooltip',
        'pinned_badge_label',
        'pinned_to_top_snack',
        'unpinned_snack',
      ];
      for (final lang in const ['th', 'en', 'zh', 'ms']) {
        final s = AppStrings(lang);
        for (final key in keys) {
          final val = s.get(key);
          expect(val, isNotEmpty, reason: 'Missing $key for $lang');
          expect(val, isNot(key), reason: 'Raw key returned for $key in $lang');
        }
      }
    });
  });

  group('Task 3 (P1) — AlertsScreen Pinning, Critical-Always-Visible Guard & PDPA Wipe', () {
    List<Map<String, dynamic>> sampleAmphoes({bool includeCritical = true}) {
      Map<String, dynamic> ampEntry(
        String name, {
        int level = 1,
        double rain24h = 2.0,
        double forecast24h = 4.0,
      }) =>
          {
            'amphoe': name,
            'basin': 'ลุ่มน้ำปัตตานี',
            'assessment': {
              'level': level,
              'score': level * 15.0,
              'label_th': level >= 5
                  ? 'อันตราย'
                  : (level >= 3 ? 'เตือนภัย' : 'ปกติ'),
              'action_th': level >= 5 ? 'อพยพทันที' : 'ติดตามปกติ',
            },
            'rain': {'max_rain_1h_mm': 0.0, 'max_rain_24h_mm': rain24h},
            'weather_forecast': {
              'forecast_24h_mm': forecast24h,
              'forecast_72h_mm': forecast24h * 1.5,
            },
          };

      // All 8 Yala amphoes in intentionally unsorted raw order to prove severity DESC sorting!
      return [
        ampEntry('เบตง', level: 1, rain24h: 2.0, forecast24h: 4.0),
        ampEntry('กาบัง', level: 1, rain24h: 1.0, forecast24h: 2.0),
        ampEntry('รามัน', level: 3, rain24h: 45.0, forecast24h: 60.0),
        ampEntry('ยะหา', level: 2, rain24h: 15.0, forecast24h: 20.0),
        ampEntry('ธารโต', level: 1, rain24h: 3.0, forecast24h: 5.0),
        ampEntry('กรงปินัง', level: 2, rain24h: 18.0, forecast24h: 22.0),
        ampEntry('บันนังสตา', level: 2, rain24h: 25.0, forecast24h: 30.0),
        ampEntry(
          'เมืองยะลา',
          level: includeCritical ? 5 : 2,
          rain24h: includeCritical ? 120.0 : 18.0,
          forecast24h: includeCritical ? 140.0 : 25.0,
        ),
      ];
    }

    List<Map<String, dynamic>> sampleStations({bool includeCritical = true}) {
      final nowBkk = DateTime.now().toUtc().add(const Duration(hours: 7));
      final nowStr =
          '${nowBkk.year.toString().padLeft(4, '0')}-${nowBkk.month.toString().padLeft(2, '0')}-${nowBkk.day.toString().padLeft(2, '0')} '
          '${nowBkk.hour.toString().padLeft(2, '0')}:${nowBkk.minute.toString().padLeft(2, '0')}';
      return [
        {
          'id': 101,
          'oldcode': 'ST_LOW',
          'name': 'สถานีปกติ เบตง',
          'amphoe': 'เบตง',
          'tumbon': 'เบตง',
          'lat': 5.7743,
          'lon': 101.0723,
          'level_msl': 250.0,
          'bank_m': 260.0,
          'situation_level': 3,
          'stale': false,
          'observed_at': nowStr,
        },
        {
          'id': 102,
          'oldcode': 'ST_CRIT',
          'name': 'สถานีวิกฤต เมืองยะลา',
          'amphoe': 'เมืองยะลา',
          'tumbon': 'สะเตง',
          'lat': 6.5415,
          'lon': 101.2812,
          'level_msl': includeCritical ? 17.1 : 14.0,
          'bank_m': 16.5,
          'situation_level': includeCritical ? 5 : 3,
          'stale': false,
          'observed_at': nowStr,
        },
      ];
    }

    testWidgets('pins & unpins amphoe and station to top, sorts amphoes by severity DESC, and keeps Critical Strip at very top', (tester) async {
      tester.view.physicalSize = const ui.Size(430, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final snap = _buildCustomSnapshotJson(
        amphoes: sampleAmphoes(includeCritical: true),
        stations: sampleStations(includeCritical: true),
      );
      final provider = (await tester.runAsync(
        () => _createTestProvider(snapshotJson: snap),
      ))!;
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: StationsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Critical Strip must be visible at the very top (above station list)
      final criticalFinder = find.byKey(const Key('critical_alert_strip'));
      expect(criticalFinder, findsOneWidget);

      // Expand Smart Collapse normal stations so ST_LOW (Lv 1) is visible
      await tester.tap(find.byKey(const Key('toggle_normal_stations')));
      await tester.pumpAndSettle();

      // Before pinning: ST_CRIT (Lv 5) must be above ST_LOW (Lv 1)
      final critStationTopBefore = tester.getTopLeft(find.byKey(const Key('station_card_ST_CRIT'))).dy;
      final lowStationTopBefore = tester.getTopLeft(find.byKey(const Key('station_card_ST_LOW'))).dy;
      expect(critStationTopBefore, lessThan(lowStationTopBefore));

      // Tap pin on ST_LOW (Lv 1) -> ST_LOW moves into pinned section above ST_CRIT,
      // while Critical Strip remains ABOVE everything!
      await tester.ensureVisible(find.byKey(const Key('pin_station_ST_LOW')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pin_station_ST_LOW')));
      await tester.pumpAndSettle();

      // SnackBar confirmation appears when pinning
      expect(find.text(const AppStrings('th').get('pinned_to_top_snack')), findsOneWidget);

      // Scroll back to top to verify Critical Strip is still above pinned station
      await tester.scrollUntilVisible(
        criticalFinder,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(provider.isStationPinned('ST_LOW'), isTrue);
      final criticalTop = tester.getTopLeft(criticalFinder).dy;
      final lowStationTopAfter = tester.getTopLeft(find.byKey(const Key('station_card_ST_LOW'))).dy;
      final critStationTopAfter = tester.getTopLeft(find.byKey(const Key('station_card_ST_CRIT'))).dy;
      expect(criticalTop, lessThan(lowStationTopAfter), reason: 'Critical Strip must stay above pinned Lv 1 station');
      expect(lowStationTopAfter, lessThan(critStationTopAfter), reason: 'Pinned station must move to top of station section');

      // Switch to AlertsScreen (Situation) to verify Amphoe pinning + Critical Strip
      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: AlertsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('critical_alert_strip')), findsOneWidget);

      // Expand Smart Collapse normal amphoes so เบตง (Lv 1) is visible
      await tester.scrollUntilVisible(
        find.byKey(const Key('toggle_normal_amphoes')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('toggle_normal_amphoes')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('amphoe_card_เบตง')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(provider.snapshot?.amphoes.length, 8);
      // Pin เบตง (Lv 1) -> appears in "ที่ปักหมุดไว้" section right below Critical Strip!
      await tester.ensureVisible(find.byKey(const Key('pin_amphoe_เบตง')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pin_amphoe_เบตง')));
      await tester.pumpAndSettle();

      expect(provider.isAmphoePinned('เบตง'), isTrue);
      await tester.scrollUntilVisible(
        find.byKey(const Key('critical_alert_strip')),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final critTopAlerts = tester.getTopLeft(find.byKey(const Key('critical_alert_strip'))).dy;
      final pinnedSectionTop = tester.getTopLeft(find.byKey(const Key('pinned_section'))).dy;
      expect(critTopAlerts, lessThan(pinnedSectionTop));
      expect(find.byKey(const Key('pinned_amphoe_tile_เบตง')), findsOneWidget);

      // Unpin เบตง -> removed from pinned section, เมืองยะลา (Lv 5) stays above รามัน (Lv 3)
      await provider.togglePinnedAmphoe('เบตง');
      await tester.pumpAndSettle();
      expect(provider.isAmphoePinned('เบตง'), isFalse);
      await tester.scrollUntilVisible(
        find.byKey(const Key('amphoe_card_เมืองยะลา')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final mueangYUnpinned = tester.getTopLeft(find.byKey(const Key('amphoe_card_เมืองยะลา'))).dy;
      final ramanYUnpinned = tester.getTopLeft(find.byKey(const Key('amphoe_card_รามัน'))).dy;
      expect(mueangYUnpinned, lessThan(ramanYUnpinned));
    });

    testWidgets('stale station with situation_level=5 does NOT trigger _CriticalAlertStrip (LL-014)', (tester) async {
      final staleBkk = DateTime.now()
          .toUtc()
          .add(const Duration(hours: 7))
          .subtract(const Duration(hours: 12));
      final staleStr =
          '${staleBkk.year.toString().padLeft(4, '0')}-${staleBkk.month.toString().padLeft(2, '0')}-${staleBkk.day.toString().padLeft(2, '0')} '
          '${staleBkk.hour.toString().padLeft(2, '0')}:${staleBkk.minute.toString().padLeft(2, '0')}';

      final snap = _buildCustomSnapshotJson(
        amphoes: sampleAmphoes(includeCritical: false),
        stations: [
          {
            'id': 103,
            'oldcode': 'ST_STALE_5',
            'name': 'สถานีข้อมูลเก่า เมืองยะลา',
            'amphoe': 'เมืองยะลา',
            'tumbon': 'สะเตง',
            'lat': 6.5415,
            'lon': 101.2812,
            'level_msl': 17.5,
            'bank_m': 16.5,
            'situation_level': 5,
            'stale': true,
            'datetime': staleStr,
          },
        ],
      );
      final provider = (await tester.runAsync(
        () => _createTestProvider(snapshotJson: snap),
      ))!;
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: StationsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('critical_alert_strip')), findsNothing);
      expect(find.byKey(const Key('station_card_ST_STALE_5')), findsOneWidget);
    });

    test('PDPA deleteAllUserData wipes pinned amphoes and pinned stations 100%', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = LocalStore(prefs);
      final provider = AlertProvider(
        waterService: ThaiWaterService(
          client: MockClient((_) async => http.Response('{}', 500)),
          preferences: prefs,
        ),
        localStorage: store,
        snapshotService: SnapshotService(
          client: MockClient((_) async => http.Response('{}', 500)),
          preferences: prefs,
          useDiskCache: false,
        ),
      );
      addTearDown(provider.dispose);

      await provider.togglePinnedAmphoe('เบตง');
      await provider.togglePinnedStation('X.40A');
      expect(provider.pinnedAmphoes, {'เบตง'});
      expect(provider.pinnedStationCodes, {'X.40A'});
      expect(prefs.getStringList(AppConfig.pinnedAmphoesPrefsKey), ['เบตง']);
      expect(prefs.getStringList(AppConfig.pinnedStationsPrefsKey), ['X.40A']);

      await provider.deleteAllUserData();

      expect(provider.pinnedAmphoes, isEmpty);
      expect(provider.pinnedStationCodes, isEmpty);
      expect(prefs.containsKey(AppConfig.pinnedAmphoesPrefsKey), isFalse);
      expect(prefs.containsKey(AppConfig.pinnedStationsPrefsKey), isFalse);
    });

    for (final brightness in const [Brightness.light, Brightness.dark]) {
      testWidgets(
        'AlertsScreen renders with Critical Strip + pinned cards at 375x812 @ 1.35x (${brightness.name}) with 0 RenderFlex overflow',
        (tester) async {
          tester.view.physicalSize = const ui.Size(375, 812);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final snap = _buildCustomSnapshotJson(
            amphoes: sampleAmphoes(includeCritical: true),
            stations: sampleStations(includeCritical: true),
          );
          final provider = (await tester.runAsync(
            () => _createTestProvider(snapshotJson: snap),
          ))!;
          addTearDown(provider.dispose);
          await tester.runAsync(() async {
            await provider.togglePinnedStation('ST_LOW');
            await provider.togglePinnedAmphoe('เบตง');
          });

          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = (details) => errors.add(details);
          addTearDown(() => FlutterError.onError = prevOnError);

          await tester.pumpWidget(
            ChangeNotifierProvider<AlertProvider>.value(
              value: provider,
              child: MaterialApp(
                theme: ThemeData(brightness: brightness, useMaterial3: true),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(1.35),
                  ),
                  child: child!,
                ),
                home: const AlertsScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Scroll through the entire list so all amphoe & station cards build and lay out
          await tester.scrollUntilVisible(
            find.byKey(const Key('amphoe_card_รามัน')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();

          FlutterError.onError = prevOnError;
          expect(
            errors,
            isEmpty,
            reason: 'Expected 0 overflow/layout errors in ${brightness.name} at 375x812 @ 1.35x: $errors',
          );
        },
      );
    }
  });
}
