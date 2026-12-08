import 'package:material_ui/material_ui.dart';

import 'package:yala_flood_app/l10n/app_strings.dart';
import 'package:yala_flood_app/models/flood_snapshot.dart';
import 'package:yala_flood_app/models/risk_level.dart';
import 'package:yala_flood_app/models/station.dart';
import 'package:yala_flood_app/widgets/risk_badge.dart';

/// หัวข้อย่อยของแต่ละหมวดในหน้าสถานการณ์และหน้าสถานีน้ำ
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: cs.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
          ),
        ),
      ],
    );
  }
}

/// แบนเนอร์แจ้งเตือนความปลอดภัยเมื่อข้อมูล Snapshot เก่ากว่า 2 ชั่วโมง (WCAG AA Light & Dark)
class StaleDataSafetyBanner extends StatelessWidget {
  const StaleDataSafetyBanner({
    super.key,
    required this.strings,
    required this.age,
    this.compact = false,
  });

  final AppStrings strings;
  final Duration age;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final severe = age.inHours >= 6;
    final bg = severe
        ? (isDark ? const Color(0xFF3F1215) : const Color(0xFFFEF2F2))
        : (isDark ? const Color(0xFF451A03) : const Color(0xFFFFFBEB));
    final border = severe
        ? (isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706));
    final fg = severe
        ? (isDark ? const Color(0xFFFEE2E2) : const Color(0xFF7F1D1D))
        : (isDark ? const Color(0xFFFEF3C7) : const Color(0xFF78350F));
    final iconColor = severe
        ? (isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C))
        : (isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309));

    return Container(
      key: const Key('stale_data_safety_banner'),
      width: double.infinity,
      margin: compact ? EdgeInsets.zero : const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: compact ? 7 : 9,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: compact ? BorderRadius.zero : BorderRadius.circular(12),
        border: compact
            ? Border(bottom: BorderSide(color: border, width: 1.4))
            : Border.all(color: border, width: 1.4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.schedule_outlined,
              size: 18,
              color: iconColor,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              strings.staleDataBannerMessage(age),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                height: 1.35,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// แบนเนอร์แจ้งเตือนโหมดออฟไลน์พร้อมเวลาอัปเดตล่าสุด
class OfflineStatusBanner extends StatelessWidget {
  const OfflineStatusBanner({
    super.key,
    required this.strings,
    this.lastUpdated,
  });

  final AppStrings strings;
  final DateTime? lastUpdated;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF422006) : const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFF59E0B),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.wifi_off,
            size: 18,
            color: isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              lastUpdated != null
                  ? '${strings.get('offline_cached_banner')} (${strings.formatTime(lastUpdated!)})'
                  : strings.get('offline_cached_banner'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// แถบแจ้งเตือนวิกฤต (ระดับ 4–5) ที่แสดงบนสุดของหน้าเสมอตามกฎ Life-Safety (LL-019)
/// เพื่อไม่ให้การปักหมุดพื้นที่ระดับปกติ (Lv 1–2) บังเหตุวิกฤตในพื้นที่อื่นของ จ.ยะลา
class CriticalAlertStrip extends StatelessWidget {
  const CriticalAlertStrip({
    super.key,
    required this.criticalAmphoes,
    required this.criticalStations,
    required this.strings,
    required this.onTapStation,
    this.onTapAmphoe,
  });

  final List<AmphoeForecastSummary> criticalAmphoes;
  final List<Station> criticalStations;
  final AppStrings strings;
  final ValueChanged<Station> onTapStation;
  final ValueChanged<AmphoeForecastSummary>? onTapAmphoe;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF3F1215) : const Color(0xFFFEF2F2);
    final border = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final titleColor = isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B);
    final subColor = isDark ? const Color(0xFFFCA5A5) : const Color(0xFF7F1D1D);

    return Container(
      key: const Key('critical_alert_strip'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded, size: 20, color: border),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.get('critical_strip_title'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      strings.get('critical_strip_hint'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: subColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final amp in criticalAmphoes)
                _CriticalChip(
                  label:
                      '${strings.amphoePrefixed(amp.amphoeTh)} · ${strings.alertLevelLabel(amp.level)}',
                  levelValue: amp.level,
                  onTap: onTapAmphoe == null ? null : () => onTapAmphoe!(amp),
                ),
              for (final st in criticalStations)
                _CriticalChip(
                  label:
                      '${strings.stationFullName(st)} · ${strings.riskLevelLabel(st.riskLevel)}',
                  levelValue: st.riskLevel.severity,
                  onTap: () => onTapStation(st),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CriticalChip extends StatelessWidget {
  const _CriticalChip({
    required this.label,
    required this.levelValue,
    this.onTap,
  });

  final String label;
  final int levelValue;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final lv = AlertLevel.fromValue(levelValue.clamp(4, 5));
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: lv.color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: lv.onSolidColor,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    if (onTap == null) return chip;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: chip,
    );
  }
}

/// ป้ายเล็กแสดงสถานะปักหมุด
class PinnedBadge extends StatelessWidget {
  const PinnedBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: cs.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.push_pin, size: 11, color: cs.onPrimaryContainer),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: cs.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

/// แถบย่อ/ขยายกลุ่มรายการระดับปกติ (Smart Collapse — เฉพาะระดับ 1 เท่านั้น)
class SmartCollapseToggleHeader extends StatelessWidget {
  const SmartCollapseToggleHeader({
    super.key,
    required this.title,
    required this.expanded,
    required this.strings,
    required this.onToggle,
  });

  final String title;
  final bool expanded;
  final AppStrings strings;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onToggle,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 17,
              color: AlertLevel.normal.colorFor(Theme.of(context).brightness),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              strings.get(expanded ? 'tap_collapse_normal' : 'tap_expand_normal'),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: cs.primary,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              expanded ? Icons.expand_less : Icons.expand_more,
              size: 20,
              color: cs.primary,
            ),
          ],
        ),
      ),
    );
  }
}

/// แถวสถานีวัดระดับน้ำ — เน้นแสดง "ระยะเหลือถึงตลิ่ง" เป็นตัวเลขหลัก + ป้ายความถี่อัปเดตจริง + ปุ่มปักหมุด
class StationRowCard extends StatelessWidget {
  const StationRowCard({
    super.key,
    required this.station,
    required this.strings,
    required this.pinned,
    required this.onTogglePin,
    required this.onTap,
    this.showPinButton = true,
  });

  final Station station;
  final AppStrings strings;
  final bool pinned;
  final VoidCallback? onTogglePin;
  final VoidCallback onTap;
  final bool showPinButton;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final isStale = station.isStale();
    final level = isStale ? RiskLevel.unknown : station.riskLevel;
    final displayColor = level.colorFor(brightness);
    final remaining = station.remainingToBank;
    final cadenceMin = station.effectiveUpdateIntervalMinutes;
    final cadenceColor = cadenceMin <= 10
        ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1))
        : cs.onSurfaceVariant;

    final Color marginColor;
    if (isStale) {
      marginColor = cs.onSurfaceVariant;
    } else if (remaining != null) {
      if (remaining <= 0) {
        marginColor = isDark ? const Color(0xFFFF6B6B) : const Color(0xFFB71C1C);
      } else if (remaining <= 1.0) {
        marginColor = isDark ? const Color(0xFFFFB74D) : const Color(0xFFEF6C00);
      } else if (remaining <= 2.5) {
        marginColor = isDark ? const Color(0xFFFDE047) : const Color(0xFFB45309);
      } else {
        marginColor = isDark ? const Color(0xFF66BB6A) : const Color(0xFF2E7D32);
      }
    } else {
      marginColor = displayColor;
    }

    return Card(
      key: Key('station_card_${station.code}'),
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
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: displayColor.withValues(alpha: 0.16),
                    child: Icon(station.trend.icon, color: displayColor, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          strings.stationFullName(station),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        if (pinned)
                          PinnedBadge(
                            label: strings.get('pinned_badge_label'),
                          ),
                      ],
                    ),
                  ),
                  if (showPinButton && onTogglePin != null)
                    IconButton(
                      key: Key('pin_station_${station.code}'),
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
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.stationLocation(station),
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 6,
                            runSpacing: 3,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (station.displayLevel != null)
                                Text(
                                  '${strings.get('latest_water_level')} ${station.displayLevel!.toStringAsFixed(2)} ${strings.get('unit_m')}'
                                  '${station.hasBank && station.bankLevel != null ? ' / ${strings.get('bank_label')} ${station.bankLevel!.toStringAsFixed(2)}' : ''}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: cs.onSurface,
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: cadenceColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  strings.updateCadenceLabel(cadenceMin),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: cadenceColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (station.datetime != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              '${station.datetime} (${strings.get('updated_tz')})',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (isStale)
                          Container(
                            margin: const EdgeInsets.only(bottom: 3),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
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
                              strings.get('stale_station_badge'),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? const Color(0xFFFDE68A)
                                    : const Color(0xFFB45309),
                              ),
                            ),
                          ),
                        if (remaining != null) ...[
                          Text(
                            remaining >= 0
                                ? strings.get('below_bank_short')
                                : strings.get('over_bank_short'),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: marginColor,
                            ),
                          ),
                          Text(
                            remaining >= 0
                                ? '${remaining.toStringAsFixed(2)} ${strings.get('unit_m')}'
                                : '+${remaining.abs().toStringAsFixed(2)} ${strings.get('unit_m')}',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: marginColor,
                            ),
                          ),
                        ] else ...[
                          Text(
                            station.displayLevel != null
                                ? '${station.displayLevel!.toStringAsFixed(2)} ${strings.get('unit_m')}'
                                : '—',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: displayColor,
                            ),
                          ),
                        ],
                        const SizedBox(height: 3),
                        RiskBadge(level: level, compact: true, strings: strings),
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
