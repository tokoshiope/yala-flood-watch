import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yala_flood_app/models/flood_snapshot.dart';
import 'package:yala_flood_app/models/station.dart';
import 'package:yala_flood_app/screens/amphoe_detail_screen.dart';
import 'package:yala_flood_app/screens/station_detail_screen.dart';
import 'package:yala_flood_app/state/alert_provider.dart';
import 'package:yala_flood_app/widgets/flood_status_widgets.dart';

/// แท็บที่ 3 "สถานีน้ำ" (AppBar ชื่อเต็ม "สถานีวัดระดับน้ำ"):
/// 1) CriticalAlertStrip (ระดับ 4–5 แสดงบนสุดเสมอ ห้ามถูกบังด้วยการปักหมุด — LL-019)
/// 2) แบนเนอร์ Offline (ถ้าออฟไลน์)
/// 3) สถานีที่ปักหมุดไว้ (#5) ด้านบน
/// 4) สถานีวัดระดับน้ำ 14 แห่ง พร้อม Smart Collapse (#6):
///    - สถานีระดับ ≥ 2 แสดงเปิดเสมอ ห้ามย่อซ่อน
///    - สถานีระดับ 1 ปกติ สามารถย่อ/ขยายกลุ่มได้
class StationsScreen extends StatefulWidget {
  const StationsScreen({super.key, this.embedded = false});

  /// When true, renders only the scrollable body without Scaffold/AppBar
  /// so it can be embedded inside [AlertsScreen]'s Stations segment.
  final bool embedded;

  @override
  State<StationsScreen> createState() => _StationsScreenState();
}

class _StationsScreenState extends State<StationsScreen> {
  bool? _normalStationsExpandedOverride;

  int _compareStations(Station a, Station b) {
    final aSev = a.isStale() ? 0 : a.riskLevel.severity;
    final bSev = b.isStale() ? 0 : b.riskLevel.severity;
    final byRisk = bSev.compareTo(aSev);
    if (byRisk != 0) return byRisk;
    final aRem = a.remainingToBank;
    final bRem = b.remainingToBank;
    if (aRem != null && bRem != null) {
      final byRem = aRem.compareTo(bRem);
      if (byRem != 0) return byRem;
    } else if (aRem != null) {
      return -1;
    } else if (bRem != null) {
      return 1;
    }
    return a.nameTh.compareTo(b.nameTh);
  }

  void _togglePin(BuildContext context, AlertProvider provider, Station station) {
    final strings = provider.strings;
    final wasPinned = provider.isStationPinned(station.code);
    provider.togglePinnedStation(station.code);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            strings.get(wasPinned ? 'unpinned_snack' : 'pinned_to_top_snack'),
          ),
        ),
      );
  }

  void _openStation(BuildContext context, AlertProvider provider, Station station) {
    provider.setSelectedStation(station.code);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StationDetailScreen(stationCode: station.code),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AlertProvider>();
    final strings = provider.strings;
    final rawAmphoes =
        provider.snapshot?.amphoes ?? const <AmphoeForecastSummary>[];

    // 1. Life-Safety Critical Strip (Lv 4–5 always on top)
    final criticalAmphoes = rawAmphoes.where((a) => a.level >= 4).toList()
      ..sort((a, b) {
        final byLv = b.level.compareTo(a.level);
        return byLv != 0 ? byLv : a.amphoeTh.compareTo(b.amphoeTh);
      });
    final criticalStations = provider.stations
        .where((s) => !s.isStale() && s.riskLevel.severity >= 4)
        .toList()
      ..sort((a, b) {
        final byLv = b.riskLevel.severity.compareTo(a.riskLevel.severity);
        return byLv != 0 ? byLv : a.nameTh.compareTo(b.nameTh);
      });
    final hasCritical =
        criticalAmphoes.isNotEmpty || criticalStations.isNotEmpty;

    final allSorted = [...provider.stations]..sort(_compareStations);
    final pinnedStations =
        allSorted.where((s) => provider.isStationPinned(s.code)).toList();
    final unpinnedStations =
        allSorted.where((s) => !provider.isStationPinned(s.code)).toList();

    // Smart Collapse (#6): Lv >= 2 (fresh) ALWAYS expanded; Lv 1 / stale collapsible
    final elevatedStations = unpinnedStations
        .where((s) => !s.isStale() && s.riskLevel.severity >= 2)
        .toList();
    final normalStations = unpinnedStations
        .where((s) => s.isStale() || s.riskLevel.severity < 2)
        .toList();

    final normalExpanded =
        _normalStationsExpandedOverride ?? elevatedStations.isEmpty;

    final listBody = ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
      children: [
        if (hasCritical) ...[
          CriticalAlertStrip(
            criticalAmphoes: criticalAmphoes,
            criticalStations: criticalStations,
            strings: strings,
            onTapAmphoe: (amp) => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AmphoeDetailScreen(amphoeTh: amp.amphoeTh),
              ),
            ),
            onTapStation: (st) => _openStation(context, provider, st),
          ),
          const SizedBox(height: 10),
        ],
        if (!widget.embedded &&
            provider.isSnapshotAged &&
            provider.snapshotAge != null)
          StaleDataSafetyBanner(
            strings: strings,
            age: provider.snapshotAge!,
          ),
        if (provider.isOffline)
          OfflineStatusBanner(
            strings: strings,
            lastUpdated: provider.lastUpdated,
          ),

        // 3. สถานีที่ปักหมุดไว้ (#5)
        if (pinnedStations.isNotEmpty) ...[
          SectionHeader(
            icon: Icons.push_pin,
            title:
                '${strings.get('pinned_stations_section')} (${pinnedStations.length})',
          ),
          const SizedBox(height: 6),
          for (final station in pinnedStations)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: StationRowCard(
                station: station,
                strings: strings,
                pinned: true,
                onTogglePin: () => _togglePin(context, provider, station),
                onTap: () => _openStation(context, provider, station),
              ),
            ),
          const SizedBox(height: 8),
        ],

        // 4. สถานีวัดระดับน้ำทั้งหมด + Smart Collapse
        SectionHeader(
          icon: Icons.water_outlined,
          title:
              '${strings.get('latest_stations')} (${provider.stations.length} ${strings.get('stations_unit')})',
        ),
        const SizedBox(height: 6),
        // ระดับ >= 2 แสดงเปิดเสมอ ห้ามย่อซ่อน
        for (final station in elevatedStations)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: StationRowCard(
              station: station,
              strings: strings,
              pinned: false,
              onTogglePin: () => _togglePin(context, provider, station),
              onTap: () => _openStation(context, provider, station),
            ),
          ),

        if (normalStations.isNotEmpty) ...[
          SmartCollapseToggleHeader(
            key: const Key('toggle_normal_stations'),
            title:
                '${strings.get('normal_stations_group')} (${normalStations.length} ${strings.get('stations_unit')})',
            expanded: normalExpanded,
            strings: strings,
            onToggle: () => setState(
              () => _normalStationsExpandedOverride = !normalExpanded,
            ),
          ),
          const SizedBox(height: 8),
          if (normalExpanded)
            for (final station in normalStations)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: StationRowCard(
                  station: station,
                  strings: strings,
                  pinned: false,
                  onTogglePin: () => _togglePin(context, provider, station),
                  onTap: () => _openStation(context, provider, station),
                ),
              ),
        ],
      ],
    );

    if (widget.embedded) return listBody;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.get('stations_title')),
        actions: [
          IconButton(
            tooltip: strings.get('refresh_tooltip'),
            onPressed: provider.loading
                ? null
                : () => provider.refresh(force: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: listBody,
    );
  }
}
