import 'dart:io';

import 'package:flutter/material.dart';

import '../services/alarm_planner.dart';
import '../services/platform_bridge.dart';
import 'screens/alarm_overlay.dart';
import 'screens/calendar_screen.dart';
import 'screens/more_screen.dart';
import 'screens/mosques_screen.dart';
import 'screens/qibla_screen.dart';
import 'screens/sawm_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/tasbih_screen.dart';
import 'screens/today_screen.dart';
import 'screens/tracker_screen.dart';
import 'widgets/common.dart';

class _Dest {
  final IconData icon;
  final IconData selected;
  final String label;
  final Widget page;
  const _Dest(this.icon, this.selected, this.label, this.page);
}

/// Bottom navigation on phones; a navigation rail on wide windows (Windows).
class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  bool? _wasWide;

  // A bottom bar holds five tabs at most, so on phones the Qibla compass
  // (Android only) is opened from More.
  static const _phone = [
    _Dest(Icons.wb_sunny_outlined, Icons.wb_sunny_rounded, 'Today', TodayScreen()),
    _Dest(Icons.mosque_outlined, Icons.mosque_rounded, 'Mosques', MosquesScreen()),
    _Dest(Icons.insights_outlined, Icons.insights_rounded, 'Tracker', TrackerScreen()),
    _Dest(Icons.no_meals_outlined, Icons.no_meals_rounded, 'Sawm', SawmScreen()),
    _Dest(Icons.grid_view_outlined, Icons.grid_view_rounded, 'More', MoreScreen()),
  ];

  // The Qibla compass needs a magnetometer, which laptops and desktops do not
  // have, so it is offered on Android only.
  static final _wide = [
    const _Dest(Icons.wb_sunny_outlined, Icons.wb_sunny_rounded, 'Today', TodayScreen()),
    const _Dest(Icons.calendar_month_outlined, Icons.calendar_month_rounded, 'Timetable', CalendarScreen()),
    const _Dest(Icons.mosque_outlined, Icons.mosque_rounded, 'Mosques', MosquesScreen()),
    const _Dest(Icons.insights_outlined, Icons.insights_rounded, 'Tracker', TrackerScreen()),
    const _Dest(Icons.no_meals_outlined, Icons.no_meals_rounded, 'Sawm', SawmScreen()),
    if (AndroidBridge.compassAvailable) const _Dest(Icons.explore_outlined, Icons.explore_rounded, 'Qibla', QiblaScreen()),
    const _Dest(Icons.radio_button_unchecked, Icons.radio_button_checked_rounded, 'Tasbih', TasbihScreen()),
    const _Dest(Icons.settings_outlined, Icons.settings_rounded, 'Settings', SettingsScreen()),
  ];

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final dests = wide ? _wide : _phone;
    // Keep the same page selected when the window is resized across the
    // phone/desktop breakpoint (the two layouts order their tabs differently).
    if (_wasWide != null && _wasWide != wide) {
      final label = (_wasWide! ? _wide : _phone)[_index.clamp(0, (_wasWide! ? _wide : _phone).length - 1)].label;
      final i = dests.indexWhere((d) => d.label == label);
      _index = i >= 0 ? i : 0;
    }
    _wasWide = wide;
    final index = _index.clamp(0, dests.length - 1);

    final body = IndexedStack(
      index: index,
      children: [
        for (var i = 0; i < dests.length; i++)
          TabActive(active: i == index, child: HeroMode(enabled: false, child: dests[i].page)),
      ],
    );

    final scaffold = wide
        ? Scaffold(
            body: Row(children: [
              NavigationRail(
                selectedIndex: index,
                onDestinationSelected: (i) => setState(() => _index = i),
                labelType: NavigationRailLabelType.all,
                groupAlignment: -0.85,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.asset('assets/branding/logo.png', width: 44, height: 44)),
                ),
                destinations: [
                  for (final d in dests) NavigationRailDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selected), label: Text(d.label)),
                ],
              ),
              Expanded(
                child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: body)),
              ),
            ]),
          )
        : PopScope(
            // Back from any other tab returns to Today before leaving the app.
            canPop: index == 0,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) setState(() => _index = 0);
            },
            child: Scaffold(
              extendBody: true,
              body: body,
              bottomNavigationBar: NavigationBar(
                selectedIndex: index,
                onDestinationSelected: (i) {
                  haptic(context);
                  setState(() => _index = i);
                },
                destinations: [
                  for (final d in dests) NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selected), label: d.label),
                ],
              ),
            ),
          );

    // In-app alarm (Windows) sits above everything.
    return ValueListenableBuilder<AlarmEvent?>(
      valueListenable: c.ringing,
      builder: (context, e, child) => Stack(children: [
        child!,
        if (e != null && !Platform.isAndroid) Positioned.fill(child: AlarmOverlay(event: e)),
      ]),
      child: scaffold,
    );
  }
}
