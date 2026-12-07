import 'dart:io';

import 'package:flutter/material.dart';

import '../../../data/models.dart';
import '../../widgets/common.dart';
import '../about_screen.dart';
import 'alerts_settings.dart';
import 'appearance_settings.dart';
import 'backup_settings.dart';
import 'calculation_settings.dart';
import 'jumuah_settings.dart';
import 'location_settings.dart';
import 'system_settings.dart';
import 'updates_settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    void go(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    final enabledAlerts =
        AlertKey.values.where((k) => s.alert(k).enabled && (k != AlertKey.jumuah || s.jumuahOwnAlert)).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, scrollBottomPadding(context)),
        children: [
          SettingsGroup(title: 'General', children: [
            SettingTile(
              icon: Icons.palette_outlined,
              title: 'Appearance',
              subtitle: '${s.themeMode.name[0].toUpperCase()}${s.themeMode.name.substring(1)} · ${s.palette.label} · ${s.use24h ? '24-hour' : '12-hour'}',
              onTap: () => go(const AppearanceSettingsPage()),
            ),
            SettingTile(
              icon: Icons.location_on_outlined,
              title: 'Location',
              subtitle: s.location?.display ?? 'Not set',
              onTap: () => go(const LocationSettingsPage()),
            ),
          ]),
          SettingsGroup(title: 'Prayer times', children: [
            SettingTile(
              icon: Icons.calculate_outlined,
              title: 'Calculation & madhab',
              subtitle: '${s.madhab.label} · ${s.method.name}',
              onTap: () => go(const CalculationSettingsPage()),
            ),
            SettingTile(
              icon: Icons.tune_rounded,
              title: 'Manual adjustments',
              subtitle: s.adjustments.values.any((v) => v != 0) ? 'Custom minute offsets active' : 'No offsets',
              onTap: () => go(const AdjustmentsPage()),
            ),
            SettingTile(
              icon: Icons.do_not_disturb_on_outlined,
              title: 'Prohibited times',
              subtitle: 'Sunrise ${s.forbiddenSunrise} · Zawal ${s.forbiddenZawal} · Sunset ${s.forbiddenSunset} min',
              onTap: () => go(const ProhibitedSettingsPage()),
            ),
            SettingTile(
              icon: Icons.groups_outlined,
              title: "Jumu'ah (Friday)",
              subtitle: s.jumuahOwnAlert ? 'Own mosque choice & alarm' : 'Mosque choice · uses the Dhuhr alarm',
              onTap: () => go(const JumuahSettingsPage()),
            ),
            SettingTile(
              icon: Icons.calendar_today_outlined,
              title: 'Hijri date',
              subtitle: s.hijriAdjust == 0 ? 'No adjustment' : '${s.hijriAdjust > 0 ? '+' : ''}${s.hijriAdjust} day(s)',
              onTap: () => go(const HijriSettingsPage()),
            ),
          ]),
          SettingsGroup(title: 'Alerts', children: [
            SettingTile(
              icon: Icons.notifications_active_outlined,
              title: 'Alarms & notifications',
              subtitle: '$enabledAlerts active · custom sounds & messages',
              onTap: () => go(const AlertsSettingsPage()),
            ),
            SettingTile(
              icon: Platform.isWindows ? Icons.desktop_windows_outlined : Icons.battery_charging_full_rounded,
              title: Platform.isWindows ? 'Windows integration' : 'Background & battery',
              subtitle: Platform.isWindows ? 'Start with Windows, tray, alarm pop-up' : 'Keep alarms reliable, permissions',
              onTap: () => go(const SystemSettingsPage()),
            ),
          ]),
          SettingsGroup(title: 'Tracker', children: [
            SwitchTile(
              icon: Icons.fact_check_outlined,
              title: 'Ask "Did you pray?"',
              subtitle: 'A quick prompt on Today, 20 minutes after each prayer begins',
              value: s.askAfterPrayer,
              onChanged: (v) => c.updateSettings((x) => x.copyWith(askAfterPrayer: v), reschedule: false),
            ),
            SwitchTile(
              icon: Icons.add_task_rounded,
              title: 'Track extra good deeds',
              subtitle: 'Witr, Tahajjud, Duha, Sunnah, Quran, fasting',
              value: s.trackExtras,
              onChanged: (v) => c.updateSettings((x) => x.copyWith(trackExtras: v), reschedule: false),
            ),
          ]),
          SettingsGroup(title: 'Data', children: [
            SettingTile(
              icon: Icons.import_export_rounded,
              title: 'Backup & restore',
              subtitle: 'Export or restore a local backup',
              onTap: () => go(const BackupSettingsPage()),
            ),
          ]),
          SettingsGroup(title: 'App', children: [
            if (Platform.isAndroid || Platform.isWindows)
              SettingTile(
                icon: Icons.system_update_outlined,
                title: 'App updates',
                subtitle: 'Check and download from GitHub',
                onTap: () => go(const UpdatesSettingsPage()),
              ),
            SettingTile(
              icon: Icons.info_outline_rounded,
              title: 'About & guide',
              subtitle: 'Madhab differences, sources, version',
              onTap: () => go(const AboutScreen()),
            ),
          ]),
        ],
      ),
    );
  }
}
