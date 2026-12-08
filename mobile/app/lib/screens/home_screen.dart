import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yala_flood_app/config/app_config.dart';
import 'package:yala_flood_app/l10n/app_strings.dart';
import 'package:yala_flood_app/models/flood_snapshot.dart';
import 'package:yala_flood_app/models/risk_level.dart';
import 'package:yala_flood_app/models/saved_place.dart';
import 'package:yala_flood_app/models/station.dart';
import 'package:yala_flood_app/screens/guide_screen.dart';
import 'package:yala_flood_app/screens/station_detail_screen.dart';
import 'package:yala_flood_app/services/caching_tile_provider.dart';
import 'package:yala_flood_app/services/snapshot_service.dart';
import 'package:yala_flood_app/services/voice_briefing_service.dart';
import 'package:yala_flood_app/state/alert_provider.dart';
import 'package:yala_flood_app/widgets/family_watch_strip.dart';
import 'package:yala_flood_app/widgets/flood_status_widgets.dart';
import 'package:yala_flood_app/widgets/risk_badge.dart';
import 'package:yala_flood_app/widgets/share_status_sheet.dart';
import 'package:yala_flood_app/widgets/station_marker.dart';

/// แถบที่ 1 "แผนที่":
/// - รองรับ iOS Light Mode & Dark Mode ชัดเจนทุกตัวอักษรและป้ายแผนที่
/// - ระบายสีไล่ระดับจริงตามความสูงภูมิประเทศจากระดับน้ำทะเล (Copernicus DEM ม.รทก.)
/// - เส้นขอบเว้าโค้งตามพื้นที่อ้างอิงจริง 3 ระดับ (8 อำเภอ → 58 ตำบล → โซนหมู่บ้าน)
/// - ป้ายสถานีแสดงชื่อสถานีจริง (เช่น บ้านปายอยือนิ) รองรับ 4 ภาษาเต็มรูปแบบ
/// - ปุ่มระบุพิกัด GPS เครื่องผู้ใช้ (PDPA) และปักหมุดบนแผนที่เพื่อเทียบความสูงและระดับแจ้งเตือน
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final MapController _mapController = MapController();
  final CachingTileProvider _tileProvider = CachingTileProvider();
  String? _selectedCode;
  String? _drillAmphoe;
  String? _drillTumbon;
  bool _pinDropMode = false;
  bool _locatingGps = false;
  bool _showElevationLayer = false;
  bool _damExpanded = false;
  bool _familyExpanded = false;

  // Memoized map polygons so unrelated notifyListeners() calls don't reallocate 400+ polygons
  String? _cachedPolyKey;
  List<Polygon> _cachedPolygons = const <Polygon>[];

  static const ColorFilter _kDarkMapColorFilter = ColorFilter.matrix(<double>[
    -0.82, 0, 0, 0, 224,
    0, -0.82, 0, 0, 232,
    0, 0, -0.78, 0, 242,
    0, 0, 0, 1, 0,
  ]);

  static Widget _darkMapTileBuilder(
    BuildContext context,
    Widget tileWidget,
    TileImage tile,
  ) {
    return ColorFiltered(
      colorFilter: _kDarkMapColorFilter,
      child: tileWidget,
    );
  }

  static final LatLngBounds _yalaBounds = LatLngBounds(
    const LatLng(5.55, 100.78),
    const LatLng(6.76, 101.68),
  );

  static const List<LatLng> _outerWorldMask = [
    LatLng(-20, 60),
    LatLng(-20, 140),
    LatLng(35, 140),
    LatLng(35, 60),
  ];

  @override
  void dispose() {
    _mapController.dispose();
    _tileProvider.dispose();
    super.dispose();
  }

  void _drillToProvince() {
    setState(() {
      _drillAmphoe = null;
      _drillTumbon = null;
      _selectedCode = null;
    });
    _mapController.move(
      const LatLng(AppConfig.defaultLat, AppConfig.defaultLng),
      AppConfig.defaultZoom,
    );
  }

  void _drillToAmphoe(AlertProvider provider, String amphoeTh) {
    setState(() {
      _drillAmphoe = amphoeTh;
      _drillTumbon = null;
    });
    unawaited(provider.ensureSubdistrictsLoaded());
    unawaited(provider.ensureVillagesAndZonesLoaded());
    for (final b in provider.boundaries) {
      if (b.amphoeTh == amphoeTh) {
        _mapController.move(b.pinPoint, 10.6);
        break;
      }
    }
  }

  void _drillToTumbon(AlertProvider provider, String amphoeTh, String tumbonTh) {
    setState(() {
      _drillAmphoe = amphoeTh;
      _drillTumbon = tumbonTh;
    });
    unawaited(provider.ensureVillagesAndZonesLoaded());
    for (final sub in provider.subdistrictsOf(amphoeTh)) {
      if (sub.tumbonTh == tumbonTh) {
        _mapController.move(sub.centroid, 12.2);
        break;
      }
    }
  }

  void _toggleElevationLayer(AlertProvider provider, bool nextValue) {
    setState(() => _showElevationLayer = nextValue);
    if (nextValue) {
      unawaited(provider.ensureElevationZonesLoaded());
    }
  }

  Future<void> _locateUserOnMap(AlertProvider provider) async {
    final strings = provider.strings;
    if (!provider.gpsConsentGranted) {
      final approved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.get('gps_consent_title')),
          content: Text(strings.get('gps_consent_body')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(strings.get('gps_decline')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(strings.get('gps_accept')),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
      await provider.setGpsConsent(true);
    }

    setState(() => _locatingGps = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(strings.get('gps_permission_denied'))),
          );
        }
        return;
      }
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(strings.get('gps_service_disabled'))),
          );
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      final inYala = pos.latitude >= 5.5 &&
          pos.latitude <= 7.2 &&
          pos.longitude >= 100.5 &&
          pos.longitude <= 101.9;
      if (!inYala) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.get('outside_yala_notice'))),
        );
        return;
      }
      await provider.setPinnedLocation(pos.latitude, pos.longitude, isGps: true);
      if (mounted) {
        setState(() => _pinDropMode = false);
        _mapController.move(LatLng(pos.latitude, pos.longitude), 12.2);
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.get('gps_permission_denied'))),
        );
      }
    } finally {
      if (mounted) setState(() => _locatingGps = false);
    }
  }

  Future<void> _dropPinAt(AlertProvider provider, LatLng pt) async {
    final strings = provider.strings;
    final inYala = pt.latitude >= 5.5 &&
        pt.latitude <= 7.2 &&
        pt.longitude >= 100.5 &&
        pt.longitude <= 101.9;
    if (!inYala) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.get('outside_yala_notice'))),
      );
      return;
    }
    await provider.setPinnedLocation(pt.latitude, pt.longitude, isGps: false);
    if (mounted) {
      setState(() => _pinDropMode = false);
    }
  }

  void _openDetail(Station station) {
    context.read<AlertProvider>().setSelectedStation(station.code);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StationDetailScreen(stationCode: station.code),
      ),
    );
  }

  Future<void> _showStationSheet(Station station, AppStrings strings) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.stationFullName(station),
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                  ),
                  RiskBadge(level: station.riskLevel, strings: strings),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                strings.stationLocation(station),
                style: Theme.of(sheetContext).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Text(_stationSummary(station, strings)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _openDetail(station);
                  },
                  icon: const Icon(Icons.insights_outlined),
                  label: Text(strings.get('view_station_detail')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _stationSummary(Station station, AppStrings strings) {
    final level = station.displayLevel;
    final buffer = StringBuffer();
    if (level != null) {
      buffer.write(
        '${strings.get('latest_water_level')} ${level.toStringAsFixed(2)} ${strings.get('unit_msl')}',
      );
    } else {
      buffer.write(strings.get('no_water_reading'));
    }
    final remaining = station.remainingToBank;
    if (remaining != null) {
      buffer.write(' · ${strings.remainingToBankText(remaining)}');
    }
    if (station.trend != WaterTrend.unknown) {
      buffer.write(' · ${strings.waterTrendLabel(station.trend)}');
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AlertProvider>();
    final strings = provider.strings;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.get('app_title'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            if (provider.lastUpdated != null)
              Text(
                strings.formatTime(provider.lastUpdated!),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: strings.get('share_status_btn'),
            onPressed: () {
              final targetAmp = _drillAmphoe ??
                  provider.settings.selectedAmphoeTh ??
                  'เมืองยะลา';
              final lv = provider.amphoeAlertLevel(targetAmp).value;
              showShareStatusSheet(
                context,
                provider: provider,
                placeLabel: strings.amphoe(targetAmp),
                amphoeTh: targetAmp,
                level: lv,
              );
            },
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(
            tooltip: strings.get('guide_title'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const GuideScreen()),
            ),
            icon: const Icon(Icons.menu_book_outlined),
          ),
          IconButton(
            tooltip: strings.get('refresh_tooltip'),
            onPressed: provider.loading
                ? null
                : () => provider.refresh(force: true),
            icon: provider.loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: _buildBody(context, provider),
    );
  }

  Widget _buildBody(BuildContext context, AlertProvider provider) {
    final strings = provider.strings;
    if (provider.loading && provider.stations.isEmpty) {
      return _LoadingView(strings: strings);
    }
    if (provider.stations.isEmpty) {
      return _ErrorView(
        strings: strings,
        message: strings.lang == 'th'
            ? (provider.errorTh ?? strings.get('no_station_data'))
            : strings.get('no_station_data'),
        onRetry: () => provider.refresh(force: true),
      );
    }

    final dam = provider.snapshot?.bangLangDam;
    final pinAssessment = provider.userPinAssessment;

    return Column(
      children: [
        if (provider.isSnapshotAged && provider.snapshotAge != null)
          StaleDataSafetyBanner(
            strings: strings,
            age: provider.snapshotAge!,
            compact: true,
          ),
        if (provider.isOffline || provider.noticeTh != null)
          _OfflineBanner(strings: strings, messageTh: provider.noticeTh),
        _MyAreaStatusCard(
          provider: provider,
          drillAmphoe: _drillAmphoe,
          dam: dam,
          damExpanded: _damExpanded,
          familyExpanded: _familyExpanded,
          onToggleDam: () => setState(() => _damExpanded = !_damExpanded),
          onToggleFamily: () {
            final next = !_familyExpanded;
            setState(() => _familyExpanded = next);
            if (next) {
              unawaited(provider.ensureSubdistrictsLoaded());
              unawaited(provider.ensureDemGridLoaded());
              unawaited(provider.ensureVillagesAndZonesLoaded());
            }
          },
        ),
        if (_damExpanded && dam != null)
          _BangLangDamCard(dam: dam, strings: strings),
        if (_familyExpanded ||
            (!provider.onboardingDone && provider.savedPlaces.isEmpty))
          FamilyWatchStrip(
            provider: provider,
            onFocusPoint: (pt, amphoeTh) {
              setState(() {
                _drillAmphoe = amphoeTh;
                _drillTumbon = null;
                _familyExpanded = false;
              });
              unawaited(provider.ensureSubdistrictsLoaded());
              unawaited(provider.ensureVillagesAndZonesLoaded());
              _mapController.move(pt, 12.0);
            },
          ),
        if (_drillAmphoe != null)
          _DrillBreadcrumbBar(
            drillAmphoe: _drillAmphoe,
            drillTumbon: _drillTumbon,
            provider: provider,
            onBackProvince: _drillToProvince,
            onBackAmphoe: () => _drillToAmphoe(provider, _drillAmphoe!),
          ),
        if (_pinDropMode)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Row(
              children: [
                Icon(
                  Icons.push_pin,
                  size: 16,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    strings.get('pin_mode_hint'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => setState(() => _pinDropMode = false),
                  child: Text(strings.get('cancel')),
                ),
              ],
            ),
          ),
        if (_drillTumbon != null)
          Container(
            key: const Key('village_zone_approx_notice'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 14,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    strings.get('village_zone_approx_notice'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              _buildMap(context, provider),
              // ปุ่มควบคุมตำแหน่ง GPS, ปักหมุด และสลับชั้นข้อมูลพื้นที่ลุ่มต่ำ (DEM)
              Positioned(
                right: 10,
                top: 10,
                child: Column(
                  children: [
                    _MapActionFab(
                      icon: _locatingGps ? Icons.gps_not_fixed : Icons.my_location,
                      tooltip: strings.get('my_location_btn'),
                      active: pinAssessment?.isGps == true,
                      loading: _locatingGps,
                      onPressed: _locatingGps ? null : () => _locateUserOnMap(provider),
                    ),
                    const SizedBox(height: 8),
                    _MapActionFab(
                      icon: _pinDropMode ? Icons.close : Icons.add_location_alt,
                      tooltip: strings.get('pin_mode_btn'),
                      active: _pinDropMode || (pinAssessment != null && !pinAssessment.isGps),
                      onPressed: () => setState(() => _pinDropMode = !_pinDropMode),
                    ),
                    const SizedBox(height: 8),
                    _MapActionFab(
                      key: const Key('dem_layer_toggle'),
                      icon: Icons.terrain,
                      tooltip: strings.get('dem_layer_btn'),
                      active: _showElevationLayer,
                      onPressed: () =>
                          _toggleElevationLayer(provider, !_showElevationLayer),
                    ),
                  ],
                ),
              ),
              // แถบคำอธิบายชั้นข้อมูล: แสดง DEM legend เมื่อเปิดชั้น DEM (แตะปิดได้) หรือปุ่มสวิตช์ขนาดกะทัดรัดเมื่อปิด
              Positioned(
                left: 10,
                bottom: pinAssessment != null ? 102 : 10,
                child: _showElevationLayer
                    ? _ElevationLegendChip(
                        strings: strings,
                        onClose: () => _toggleElevationLayer(provider, false),
                      )
                    : _DemToggleChip(
                        strings: strings,
                        onTap: () => _toggleElevationLayer(provider, true),
                      ),
              ),
              // การ์ดสรุปพิกัดของผู้ใช้ / หมุดปักเทียบระดับน้ำและระดับแจ้งเตือน
              if (pinAssessment != null)
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  child: _UserPinCard(
                    assessment: pinAssessment,
                    provider: provider,
                    onClear: () => provider.clearPinnedLocation(),
                    onFocus: () => _mapController.move(pinAssessment.point, 13.0),
                  ),
                ),
            ],
          ),
        ),
        _DrillListStrip(
          provider: provider,
          drillAmphoe: _drillAmphoe,
          drillTumbon: _drillTumbon,
          onSelectAmphoe: (amp) => _drillToAmphoe(provider, amp),
          onSelectTumbon: (amp, tam) => _drillToTumbon(provider, amp, tam),
          onSelectVillage: (v) => _mapController.move(v.point, 14.0),
        ),
      ],
    );
  }

  List<Polygon> _buildMemoizedPolygons(
    AlertProvider provider,
    bool isDark,
  ) {
    final stSig = provider.stations
        .map((s) => '${s.code}:${s.riskLevel.severity}:${s.displayLevel?.toStringAsFixed(2) ?? ''}')
        .join(',');
    final polyKey = '${_drillAmphoe ?? ''}|${_drillTumbon ?? ''}|'
        '${isDark ? 1 : 0}|${_showElevationLayer ? 1 : 0}|'
        '${provider.snapshot?.contentHash ?? ''}|'
        '${provider.boundaries.length}|${provider.subdistricts.length}|'
        '${provider.elevationZones.length}|${provider.villageZones.length}|$stSig';
    if (_cachedPolyKey == polyKey) {
      return _cachedPolygons;
    }

    final maskHoles = <List<LatLng>>[
      for (final b in provider.boundaries) ...b.rings,
    ];
    final polygons = <Polygon>[];
    if (maskHoles.isNotEmpty) {
      polygons.add(
        Polygon(
          points: _outerWorldMask,
          holePointsList: maskHoles,
          color: const Color(0xD90F172A),
          borderColor: Colors.transparent,
          borderStrokeWidth: 0,
        ),
      );
    }

    // ชั้นความสูงภูมิประเทศ (DEM) — ปิดเป็นค่าเริ่มต้นเพื่อให้เห็นถนน/แม่น้ำบนแผนที่ชัดเจน (#1)
    final elevZones = _showElevationLayer
        ? provider.elevationZonesOf(_drillAmphoe)
        : const <ElevationBandZone>[];
    if (_showElevationLayer && _drillTumbon == null && elevZones.isNotEmpty) {
      for (final ez in elevZones) {
        final gradColor = provider.elevationGradientColor(
          ez.elevMid,
          ez.amphoeTh,
          exposureZone: ez.exposureZone,
        );
        polygons.add(
          Polygon(
            points: ez.ring,
            color: gradColor.withValues(alpha: _drillAmphoe == null ? 0.44 : 0.36),
            borderColor: Colors.transparent,
            borderStrokeWidth: 0,
          ),
        );
      }
    }

    if (_drillAmphoe == null) {
      // ระดับจังหวัด: ระบายสีเฉพาะพื้นที่ที่มีผลกระทบ Lv >= 2 (ไม่ระบายสีเขียวทับพื้นที่ Lv 1)
      for (final boundary in provider.boundaries) {
        final level = provider.amphoeAlertLevel(boundary.amphoeTh);
        var drewAffectedZones = false;
        if (!_showElevationLayer && level.value >= 2) {
          final vZones = provider.villageZonesForAmphoe(boundary.amphoeTh);
          for (final vz in vZones) {
            final effLv = provider
                .elevationFloodLevel(
                  vz.elevationMsl,
                  vz.amphoeTh,
                  exposureZone: vz.exposureZone,
                  relHeightM: vz.relHeightM,
                )
                .level;
            if (effLv >= 2) {
              drewAffectedZones = true;
              final fillColor = AlertLevel.fromValue(effLv).color;
              for (final ring in vz.rings) {
                polygons.add(
                  Polygon(
                    points: ring,
                    color: fillColor.withValues(alpha: 0.40),
                    borderColor: Colors.transparent,
                    borderStrokeWidth: 0,
                  ),
                );
              }
            }
          }
        }
        for (final ring in boundary.rings) {
          // Subtle offline-resilient land fill so 8-amphoe vector map stays 100% legible even with 0 tiles
          final neutralLandFill = isDark
              ? const Color(0x281E293B)
              : const Color(0x22F8FAFC);
          final fillColor = _showElevationLayer
              ? (elevZones.isEmpty
                  ? level.color.withValues(alpha: 0.34)
                  : Colors.transparent)
              : (level.value >= 2 && !drewAffectedZones
                  ? level.color.withValues(alpha: 0.28)
                  : neutralLandFill);
          polygons.add(
            Polygon(
              points: ring,
              color: fillColor,
              borderColor: isDark ? const Color(0xE6E2E8F0) : const Color(0xFF1E293B),
              borderStrokeWidth: 1.8,
            ),
          );
        }
      }
    } else if (_drillTumbon == null) {
      final ampLv = provider.amphoeAlertLevel(_drillAmphoe!);
      var drewAffectedZones = false;
      if (!_showElevationLayer && ampLv.value >= 2) {
        final vZones = provider.villageZonesForAmphoe(_drillAmphoe!);
        for (final vz in vZones) {
          final effLv = provider
              .elevationFloodLevel(
                vz.elevationMsl,
                vz.amphoeTh,
                exposureZone: vz.exposureZone,
                relHeightM: vz.relHeightM,
              )
              .level;
          if (effLv >= 2) {
            drewAffectedZones = true;
            final fillColor = AlertLevel.fromValue(effLv).color;
            for (final ring in vz.rings) {
              polygons.add(
                Polygon(
                  points: ring,
                  color: fillColor.withValues(alpha: 0.40),
                  borderColor: Colors.transparent,
                  borderStrokeWidth: 0,
                ),
              );
            }
          }
        }
      }
      final subs = provider.subdistrictsOf(_drillAmphoe!);
      for (final sub in subs) {
        final elev = provider.elevationFloodLevel(
          sub.minElevationMsl ?? sub.elevationMsl,
          sub.amphoeTh,
        );
        final lv = AlertLevel.fromValue(elev.level);
        final fillColor = _showElevationLayer
            ? (elevZones.isEmpty
                ? lv.color.withValues(alpha: 0.42)
                : lv.color.withValues(alpha: 0.12))
            : (lv.value >= 2 && !drewAffectedZones
                ? lv.color.withValues(alpha: 0.28)
                : Colors.transparent);
        for (final ring in sub.rings) {
          polygons.add(
            Polygon(
              points: ring,
              color: fillColor,
              borderColor: isDark ? Colors.white : const Color(0xFF1E293B),
              borderStrokeWidth: 1.5,
            ),
          );
        }
      }
    } else {
      final vZones = provider.villageZonesOf(_drillAmphoe!, _drillTumbon!);
      for (final vz in vZones) {
        final effLv = provider
            .elevationFloodLevel(
              vz.elevationMsl,
              vz.amphoeTh,
              exposureZone: vz.exposureZone,
              relHeightM: vz.relHeightM,
            )
            .level;
        final Color fillColor;
        if (_showElevationLayer) {
          final gradColor = vz.elevationMsl != null
              ? provider.elevationGradientColor(
                  vz.elevationMsl!,
                  vz.amphoeTh,
                  exposureZone: vz.exposureZone,
                  relHeightM: vz.relHeightM,
                )
              : provider.amphoeAlertLevel(vz.amphoeTh).color;
          fillColor = gradColor.withValues(alpha: 0.34);
        } else {
          fillColor = effLv >= 2
              ? AlertLevel.fromValue(effLv).color.withValues(alpha: 0.38)
              : Colors.transparent;
        }
        for (final ring in vz.rings) {
          polygons.add(
            Polygon(
              points: ring,
              color: fillColor,
              borderColor: isDark ? Colors.white70 : const Color(0xAA0F172A),
              borderStrokeWidth: 1.1,
            ),
          );
        }
      }
      final subs = provider.subdistrictsOf(_drillAmphoe!);
      for (final sub in subs) {
        final isTarget = sub.tumbonTh == _drillTumbon;
        for (final ring in sub.rings) {
          polygons.add(
            Polygon(
              points: ring,
              color: isTarget ? Colors.transparent : const Color(0x401E293B),
              borderColor: isTarget
                  ? (isDark ? const Color(0xFF60A5FA) : const Color(0xFF0E5FA6))
                  : Colors.white54,
              borderStrokeWidth: isTarget ? 2.4 : 1.0,
            ),
          );
        }
      }
    }

    _cachedPolyKey = polyKey;
    _cachedPolygons = polygons;
    return polygons;
  }

  Widget _buildMap(BuildContext context, AlertProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final strings = provider.strings;

    final pillBg = isDark ? const Color(0xF00F172A) : const Color(0xF5FFFFFF);
    final pillFg = isDark ? Colors.white : const Color(0xFF0F172A);

    final polygons = _buildMemoizedPolygons(provider, isDark);
    final areaMarkers = <Marker>[];

    if (_drillAmphoe == null) {
      // หมุดศาลากลางจังหวัดยะลา (6.5413, 101.2803)
      final provOffice = provider.provinceOffice;
      areaMarkers.add(
        Marker(
          point: provOffice.point,
          width: 28,
          height: 28,
          alignment: Alignment.center,
          child: Tooltip(
            message: strings.get('province_office_label'),
            child: Container(
              key: const Key('province_office_marker'),
              decoration: BoxDecoration(
                color: const Color(0xFF0E5FA6),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: const [
                  BoxShadow(color: Color(0x55000000), blurRadius: 4),
                ],
              ),
              child: const Icon(
                Icons.account_balance,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
        ),
      );
      // หมุด 8 อำเภอ วางตรงพิกัดที่ว่าการอำเภอทั้ง 8 แห่ง
      for (final boundary in provider.boundaries) {
        final level = provider.amphoeAlertLevel(boundary.amphoeTh);
        final borderColor = level.colorFor(Theme.of(context).brightness);
        areaMarkers.add(
          Marker(
            point: boundary.pinPoint,
            width: 126,
            height: 28,
            child: Center(
              child: GestureDetector(
                onTap: () => _drillToAmphoe(provider, boundary.amphoeTh),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor, width: 1.6),
                    boxShadow: const [
                      BoxShadow(color: Color(0x44000000), blurRadius: 3),
                    ],
                  ),
                  child: Text(
                    strings.amphoe(boundary.amphoeTh),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: pillFg,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
    } else if (_drillTumbon == null) {
      final subs = provider.subdistrictsOf(_drillAmphoe!);
      for (final sub in subs) {
        final elev = provider.elevationFloodLevel(
          sub.minElevationMsl ?? sub.elevationMsl,
          sub.amphoeTh,
        );
        final lv = AlertLevel.fromValue(elev.level);
        final borderColor = lv.colorFor(Theme.of(context).brightness);
        areaMarkers.add(
          Marker(
            point: sub.centroid,
            width: 128,
            height: 28,
            child: GestureDetector(
              onTap: () => _drillToTumbon(provider, sub.amphoeTh, sub.tumbonTh),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: borderColor, width: 1.5),
                    boxShadow: const [
                      BoxShadow(color: Color(0x44000000), blurRadius: 3),
                    ],
                  ),
                  child: Text(
                    strings.tumbonName(sub.tumbonTh, sub.tumbonEn),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: pillFg,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
    } else {
      final villages = provider.villagesOf(_drillAmphoe!, _drillTumbon!);
      for (final v in villages) {
        final elev = provider.elevationFloodLevel(
          v.elevationMsl,
          v.amphoeTh,
          exposureZone: v.exposureZone,
          relHeightM: v.relHeightM,
        );
        final lv = AlertLevel.fromValue(elev.level);
        areaMarkers.add(
          Marker(
            point: v.point,
            width: 132,
            height: 38,
            child: GestureDetector(
              onTap: () => _showVillageSheet(v, elev, lv, strings),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: lv.color,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: lv.colorFor(Theme.of(context).brightness),
                        width: 1.0,
                      ),
                    ),
                    child: Text(
                      strings.villageName(v.moo, v.nameTh, v.nameEn),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: pillFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    }

    // หมุดสถานีวัดระดับน้ำ: ระดับจังหวัดแสดงจุด/หยดน้ำกะทัดรัดไม่บังป้ายอำเภอและศาลากลาง
    // เมื่อซูมเข้าอำเภอแสดงป้ายชื่อสถานีจริงเต็มรูปแบบ (เช่น บ้านปายอยือนิ)
    final stationMarkers = <Marker>[];
    final isProvinceView = _drillAmphoe == null;
    if (_drillTumbon == null) {
      for (final station in provider.stations) {
        final lat = station.lat;
        final lng = station.lng;
        if (lat == null || lng == null) continue;
        if (_drillAmphoe != null && station.amphoeTh != _drillAmphoe) continue;
        stationMarkers.add(
          Marker(
            point: LatLng(lat, lng),
            width: isProvinceView ? 28 : 138,
            height: isProvinceView ? 28 : 60,
            alignment: isProvinceView ? Alignment.center : Alignment.topCenter,
            child: StationMarker(
              key: Key('station_marker_${station.code}'),
              station: station,
              strings: strings,
              showLabel: !isProvinceView,
              selected: _selectedCode == station.code,
              onTap: () {
                setState(() => _selectedCode = station.code);
                _mapController.move(LatLng(lat, lng), 12.0);
                _showStationSheet(station, strings);
              },
            ),
          ),
        );
      }
    }

    // หมุดตำแหน่ง GPS หรือจุดปักหมุดของผู้ใช้
    final userMarkers = <Marker>[];
    final pin = provider.userPinAssessment;
    if (pin != null) {
      final pinLv = AlertLevel.fromValue(pin.level);
      userMarkers.add(
        Marker(
          point: pin.point,
          width: 44,
          height: 44,
          alignment: Alignment.center,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: 0.22),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF2563EB), width: 2),
            ),
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: pin.isGps ? const Color(0xFF2563EB) : pinLv.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [
                    BoxShadow(color: Color(0x66000000), blurRadius: 6),
                  ],
                ),
                child: Icon(
                  pin.isGps ? Icons.my_location : Icons.push_pin,
                  size: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        backgroundColor:
            isDark ? const Color(0xFF0F172A) : const Color(0xFFE8EEF5),
        initialCenter: const LatLng(AppConfig.defaultLat, AppConfig.defaultLng),
        initialZoom: AppConfig.defaultZoom,
        minZoom: 8.5,
        maxZoom: 16,
        cameraConstraint: CameraConstraint.containCenter(bounds: _yalaBounds),
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.pinchZoom |
              InteractiveFlag.drag |
              InteractiveFlag.doubleTapZoom |
              InteractiveFlag.scrollWheelZoom,
        ),
        onTap: (_, pt) {
          if (_pinDropMode) {
            _dropPinAt(provider, pt);
            return;
          }
          if (_selectedCode != null) {
            setState(() => _selectedCode = null);
            return;
          }
          // Tap-on-Polygon Drill-Down (#2): แตะพื้นที่โพลิกอนเพื่อซูมเข้าอำเภอ/ตำบล
          if (_drillAmphoe == null) {
            for (final b in provider.boundaries) {
              if (SnapshotService.pointInRings(pt, b.rings)) {
                _drillToAmphoe(provider, b.amphoeTh);
                return;
              }
            }
          } else if (_drillTumbon == null) {
            for (final sub in provider.subdistrictsOf(_drillAmphoe!)) {
              if (SnapshotService.pointInRings(pt, sub.rings)) {
                _drillToTumbon(provider, sub.amphoeTh, sub.tumbonTh);
                return;
              }
            }
            for (final b in provider.boundaries) {
              if (b.amphoeTh != _drillAmphoe &&
                  SnapshotService.pointInRings(pt, b.rings)) {
                _drillToAmphoe(provider, b.amphoeTh);
                return;
              }
            }
          }
        },
        onLongPress: (_, pt) => _dropPinAt(provider, pt),
      ),
      children: [
        TileLayer(
          urlTemplate: AppConfig.mapTileUrl(isDark: isDark),
          tileProvider: _tileProvider,
          tileBuilder: isDark ? _darkMapTileBuilder : null,
          userAgentPackageName: AppConfig.packageName,
          evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
          maxZoom: 18,
        ),
        if (polygons.isNotEmpty) PolygonLayer(polygons: polygons),
        if (isProvinceView) ...[
          if (stationMarkers.isNotEmpty) MarkerLayer(markers: stationMarkers),
          if (areaMarkers.isNotEmpty) MarkerLayer(markers: areaMarkers),
        ] else ...[
          if (areaMarkers.isNotEmpty) MarkerLayer(markers: areaMarkers),
          if (stationMarkers.isNotEmpty) MarkerLayer(markers: stationMarkers),
        ],
        if (userMarkers.isNotEmpty) MarkerLayer(markers: userMarkers),
        RichAttributionWidget(
          attributions: [
            TextSourceAttribution(
              AppConfig.mapTileAttribution,
              onTap: () {},
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _showVillageSheet(
    VillagePoint v,
    ElevationFloodResult elev,
    AlertLevel lv,
    AppStrings strings,
  ) async {
    final elevSummary = elev.marginMeters != null
        ? strings.elevationMarginText(elev.marginMeters!)
        : strings.alertLevelLabel(elev.level);

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.villageName(v.moo, v.nameTh, v.nameEn),
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: lv.color,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      strings.alertLevelLabel(lv.value),
                      style: TextStyle(
                        color: lv.onSolidColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${strings.tumbonName(v.tumbonTh, context.read<AlertProvider>().tumbonEnOf(v.amphoeTh, v.tumbonTh))} · ${strings.amphoePrefixed(v.amphoeTh)} · ${strings.get('yala_province')}',
              ),
              const SizedBox(height: 8),
              Text(
                '${strings.get('ground_elevation')}: ${v.elevationMsl?.toStringAsFixed(0) ?? '-'} ${strings.get('unit_msl')} · $elevSummary',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (elev.refWaterMsl != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${strings.get('ref_river_level')}: ${elev.refWaterMsl!.toStringAsFixed(2)} ${strings.get('unit_msl')}',
                    style: Theme.of(sheetContext).textTheme.bodySmall,
                  ),
                ),
              if (elev.advisoryNote != null && elev.advisoryNote!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFF59E0B)),
                    ),
                    child: Text(
                      elev.advisoryNote!,
                      style: const TextStyle(fontSize: 12.5, height: 1.4),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapActionFab extends StatelessWidget {
  const _MapActionFab({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = active
        ? const Color(0xFF0E5FA6)
        : (isDark ? const Color(0xEE0F172A) : const Color(0xF5FFFFFF));
    final fg = active
        ? Colors.white
        : (isDark ? Colors.white : const Color(0xFF0F172A));

    return Material(
      color: bg,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: active
              ? Colors.white
              : (isDark ? Colors.white24 : const Color(0x33000000)),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Center(
              child: loading
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                    )
                  : Icon(icon, size: 21, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

class _DemToggleChip extends StatelessWidget {
  const _DemToggleChip({required this.strings, required this.onTap});

  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? const Color(0xEB0F172A) : const Color(0xF5FFFFFF),
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isDark ? Colors.white24 : const Color(0x28000000),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.terrain,
                size: 14,
                color: isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0E5FA6),
              ),
              const SizedBox(width: 5),
              Text(
                strings.get('dem_layer_btn'),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ElevationLegendChip extends StatelessWidget {
  const _ElevationLegendChip({
    required this.strings,
    required this.onClose,
  });

  final AppStrings strings;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? const Color(0xEB0F172A) : const Color(0xF0FFFFFF),
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isDark ? Colors.white24 : const Color(0x28000000),
        ),
      ),
      child: InkWell(
        key: const Key('dem_legend_close'),
        borderRadius: BorderRadius.circular(10),
        onTap: onClose,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 158,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        strings.get('elev_legend_title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.close,
                      size: 13,
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 158,
                height: 7,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFB71C1C),
                      Color(0xFFEF6C00),
                      Color(0xFFF9A825),
                      Color(0xFF66BB6A),
                      Color(0xFF1B5E20),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 2),
              SizedBox(
                width: 158,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        strings.get('elev_low_risk'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white70 : const Color(0xFF334155),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        strings.get('elev_high_safe'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white70 : const Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserPinCard extends StatelessWidget {
  const _UserPinCard({
    required this.assessment,
    required this.provider,
    required this.onClear,
    required this.onFocus,
  });

  final UserPinAssessment assessment;
  final AlertProvider provider;
  final VoidCallback onClear;
  final VoidCallback onFocus;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final strings = provider.strings;
    final lv = AlertLevel.fromValue(assessment.level);
    final nearestSt = provider.stationByCode(assessment.nearestStationCode);
    final areaParts = <String>[
      if (assessment.tumbonTh != null)
        strings.tumbonName(assessment.tumbonTh!, assessment.tumbonEn),
      if (assessment.amphoeTh != null) strings.amphoePrefixed(assessment.amphoeTh!),
    ];

    return Material(
      color: isDark ? const Color(0xF50F172A) : const Color(0xFAFFFFFF),
      elevation: 6,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onFocus,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: lv.colorFor(Theme.of(context).brightness),
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    assessment.isGps ? Icons.my_location : Icons.push_pin,
                    size: 16,
                    color: lv.colorFor(Theme.of(context).brightness),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${assessment.isGps ? strings.get('gps_point_title') : strings.get('pinned_point_title')}'
                      '${areaParts.isNotEmpty ? ' · ${areaParts.join(' ')}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: lv.color,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      strings.alertLevelLabel(lv.value),
                      style: TextStyle(
                        color: lv.onSolidColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: onClear,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${strings.get('ground_elevation')}: '
                '${assessment.elevationMsl != null ? '${assessment.elevationMsl!.toStringAsFixed(1)} ${strings.get('unit_msl')}' : '—'}'
                '${assessment.marginMeters != null ? ' · ${strings.elevationMarginText(assessment.marginMeters!)}' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
                ),
              ),
              if (nearestSt != null)
                Text(
                  '${strings.get('nearest_station')}: ${strings.stationShortName(nearestSt)}'
                  '${assessment.nearestStationDistKm != null ? ' (${assessment.nearestStationDistKm!.toStringAsFixed(1)} ${strings.get('unit_km')})' : ''}'
                  '${nearestSt.displayLevel != null ? ' · ${nearestSt.displayLevel!.toStringAsFixed(2)} ${strings.get('unit_msl')}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
              if (assessment.advisoryNote != null &&
                  assessment.advisoryNote!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    assessment.advisoryNote!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFFFCD34D)
                          : const Color(0xFFB45309),
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (provider.savedPlaces.length < SavedPlace.maxSavedPlaces &&
                      assessment.amphoeTh != null)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.bookmark_add_outlined, size: 14),
                      label: Text(
                        strings.get('family_save_pin_btn'),
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                      ),
                      onPressed: () {
                        final label = assessment.tumbonTh != null
                            ? strings.tumbonName(
                                assessment.tumbonTh!,
                                assessment.tumbonEn,
                              )
                            : strings.amphoe(assessment.amphoeTh!);
                        provider.addSavedPlace(
                          label: label,
                          amphoeTh: assessment.amphoeTh!,
                          tumbonTh: assessment.tumbonTh,
                          lat: assessment.lat,
                          lng: assessment.lng,
                          isGps: assessment.isGps,
                        );
                      },
                    ),
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.share_outlined, size: 14),
                    label: Text(
                      strings.get('share_status_btn'),
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () => showShareStatusSheet(
                      context,
                      provider: provider,
                      placeLabel: assessment.tumbonTh != null
                          ? strings.tumbonName(
                              assessment.tumbonTh!,
                              assessment.tumbonEn,
                            )
                          : strings.amphoe(assessment.amphoeTh ?? 'เมืองยะลา'),
                      amphoeTh: assessment.amphoeTh ?? 'เมืองยะลา',
                      level: assessment.level,
                      exposureZone: assessment.exposureZone,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// การ์ดสรุป "สถานะพื้นที่ฉัน" แบบเรียบง่าย (Calm Map Chrome Diet):
/// ตอบคำถาม "พื้นที่ฉันปลอดภัยไหม และควรทำอะไร?" ใน 2 วินาที
/// พร้อมชิปขยายดูเขื่อนบางลางและจุดเฝ้าระวังครอบครัวเมื่อต้องการ
class _MyAreaStatusCard extends StatelessWidget {
  const _MyAreaStatusCard({
    required this.provider,
    required this.drillAmphoe,
    required this.dam,
    required this.damExpanded,
    required this.familyExpanded,
    required this.onToggleDam,
    required this.onToggleFamily,
  });

  final AlertProvider provider;
  final String? drillAmphoe;
  final BangLangDamStatus? dam;
  final bool damExpanded;
  final bool familyExpanded;
  final VoidCallback onToggleDam;
  final VoidCallback onToggleFamily;

  ({String label, String amphoeTh, int level}) _resolveFocusArea(
    AppStrings strings,
  ) {
    final targetAmphoe = drillAmphoe ?? provider.settings.selectedAmphoeTh;
    if (targetAmphoe != null && targetAmphoe.isNotEmpty) {
      return (
        label: strings.amphoePrefixed(targetAmphoe),
        amphoeTh: targetAmphoe,
        level: provider.amphoeAlertLevel(targetAmphoe).value,
      );
    }
    var maxLv = 1;
    var worstAmphoe = 'เมืองยะลา';
    for (final amp in AppConfig.riskAmphoeTh) {
      final lv = provider.amphoeAlertLevel(amp).value;
      if (lv > maxLv) {
        maxLv = lv;
        worstAmphoe = amp;
      }
    }
    return (
      label: strings.get('province_overview_label'),
      amphoeTh: worstAmphoe,
      level: maxLv,
    );
  }

  Future<void> _toggleVoice(
    BuildContext context,
    String placeLabel,
    String amphoeTh,
    int level,
  ) async {
    final voice = VoiceBriefingService.instance;
    if (voice.isSpeaking.value) {
      await voice.stop();
      return;
    }
    final strings = provider.strings;
    final ampSummary = provider.snapshot?.byAmphoe(amphoeTh);
    final text = strings.voiceBriefingText(
      placeLabel: placeLabel,
      amphoeTh: amphoeTh,
      level: level,
      damPercent: dam?.storagePercent,
      leadTime: ampSummary?.leadTimeHours,
    );
    final ok = await voice.speak(text: text, langCode: strings.lang);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.get('voice_unavailable_snack'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = provider.strings;
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final focus = _resolveFocusArea(strings);
    final lv = AlertLevel.fromValue(focus.level);
    final accentColor = lv.colorFor(brightness);
    final spill = dam?.spillwayActive ?? false;
    final familyCount = provider.savedPlaces.length;

    return Container(
      key: const Key('my_area_status_card'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(
          bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.7)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: lv.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      strings.get('my_area_status_title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      focus.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: lv.color,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  strings.alertLevelLabel(lv.value),
                  style: TextStyle(
                    color: lv.onSolidColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              ValueListenableBuilder<bool>(
                valueListenable: VoiceBriefingService.instance.isSpeaking,
                builder: (context, speaking, _) => IconButton(
                  key: const Key('my_area_voice_btn'),
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  padding: EdgeInsets.zero,
                  tooltip: speaking
                      ? strings.get('voice_stop_btn')
                      : strings.get('voice_listen_btn'),
                  onPressed: () => _toggleVoice(
                    context,
                    focus.label,
                    focus.amphoeTh,
                    focus.level,
                  ),
                  icon: Icon(
                    speaking
                        ? Icons.stop_circle_outlined
                        : Icons.volume_up_rounded,
                    size: 20,
                    color: cs.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            strings.alertLevelAction(lv.value),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: focus.level >= 3 ? accentColor : cs.onSurfaceVariant,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (dam != null)
                _CompactDrawerChip(
                  key: const Key('toggle_dam_drawer'),
                  icon: Icons.water,
                  label: dam!.storagePercent != null
                      ? '${strings.get('dam_title')} ${dam!.storagePercent!.toStringAsFixed(0)}%'
                      : strings.get('dam_title'),
                  expanded: damExpanded,
                  urgent: spill,
                  isDark: isDark,
                  onTap: onToggleDam,
                ),
              _CompactDrawerChip(
                key: const Key('toggle_family_drawer'),
                icon: Icons.family_restroom_outlined,
                label: familyCount > 0
                    ? '${strings.get('family_chip_short')} ($familyCount)'
                    : strings.get('family_chip_short'),
                expanded: familyExpanded,
                urgent: false,
                isDark: isDark,
                onTap: onToggleFamily,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactDrawerChip extends StatelessWidget {
  const _CompactDrawerChip({
    super.key,
    required this.icon,
    required this.label,
    required this.expanded,
    required this.urgent,
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool expanded;
  final bool urgent;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = urgent
        ? (isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFEE2E2))
        : (expanded ? cs.primaryContainer : cs.surfaceContainerHighest);
    final fg = urgent
        ? (isDark ? const Color(0xFFFEE2E2) : const Color(0xFF991B1B))
        : (expanded ? cs.onPrimaryContainer : cs.onSurface);
    final border = urgent
        ? (isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
        : (expanded ? cs.primary : cs.outlineVariant);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13.5, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                expanded ? Icons.expand_less : Icons.expand_more,
                size: 14,
                color: fg,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// กรอบสถานะเขื่อนบางลาง ด้านบนต่อจากแถบหัวเรื่อง
class _BangLangDamCard extends StatelessWidget {
  const _BangLangDamCard({required this.dam, required this.strings});

  final BangLangDamStatus dam;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final spill = dam.spillwayActive;
    final bgStart = spill ? const Color(0xFF991B1B) : const Color(0xFF0B3B75);
    final bgEnd = spill ? const Color(0xFFDC2626) : const Color(0xFF145DA0);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [bgStart, bgEnd]),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.water, color: Colors.white, size: 17),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  strings.get('dam_title'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: spill ? Colors.amber : Colors.white24,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  spill ? strings.get('dam_spillway_alert') : strings.get('dam_normal'),
                  style: TextStyle(
                    color: spill ? const Color(0xFF111827) : Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _metric(
                strings.get('dam_storage_pct'),
                dam.storagePercent != null
                    ? '${dam.storagePercent!.toStringAsFixed(1)}%'
                    : '—',
              ),
              const SizedBox(width: 8),
              _metric(
                strings.get('dam_volume'),
                dam.storageMcm != null
                    ? '${dam.storageMcm!.toStringAsFixed(0)} ${strings.get('unit_mcm')}'
                    : '—',
              ),
              const SizedBox(width: 8),
              _metric(
                strings.get('dam_release_day'),
                dam.releasedDailyMcm != null
                    ? '${dam.releasedDailyMcm!.toStringAsFixed(2)} ${strings.get('unit_mcm')}'
                    : '—',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrillBreadcrumbBar extends StatelessWidget {
  const _DrillBreadcrumbBar({
    required this.drillAmphoe,
    required this.drillTumbon,
    required this.provider,
    required this.onBackProvince,
    required this.onBackAmphoe,
  });

  final String? drillAmphoe;
  final String? drillTumbon;
  final AlertProvider provider;
  final VoidCallback onBackProvince;
  final VoidCallback? onBackAmphoe;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final strings = provider.strings;

    String? tumbonEn;
    if (drillAmphoe != null && drillTumbon != null) {
      for (final s in provider.subdistrictsOf(drillAmphoe!)) {
        if (s.tumbonTh == drillTumbon) {
          tumbonEn = s.tumbonEn;
          break;
        }
      }
    }

    final String path;
    if (drillAmphoe == null) {
      path = strings.get('map_province_hint');
    } else if (drillTumbon == null) {
      final subCount = provider.subdistrictsOf(drillAmphoe!).length;
      final countSuffix = (subCount == 0 && provider.isLoadingSubdistricts)
          ? ''
          : ' ($subCount ${strings.get('subdistricts_unit')})';
      path =
          '${strings.get('yala_province')} › ${strings.amphoePrefixed(drillAmphoe!)}$countSuffix';
    } else {
      final vilCount = provider.villagesOf(drillAmphoe!, drillTumbon!).length;
      final countSuffix = (vilCount == 0 && provider.isLoadingVillages)
          ? ''
          : ' ($vilCount ${strings.get('villages_unit')})';
      path =
          '${strings.amphoePrefixed(drillAmphoe!)} › ${strings.tumbonName(drillTumbon!, tumbonEn)}$countSuffix';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      color: cs.surfaceContainerHighest,
      child: Row(
        children: [
          Icon(Icons.layers_outlined, size: 15, color: cs.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              path,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
          ),
          if (drillTumbon != null && onBackAmphoe != null)
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: onBackAmphoe,
              child: Text(
                strings.get('map_back_tumbon'),
                style: const TextStyle(fontSize: 11),
              ),
            ),
          if (drillAmphoe != null)
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: onBackProvince,
              child: Text(
                strings.get('map_back_province'),
                style: const TextStyle(fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}

class _DrillListStrip extends StatelessWidget {
  const _DrillListStrip({
    required this.provider,
    required this.drillAmphoe,
    required this.drillTumbon,
    required this.onSelectAmphoe,
    required this.onSelectTumbon,
    required this.onSelectVillage,
  });

  final AlertProvider provider;
  final String? drillAmphoe;
  final String? drillTumbon;
  final ValueChanged<String> onSelectAmphoe;
  final void Function(String amphoe, String tumbon) onSelectTumbon;
  final ValueChanged<VillagePoint> onSelectVillage;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 62,
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(top: BorderSide(color: cs.outlineVariant)),
      ),
      child: _buildItems(provider.strings),
    );
  }

  Widget _buildItems(AppStrings strings) {
    if (drillAmphoe == null) {
      return ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        itemCount: AppConfig.riskAmphoeTh.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final amp = AppConfig.riskAmphoeTh[i];
          final lv = provider.amphoeAlertLevel(amp);
          return ActionChip(
            avatar: CircleAvatar(backgroundColor: lv.color, radius: 6),
            label: Text(strings.amphoe(amp), style: const TextStyle(fontSize: 12)),
            onPressed: () => onSelectAmphoe(amp),
          );
        },
      );
    }

    if (drillTumbon == null) {
      final subs = provider.subdistrictsOf(drillAmphoe!);
      if (subs.isEmpty && provider.isLoadingSubdistricts) {
        return const Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      return ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        itemCount: subs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final sub = subs[i];
          final elev = provider.elevationFloodLevel(
            sub.minElevationMsl ?? sub.elevationMsl,
            sub.amphoeTh,
          );
          final lv = AlertLevel.fromValue(elev.level);
          return ActionChip(
            avatar: CircleAvatar(backgroundColor: lv.color, radius: 6),
            label: Text(
              '${strings.tumbonName(sub.tumbonTh, sub.tumbonEn)} (${sub.minElevationMsl?.toStringAsFixed(0) ?? '-'} ${strings.get('unit_msl')})',
              style: const TextStyle(fontSize: 11.5),
            ),
            onPressed: () => onSelectTumbon(sub.amphoeTh, sub.tumbonTh),
          );
        },
      );
    }

    final villages = provider.villagesOf(drillAmphoe!, drillTumbon!);
    if (villages.isEmpty && provider.isLoadingVillages) {
      return const Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      itemCount: villages.length,
      separatorBuilder: (_, _) => const SizedBox(width: 6),
      itemBuilder: (_, i) {
        final v = villages[i];
        final elev = provider.elevationFloodLevel(
          v.elevationMsl,
          v.amphoeTh,
          exposureZone: v.exposureZone,
          relHeightM: v.relHeightM,
        );
        final lv = AlertLevel.fromValue(elev.level);
        return ActionChip(
          avatar: CircleAvatar(backgroundColor: lv.color, radius: 6),
          label: Text(
            '${strings.villageName(v.moo, v.nameTh, v.nameEn)} (${v.elevationMsl?.toStringAsFixed(0) ?? '-'} ${strings.get('unit_m')})',
            style: const TextStyle(fontSize: 11.5),
          ),
          onPressed: () => onSelectVillage(v),
        );
      },
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.strings, this.messageTh});

  final AppStrings strings;
  final String? messageTh;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF3E2723) : const Color(0xFFFFF3E0);
    final fg = isDark ? const Color(0xFFFFCC80) : const Color(0xFF6D4C00);
    final iconColor = isDark ? const Color(0xFFFFB74D) : const Color(0xFFEF6C00);
    final text = strings.lang == 'th'
        ? (messageTh ?? strings.get('offline_cached_notice'))
        : strings.get('offline_cached_notice');

    return Container(
      width: double.infinity,
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Icon(Icons.cloud_off, size: 16, color: iconColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 12, color: fg)),
          ),
        ],
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(strings.get('loading_yala'), style: const TextStyle(fontSize: 15)),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.strings,
    required this.message,
    required this.onRetry,
  });

  final AppStrings strings;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.water_damage_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              strings.get('load_failed'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(strings.get('retry')),
            ),
          ],
        ),
      ),
    );
  }
}
