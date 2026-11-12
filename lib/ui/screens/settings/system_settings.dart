import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../data/models.dart';
import '../../../services/platform_bridge.dart';
import '../../widgets/common.dart';

class SystemSettingsPage extends StatefulWidget {
  const SystemSettingsPage({super.key});
  @override
  State<SystemSettingsPage> createState() => _SystemSettingsPageState();
}

class _SystemSettingsPageState extends State<SystemSettingsPage> with WidgetsBindingObserver {
  AndroidPermissions _perms = const AndroidPermissions();
  bool _startupActive = false;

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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _recheck();
  }

  final List<Timer> _rechecks = [];

  /// Checks now and again shortly after: some phones report a newly granted
  /// permission a moment after returning from their settings screen.
  void _recheck() {
    _refresh();
    for (final t in _rechecks) {
      t.cancel();
    }
    _rechecks.clear();
    if (!Platform.isAndroid) return;
    _rechecks.addAll([
      for (final ms in const [400, 1200, 3000]) Timer(Duration(milliseconds: ms), _refresh),
    ]);
  }

  Future<void> _refresh() async {
    if (Platform.isAndroid) {
      final before = _perms;
      final p = await AndroidBridge.permissions();
      if (!mounted) return;
      setState(() => _perms = p);
      // Only a changed permission needs the alarms to be planned again.
      if (p.notifications != before.notifications || p.exactAlarms != before.exactAlarms || p.fullScreen != before.fullScreen) {
        await AppScope.read(context).rescheduleNow();
      }
    } else if (Platform.isWindows) {
      final v = await WindowsBridge.isLaunchAtStartup();
      if (mounted) setState(() => _startupActive = v);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(Platform.isWindows ? 'Windows integration' : 'Background & battery')),
      body: Platform.isWindows ? _windows(context) : _android(context),
    );
  }

  Widget _status(bool ok, String fix, VoidCallback onFix) => ok
      ? const Icon(Icons.check_circle_rounded, color: Color(0xFF22C55E))
      : FilledButton.tonal(onPressed: onFix, child: Text(fix));

  Widget _android(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = AppScope.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
      children: [
        if (!_perms.allGood)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: AppCard(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
              child: const Text(
                'Some settings may delay or block your alarms. Fix the items below so prayer alerts always arrive on time.',
              ),
            ),
          ),
        SettingsGroup(title: 'Permissions', children: [
          SettingTile(
            icon: Icons.notifications_active_outlined,
            title: 'Notifications',
            subtitle: 'Required for every alert',
            trailing: _status(_perms.notifications, 'Allow', () async {
              final ok = await AndroidBridge.requestNotifications();
              if (!ok) await AndroidBridge.openNotificationSettings();
              if (mounted) _recheck();
            }),
          ),
          SettingTile(
            icon: Icons.alarm_on_rounded,
            title: 'Exact alarms',
            subtitle: 'Ring at the exact minute',
            trailing: _status(_perms.exactAlarms, 'Allow', AndroidBridge.openExactAlarmSettings),
          ),
          SettingTile(
            icon: Icons.battery_saver_outlined,
            title: 'Ignore battery optimisation',
            subtitle: 'Keeps alarms running in the background',
            trailing: _status(_perms.batteryUnrestricted, 'Allow', AndroidBridge.requestBatteryExemption),
          ),
          SettingTile(
            icon: Icons.fullscreen_rounded,
            title: 'Full-screen alarms',
            subtitle: 'Show the alarm over the lock screen',
            trailing: _status(_perms.fullScreen, 'Allow', AndroidBridge.openFullScreenSettings),
          ),
        ]),
        SettingsGroup(title: 'Manufacturer settings', children: [
          SettingTile(
            icon: Icons.rocket_launch_outlined,
            title: 'Auto-start / background launch',
            subtitle: 'Xiaomi, Oppo, Vivo, Huawei, Realme, Samsung… may block alarms unless allowed here',
            onTap: () async {
              final found = await AndroidBridge.openAutostartSettings();
              if (!found && context.mounted) toast(context, 'Opened app settings — look for "Battery" or "Auto-start".');
            },
          ),
          SettingTile(
            icon: Icons.tune_rounded,
            title: 'Notification channels',
            subtitle: 'Fine-tune sounds, Do Not Disturb override, lock screen',
            onTap: AndroidBridge.openNotificationSettings,
          ),
          SettingTile(icon: Icons.settings_applications_outlined, title: 'App info', onTap: AndroidBridge.openAppSettings),
        ]),
        SettingsGroup(title: 'Check', children: [
          SettingTile(
            icon: Icons.play_circle_outline_rounded,
            title: 'Test full alarm now',
            onTap: () => c.testAlarm(AlertKey.fajr),
          ),
        ]),
        const SizedBox(height: 12),
        Text(
          'Alarms are scheduled with Android\'s AlarmManager and survive reboots, so Salat Tracker does not need to keep running. '
          'Add the "Next prayer" widget to your home screen for an always-visible countdown.',
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
        ),
      ],
    );
  }

  Widget _windows(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
      children: [
        SettingsGroup(title: 'Startup', children: [
          SwitchTile(
            icon: Icons.power_settings_new_rounded,
            title: 'Start with Windows',
            subtitle: _startupActive ? 'Registered for this user' : 'Not registered',
            value: s.launchAtStartup,
            onChanged: (v) async {
              await c.updateSettings((x) => x.copyWith(launchAtStartup: v), reschedule: false);
              await Future<void>.delayed(const Duration(milliseconds: 300));
              _refresh();
            },
          ),
          SwitchTile(
            icon: Icons.minimize_rounded,
            title: 'Start minimised to tray',
            subtitle: 'Runs quietly in the notification area',
            value: s.startMinimized,
            onChanged: (v) => c.updateSettings((x) => x.copyWith(startMinimized: v), reschedule: false),
          ),
          SwitchTile(
            icon: Icons.close_fullscreen_rounded,
            title: 'Close button hides to tray',
            subtitle: 'Keep alarms working after closing the window. Quit from the tray menu.',
            value: s.closeToTray,
            onChanged: (v) => c.updateSettings((x) => x.copyWith(closeToTray: v), reschedule: false),
          ),
        ]),
        SettingsGroup(title: 'Alarm pop-up', children: [
          SwitchTile(
            icon: Icons.picture_in_picture_alt_outlined,
            title: 'Show on top of other windows',
            subtitle: 'The alarm message stays above everything until dismissed',
            value: s.popupOnTop,
            onChanged: (v) => c.updateSettings((x) => x.copyWith(popupOnTop: v), reschedule: false),
          ),
          SettingTile(icon: Icons.play_circle_outline_rounded, title: 'Test alarm now', onTap: () => c.testAlarm(AlertKey.fajr)),
        ]),
        const SizedBox(height: 12),
        Text(
          'Alarms on Windows need Salat Tracker running (it can sit in the system tray). '
          'Notifications appear in the Windows notification centre; full alarms ring and pop up with your custom message.',
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
        ),
      ],
    );
  }
}
