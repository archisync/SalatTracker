import 'package:flutter/material.dart';

import '../../../core/prayer_models.dart';
import '../../../data/models.dart';
import '../../../services/alarm_planner.dart';
import '../../widgets/common.dart';
import '../../widgets/mosque_choice.dart';
import '../mosques_screen.dart';
import 'alerts_settings.dart';

/// Everything about Friday's Jumu'ah in one place: where it is prayed (a
/// mosque or a custom jamat time), its azan / jamat times and its alarm.
class JumuahSettingsPage extends StatelessWidget {
  const JumuahSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final cs = Theme.of(context).colorScheme;
    final h24 = s.use24h;
    String f(DateTime t) => TimeFmt.hm(c.tzh.local(t), h24: h24);
    void go(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

    final friday = c.dayFor(c.nextFriday);
    final jamaah = friday == null ? null : c.jamaahFor(friday, Prayer.dhuhr);
    final alerts = friday == null ? const <PrayerAlert>[] : c.alertsFor(friday, Prayer.dhuhr);
    final mosque = jamaah?.mosque;
    final alertKey = s.jumuahOwnAlert ? AlertKey.jumuah : AlertKey.dhuhr;

    return Scaffold(
      appBar: AppBar(title: const Text("Jumu'ah (Friday)")),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          if (friday != null)
            AppCard(
              child: Row(children: [
                Icon(Icons.groups_rounded, color: cs.primary, size: 32),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text("Next Jumu'ah · ${TimeFmt.dateShort(friday.date)}", style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      jamaah == null
                          ? 'Azan ${f(friday[Prayer.dhuhr])} · no mosque planned'
                          : 'Jamat ${f(jamaah.at)} · azan ${f(jamaah.azan)} · ${jamaah.place}',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                    if (alerts.isNotEmpty)
                      Text('Alarm – ${alerts.map((a) => f(a.at)).join(', ')}', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
                  ]),
                ),
              ]),
            ),
          SettingsGroup(title: "Where you pray Jumu'ah", children: [
            SettingTile(
              icon: Icons.mosque_outlined,
              title: "Jumu'ah mosque",
              subtitle: jumuahMosqueLabel(c),
              onTap: () => showJumuahChoiceSheet(context),
            ),
            if (mosque != null)
              SettingTile(
                icon: Icons.edit_calendar_outlined,
                title: "${mosque.name}'s Jumu'ah times",
                subtitle: [
                  mosque.jumuahAzan == null ? 'Azan as Dhuhr' : 'Azan ${minutesToHm(mosque.jumuahAzan!, h24: h24)}',
                  mosque.jumuah.isEmpty
                      ? 'jamat as Dhuhr'
                      : 'jamat ${mosque.jumuah.map((m) => minutesToHm(m, h24: h24)).join(', ')}',
                ].join(' · '),
                onTap: () => go(MosqueEditor(mosque: mosque)),
              )
            else if (c.mosques.isEmpty)
              SettingTile(
                icon: Icons.add_business_outlined,
                title: 'Add a mosque',
                subtitle: "Save its Jumu'ah azan and jamat times",
                onTap: () => go(const MosqueEditor()),
              ),
          ]),
          SettingsGroup(title: 'Alarm', children: [
            SwitchTile(
              icon: Icons.tune_rounded,
              title: "Separate Jumu'ah alarm",
              subtitle: s.jumuahOwnAlert
                  ? 'Fridays ring with their own settings (azan, jamat, reminders, sound)'
                  : 'Off: Fridays use the Dhuhr alarm',
              value: s.jumuahOwnAlert,
              onChanged: (v) => c.updateSettings((x) => x.copyWith(jumuahOwnAlert: v)),
            ),
            SettingTile(
              icon: s.alert(alertKey).style.icon,
              title: s.jumuahOwnAlert ? "Jumu'ah alarm" : 'Dhuhr alarm (used on Fridays)',
              subtitle: alertSummary(s, alertKey),
              onTap: () => go(AlertDetailPage(alertKey: alertKey)),
            ),
            SettingTile(
              icon: AlertKey.friday.icon,
              title: AlertKey.friday.label,
              subtitle: alertSummary(s, AlertKey.friday),
              onTap: () => go(const AlertDetailPage(alertKey: AlertKey.friday)),
            ),
          ]),
          const SizedBox(height: 12),
          Text(
            "On Fridays the Dhuhr row becomes Jumu'ah: the Today screen, the alarms and the Friday reminder use the "
            "Jumu'ah mosque chosen here (or a choice made for one particular Friday), its Jumu'ah azan and the starred "
            'jamat time.',
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}
