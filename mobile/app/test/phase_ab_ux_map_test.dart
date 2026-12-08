import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yala_flood_app/config/app_config.dart';
import 'package:yala_flood_app/l10n/app_strings.dart';
import 'package:yala_flood_app/models/flood_snapshot.dart';
import 'package:yala_flood_app/screens/alerts_screen.dart';
import 'package:yala_flood_app/screens/amphoe_detail_screen.dart';
import 'package:yala_flood_app/screens/app_shell.dart';
import 'package:yala_flood_app/screens/emergency_screen.dart';
import 'package:yala_flood_app/screens/home_screen.dart';
import 'package:yala_flood_app/screens/settings_screen.dart';
import 'package:yala_flood_app/screens/stations_screen.dart';
import 'package:yala_flood_app/services/deep_link_service.dart';
import 'package:yala_flood_app/services/local_store.dart';
import 'package:yala_flood_app/services/snapshot_service.dart';
import 'package:yala_flood_app/services/thai_water_service.dart';
import 'package:yala_flood_app/state/alert_provider.dart';
import 'package:yala_flood_app/widgets/station_marker.dart';

Map<String, dynamic> _buildPhaseAbSnapshot({
  bool emptyHourly = false,
  bool cachedFallback = false,
  bool includeElevated = false,
}) {
  final nowIso = DateTime.now().toIso8601String();
  final nowBkk = DateTime.now().toUtc().add(const Duration(hours: 7));
  final dtStr =
      '${nowBkk.year.toString().padLeft(4, '0')}-${nowBkk.month.toString().padLeft(2, '0')}-${nowBkk.day.toString().padLeft(2, '0')} '
      '${nowBkk.hour.toString().padLeft(2, '0')}:${nowBkk.minute.toString().padLeft(2, '0')}';

  final hourly = emptyHourly
      ? <Map<String, dynamic>>[]
      : [
          for (var i = 0; i < 6; i++)
            {
              'time': '2026-12-02T${(10 + i).toString().padLeft(2, '0')}:00',
              'mm': i == 2 ? 6.4 : 0.5,
              'prob': 40 + i * 5,
            },
        ];

  final amphoes = [
    for (final amp in AppConfig.riskAmphoeTh)
      {
        'amphoe': amp,
        'basin': 'ลุ่มน้ำปัตตานี',
        'rain': {
          'max_rain_1h_mm': 0.5,
          'max_rain_24h_mm': amp == 'เมืองยะลา' ? 18.5 : 3.2,
          'is_cached_fallback': cachedFallback,
          'rain_fetched_at': nowIso,
        },
        'weather_forecast': {
          'forecast_6h_mm': 4.0,
          'forecast_24h_mm': 12.5,
          'forecast_72h_mm': 24.0,
          'hourly_next_24h': hourly,
          'is_cached_fallback': cachedFallback,
          'weather_fetched_at': nowIso,
        },
        'assessment': {
          'level': includeElevated && amp == 'เมืองยะลา' ? 3 : 1,
          'score': includeElevated && amp == 'เมืองยะลา' ? 55.0 : 5.0,
          'label_th': includeElevated && amp == 'เมืองยะลา' ? 'เตือนภัย' : 'ปกติ',
          'action_th': 'ติดตามสถานการณ์',
          'lead_time_hours': amp == 'เมืองยะลา' ? '6–12 ชม.' : null,
        },
        'watch_areas': const <Map<String, dynamic>>[],
      },
  ];

  final stations = [
    {
      'id': 1,
      'oldcode': 'X.40A',
      'name': 'สะพานท่าสาป',
      'amphoe': 'เมืองยะลา',
      'tumbon': 'ท่าสาป',
      'lat': 6.548,
      'lon': 101.258,
      'level_msl': includeElevated ? 16.0 : 12.5,
      'bank_m': 16.5,
      'watch_m': 14.5,
      'critical_m': 16.5,
      'situation_level': includeElevated ? 4 : 3,
      'datetime': dtStr,
    },
    {
      'id': 2,
      'oldcode': 'X.273',
      'name': 'บ้านปายอยือนิ',
      'amphoe': 'รามัน',
      'tumbon': 'กายูบอเกาะ',
      'lat': 6.479,
      'lon': 101.444,
      'level_msl': 11.2,
      'bank_m': 16.5,
      'watch_m': 14.0,
      'critical_m': 16.5,
      'situation_level': 3,
      'datetime': dtStr,
    },
    {
      'id': 3,
      'oldcode': 'X.77',
      'name': 'บ้านหัวสะพาน',
      'amphoe': 'ธารโต',
      'tumbon': 'คีรีเขต',
      'lat': 6.1525,
      'lon': 101.0809,
      'level_msl': 35.0,
      'bank_m': 40.3,
      'watch_m': 38.0,
      'critical_m': 39.7,
      'situation_level': 3,
      'datetime': dtStr,
    },
  ];

  return {
    'schema_version': 2,
    'formula_version': 5,
    'generated_at': nowIso,
    'content_hash': 'phase_ab_test_hash_001',
    'province': {'code': '95', 'name_th': 'ยะลา'},
    'degraded_sources': cachedFallback ? ['open_meteo_weather'] : <String>[],
    'rain_gauges_summary': {'total': 87},
    'amphoes': amphoes,
    'stations': stations,
  };
}

Future<AlertProvider> _createLoadedProvider({
  Map<String, dynamic>? snapshotJson,
}) async {
  final snap = snapshotJson ?? _buildPhaseAbSnapshot();
  SharedPreferences.setMockInitialValues({
    AppConfig.cacheSnapshotKey: jsonEncode(snap),
  });
  final prefs = await SharedPreferences.getInstance();
  final provider = AlertProvider(
    waterService: ThaiWaterService(
      client: MockClient((_) async => http.Response('{}', 500)),
      preferences: prefs,
    ),
    localStorage: LocalStore(prefs),
    snapshotService: SnapshotService(
      client: MockClient((_) async => http.Response('{}', 500)),
      preferences: prefs,
      useDiskCache: false,
    ),
  );
  await provider.hydrate();
  return provider;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase A+B — GeoJSON Offices, 449 Village Zones & Snapshot Parsing', () {
    test('parses Provincial Hall (6.5413, 101.2803) and all 8 Amphoe District Offices inside own rings', () {
      final raw = File('assets/geo/yala_amphoes.geojson').readAsStringSync();
      final office = SnapshotService.parseProvinceOffice(raw);
      expect(office, isNotNull);
      expect(office!.nameTh, 'ศาลากลางจังหวัดยะลา');
      expect(office.lat, closeTo(6.5413, 0.001));
      expect(office.lon, closeTo(101.2803, 0.001));

      final bounds = SnapshotService.parseGeoJsonBoundaries(raw);
      expect(bounds.length, 8);
      for (final b in bounds) {
        expect(b.officePoint, isNotNull, reason: '${b.amphoeTh} missing officePoint');
        expect(b.officeNameTh, isNotEmpty, reason: '${b.amphoeTh} missing officeNameTh');
        expect(
          SnapshotService.pointInRings(b.officePoint!, b.rings),
          isTrue,
          reason: '${b.amphoeTh} officePoint must be inside its own polygon',
        );
      }

      final vzRaw = File('assets/geo/yala_village_zones.geojson').readAsStringSync();
      final vz = SnapshotService.parseVillageZones(vzRaw);
      expect(vz.length, 449);
    });

    test('FloodSnapshot parses degraded_sources and rain/weather cached fallback fields (#4)', () {
      final snap = FloodSnapshot.fromJson(
        _buildPhaseAbSnapshot(emptyHourly: true, cachedFallback: true),
      );
      expect(snap.degradedSources, ['open_meteo_weather']);
      final mueang = snap.byAmphoe('เมืองยะลา')!;
      expect(mueang.weatherIsCachedFallback, isTrue);
      expect(mueang.weatherFetchedAt, isNotNull);
      expect(mueang.rainIsCachedFallback, isTrue);
      expect(mueang.hourlyNext24h, isEmpty);
    });
  });

  group('Phase A+B — Rain Forecast Fallback Card (#4) & Clean Amphoe Card + Detail Screen (#11)', () {
    testWidgets('Rain card stays visible when hourlyNext24h is empty and shows cached fallback badge', (tester) async {
      final provider = (await tester.runAsync(
        () => _createLoadedProvider(
          snapshotJson: _buildPhaseAbSnapshot(
            emptyHourly: true,
            cachedFallback: true,
          ),
        ),
      ))!;
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: AlertsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('rain_forecast_card')), findsOneWidget);
      expect(find.byKey(const Key('rain_forecast_empty_notice')), findsOneWidget);
      expect(find.byKey(const Key('rain_cached_fallback_badge')), findsOneWidget);
    });

    testWidgets('Lv 1 amphoe card hides village list; tapping opens AmphoeDetailScreen with ALL villages (not capped at 10)', (tester) async {
      final provider = (await tester.runAsync(() async {
        final p = await _createLoadedProvider();
        await p.ensureSubdistrictsLoaded();
        await p.ensureVillagesAndZonesLoaded();
        return p;
      }))!;
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: AlertsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Lv 1 amphoe card must NOT show watch_areas_header on the card itself
      expect(find.text('พื้นที่หมู่บ้าน/ตำบลที่ต้องเฝ้าระวัง'), findsNothing);

      final mueangCard = find.byKey(const Key('amphoe_card_เมืองยะลา'));
      await tester.scrollUntilVisible(
        mueangCard,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(mueangCard);
      await tester.pumpAndSettle();

      expect(find.byType(AmphoeDetailScreen), findsOneWidget);
      // เมืองยะลา has 14 tambons and > 70 villages (not capped at 10!)
      final mueangVillages = provider.villagesForAmphoe('เมืองยะลา');
      expect(mueangVillages.length, greaterThan(50));
      expect(find.textContaining('${mueangVillages.length} หมู่บ้าน'), findsOneWidget);

      // Search filters tambon/village cleanly
      await tester.enterText(find.byKey(const Key('amphoe_detail_search')), 'สะเตง');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tambon_group_สะเตง')), findsOneWidget);
    });
  });

  group('Phase A+B — ThemeMode (#7) & PDPA Reset', () {
    testWidgets('SettingsScreen SegmentedButton updates themeMode and deleteAllUserData resets to system', (tester) async {
      final provider = (await tester.runAsync(() => _createLoadedProvider()))!;
      addTearDown(provider.dispose);

      expect(provider.settings.themeMode, 'system');

      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('theme_mode_selector')), findsOneWidget);
      await tester.tap(find.text('มืด'));
      await tester.pumpAndSettle();
      expect(provider.settings.themeMode, 'dark');

      await tester.tap(find.text('สว่าง'));
      await tester.pumpAndSettle();
      expect(provider.settings.themeMode, 'light');

      // PDPA wipe resets themeMode back to 'system'
      await tester.runAsync(() => provider.deleteAllUserData());
      expect(provider.settings.themeMode, 'system');
    });
  });

  group('Phase A+B — Smart Collapse (#6) & Map DEM Toggle (#1)', () {
    testWidgets('Elevated amphoe (Lv >= 2) stays expanded while Lv 1 amphoes collapse/expand cleanly', (tester) async {
      final provider = (await tester.runAsync(
        () => _createLoadedProvider(
          snapshotJson: _buildPhaseAbSnapshot(includeElevated: true),
        ),
      ))!;
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: AlertsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // เมืองยะลา (Lv 3) MUST be visible immediately without expanding Lv 1 group
      await tester.scrollUntilVisible(
        find.byKey(const Key('amphoe_card_เมืองยะลา')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('amphoe_card_เมืองยะลา')), findsOneWidget);
      // เบตง (Lv 1) is collapsed by default when there is an elevated amphoe
      expect(find.byKey(const Key('amphoe_card_เบตง')), findsNothing);

      // Tapping toggle expands normal amphoes
      await tester.scrollUntilVisible(
        find.byKey(const Key('toggle_normal_amphoes')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('toggle_normal_amphoes')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('amphoe_card_เบตง')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('amphoe_card_เบตง')), findsOneWidget);
    });

    testWidgets('HomeScreen DEM layer is OFF by default and toggles cleanly via FAB and legend close chip', (tester) async {
      final provider = (await tester.runAsync(() => _createLoadedProvider()))!;
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const Key('dem_layer_toggle')), findsOneWidget);
      expect(find.text('พื้นที่ลุ่มต่ำ (DEM)'), findsOneWidget);
      expect(find.text('ความสูงพื้นที่ (ม.รทก.)'), findsNothing);

      // เปิดชั้น DEM ผ่านปุ่มไอคอนภูเขามุมขวาบน
      await tester.tap(find.byKey(const Key('dem_layer_toggle')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('ความสูงพื้นที่ (ม.รทก.)'), findsOneWidget);
      expect(find.byKey(const Key('dem_legend_close')), findsOneWidget);

      // แตะที่แถบ DEM legend มุมซ้ายล่างเพื่อปิดกลับเป็นปุ่มพื้นที่ลุ่มต่ำ (DEM)
      await tester.tap(find.byKey(const Key('dem_legend_close')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('ความสูงพื้นที่ (ม.รทก.)'), findsNothing);
      expect(find.text('พื้นที่ลุ่มต่ำ (DEM)'), findsOneWidget);
    });
  });

  group('Phase A+B — QA & User Tester Remediation Regressions (LL-022)', () {
    test('DeepLinkService.parse routes yalaflood://stations, /sos, /shelters and /station/<code>', () {
      final stations = DeepLinkService.parse(Uri.parse('yalaflood://stations'));
      expect(stations, isNotNull);
      expect(stations!.route, '/stations');

      final sos = DeepLinkService.parse(Uri.parse('yalaflood://sos'));
      expect(sos, isNotNull);
      expect(sos!.route, '/sos');

      final shelters = DeepLinkService.parse(Uri.parse('yalaflood://shelters'));
      expect(shelters, isNotNull);
      expect(shelters!.route, '/shelters');

      final station = DeepLinkService.parse(Uri.parse('yalaflood://station/PAT002'));
      expect(station, isNotNull);
      expect(station!.route, '/station');
      expect(station.argument, 'PAT002');
    });

    test('onboarding_banner_sub Thai copy is concise to avoid mid-word truncation on 375pt screens', () {
      final sub = const AppStrings('th').get('onboarding_banner_sub');
      expect(sub.length, lessThanOrEqualTo(60));
      expect(sub, isNot(contains('...')));
    });

    testWidgets('Province view uses compact station dots (no long label occluding amphoe/provincial hall) and shows full labels when drilled into amphoe', (tester) async {
      final provider = (await tester.runAsync(() => _createLoadedProvider()))!;
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AlertProvider>.value(
          value: provider,
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      // ระดับจังหวัด: หมุดศาลากลางและป้ายอำเภอแสดงชัดเจน ส่วนสถานีเป็นจุดกะทัดรัด (showLabel == false)
      expect(find.byKey(const Key('province_office_marker')), findsOneWidget);
      final markerFinder = find.byKey(const Key('station_marker_X.77'));
      expect(markerFinder, findsOneWidget);
      final compactMarker = tester.widget<StationMarker>(markerFinder);
      expect(compactMarker.showLabel, isFalse);
      expect(find.text('บ้านหัวสะพาน'), findsNothing);
      expect(find.text('บ้านปายอยือนิ'), findsNothing);

      // ยังคงแตะจุดสถานีเพื่อเปิดการ์ดรายละเอียดสถานีได้ตามเดิม
      await tester.tap(markerFinder);
      await tester.pumpAndSettle();
      expect(find.text('ดูรายละเอียดสถานี'), findsOneWidget);

      // ปิด bottom sheet แล้วแตะแผนที่ขณะยังมี _selectedCode อยู่ -> ต้องล้าง _selectedCode ก่อนโดยไม่ drill-down เข้าอำเภอ
      Navigator.of(tester.element(find.text('ดูรายละเอียดสถานี'))).pop();
      await tester.pumpAndSettle();
      expect(tester.widget<StationMarker>(markerFinder).selected, isTrue);

      final markerPos = tester.getCenter(markerFinder);
      // แตะพื้นที่ว่างบนแผนที่ใกล้เคียง (อยู่ในโพลิกอน จ.ยะลา แต่ไม่โดนตัวหมุด)
      await tester.tapAt(markerPos + const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<StationMarker>(markerFinder).selected, isFalse);
      // ยังอยู่ที่มุมมองระดับจังหวัด (ไม่ทะลุไป drill-down เข้าอำเภอในจังหวะเดียวกัน)
      expect(
        find.byKey(const Key('my_area_status_card')),
        findsOneWidget,
      );
      expect(
        find.text(const AppStrings('th').get('map_back_province')),
        findsNothing,
      );

      // เมื่อซูมเข้าอำเภอรามันผ่านแถบด้านล่าง -> ป้ายชื่อสถานีวัดน้ำเต็ม (บ้านปายอยือนิ) แสดงตามปกติ
      final ramanChip = find.widgetWithText(ActionChip, 'รามัน');
      await tester.tap(ramanChip);
      await tester.pump(const Duration(milliseconds: 400));
      final expandedMarker = tester.widget<StationMarker>(
        find.byKey(const Key('station_marker_X.273')),
      );
      expect(expandedMarker.showLabel, isTrue);
      expect(find.text('บ้านปายอยือนิ'), findsOneWidget);
    });
  });

  group('Phase A+B — 4-Language Zero Thai Leakage Audit', () {
    test('All new Phase A+B keys have zero Thai characters in en, zh, ms', () {
      final thaiRegex = RegExp(r'[\u0E00-\u0E7F]');
      const newKeys = [
        'tab_alerts',
        'tab_stations',
        'info_title',
        'stations_title',
        'emergency_title',
        'emergency_seg_contacts',
        'emergency_seg_shelters',
        'pinned_section_header',
        'pinned_stations_section',
        'normal_amphoes_group',
        'normal_stations_group',
        'tap_expand_normal',
        'tap_collapse_normal',
        'rain_forecast_unavailable',
        'rain_cached_fallback_badge',
        'tap_view_all_villages_hint',
        'amphoe_detail_villages_header',
        'search_tambon_village_hint',
        'downstream_lead_time_label',
        'stations_in_amphoe_header',
        'no_stations_in_amphoe',
        'no_matching_village',
        'zone_label_short',
        'theme_section',
        'theme_system',
        'theme_light',
        'theme_dark',
        'dem_layer_btn',
        'village_zone_approx_notice',
        'province_office_label',
        'impact_area_legend_title',
        'impact_area_normal_hint',
      ];
      for (final lang in const ['en', 'zh', 'ms']) {
        final s = AppStrings(lang);
        for (final key in newKeys) {
          final val = s.get(key);
          expect(val, isNot(key), reason: 'Missing $lang translation for $key');
          expect(
            thaiRegex.hasMatch(val),
            isFalse,
            reason: 'Thai leakage in $lang for $key: $val',
          );
        }
      }
    });
  });

  group('Phase A+B — 375x812 @ 1.35x Light & Dark 0 RenderFlex Overflow Regression', () {
    for (final brightness in const [Brightness.light, Brightness.dark]) {
      testWidgets(
        'AppShell (4 tabs), StationsScreen, EmergencyScreen, AmphoeDetailScreen & SettingsScreen render with 0 overflow (${brightness.name})',
        (tester) async {
          tester.view.physicalSize = const ui.Size(375, 812);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final provider = (await tester.runAsync(
            () => _createLoadedProvider(
              snapshotJson: _buildPhaseAbSnapshot(includeElevated: true),
            ),
          ))!;
          addTearDown(provider.dispose);
          await tester.runAsync(() async {
            await provider.togglePinnedAmphoe('เมืองยะลา');
            await provider.togglePinnedStation('X.40A');
          });

          final screenErrors = <String>[];
          final prevOnError = FlutterError.onError;
          String currentScreen = '';
          FlutterError.onError = (details) {
            screenErrors.add('[$currentScreen] ${details.exceptionAsString()}');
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

          try {
            for (final entry in <(String, Widget)>[
              ('AppShell', const AppShell()),
              ('StationsScreen', const StationsScreen()),
              ('EmergencyScreen.contacts', const EmergencyScreen(initialSegment: EmergencySegment.contacts)),
              ('EmergencyScreen.shelters', const EmergencyScreen(initialSegment: EmergencySegment.shelters)),
              ('AmphoeDetailScreen', const AmphoeDetailScreen(amphoeTh: 'เมืองยะลา')),
              ('SettingsScreen', const SettingsScreen()),
            ]) {
              currentScreen = entry.$1;
              await tester.pumpWidget(wrap(entry.$2));
              await tester.pump(const Duration(milliseconds: 350));
            }
          } finally {
            FlutterError.onError = prevOnError;
          }

          expect(
            screenErrors,
            isEmpty,
            reason: 'Overflow/layout errors in ${brightness.name} at 375x812 @ 1.35x:\n${screenErrors.join('\n')}',
          );
        },
      );
    }
  });
}
