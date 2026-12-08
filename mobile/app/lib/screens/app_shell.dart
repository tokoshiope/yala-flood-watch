import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yala_flood_app/l10n/app_strings.dart';
import 'package:yala_flood_app/screens/alerts_screen.dart';
import 'package:yala_flood_app/screens/emergency_screen.dart';
import 'package:yala_flood_app/screens/home_screen.dart';
import 'package:yala_flood_app/screens/settings_screen.dart';
import 'package:yala_flood_app/state/alert_provider.dart';

/// กรอบแอพหลัก: แถบนำทางด้านล่าง 4 แท็บที่เรียบง่ายและชัดเจน
/// 0) แผนที่ · 1) สถานการณ์ (อำเภอ + สถานีน้ำ 14 แห่ง) · 2) ฉุกเฉิน (เบอร์โทร + ศูนย์พักพิง) · 3) ตั้งค่า
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.initialIndex = 0,
    this.initialStatusSegment = StatusSegment.districts,
  });

  final int initialIndex;
  final StatusSegment initialStatusSegment;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index;
  late List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, 3);
    _screens = <Widget>[
      const HomeScreen(),
      AlertsScreen(initialSegment: widget.initialStatusSegment),
      const EmergencyScreen(),
      const SettingsScreen(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final langCode = context.select<AlertProvider, String>(
      (p) => p.settings.languageCode,
    );
    final unread = context.select<AlertProvider, int>((p) => p.unreadCount);
    final strings = AppStrings(langCode);

    return Scaffold(
      body: IndexedStack(index: _index, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.map_outlined),
            selectedIcon: const Icon(Icons.map),
            label: strings.get('tab_home'),
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.analytics_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.analytics),
            ),
            label: strings.get('tab_alerts'),
          ),
          NavigationDestination(
            icon: Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                color: Color(0xFFB71C1C),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.phone_in_talk,
                color: Colors.white,
                size: 19,
              ),
            ),
            label: strings.get('tab_sos'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: strings.get('tab_settings'),
          ),
        ],
      ),
    );
  }
}
