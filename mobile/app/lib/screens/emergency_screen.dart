import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:yala_flood_app/config/app_config.dart';
import 'package:yala_flood_app/l10n/app_strings.dart';
import 'package:yala_flood_app/models/shelter.dart';
import 'package:yala_flood_app/screens/guide_screen.dart';
import 'package:yala_flood_app/state/alert_provider.dart';

/// เซกเมนต์ในหน้าฉุกเฉิน: ค่าเริ่มต้นคือเบอร์ฉุกเฉินเสมอ เพื่อให้โทร 1784 / 073-203559 / 1669 ได้ใน 1 จังหวะ
enum EmergencySegment { contacts, shelters }

/// แท็บที่ 4 "ฉุกเฉิน" — รวมช่องทางติดต่อฉุกเฉินทางการ (เบอร์โทร/LINE/Facebook) และศูนย์พักพิงชั่วคราว
/// - ค่าเริ่มต้นเปิดที่ "เบอร์ฉุกเฉิน" เสมอ (1-tap call 1784 / 073-203559 / 1669)
/// - คงกฎความปลอดภัย LL-017 สำหรับศูนย์พักพิงอ้างอิงประวัติ (ล็อกปุ่มดูตำแหน่งด้วยกล่องยืนยันโทรก่อนเดินทาง)
/// - 0% UGC · 0% Server PII
class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({
    super.key,
    this.initialSegment = EmergencySegment.contacts,
  });

  final EmergencySegment initialSegment;

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  late EmergencySegment _segment;
  String? _shelterAmphoe;

  @override
  void initState() {
    super.initState();
    _segment = widget.initialSegment;
  }

  Future<bool> _call(String number, AppStrings strings) async {
    final sanitized = number.replaceAll(RegExp(r'[^0-9+*#]'), '');
    if (sanitized.isEmpty) return false;
    final uri = Uri(scheme: 'tel', path: sanitized);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${strings.get('cannot_call')} ($number)')),
      );
    }
    return ok;
  }

  Future<bool> _openExternalUrl(String url, AppStrings strings) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return false;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.get('cannot_open_link'))),
      );
    }
    return ok;
  }

  Future<void> _openGoogleMaps(Shelter shelter, AppStrings strings) async {
    final uri = Uri.tryParse(
      AppConfig.googleMapsDirectionsUrl(shelter.lat, shelter.lng),
    );
    if (uri == null || uri.scheme != 'https') return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.get('cannot_open_maps'))),
      );
    }
  }

  Future<void> _confirmAndOpenHistoricalMap(
    Shelter shelter,
    AppStrings strings,
  ) async {
    final phone = shelter.phone ?? AppConfig.emergencyYalaCenterDisplay;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(strings.get('shelter_unconfirmed_dialog_title')),
        content: SingleChildScrollView(
          child: Text(strings.get('shelter_unconfirmed_dialog_body')),
        ),
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(strings.get('close')),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(strings.get('shelter_open_ref_map_confirm')),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop(false);
              _call(phone, strings);
            },
            icon: const Icon(Icons.phone, size: 17),
            label: Text(
              '${strings.get('shelter_call_verify_first')} (${AppStrings.formatPhoneDisplay(phone)})',
            ),
          ),
        ],
      ),
    );
    if (proceed == true && mounted) {
      await _openGoogleMaps(shelter, strings);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AlertProvider>();
    final strings = provider.strings;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _segment == EmergencySegment.contacts
              ? strings.get('sos_title')
              : strings.get('shelters_title'),
        ),
        actions: [
          IconButton(
            tooltip: strings.get('guide_tab_evac'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const GuideScreen(initialTab: 1),
              ),
            ),
            icon: const Icon(Icons.menu_book_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<EmergencySegment>(
                key: const Key('emergency_segment_control'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment<EmergencySegment>(
                    value: EmergencySegment.contacts,
                    icon: const Icon(Icons.phone_in_talk, size: 17),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        strings.get('emergency_seg_contacts'),
                        maxLines: 1,
                      ),
                    ),
                  ),
                  ButtonSegment<EmergencySegment>(
                    value: EmergencySegment.shelters,
                    icon: const Icon(Icons.home_work_outlined, size: 17),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        strings.get('emergency_seg_shelters'),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
                selected: <EmergencySegment>{_segment},
                onSelectionChanged: (sel) {
                  if (sel.isNotEmpty) {
                    setState(() => _segment = sel.first);
                  }
                },
              ),
            ),
          ),
          Expanded(
            child: _segment == EmergencySegment.contacts
                ? _buildContactsBody(context, strings)
                : _buildSheltersBody(context, provider, strings),
          ),
        ],
      ),
    );
  }

  Widget _buildContactsBody(BuildContext context, AppStrings strings) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
      children: [
        _SafetyBanner(strings: strings),
        const SizedBox(height: 12),
        _CallButtons(
          strings: strings,
          onCall: (phone) => _call(phone, strings),
          onOpenUrl: (u) => _openExternalUrl(u, strings),
        ),
      ],
    );
  }

  List<String> _amphoesFrom(List<Shelter> all) {
    final set = all.map((s) => s.amphoeTh).toSet().toList()..sort();
    return set;
  }

  List<({Shelter shelter, double? distKm})> _filteredSortedShelters(
    AlertProvider provider,
  ) {
    final all = provider.shelters;
    final list = _shelterAmphoe == null
        ? all
        : all.where((s) => s.amphoeTh == _shelterAmphoe).toList();
    final withDist = [
      for (final s in list)
        (shelter: s, distKm: provider.distanceKmFromUser(s.lat, s.lng)),
    ];
    if (provider.referenceUserPoint != null) {
      withDist.sort((a, b) {
        final da = a.distKm ?? 9999.0;
        final db = b.distKm ?? 9999.0;
        return da.compareTo(db);
      });
    }
    return withDist;
  }

  Widget _buildSheltersBody(
    BuildContext context,
    AlertProvider provider,
    AppStrings strings,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final allShelters = provider.shelters;
    final amphoes = _amphoesFrom(allShelters);
    final items = _filteredSortedShelters(provider);
    final hasRefPoint = provider.referenceUserPoint != null;

    return Column(
      children: [
        Container(
          width: double.infinity,
          color: isDark ? const Color(0xFF0F2942) : const Color(0xFFE3F2FD),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 16,
                    color: isDark
                        ? const Color(0xFF90CAF9)
                        : const Color(0xFF0E5FA6),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      strings.get('shelters_call_notice'),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? const Color(0xFFE3F2FD)
                            : const Color(0xFF0B2545),
                      ),
                    ),
                  ),
                ],
              ),
              if (hasRefPoint || provider.hasOtaShelters) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (hasRefPoint)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '📍 ${strings.get('shelters_nearest_badge')}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: cs.primary,
                          ),
                        ),
                      ),
                    if (provider.hasOtaShelters)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E7D32).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '✓ ${strings.get('shelters_ota_badge')}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? const Color(0xFF81C784)
                                : const Color(0xFF1B5E20),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(strings.get('all_amphoes')),
                  selected: _shelterAmphoe == null,
                  onSelected: (_) => setState(() => _shelterAmphoe = null),
                ),
              ),
              for (final amphoe in amphoes)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(strings.amphoe(amphoe)),
                    selected: _shelterAmphoe == amphoe,
                    onSelected: (_) => setState(() => _shelterAmphoe = amphoe),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final entry = items[index];
              final shelter = entry.shelter;
              final distKm = entry.distKm;
              final displayName = strings.shelterName(shelter.nameTh);
              final displayAddress =
                  strings.shelterAddress(shelter.nameTh, shelter.addressTh);
              final displayNotes =
                  strings.shelterNotes(shelter.nameTh, shelter.notesTh);

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              displayName,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                          if (distKm != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: cs.primaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                strings.distanceKmLabel(distKm),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: cs.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        displayAddress,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      if (shelter.isHistoricalUnconfirmed) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF422006)
                                : const Color(0xFFFFF7ED),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFFFBBF24)
                                  : const Color(0xFFF59E0B),
                            ),
                          ),
                          child: Text(
                            strings.get('hist_shelter_badge'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? const Color(0xFFFDE68A)
                                  : const Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ],
                      if (displayNotes.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          displayNotes,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _call(
                                shelter.phone ??
                                    AppConfig.emergencyYalaCenterDisplay,
                                strings,
                              ),
                              icon: const Icon(Icons.phone, size: 17),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  strings.callShelterWithNumber(
                                    shelter.phone ??
                                        AppConfig.emergencyYalaCenterDisplay,
                                  ),
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => shelter.isHistoricalUnconfirmed
                                  ? _confirmAndOpenHistoricalMap(shelter, strings)
                                  : _openGoogleMaps(shelter, strings),
                              icon: Icon(
                                shelter.isHistoricalUnconfirmed
                                    ? Icons.map_outlined
                                    : Icons.directions,
                                size: 18,
                              ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  shelter.isHistoricalUnconfirmed
                                      ? strings.get('shelter_view_ref_map')
                                      : strings.get('nav_google_maps'),
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SafetyBanner extends StatelessWidget {
  const _SafetyBanner({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF3B1219) : const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFFEF5350) : const Color(0xFFEF9A9A),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.health_and_safety,
            color: isDark
                ? const Color(0xFFFF8A80)
                : const Color(AppConfig.colorDanger),
            size: 22,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              strings.get('life_safety_disclaimer'),
              style: TextStyle(
                fontSize: 12.5,
                color: isDark
                    ? const Color(0xFFFFCDD2)
                    : const Color(0xFF7F0000),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CallButtons extends StatelessWidget {
  const _CallButtons({
    required this.strings,
    required this.onCall,
    required this.onOpenUrl,
  });

  final AppStrings strings;
  final ValueChanged<String> onCall;
  final ValueChanged<String> onOpenUrl;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.get('emergency_channels'),
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            _callTile(
              context,
              number: AppConfig.emergencyDDPM,
              display: '1784',
              icon: Icons.sos,
              lineLabel: 'LINE @1784DDPM',
              lineUrl: AppConfig.lineDdpmUrl,
              fbLabel: 'Facebook DDPM',
              fbUrl: AppConfig.fbDdpmUrl,
            ),
            _callTile(
              context,
              number: AppConfig.emergencyYalaCenter,
              display: AppConfig.emergencyYalaCenterDisplay,
              icon: Icons.account_balance,
              lineLabel: 'LINE @1784DDPM',
              lineUrl: AppConfig.lineDdpmUrl,
              fbLabel: 'Facebook DDPM',
              fbUrl: AppConfig.fbDdpmUrl,
            ),
            _callTile(
              context,
              number: AppConfig.emergencyYalaMunicipality,
              display: AppConfig.emergencyYalaMunicipalityDisplay,
              icon: Icons.fire_truck,
              lineLabel: 'LINE @yalacity',
              lineUrl: AppConfig.lineYalaCityUrl,
            ),
            _callTile(
              context,
              number: AppConfig.emergencyMedical,
              display: '1669',
              icon: Icons.local_hospital,
              fbLabel: 'Facebook 1669',
              fbUrl: AppConfig.fbNiemsUrl,
            ),
            _callTile(
              context,
              number: AppConfig.emergencyYalaHospital,
              display: AppConfig.emergencyYalaHospitalDisplay,
              icon: Icons.local_hospital_outlined,
              fbLabel: 'Facebook Yala Hospital',
              fbUrl: AppConfig.fbYalaHospitalUrl,
            ),
            _callTile(
              context,
              number: AppConfig.emergencyDisaster,
              display: '199',
              icon: Icons.emergency,
              lineLabel: 'LINE @1784DDPM',
              lineUrl: AppConfig.lineDdpmUrl,
            ),
            _callTile(
              context,
              number: AppConfig.emergencyArmyMtb46,
              display: AppConfig.emergencyArmyMtb46Display,
              icon: Icons.shield_outlined,
            ),
            _callTile(
              context,
              number: AppConfig.emergencyPolice,
              display: '191',
              icon: Icons.local_police,
            ),
            _callTile(
              context,
              number: AppConfig.emergencyVolunteer,
              display: '1677',
              icon: Icons.volunteer_activism,
              fbLabel: 'Facebook 1677',
              fbUrl: AppConfig.fbRuamduayUrl,
              isLast: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _callTile(
    BuildContext context, {
    required String number,
    required String display,
    required IconData icon,
    String? lineLabel,
    String? lineUrl,
    String? fbLabel,
    String? fbUrl,
    bool isLast = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lineColor = isDark ? const Color(0xFF4ADE80) : const Color(0xFF04783A);
    final fbColor = isDark ? const Color(0xFF60A5FA) : const Color(0xFF145DBF);
    final dangerIconColor = isDark
        ? const Color(0xFFFF8A80)
        : const Color(AppConfig.colorDanger);

    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: dangerIconColor.withValues(alpha: 0.16),
                child: Icon(icon, color: dangerIconColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.contactTitle(number, number),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      strings.contactSubtitle(number, ''),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => onCall(number),
                icon: const Icon(Icons.call, size: 15),
                label: Text(display),
              ),
            ],
          ),
          if (lineUrl != null || fbUrl != null) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 50),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (lineUrl != null)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: lineColor,
                        side: BorderSide(color: lineColor),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => onOpenUrl(lineUrl),
                      icon: const Icon(Icons.chat_bubble_outline, size: 15),
                      label: Text(
                        lineLabel ?? 'LINE',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  if (fbUrl != null)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: fbColor,
                        side: BorderSide(color: fbColor),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => onOpenUrl(fbUrl),
                      icon: const Icon(Icons.facebook, size: 15),
                      label: Text(
                        fbLabel ?? 'Facebook',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (!isLast) const Divider(height: 14),
        ],
      ),
    );
  }
}
