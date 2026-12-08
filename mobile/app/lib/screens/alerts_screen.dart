import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yala_flood_app/l10n/app_strings.dart';
import 'package:yala_flood_app/models/alert.dart';
import 'package:yala_flood_app/models/flood_snapshot.dart';
import 'package:yala_flood_app/models/risk_level.dart';
import 'package:yala_flood_app/models/station.dart';
import 'package:yala_flood_app/screens/amphoe_detail_screen.dart';
import 'package:yala_flood_app/screens/station_detail_screen.dart';
import 'package:yala_flood_app/screens/stations_screen.dart';
import 'package:yala_flood_app/state/alert_provider.dart';
import 'package:yala_flood_app/widgets/flood_status_widgets.dart';
import 'package:yala_flood_app/widgets/risk_badge.dart';

typedef SituationScreen = AlertsScreen;

/// เซกเมนต์ในแท็บ "สถานการณ์": สถานการณ์อำเภอ (ค่าเริ่มต้น) หรือ สถานีน้ำ 14 แห่ง
enum StatusSegment { districts, stations }

/// แท็บที่ 2 "สถานการณ์" (รวมสถานการณ์รายอำเภอ + สถานีวัดระดับน้ำ 14 แห่งในหน้าเดียวผ่าน SegmentedButton):
/// 1) แบนเนอร์ความปลอดภัยเมื่อข้อมูลเก่าเกิน 2 ชั่วโมง (>2h Stale-Data Safety Banner)
/// 2) CriticalAlertStrip (Lv 4–5 แสดงบนสุดเสมอ ห้ามถูกบังด้วยการปักหมุด — LL-019)
/// 3) แบนเนอร์ Offline (ถ้าออฟไลน์)
/// 4) หมวด "ที่ปักหมุดไว้" (#5) แสดงการ์ดอำเภอ/สถานีที่ปักหมุดแบบกระชับ
/// 5) กราฟพยากรณ์ฝนรายชั่วโมงแนว iOS Weather (ไม่ซ่อนเงียบเมื่อข้อมูลว่าง + แสดงป้ายแคชล่าสุด)
/// 6) ประกาศแจ้งเตือนล่าสุด + สถานการณ์รายอำเภอ (8 อำเภอ) หรือสถานีน้ำ 14 แห่ง
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({
    super.key,
    this.initialSegment = StatusSegment.districts,
  });

  final StatusSegment initialSegment;

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  late StatusSegment _segment;
  bool _rainDrawerOpen = true;
  String? _selectedRainAmphoe;
  bool? _normalAmphoesExpandedOverride;

  @override
  void initState() {
    super.initState();
    _segment = widget.initialSegment;
  }

  @override
  void didUpdateWidget(covariant AlertsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSegment != widget.initialSegment) {
      _segment = widget.initialSegment;
    }
  }

  AmphoeForecastSummary? _focusAmphoeForecast(AlertProvider provider) {
    final snap = provider.snapshot;
    if (snap == null || snap.amphoes.isEmpty) return null;
    final target = _selectedRainAmphoe ?? provider.settings.selectedAmphoeTh;
    if (target != null) {
      final matched = snap.byAmphoe(target);
      if (matched != null) return matched;
    }
    return snap.amphoes.first;
  }

  List<AmphoeForecastSummary> _sortedAmphoes(AlertProvider provider) {
    final list = [
      ...(provider.snapshot?.amphoes ?? const <AmphoeForecastSummary>[]),
    ];
    list.sort((a, b) {
      final aPinned = provider.isAmphoePinned(a.amphoeTh);
      final bPinned = provider.isAmphoePinned(b.amphoeTh);
      if (aPinned != bPinned) return aPinned ? -1 : 1;

      final byLevel = b.level.compareTo(a.level);
      if (byLevel != 0) return byLevel;
      final byRain = b.rain24hMaxMm.compareTo(a.rain24hMaxMm);
      if (byRain != 0) return byRain;
      return a.amphoeTh.compareTo(b.amphoeTh);
    });
    return list;
  }

  void _openAmphoeDetail(BuildContext context, String amphoeTh) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AmphoeDetailScreen(amphoeTh: amphoeTh),
      ),
    );
  }

  void _openStationDetail(
    BuildContext context,
    AlertProvider provider,
    Station station,
  ) {
    provider.setSelectedStation(station.code);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StationDetailScreen(stationCode: station.code),
      ),
    );
  }

  void _toggleAmphoePin(
    BuildContext context,
    AlertProvider provider,
    String amphoeTh,
  ) {
    final strings = provider.strings;
    final wasPinned = provider.isAmphoePinned(amphoeTh);
    provider.togglePinnedAmphoe(amphoeTh);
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

  void _toggleStationPin(
    BuildContext context,
    AlertProvider provider,
    Station station,
  ) {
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

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AlertProvider>();
    final strings = provider.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final focusAmphoe = _focusAmphoeForecast(provider);
    final rawAmphoeList =
        provider.snapshot?.amphoes ?? const <AmphoeForecastSummary>[];
    final amphoeList = _sortedAmphoes(provider);

    // 1. Life-Safety Critical Strip (Lv 4–5 always on top — LL-019)
    final criticalAmphoes = rawAmphoeList.where((a) => a.level >= 4).toList()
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

    // 3. Pinned items (#5)
    final pinnedAmphoes =
        amphoeList.where((a) => provider.isAmphoePinned(a.amphoeTh)).toList();
    final pinnedStations = provider.stations
        .where((s) => provider.isStationPinned(s.code))
        .toList()
      ..sort((a, b) => b.riskLevel.severity.compareTo(a.riskLevel.severity));
    final hasPinned = pinnedAmphoes.isNotEmpty || pinnedStations.isNotEmpty;

    // 6. Smart Collapse (#6) for Amphoes: Lv >= 2 ALWAYS expanded; Lv 1 collapsible
    final elevatedAmphoes = amphoeList.where((a) => a.level >= 2).toList();
    final normalAmphoes = amphoeList.where((a) => a.level < 2).toList();
    final normalExpanded =
        _normalAmphoesExpandedOverride ?? elevatedAmphoes.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _segment == StatusSegment.stations
              ? strings.get('stations_title')
              : strings.get('info_title'),
        ),
        actions: [
          if (_segment == StatusSegment.districts && provider.alerts.isNotEmpty)
            TextButton.icon(
              onPressed: provider.markAllAlertsRead,
              icon: const Icon(Icons.done_all, size: 18),
              label: Text(strings.get('mark_all_read')),
            ),
          IconButton(
            tooltip: strings.get('refresh_tooltip'),
            onPressed: provider.loading
                ? null
                : () => provider.refresh(force: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (provider.isSnapshotAged && provider.snapshotAge != null)
            StaleDataSafetyBanner(
              strings: strings,
              age: provider.snapshotAge!,
              compact: true,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<StatusSegment>(
                key: const Key('status_segment_control'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment<StatusSegment>(
                    value: StatusSegment.districts,
                    icon: const Icon(Icons.location_city_outlined, size: 17),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        strings.get('status_seg_districts'),
                        maxLines: 1,
                      ),
                    ),
                  ),
                  ButtonSegment<StatusSegment>(
                    value: StatusSegment.stations,
                    icon: const Icon(Icons.water_outlined, size: 17),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        strings.get('status_seg_stations'),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
                selected: <StatusSegment>{_segment},
                onSelectionChanged: (sel) {
                  if (sel.isNotEmpty) {
                    setState(() => _segment = sel.first);
                  }
                },
              ),
            ),
          ),
          Expanded(
            child: _segment == StatusSegment.stations
                ? const StationsScreen(embedded: true)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 28),
                    children: [
                      // 1. Life-Safety Critical Strip (Lv 4–5 always on top)
                      if (hasCritical) ...[
                        CriticalAlertStrip(
                          criticalAmphoes: criticalAmphoes,
                          criticalStations: criticalStations,
                          strings: strings,
                          onTapAmphoe: (amp) =>
                              _openAmphoeDetail(context, amp.amphoeTh),
                          onTapStation: (st) =>
                              _openStationDetail(context, provider, st),
                        ),
                        const SizedBox(height: 10),
                      ],

                      // 2. แบนเนอร์ Offline
                      if (provider.isOffline)
                        OfflineStatusBanner(
                          strings: strings,
                          lastUpdated: provider.lastUpdated,
                        ),

          // 3. หมวด "ที่ปักหมุดไว้" (#5)
          if (hasPinned) ...[
            Container(
              key: const Key('pinned_section'),
              margin: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    icon: Icons.push_pin,
                    title:
                        '${strings.get('pinned_section_header')} (${pinnedAmphoes.length + pinnedStations.length})',
                  ),
                  const SizedBox(height: 6),
                  for (final amp in pinnedAmphoes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _CompactPinnedAmphoeTile(
                        amphoe: amp,
                        strings: strings,
                        onTap: () => _openAmphoeDetail(context, amp.amphoeTh),
                        onUnpin: () =>
                            _toggleAmphoePin(context, provider, amp.amphoeTh),
                      ),
                    ),
                  for (final st in pinnedStations)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _CompactPinnedStationTile(
                        station: st,
                        strings: strings,
                        onTap: () => _openStationDetail(context, provider, st),
                        onUnpin: () => _toggleStationPin(context, provider, st),
                      ),
                    ),
                ],
              ),
            ),
          ],

          // 4. กราฟพยากรณ์ฝนรายชั่วโมง (ห้ามซ่อนเงียบเมื่อข้อมูลว่าง — #4)
          if (focusAmphoe != null) ...[
            _RainForecastCard(
              amphoes: amphoeList,
              selected: focusAmphoe,
              expanded: _rainDrawerOpen,
              strings: strings,
              onSelectAmphoe: (amp) =>
                  setState(() => _selectedRainAmphoe = amp),
              onToggle: () =>
                  setState(() => _rainDrawerOpen = !_rainDrawerOpen),
            ),
            const SizedBox(height: 12),
          ],

          // 5. ประกาศแจ้งเตือนล่าสุด
          if (provider.activeAlerts.isEmpty && provider.alerts.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1B3A26) : const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      isDark ? const Color(0xFF4CAF50) : const Color(0xFFA5D6A7),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 18,
                    color: isDark
                        ? const Color(0xFF81C784)
                        : const Color(0xFF2E7D32),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      strings.get('all_stations_normal'),
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? const Color(0xFFE8F5E9)
                            : const Color(0xFF1B5E20),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (provider.alerts.isNotEmpty) ...[
            SectionHeader(
              icon: Icons.campaign_outlined,
              title:
                  '${strings.get('latest_alerts_header')} (${provider.alerts.length})',
            ),
            const SizedBox(height: 6),
            for (final alert in provider.alerts.take(8))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _AlertTile(alert: alert, strings: strings),
              ),
            const SizedBox(height: 8),
          ],

          // 6. สถานการณ์รายอำเภอ (8 อำเภอ) + Smart Collapse (#6)
          if (amphoeList.isNotEmpty) ...[
            SectionHeader(
              icon: Icons.location_city_outlined,
              title:
                  '${strings.get('district_summary_header')} (${amphoeList.length} ${strings.get('districts_unit')})',
            ),
            const SizedBox(height: 6),
            // อำเภอ Lv >= 2 แสดงเปิดเสมอ ห้ามย่อซ่อน
            for (final amp in elevatedAmphoes)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _AmphoeStatusCard(
                  amphoe: amp,
                  provider: provider,
                  strings: strings,
                  pinned: provider.isAmphoePinned(amp.amphoeTh),
                  onTap: () => _openAmphoeDetail(context, amp.amphoeTh),
                  onTogglePin: () =>
                      _toggleAmphoePin(context, provider, amp.amphoeTh),
                ),
              ),
            if (normalAmphoes.isNotEmpty) ...[
              SmartCollapseToggleHeader(
                key: const Key('toggle_normal_amphoes'),
                title:
                    '${strings.get('normal_amphoes_group')} (${normalAmphoes.length} ${strings.get('districts_unit')})',
                expanded: normalExpanded,
                strings: strings,
                onToggle: () => setState(
                  () => _normalAmphoesExpandedOverride = !normalExpanded,
                ),
              ),
              const SizedBox(height: 8),
              if (normalExpanded)
                for (final amp in normalAmphoes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _AmphoeStatusCard(
                      amphoe: amp,
                      provider: provider,
                      strings: strings,
                      pinned: provider.isAmphoePinned(amp.amphoeTh),
                      onTap: () => _openAmphoeDetail(context, amp.amphoeTh),
                      onTogglePin: () =>
                          _toggleAmphoePin(context, provider, amp.amphoeTh),
                    ),
                  ),
            ],
          ],
        ],
      ),
          ),
        ],
      ),
    );
  }
}

class _CompactPinnedAmphoeTile extends StatelessWidget {
  const _CompactPinnedAmphoeTile({
    required this.amphoe,
    required this.strings,
    required this.onTap,
    required this.onUnpin,
  });

  final AmphoeForecastSummary amphoe;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback onUnpin;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lv = AlertLevel.fromValue(amphoe.level);
    return Card(
      key: Key('pinned_amphoe_tile_${amphoe.amphoeTh}'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.primary.withValues(alpha: 0.45), width: 1.2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          child: Row(
            children: [
              Icon(Icons.location_city, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.amphoePrefixed(amphoe.amphoeTh),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      '${strings.get('rain_24h_label')} ${amphoe.rain24hMaxMm.toStringAsFixed(1)} ${strings.get('unit_mm')} · '
                      '${strings.get('forecast_24h_label')} ${amphoe.forecast24hMm.toStringAsFixed(1)} ${strings.get('unit_mm')}',
                      style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                decoration: BoxDecoration(
                  color: lv.color,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  strings.alertLevelLabel(lv.value),
                  style: TextStyle(
                    color: lv.onSolidColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 10.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: strings.get('unpin_card_tooltip'),
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: EdgeInsets.zero,
                onPressed: onUnpin,
                icon: Icon(Icons.push_pin, size: 18, color: cs.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactPinnedStationTile extends StatelessWidget {
  const _CompactPinnedStationTile({
    required this.station,
    required this.strings,
    required this.onTap,
    required this.onUnpin,
  });

  final Station station;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback onUnpin;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isStale = station.isStale();
    final level = isStale ? RiskLevel.unknown : station.riskLevel;
    final rem = station.remainingToBank;
    return Card(
      key: Key('pinned_station_tile_${station.code}'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.primary.withValues(alpha: 0.45), width: 1.2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          child: Row(
            children: [
              Icon(Icons.water_outlined, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.stationFullName(station),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      rem != null
                          ? strings.remainingToBankText(rem)
                          : (station.displayLevel != null
                              ? '${station.displayLevel!.toStringAsFixed(2)} ${strings.get('unit_m')}'
                              : '—'),
                      style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              RiskBadge(level: level, compact: true, strings: strings),
              IconButton(
                tooltip: strings.get('unpin_card_tooltip'),
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: EdgeInsets.zero,
                onPressed: onUnpin,
                icon: Icon(Icons.push_pin, size: 18, color: cs.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// กราฟแท่งพยากรณ์ฝนรายชั่วโมงสไตล์แอป Weather บน iOS
/// - ห้ามซ่อนการ์ดเงียบ ๆ เมื่อ `hourlyNext24h` ว่าง (#4)
/// - แสดงป้ายแคชล่าสุดพร้อมเวลาหากเป็น `isCachedFallback`
/// - แสดงแถวโอกาสฝนตก (%) ครบทุกชั่วโมง (LL-007)
class _RainForecastCard extends StatefulWidget {
  const _RainForecastCard({
    required this.amphoes,
    required this.selected,
    required this.expanded,
    required this.strings,
    required this.onSelectAmphoe,
    required this.onToggle,
  });

  final List<AmphoeForecastSummary> amphoes;
  final AmphoeForecastSummary selected;
  final bool expanded;
  final AppStrings strings;
  final ValueChanged<String> onSelectAmphoe;
  final VoidCallback onToggle;

  @override
  State<_RainForecastCard> createState() => _RainForecastCardState();
}

class _RainForecastCardState extends State<_RainForecastCard> {
  int? _selectedBarIndex;

  @override
  void didUpdateWidget(covariant _RainForecastCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected.amphoeTh != widget.selected.amphoeTh) {
      _selectedBarIndex = null;
    }
  }

  int _defaultFocusIndex(List<HourlyRainPoint> points) {
    if (points.isEmpty) return 0;
    var bestIdx = 0;
    var bestMm = -1.0;
    for (var i = 0; i < points.length; i++) {
      if (points[i].mm > bestMm) {
        bestMm = points[i].mm;
        bestIdx = i;
      }
    }
    return bestMm > 0 ? bestIdx : 0;
  }

  Color _barColor(double mm, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    if (mm >= 20) return dark ? const Color(0xFFFF6B6B) : const Color(0xFFDC2626);
    if (mm >= 10) return dark ? const Color(0xFFFB923C) : const Color(0xFFEA580C);
    if (mm >= 3) return dark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    if (mm > 0) return dark ? const Color(0xFF60A5FA) : const Color(0xFF38BDF8);
    return dark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
  }

  Color _rainTextColor(double mm, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    if (mm >= 20) return dark ? const Color(0xFFFF6B6B) : const Color(0xFFB91C1C);
    if (mm >= 10) return dark ? const Color(0xFFFB923C) : const Color(0xFFC2410C);
    return dark ? const Color(0xFF60A5FA) : const Color(0xFF0369A1);
  }

  String _formatFetchedAtShort(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final parsed = DateTime.tryParse(iso);
    if (parsed != null) return widget.strings.formatTime(parsed);
    if (iso.contains('T')) {
      final t = iso.split('T')[1];
      return t.length >= 5 ? t.substring(0, 5) : t;
    }
    return iso;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final points = widget.selected.hourlyNext24h;
    final rawMax = points.fold<double>(0.0, (prev, e) => math.max(prev, e.mm));
    final double scaleMax = rawMax <= 5
        ? 5.0
        : rawMax <= 10
            ? 10.0
            : rawMax <= 20
                ? 20.0
                : (rawMax / 10).ceil() * 10.0;
    final focusIdx =
        (_selectedBarIndex != null && _selectedBarIndex! < points.length)
            ? _selectedBarIndex!
            : _defaultFocusIndex(points);
    final focusPt = points.isNotEmpty ? points[focusIdx] : null;

    final chartBg = isDark ? const Color(0xFF0F1E33) : const Color(0xFFF0F7FF);
    final chartBorder = isDark
        ? const Color(0xFF1E3A5F)
        : const Color(0xFFBFDBFE);
    final gridColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : const Color(0xFF94A3B8).withValues(alpha: 0.35);

    final cachedAtStr = _formatFetchedAtShort(widget.selected.weatherFetchedAt);

    return Card(
      key: const Key('rain_forecast_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: widget.onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                children: [
                  Icon(Icons.water_drop_rounded, size: 19, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.expanded
                              ? widget.strings.get('rain_drawer_open')
                              : widget.strings.get('rain_drawer_closed'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: cs.primary,
                          ),
                        ),
                        Text(
                          '${widget.strings.amphoe(widget.selected.amphoeTh)} · '
                          '${widget.strings.get('forecast_24h_label')} '
                          '${widget.selected.forecast24hMm.toStringAsFixed(1)} '
                          '${widget.strings.get('unit_mm')}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (widget.selected.weatherIsCachedFallback) ...[
                          const SizedBox(height: 4),
                          Container(
                            key: const Key('rain_cached_fallback_badge'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF422006)
                                  : const Color(0xFFFFF7ED),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFFFBBF24)
                                    : const Color(0xFFF59E0B),
                              ),
                            ),
                            child: Text(
                              cachedAtStr.isNotEmpty
                                  ? '${widget.strings.get('rain_cached_fallback_badge')} ($cachedAtStr)'
                                  : widget.strings.get('rain_cached_fallback_badge'),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? const Color(0xFFFDE68A)
                                    : const Color(0xFFB45309),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    widget.expanded ? Icons.expand_less : Icons.expand_more,
                    color: cs.primary,
                  ),
                ],
              ),
            ),
          ),
          if (widget.expanded) ...[
            if (widget.amphoes.length > 1)
              SizedBox(
                height: 50,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  itemCount: widget.amphoes.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, idx) {
                    final a = widget.amphoes[idx];
                    return ChoiceChip(
                      label: Text(
                        widget.strings.amphoe(a.amphoeTh),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      selected: a.amphoeTh == widget.selected.amphoeTh,
                      onSelected: (_) => widget.onSelectAmphoe(a.amphoeTh),
                    );
                  },
                ),
              ),
            const SizedBox(height: 6),
            if (points.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                child: Container(
                  key: const Key('rain_forecast_empty_notice'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: chartBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: chartBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.cloud_off_outlined,
                        size: 18,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.strings.get('rain_forecast_unavailable'),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              if (focusPt != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: chartBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: chartBorder),
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(
                          Icons.umbrella_outlined,
                          size: 16,
                          color: _rainTextColor(focusPt.mm, brightness),
                        ),
                        Text(
                          widget.strings.formatHourLabel(focusPt.hourMinute),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: cs.onSurface,
                          ),
                        ),
                        Text(
                          '${focusPt.mm.toStringAsFixed(1)} ${widget.strings.get('unit_mm')}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: _rainTextColor(focusPt.mm, brightness),
                          ),
                        ),
                        Text(
                          '${widget.strings.get('rain_prob_label')} ${focusPt.probPct}%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: MediaQuery.textScalerOf(context).clamp(
                          minScaleFactor: 0.9,
                          maxScaleFactor: 1.15,
                        ),
                      ),
                      child: Container(
                        height: 214,
                        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
                        decoration: BoxDecoration(
                          color: chartBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: chartBorder),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: 44,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        top: 18,
                                        bottom: 4,
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              scaleMax.toStringAsFixed(0),
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              (scaleMax / 2).toStringAsFixed(
                                                scaleMax >= 10 ? 0 : 1,
                                              ),
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              '0 ${widget.strings.get('unit_mm')}',
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    height: 18,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '%',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: isDark
                                                ? const Color(0xFF7DD3FC)
                                                : const Color(0xFF0369A1),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    height: 18,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          widget.strings.lang == 'th'
                                              ? 'น.'
                                              : 'hr',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w600,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    top: 20,
                                    bottom: 40,
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        for (var i = 0; i < 3; i++)
                                          Container(height: 1, color: gridColor),
                                      ],
                                    ),
                                  ),
                                  ListView.builder(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: points.length,
                                    itemBuilder: (context, idx) {
                                      final pt = points[idx];
                                      final ratio =
                                          (pt.mm / scaleMax).clamp(0.0, 1.0);
                                      final isSelected = idx == focusIdx;
                                      final barColor =
                                          _barColor(pt.mm, brightness);
                                      final valTextColor =
                                          _rainTextColor(pt.mm, brightness);
                                      final probTextColor = pt.probPct >= 50
                                          ? (isDark
                                              ? const Color(0xFF7DD3FC)
                                              : const Color(0xFF0369A1))
                                          : cs.onSurfaceVariant;
                                      const maxBarHeight = 104.0;
                                      final barHeight = pt.mm > 0
                                          ? math.max(8.0, maxBarHeight * ratio)
                                          : 3.0;

                                      return GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => setState(
                                          () => _selectedBarIndex = idx,
                                        ),
                                        child: Container(
                                          width: 42,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 2,
                                          ),
                                          decoration: isSelected
                                              ? BoxDecoration(
                                                  color: cs.primary.withValues(
                                                    alpha: isDark ? 0.16 : 0.09,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                )
                                              : null,
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            children: [
                                              SizedBox(
                                                height: 18,
                                                child: Center(
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: Text(
                                                      pt.mm >= 0.1
                                                          ? pt.mm.toStringAsFixed(
                                                              pt.mm >= 10
                                                                  ? 0
                                                                  : 1,
                                                            )
                                                          : '0',
                                                      maxLines: 1,
                                                      style: TextStyle(
                                                        fontSize: 9.5,
                                                        fontWeight: isSelected
                                                            ? FontWeight.w800
                                                            : FontWeight.w600,
                                                        color: pt.mm >= 0.1
                                                            ? valTextColor
                                                            : cs.onSurfaceVariant
                                                                .withValues(
                                                                  alpha: 0.65,
                                                                ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: Align(
                                                  alignment:
                                                      Alignment.bottomCenter,
                                                  child: AnimatedContainer(
                                                    duration: const Duration(
                                                      milliseconds: 220,
                                                    ),
                                                    width: isSelected ? 18 : 14,
                                                    height: barHeight,
                                                    decoration: BoxDecoration(
                                                      borderRadius:
                                                          const BorderRadius.vertical(
                                                        top: Radius.circular(6),
                                                        bottom:
                                                            Radius.circular(2),
                                                      ),
                                                      gradient: pt.mm > 0
                                                          ? LinearGradient(
                                                              begin: Alignment
                                                                  .topCenter,
                                                              end: Alignment
                                                                  .bottomCenter,
                                                              colors: [
                                                                barColor,
                                                                barColor
                                                                    .withValues(
                                                                  alpha: 0.72,
                                                                ),
                                                              ],
                                                            )
                                                          : null,
                                                      color: pt.mm > 0
                                                          ? null
                                                          : barColor,
                                                      border: isSelected
                                                          ? Border.all(
                                                              color: cs.onSurface
                                                                  .withValues(
                                                                    alpha: 0.55,
                                                                  ),
                                                              width: 1.2,
                                                            )
                                                          : null,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              SizedBox(
                                                height: 18,
                                                child: Center(
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: Text(
                                                      '${pt.probPct}%',
                                                      maxLines: 1,
                                                      style: TextStyle(
                                                        fontSize: 9.5,
                                                        fontWeight:
                                                            pt.probPct >= 50 ||
                                                                    isSelected
                                                                ? FontWeight
                                                                    .w800
                                                                : FontWeight
                                                                    .w600,
                                                        color: probTextColor,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              SizedBox(
                                                height: 18,
                                                child: Center(
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: Text(
                                                      pt.hourMinute.length >= 2
                                                          ? pt.hourMinute
                                                              .substring(0, 2)
                                                          : pt.hourMinute,
                                                      maxLines: 1,
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight: isSelected
                                                            ? FontWeight.w800
                                                            : FontWeight.w600,
                                                        color: isSelected
                                                            ? cs.primary
                                                            : cs.onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      widget.strings.get('rain_chart_axis_legend'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// การ์ดสถานการณ์รายอำเภอ (#11):
/// - หาก amphoe.level == 1 (ปกติ): ไม่แสดงรายชื่อหมู่บ้าน/ตำบลบนการ์ด ให้สะอาดกระชับ + คำใบ้แตะดูทุกตำบลและหมู่บ้าน
/// - หาก amphoe.level >= 2: แสดงจุดเฝ้าระวังสำคัญย่อ ๆ + คำใบ้แตะดูทั้งหมด
/// - แตะที่การ์ด → เปิด AmphoeDetailScreen แสดงครบทุกตำบลและทุกหมู่บ้าน
class _AmphoeStatusCard extends StatelessWidget {
  const _AmphoeStatusCard({
    required this.amphoe,
    required this.provider,
    required this.strings,
    required this.pinned,
    required this.onTap,
    required this.onTogglePin,
  });

  final AmphoeForecastSummary amphoe;
  final AlertProvider provider;
  final AppStrings strings;
  final bool pinned;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;

  @override
  Widget build(BuildContext context) {
    final lv = AlertLevel.fromValue(amphoe.level);
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    // เฉพาะระดับ >= 2 เท่านั้นที่แสดงจุดเฝ้าระวังย่อ ๆ บนการ์ด
    final shownVillages = amphoe.level >= 2
        ? provider.watchVillagesForAmphoe(amphoe.amphoeTh, limit: 4)
        : const <({VillagePoint village, ElevationFloodResult eval})>[];

    final areaBoxBg = lv.value >= 3
        ? lv.colorFor(brightness).withValues(alpha: isDark ? 0.16 : 0.08)
        : (isDark ? const Color(0xFF172536) : const Color(0xFFF8FAFC));
    final areaBoxBorder = lv.value >= 3
        ? lv.colorFor(brightness).withValues(alpha: 0.45)
        : cs.outlineVariant;

    return Card(
      key: Key('amphoe_card_${amphoe.amphoeTh}'),
      shape: pinned
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: cs.primary.withValues(alpha: 0.6),
                width: 1.5,
              ),
            )
          : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          strings.amphoePrefixed(amphoe.amphoeTh),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        if (pinned)
                          PinnedBadge(
                            label: strings.get('pinned_badge_label'),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: lv.color,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      strings.alertLevelLabel(lv.value),
                      style: TextStyle(
                        color: lv.onSolidColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  IconButton(
                    key: Key('pin_amphoe_${amphoe.amphoeTh}'),
                    tooltip: strings.get(
                      pinned ? 'unpin_card_tooltip' : 'pin_card_tooltip',
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: onTogglePin,
                    icon: Icon(
                      pinned ? Icons.push_pin : Icons.push_pin_outlined,
                      size: 20,
                      color: pinned ? cs.primary : cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${strings.get('rain_24h_label')} ${amphoe.rain24hMaxMm.toStringAsFixed(1)} ${strings.get('unit_mm')} · '
                '${strings.get('forecast_24h_label')} ${amphoe.forecast24hMm.toStringAsFixed(1)} ${strings.get('unit_mm')}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (amphoe.alertBasis == 'rain_dam_early_warning' ||
                  amphoe.floodMechanism != 'monitoring') ...[
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (amphoe.alertBasis == 'rain_dam_early_warning')
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: lv.color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: lv.color.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          strings.get('early_warning_rain_dam_badge'),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: lv.colorFor(brightness),
                          ),
                        ),
                      ),
                    if (amphoe.floodMechanism != 'monitoring')
                      Text(
                        strings.mechanismLabel(amphoe.floodMechanism),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: lv.colorFor(brightness),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              Text(
                strings.alertLevelAction(lv.value),
                style: const TextStyle(fontSize: 12.5),
              ),
              if (shownVillages.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  decoration: BoxDecoration(
                    color: areaBoxBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: areaBoxBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.place_outlined,
                            size: 15,
                            color: lv.value >= 3
                                ? lv.colorFor(brightness)
                                : cs.primary,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              strings.get('watch_areas_header'),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      for (final entry in shownVillages)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                margin: const EdgeInsets.only(top: 5, right: 6),
                                decoration: BoxDecoration(
                                  color: AlertLevel.fromValue(entry.eval.level)
                                      .colorFor(brightness),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 2,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${strings.villageName(entry.village.moo, entry.village.nameTh, entry.village.nameEn)} '
                                      '(${strings.tumbonName(entry.village.tumbonTh, provider.tumbonEnOf(entry.village.amphoeTh, entry.village.tumbonTh))})',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    if (entry.eval.marginMeters != null)
                                      Text(
                                        strings.elevationMarginText(
                                          entry.eval.marginMeters!,
                                        ),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: AlertLevel.fromValue(
                                            entry.eval.level,
                                          ).colorFor(brightness),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.get('tap_view_all_villages_hint'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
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

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.alert, required this.strings});

  final AlertItem alert;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<AlertProvider>();
    final station = provider.stationByCode(alert.stationCode);
    final displayTitle = station != null
        ? '${strings.riskLevelLabel(alert.level)}: ${strings.stationFullName(station)}'
        : alert.title;
    final alertLvVal =
        alert.alertLevel?.value ?? alert.level.severity.clamp(1, 5);
    final displayMsg = strings.lang == 'th'
        ? alert.message
        : (alert.waterLevelMsl != null
            ? '${strings.get('latest_water_level')} ${alert.waterLevelMsl!.toStringAsFixed(2)} ${strings.get('unit_msl')} · ${strings.alertLevelAction(alertLvVal)}'
            : strings.alertLevelAction(alertLvVal));

    final nearVillages = station != null
        ? provider.watchVillagesNearStation(station, limit: 3)
        : const <({VillagePoint village, ElevationFloodResult eval, double distKm})>[];

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          provider.markAlertRead(alert.id);
          if (station != null) {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    StationDetailScreen(stationCode: alert.stationCode),
              ),
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 4,
                height: 54,
                decoration: BoxDecoration(
                  color: alert.level.color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            displayTitle,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        if (!alert.read)
                          Container(
                            width: 9,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: Color(0xFFC62828),
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    if (station != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        strings.stationLocation(station),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(displayMsg, style: const TextStyle(fontSize: 13)),
                    if (nearVillages.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        '${strings.get('watch_areas_header')}: '
                        '${nearVillages.map((e) => '${strings.villageName(e.village.moo, e.village.nameTh, e.village.nameEn)} (${strings.tumbonName(e.village.tumbonTh, provider.tumbonEnOf(e.village.amphoeTh, e.village.tumbonTh))})').join(', ')}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        RiskBadge(
                          level: alert.level,
                          compact: true,
                          strings: strings,
                        ),
                        Text(
                          strings.relativeTime(alert.createdAt),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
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
