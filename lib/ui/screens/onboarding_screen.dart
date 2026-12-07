import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../services/platform_bridge.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'settings/calculation_settings.dart';
import 'settings/location_settings.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _index = 0;

  int get _count => Platform.isAndroid ? 4 : 3;

  void _next() {
    final c = AppScope.read(context);
    if (_index == 1 && !c.hasLocation) {
      toast(context, 'Please choose a location first');
      return;
    }
    if (_index >= _count - 1) {
      c.updateSettings((s) => s.copyWith(onboarded: true));
      return;
    }
    _page.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    AppScope.of(context); // rebuild when settings change
    final cs = Theme.of(context).colorScheme;
    final pages = [
      const _Welcome(),
      _Step(
        title: 'Where do you pray?',
        subtitle: 'Prayer times are calculated for your exact location.',
        child: LocationSettingsPage(
          onboarding: true,
          onPicked: () {
            if (_index == 1) _next();
          },
        ),
      ),
      _Step(
        title: 'Your madhab',
        subtitle: 'This sets the start of Asr. You can change it any time.',
        child: const SingleChildScrollView(padding: EdgeInsets.symmetric(horizontal: 16), child: MadhabSelector()),
      ),
      if (Platform.isAndroid) const _Permissions(),
    ];
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: PageView(
              controller: _page,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (i) => setState(() => _index = i),
              children: pages,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(children: [
              if (_index > 0)
                TextButton(
                  onPressed: () => _page.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                  child: const Text('Back'),
                )
              else
                const SizedBox(width: 64),
              Expanded(
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < _count; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _index ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(color: i == _index ? cs.primary : cs.outlineVariant, borderRadius: BorderRadius.circular(4)),
                    ),
                ]),
              ),
              FilledButton(onPressed: _next, child: Text(_index == _count - 1 ? 'Start' : 'Next')),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        ClipRRect(borderRadius: BorderRadius.circular(36), child: Image.asset('assets/branding/logo.png', width: 140, height: 140)),
        const SizedBox(height: 28),
        Text('Salat Tracker', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 4),
        const Text('بِسْمِ ٱللَّٰهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ', style: TextStyle(fontFamily: AppTheme.arabicFont, fontSize: 22)),
        const SizedBox(height: 18),
        Text(
          'Accurate prayer times, beautiful alarms, your mosques\' azan and jamat times and a gentle prayer tracker — all in one place.',
          textAlign: TextAlign.center,
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15, height: 1.5),
        ),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.subtitle, required this.child});
  final String title;
  final String subtitle;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
        Expanded(child: child),
      ]);
}

class _Permissions extends StatefulWidget {
  const _Permissions();
  @override
  State<_Permissions> createState() => _PermissionsState();
}

class _PermissionsState extends State<_Permissions> with WidgetsBindingObserver {
  AndroidPermissions _p = const AndroidPermissions(notifications: false, batteryUnrestricted: false);
  final List<Timer> _rechecks = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final t in _rechecks) {
      t.cancel();
    }
    super.dispose();
  }

  /// Most of these permissions are granted on a system screen or dialog, so
  /// the answer is only known once the user is back in the app.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _recheck();
  }

  Future<void> _refresh() async {
    final before = _p;
    final p = await AndroidBridge.permissions();
    if (!mounted) return;
    setState(() => _p = p);
    // A newly granted permission (exact alarms, notifications) changes how
    // alarms can be scheduled.
    if (p.notifications != before.notifications || p.exactAlarms != before.exactAlarms) {
      unawaited(AppScope.read(context).rescheduleNow());
    }
  }

  /// Checks now and again shortly after: some phones report the new state a
  /// moment after returning from their settings screen.
  void _recheck() {
    _refresh();
    for (final t in _rechecks) {
      t.cancel();
    }
    _rechecks
      ..clear()
      ..addAll([
        for (final ms in const [400, 1200, 3000]) Timer(Duration(milliseconds: ms), _refresh),
      ]);
  }

  Widget _row(IconData icon, String title, String sub, bool ok, Future<void> Function() fix) => ListTile(
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(title),
        subtitle: Text(sub),
        trailing: ok
            ? const Icon(Icons.check_circle_rounded, color: Color(0xFF22C55E))
            : FilledButton.tonal(
                onPressed: () async {
                  await fix();
                  if (mounted) _recheck();
                },
                child: const Text('Allow'),
              ),
      );

  @override
  Widget build(BuildContext context) => _Step(
        title: 'Never miss a prayer',
        subtitle: 'Allow these so alarms ring on time, even when the phone is asleep.',
        child: ListView(padding: const EdgeInsets.symmetric(horizontal: 8), children: [
          _row(Icons.notifications_active_outlined, 'Notifications', 'Prayer alerts and reminders', _p.notifications, () async {
            // Android stops showing its dialog after two refusals; the
            // notification settings are then the only way to allow it.
            if (!await AndroidBridge.requestNotifications()) await AndroidBridge.openNotificationSettings();
          }),
          _row(Icons.battery_saver_outlined, 'Unrestricted battery', 'Lets alarms run in the background', _p.batteryUnrestricted,
              AndroidBridge.requestBatteryExemption),
          _row(Icons.alarm_on_rounded, 'Exact alarms', 'Ring at the exact minute', _p.exactAlarms, AndroidBridge.openExactAlarmSettings),
          _row(Icons.fullscreen_rounded, 'Full-screen alarms', 'Show alarms on the lock screen', _p.fullScreen, AndroidBridge.openFullScreenSettings),
        ]),
      );
}
