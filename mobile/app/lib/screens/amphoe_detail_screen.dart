import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yala_flood_app/l10n/app_strings.dart';
import 'package:yala_flood_app/models/flood_snapshot.dart';
import 'package:yala_flood_app/models/risk_level.dart';
import 'package:yala_flood_app/screens/station_detail_screen.dart';
import 'package:yala_flood_app/state/alert_provider.dart';
import 'package:yala_flood_app/widgets/flood_status_widgets.dart';

/// หน้ารายละเอียดอำเภอแบบเต็ม:
/// - สรุปสถานการณ์อำเภอ (ระดับแจ้งเตือน, ฝน 24 ชม., พยากรณ์ฝน 24 ชม., เวลาเตือนเขื่อนบางลางถ้าอยู่ท้ายเขื่อน)
/// - รายชื่อสถานีวัดระดับน้ำในอำเภอ
/// - รายชื่อครบทุกตำบลและครบทุกหมู่บ้านในอำเภอนั้น (ไม่จำกัด 10 หมู่บ้าน!) จัดกลุ่ม ตำบล → หมู่บ้าน พร้อมช่องค้นหา
class AmphoeDetailScreen extends StatefulWidget {
  const AmphoeDetailScreen({super.key, required this.amphoeTh});

  final String amphoeTh;

  @override
  State<AmphoeDetailScreen> createState() => _AmphoeDetailScreenState();
}

class _AmphoeDetailScreenState extends State<AmphoeDetailScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<AlertProvider>();
      unawaited(provider.ensureSubdistrictsLoaded());
      unawaited(provider.ensureVillagesAndZonesLoaded());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AlertProvider>();
    final strings = provider.strings;
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    final summary = provider.snapshot?.byAmphoe(widget.amphoeTh);
    final ampLevel = summary != null
        ? AlertLevel.fromValue(summary.level)
        : provider.amphoeAlertLevel(widget.amphoeTh);
    final isPinned = provider.isAmphoePinned(widget.amphoeTh);

    final stations = provider.stations
        .where((s) => s.amphoeTh == widget.amphoeTh)
        .toList()
      ..sort((a, b) => b.riskLevel.severity.compareTo(a.riskLevel.severity));

    final allVillages = provider.villagesForAmphoe(widget.amphoeTh);
    final subdistricts = provider.subdistrictsOf(widget.amphoeTh);

    // จัดกลุ่มหมู่บ้านทั้งหมดแยกตามตำบล (ไม่จำกัดจำนวนหมู่บ้าน!)
    final Map<String, List<VillagePoint>> byTambon = <String, List<VillagePoint>>{};
    for (final s in subdistricts) {
      byTambon.putIfAbsent(s.tumbonTh, () => <VillagePoint>[]);
    }
    for (final v in allVillages) {
      byTambon.putIfAbsent(v.tumbonTh, () => <VillagePoint>[]).add(v);
    }

    final q = _query.trim().toLowerCase();
    final List<({
      String tumbonTh,
      String? tumbonEn,
      int maxLevel,
      List<({VillagePoint village, ElevationFloodResult eval})> villages,
    })> tambonGroups = [];

    for (final entry in byTambon.entries) {
      final tumbonTh = entry.key;
      final tumbonEn = provider.tumbonEnOf(widget.amphoeTh, tumbonTh);
      final tambonMatches = q.isEmpty ||
          tumbonTh.toLowerCase().contains(q) ||
          (tumbonEn?.toLowerCase().contains(q) ?? false);

      final evaluated = <({VillagePoint village, ElevationFloodResult eval})>[];
      var maxLv = 1;
      for (final v in entry.value) {
        final ev = provider.elevationFloodLevel(
          v.elevationMsl,
          widget.amphoeTh,
          exposureZone: v.exposureZone,
          relHeightM: v.relHeightM,
        );
        if (ev.level > maxLv) maxLv = ev.level;
        final villageMatches = tambonMatches ||
            v.nameTh.toLowerCase().contains(q) ||
            v.nameEn.toLowerCase().contains(q) ||
            '${v.moo}'.contains(q);
        if (villageMatches) {
          evaluated.add((village: v, eval: ev));
        }
      }
      if (q.isNotEmpty && evaluated.isEmpty) continue;
      evaluated.sort((a, b) {
        final byLv = b.eval.level.compareTo(a.eval.level);
        if (byLv != 0) return byLv;
        final byMoo = a.village.moo.compareTo(b.village.moo);
        if (byMoo != 0) return byMoo;
        return a.village.nameTh.compareTo(b.village.nameTh);
      });
      tambonGroups.add((
        tumbonTh: tumbonTh,
        tumbonEn: tumbonEn,
        maxLevel: maxLv,
        villages: evaluated,
      ));
    }

    tambonGroups.sort((a, b) {
      final byLv = b.maxLevel.compareTo(a.maxLevel);
      if (byLv != 0) return byLv;
      return a.tumbonTh.compareTo(b.tumbonTh);
    });

    final totalShownVillages =
        tambonGroups.fold<int>(0, (sum, g) => sum + g.villages.length);

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.amphoePrefixed(widget.amphoeTh)),
        actions: [
          IconButton(
            key: Key('detail_pin_amphoe_${widget.amphoeTh}'),
            tooltip: strings.get(
              isPinned ? 'unpin_card_tooltip' : 'pin_card_tooltip',
            ),
            onPressed: () {
              provider.togglePinnedAmphoe(widget.amphoeTh);
              ScaffoldMessenger.of(context)
                ..clearSnackBars()
                ..showSnackBar(
                  SnackBar(
                    duration: const Duration(seconds: 2),
                    content: Text(
                      strings.get(
                        isPinned ? 'unpinned_snack' : 'pinned_to_top_snack',
                      ),
                    ),
                  ),
                );
            },
            icon: Icon(
              isPinned ? Icons.push_pin : Icons.push_pin_outlined,
              color: isPinned ? cs.primary : null,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
        children: [
          // 1. การ์ดสรุปสถานการณ์อำเภอ
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          strings.amphoePrefixed(widget.amphoeTh),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: ampLevel.color,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          strings.alertLevelLabel(ampLevel.value),
                          style: TextStyle(
                            color: ampLevel.onSolidColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    strings.alertLevelAction(ampLevel.value),
                    style: const TextStyle(fontSize: 13, height: 1.35),
                  ),
                  if (summary != null) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _MetricPill(
                          icon: Icons.water_drop_outlined,
                          label:
                              '${strings.get('rain_24h_label')}: ${summary.rain24hMaxMm.toStringAsFixed(1)} ${strings.get('unit_mm')}',
                        ),
                        _MetricPill(
                          icon: Icons.umbrella_outlined,
                          label:
                              '${strings.get('forecast_24h_label')}: ${summary.forecast24hMm.toStringAsFixed(1)} ${strings.get('unit_mm')}',
                        ),
                        if (summary.weatherIsCachedFallback ||
                            summary.rainIsCachedFallback)
                          _MetricPill(
                            icon: Icons.history,
                            label: strings.get('rain_cached_fallback_badge'),
                            highlight: true,
                          ),
                      ],
                    ),
                    if (summary.leadTimeHours != null &&
                        summary.leadTimeHours!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F2942)
                              : const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFF93C5FD),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.schedule_outlined,
                              size: 16,
                              color: isDark
                                  ? const Color(0xFF7DD3FC)
                                  : const Color(0xFF0369A1),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${strings.get('downstream_lead_time_label')}: '
                                '${strings.formatLeadTime(summary.leadTimeHours!)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? const Color(0xFFE0F2FE)
                                      : const Color(0xFF0C4A6E),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2. สถานีวัดระดับน้ำในอำเภอ
          SectionHeader(
            icon: Icons.water_outlined,
            title:
                '${strings.get('stations_in_amphoe_header')} (${stations.length})',
          ),
          const SizedBox(height: 6),
          if (stations.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  strings.get('no_stations_in_amphoe'),
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                ),
              ),
            )
          else
            for (final st in stations)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: StationRowCard(
                  station: st,
                  strings: strings,
                  pinned: provider.isStationPinned(st.code),
                  onTogglePin: () => provider.togglePinnedStation(st.code),
                  onTap: () {
                    provider.setSelectedStation(st.code);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            StationDetailScreen(stationCode: st.code),
                      ),
                    );
                  },
                ),
              ),
          const SizedBox(height: 12),

          // 3. รายชื่อครบทุกตำบล → ทุกหมู่บ้าน (ไม่จำกัด 10 หมู่บ้าน)
          SectionHeader(
            icon: Icons.holiday_village_outlined,
            title:
                '${strings.get('amphoe_detail_villages_header')} '
                '(${tambonGroups.length} ${strings.get('subdistricts_unit')} · '
                '$totalShownVillages ${strings.get('villages_unit')})',
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('amphoe_detail_search'),
            controller: _searchController,
            decoration: InputDecoration(
              hintText: strings.get('search_tambon_village_hint'),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.clear),
                    )
                  : null,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (val) => setState(() => _query = val),
          ),
          const SizedBox(height: 10),
          if (tambonGroups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  strings.get('no_matching_village'),
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
            )
          else
            for (final group in tambonGroups)
              Card(
                key: Key('tambon_group_${group.tumbonTh}'),
                margin: const EdgeInsets.only(bottom: 8),
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  initiallyExpanded: q.isNotEmpty || group.maxLevel >= 2,
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 2,
                  ),
                  title: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        strings.tumbonName(group.tumbonTh, group.tumbonEn),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        '(${group.villages.length} ${strings.get('villages_unit')})',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AlertLevel.fromValue(group.maxLevel).color,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          strings.alertLevelLabel(group.maxLevel),
                          style: TextStyle(
                            color: AlertLevel.fromValue(group.maxLevel)
                                .onSolidColor,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.expand_more),
                    ],
                  ),
                  children: [
                    const Divider(height: 1),
                    for (final item in group.villages)
                      _VillageDetailRow(
                        village: item.village,
                        eval: item.eval,
                        strings: strings,
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.icon,
    required this.label,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = highlight
        ? (isDark ? const Color(0xFF422006) : const Color(0xFFFFF7ED))
        : cs.surfaceContainerHighest;
    final fg = highlight
        ? (isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309))
        : cs.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VillageDetailRow extends StatelessWidget {
  const _VillageDetailRow({
    required this.village,
    required this.eval,
    required this.strings,
  });

  final VillagePoint village;
  final ElevationFloodResult eval;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final lv = AlertLevel.fromValue(eval.level);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 9,
            height: 9,
            margin: const EdgeInsets.only(top: 5, right: 8),
            decoration: BoxDecoration(
              color: lv.colorFor(brightness),
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.villageName(village.moo, village.nameTh, village.nameEn),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${strings.get('zone_label_short')} ${village.exposureZone}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(
                      strings.alertLevelLabel(lv.value),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: lv.colorFor(brightness),
                      ),
                    ),
                    if (eval.marginMeters != null)
                      Text(
                        strings.elevationMarginText(eval.marginMeters!),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
                        ),
                      )
                    else if (village.elevationMsl != null)
                      Text(
                        '${village.elevationMsl!.toStringAsFixed(0)} ${strings.get('unit_msl')}',
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
