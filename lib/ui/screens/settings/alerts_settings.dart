import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/prayer_models.dart';
import '../../../data/models.dart';
import '../../../services/alarm_planner.dart';
import '../../../services/platform_bridge.dart';
import '../../widgets/common.dart';
import '../../widgets/mosque_choice.dart';
import '../mosques_screen.dart';
import 'jumuah_settings.dart';

/// One-line summary of an alert's settings ("Full alarm · Dawn melody · azan").
String alertSummary(AppSettings s, AlertKey k) {
  final a = s.alert(k);
  if (!a.enabled) return 'Off';
  final parts = [a.style.label, a.sound == AlertSound.custom ? 'Custom sound' : a.sound.label];
  if (k.isPrayer) {
    final when = [
      if (a.preMinutes > 0) '${a.preMinutes} min before azan',
      if (a.atAdhan) 'azan',
      if (a.atIqamah) 'jamat',
      if (a.iqamahReminder > 0) '${a.iqamahReminder} min before jamat',
      if (a.customMinutes != null) minutesToHm(a.customMinutes!, h24: s.use24h),
    ];
    parts.add(when.isEmpty ? 'no time chosen' : when.join(', '));
  } else if (a.preMinutes > 0) {
    parts.add('${a.preMinutes} min before');
  }
  return parts.join(' · ');
}

class AlertsSettingsPage extends StatelessWidget {
  const AlertsSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final cs = Theme.of(context).colorScheme;
    final upcoming = c.upcomingEvents.take(6).toList();
    String summary(AlertKey k) => alertSummary(s, k);

    return Scaffold(
      appBar: AppBar(title: const Text('Alarms & notifications')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          SettingsGroup(title: 'Prayers', children: [
            for (final k in [AlertKey.fajr, AlertKey.dhuhr, AlertKey.asr, AlertKey.maghrib, AlertKey.isha])
              SettingTile(
                icon: k.icon,
                title: k.label,
                subtitle: summary(k),
                iconColor: s.alert(k).enabled ? null : cs.outline,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AlertDetailPage(alertKey: k))),
              ),
            SettingTile(
              icon: AlertKey.jumuah.icon,
              title: "Jumu'ah (Friday)",
              subtitle: s.jumuahOwnAlert ? alertSummary(s, AlertKey.jumuah) : 'Uses the Dhuhr alarm · tap to set its own',
              iconColor: (s.jumuahOwnAlert ? s.alert(AlertKey.jumuah) : s.alert(AlertKey.dhuhr)).enabled ? null : cs.outline,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JumuahSettingsPage())),
            ),
          ]),
          SettingsGroup(title: 'Extra reminders', children: [
            for (final k in [
              AlertKey.sunrise,
              AlertKey.suhoor,
              AlertKey.iftar,
              AlertKey.tahajjud,
              AlertKey.duha,
              AlertKey.forbidden,
              AlertKey.friday,
            ])
              SettingTile(
                icon: k.icon,
                title: k.label,
                subtitle: summary(k),
                iconColor: s.alert(k).enabled ? null : cs.outline,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AlertDetailPage(alertKey: k))),
              ),
          ]),
          SettingsGroup(title: 'Alarm behaviour', children: [
            SettingTile(
              icon: Icons.snooze_rounded,
              title: 'Snooze length',
              subtitle: 'Minutes until a snoozed alarm rings again',
              trailing: Stepper2(value: s.snoozeMinutes, min: 1, max: 30, signed: false,
                  onChanged: (v) => c.updateSettings((x) => x.copyWith(snoozeMinutes: v))),
            ),
            SettingTile(
              icon: Icons.timer_off_outlined,
              title: 'Stop ringing after',
              subtitle: 'An unanswered alarm silences itself',
              trailing: Stepper2(value: s.alarmDuration, min: 1, max: 30, signed: false,
                  onChanged: (v) => c.updateSettings((x) => x.copyWith(alarmDuration: v))),
            ),
            SwitchTile(
              icon: Icons.volume_up_outlined,
              title: 'Gradually increase volume',
              subtitle: 'Full alarms start quietly and reach full volume in about 30 seconds',
              value: s.fadeInAlarm,
              onChanged: (v) => c.updateSettings((x) => x.copyWith(fadeInAlarm: v)),
            ),
            SwitchTile(
              icon: Icons.nights_stay_outlined,
              title: 'Sehri & Iftar reminders only on fasting days',
              subtitle: 'Ramadan and the days marked as fasting in the Sawm tab',
              value: s.suhoorOnlyRamadan,
              onChanged: (v) => c.updateSettings((x) => x.copyWith(suhoorOnlyRamadan: v)),
            ),
            if (Platform.isAndroid) ...[
              SwitchTile(
                icon: Icons.push_pin_outlined,
                title: 'Persistent next-prayer notification',
                subtitle: 'Live countdown in your notification shade',
                value: s.persistentNotification,
                onChanged: (v) => c.updateSettings((x) => x.copyWith(persistentNotification: v)),
              ),
              SwitchTile(
                icon: Icons.alarm_on_rounded,
                title: 'Alarm-clock mode',
                subtitle: 'Most reliable timing, even in deep sleep (shows the alarm icon in the status bar)',
                value: s.alarmClockMode,
                onChanged: (v) => c.updateSettings((x) => x.copyWith(alarmClockMode: v)),
              ),
            ],
          ]),
          if (upcoming.isNotEmpty) ...[
            const SectionHeader('Coming up'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                for (final e in upcoming)
                  ListTile(
                    dense: true,
                    leading: Icon(e.style == AlertStyle.alarm ? Icons.alarm_rounded : Icons.notifications_none_rounded, color: cs.primary),
                    title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Text(
                      '${TimeFmt.dateShort(c.tzh.local(e.at))}\n${TimeFmt.hm(c.tzh.local(e.at), h24: s.use24h)}',
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

/// A reminder that is switched on or off, with its minutes shown while on.
class _MinutesOption extends StatelessWidget {
  const _MinutesOption({
    required this.icon,
    required this.title,
    required this.hint,
    required this.unit,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String title;
  final String hint;

  /// What the minutes count back from, e.g. "before jamat".
  final String unit;

  /// Minutes; 0 means the reminder is off.
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final on = value > 0;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SwitchTile(
        icon: icon,
        title: title,
        subtitle: on ? '$value min $unit' : hint,
        value: on,
        onChanged: (v) => onChanged(v ? 10 : 0),
      ),
      if (on)
        Padding(
          padding: const EdgeInsets.fromLTRB(72, 0, 16, 10),
          child: Row(children: [
            Expanded(
              child: Text('Minutes $unit', style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
            Stepper2(value: value, min: 1, max: 120, signed: false, onChanged: onChanged),
          ]),
        ),
    ]);
  }
}

/// One mosque in the "all my mosques" list.
class _MosqueCheck extends StatelessWidget {
  const _MosqueCheck({required this.name, required this.planned, required this.detail, required this.included, required this.onChanged});
  final String name;
  final bool planned;
  final String? detail;
  final bool included;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final on = planned || included;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 72, right: 12),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w500)),
      subtitle: Text([if (planned) 'Planned mosque', ?detail].join(' · '), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
      trailing: Checkbox(value: on, onChanged: planned ? null : (v) => onChanged(v ?? false)),
      onTap: planned ? null : () => onChanged(!on),
    );
  }
}

class AlertDetailPage extends StatefulWidget {
  const AlertDetailPage({super.key, required this.alertKey});
  final AlertKey alertKey;
  @override
  State<AlertDetailPage> createState() => _AlertDetailPageState();
}

class _AlertDetailPageState extends State<AlertDetailPage> {
  late final TextEditingController _msg;

  @override
  void initState() {
    super.initState();
    _msg = TextEditingController(text: AppScope.read(context).settings.alert(widget.alertKey).message);
  }

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  Future<void> _set(AlertConfig a) => AppScope.read(context).updateSettings((s) => s.withAlert(widget.alertKey, a));

  /// File name of a custom sound. A Windows path may contain a literal '%'
  /// (e.g. "100%.mp3"), which makes [Uri.decodeFull] throw.
  static String _soundName(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    if (name.isEmpty) return 'Not chosen yet';
    try {
      return Uri.decodeFull(name);
    } catch (_) {
      return name;
    }
  }

  Future<void> _pickCustom(AlertConfig a) async {
    if (Platform.isWindows) {
      final p = await WindowsBridge.pickAudioFile();
      if (p != null) await _set(a.copyWith(sound: AlertSound.custom, customSound: p));
      return;
    }
    final choice = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.library_music_outlined),
            title: const Text('System ringtones & alarm tones'),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            leading: const Icon(Icons.audio_file_outlined),
            title: const Text('Audio file (e.g. your favourite azan MP3)'),
            onTap: () => Navigator.pop(ctx, true),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (choice == null) return;
    final r = await AndroidBridge.pickSound(file: choice);
    if (r != null) {
      await _set(a.copyWith(sound: AlertSound.custom, customSound: r.$1));
      if (mounted) toast(context, 'Sound set: ${r.$2}');
    }
  }

  /// Asks for the fixed clock time of the "Custom time" option, starting
  /// from the current one or today's azan.
  Future<void> _pickCustomTime(AlertConfig a, Prayer prayer) async {
    final c = AppScope.read(context);
    var initial = a.customMinutes;
    final day = c.today;
    if (initial == null && day != null) {
      final t = c.tzh.local(day[prayer]);
      initial = t.hour * 60 + t.minute;
    }
    final minutes = await pickTimeOfDay(context, initial ?? 13 * 60, h24: c.settings.use24h);
    if (minutes != null && mounted) await _set(a.copyWith(customMinutes: minutes));
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final k = widget.alertKey;
    final a = c.settings.alert(k);
    final h24 = c.settings.use24h;
    String fmt(DateTime t) => TimeFmt.hm(c.tzh.local(t), h24: h24);
    final isJumuah = k == AlertKey.jumuah;
    // Jumu'ah settings preview the coming Friday; the others today.
    final day = isJumuah ? c.dayFor(c.nextFriday) : c.today;
    final dayName = day == null || !isJumuah ? 'Today' : TimeFmt.dateShort(day.date);
    final prayer = k.isPrayer ? k.prayer : null;
    // The mosque planned for this prayer that day (per-prayer / per-day
    // choices included), which is what the jamat options below refer to.
    final jamaah = day == null || prayer == null ? null : c.jamaahFor(day, prayer);
    final azanAt = day == null || prayer == null ? null : (jamaah?.azan ?? day[prayer]);
    // Names the mosque when its own azan differs from the prayer time.
    final azanPlace = jamaah != null && jamaah.mosque != null && day != null && prayer != null && jamaah.azan != day[prayer]
        ? ' · ${jamaah.place}'
        : '';
    final hasMosque = c.mosques.isNotEmpty;
    // Fridays use these settings only when Jumu'ah has its own alarm.
    final applies = !isJumuah || c.settings.jumuahOwnAlert;
    final alerts = day == null || prayer == null || !applies ? const <PrayerAlert>[] : c.alertsFor(day, prayer);
    final nothingChosen = !a.atAdhan && !a.atIqamah && a.iqamahReminder == 0 && a.preMinutes == 0 && a.customMinutes == null;
    final today = c.tzh.today();
    final choiceDate = isJumuah && day != null ? day.date : today;
    final todayChoice = prayer == null ? null : c.settings.dayMosques[TimeFmt.key(choiceDate)]?[prayer];
    final iqamahHint = !hasMosque
        ? 'Add a mosque first'
        : jamaah == null
            ? 'No mosque is planned for this prayer ${isJumuah ? 'on Friday' : 'today'}'
            : '$dayName ${fmt(jamaah.at)} · ${jamaah.place}';
    final preLabel = switch (k) {
      AlertKey.sunrise => 'Warn before sunrise',
      AlertKey.suhoor => 'Remind before Sehri ends',
      AlertKey.iftar => 'Remind before Iftar (preparation)',
      AlertKey.friday => "Remind before Jumu'ah",
      AlertKey.duha => 'Delay after Ishraq',
      _ => 'Reminder before',
    };
    final supportsPre = k != AlertKey.tahajjud && k != AlertKey.forbidden;

    return Scaffold(
      appBar: AppBar(title: Text(k.label)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          if (isJumuah) ...[
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              color: applies ? null : cs.errorContainer.withValues(alpha: 0.35),
              child: SwitchTile(
                icon: Icons.groups_rounded,
                title: 'Use these settings on Fridays',
                subtitle: applies ? "Fridays ring with the Jumu'ah alarm below" : 'Off: Fridays use the Dhuhr alarm',
                value: c.settings.jumuahOwnAlert,
                onChanged: (v) => c.updateSettings((s) => s.copyWith(jumuahOwnAlert: v)),
              ),
            ),
          ],
          const SectionHeader('Alert style'),
          SegmentedButton<AlertStyle>(
            segments: [for (final st in AlertStyle.values) ButtonSegment(value: st, icon: Icon(st.icon), label: Text(st.label))],
            selected: {a.style},
            onSelectionChanged: (v) => _set(a.copyWith(style: v.first)),
          ),
          const SizedBox(height: 8),
          Text(
            switch (a.style) {
              AlertStyle.off => 'No alert for this time.',
              AlertStyle.notification => 'A notification with sound. ${Platform.isWindows ? 'Shown as a Windows notification.' : ''}',
              AlertStyle.alarm => Platform.isWindows
                  ? 'Rings until stopped and brings Salat Tracker to the front of the screen with your message.'
                  : 'Rings like an alarm clock, shows a full-screen alarm even on the lock screen.',
            },
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
          ),
          if (a.enabled) ...[
            SettingsGroup(title: 'Sound', children: [
              SettingTile(
                icon: Icons.music_note_rounded,
                title: a.sound == AlertSound.custom ? 'Custom sound' : a.sound.label,
                subtitle: a.sound == AlertSound.custom ? _soundName(a.customSound) : null,
                onTap: () async {
                  final snd = await pickOption<AlertSound>(
                    context,
                    title: 'Sound',
                    options: AlertSound.values,
                    selected: a.sound,
                    label: (x) => x.label,
                  );
                  if (snd == null) return;
                  if (snd == AlertSound.custom) {
                    await _pickCustom(a);
                  } else {
                    await _set(a.copyWith(sound: snd));
                  }
                },
              ),
              if (Platform.isAndroid)
                SwitchTile(
                  icon: Icons.vibration_rounded,
                  title: 'Vibrate',
                  value: a.vibrate,
                  onChanged: (v) => _set(a.copyWith(vibrate: v)),
                ),
              SettingTile(
                icon: Icons.play_circle_outline_rounded,
                title: 'Test this alert',
                subtitle: 'Plays now with the current settings',
                onTap: () => c.testAlarm(k),
              ),
            ]),
            if (prayer == null && supportsPre)
              SettingsGroup(title: 'Timing', children: [
                SettingTile(
                  icon: Icons.timer_outlined,
                  title: preLabel,
                  subtitle: a.preMinutes == 0 ? 'Off' : null,
                  trailing: Stepper2(
                    value: a.preMinutes,
                    min: 0,
                    max: k == AlertKey.friday ? 240 : 120,
                    signed: false,
                    onChanged: (v) => _set(a.copyWith(preMinutes: v)),
                  ),
                ),
              ]),
            if (prayer != null) ...[
              // Any combination of these can be on; each one is its own alert.
              SettingsGroup(title: 'When to ring', children: [
                SwitchTile(
                  icon: Icons.campaign_outlined,
                  title: 'At azan',
                  subtitle: azanAt == null
                      ? "The mosque's azan, or the prayer time"
                      : '$dayName ${fmt(azanAt)}$azanPlace',
                  value: a.atAdhan,
                  onChanged: (v) => _set(a.copyWith(atAdhan: v)),
                ),
                SwitchTile(
                  icon: Icons.groups_rounded,
                  title: 'At jamat',
                  subtitle: iqamahHint,
                  value: a.atIqamah && hasMosque,
                  onChanged: hasMosque ? (v) => _set(a.copyWith(atIqamah: v)) : (_) {},
                ),
                _MinutesOption(
                  icon: Icons.directions_walk_rounded,
                  title: 'Reminder before jamat',
                  hint: hasMosque ? 'Time to get to the mosque' : 'Add a mosque first',
                  unit: 'before jamat',
                  value: hasMosque ? a.iqamahReminder : 0,
                  onChanged: hasMosque ? (v) => _set(a.copyWith(iqamahReminder: v)) : (_) {},
                ),
                _MinutesOption(
                  icon: Icons.timer_outlined,
                  title: 'Reminder before azan',
                  hint: 'A heads-up before the azan',
                  unit: 'before azan',
                  value: a.preMinutes,
                  onChanged: (v) => _set(a.copyWith(preMinutes: v)),
                ),
                SwitchTile(
                  icon: Icons.schedule_rounded,
                  title: 'Custom time',
                  subtitle: a.customMinutes == null
                      ? 'Ring at a time you choose'
                      : 'Every day at ${minutesToHm(a.customMinutes!, h24: h24)}',
                  value: a.customMinutes != null,
                  onChanged: (v) => v ? _pickCustomTime(a, prayer) : _set(a.copyWith(clearCustomTime: true)),
                ),
                if (a.customMinutes != null)
                  SettingTile(
                    icon: Icons.edit_calendar_outlined,
                    title: 'Change the custom time',
                    trailing: OutlinedButton(
                      onPressed: () => _pickCustomTime(a, prayer),
                      child: Text(minutesToHm(a.customMinutes!, h24: h24)),
                    ),
                  ),
              ]),
              if (nothingChosen)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                  child: Text('No time is chosen, so this alert will not ring. Turn on at least one option above.',
                      style: TextStyle(color: cs.error, fontSize: 12.5)),
                ),
              if (day != null && alerts.isNotEmpty) ...[
                SectionHeader(isJumuah ? 'Alerts on ${TimeFmt.dateShort(day.date)}' : "Today's alerts"),
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(children: [
                    for (final x in alerts)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          x.full && a.style == AlertStyle.alarm ? Icons.alarm_rounded : Icons.notifications_none_rounded,
                          color: cs.primary,
                        ),
                        title: Text(x.label),
                        trailing: Text(fmt(x.at),
                            style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                      ),
                  ]),
                ),
              ],
              SettingsGroup(title: 'Mosque', children: [
                if (!hasMosque)
                  SettingTile(
                    icon: Icons.add_business_outlined,
                    title: 'Add a mosque',
                    subtitle: 'Needed for the jamat options',
                    onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const MosqueEditor())),
                  )
                else if (isJumuah) ...[
                  SettingTile(
                    icon: Icons.mosque_outlined,
                    title: "Jumu'ah mosque",
                    subtitle: jumuahMosqueLabel(c),
                    onTap: () => showJumuahChoiceSheet(context),
                  ),
                  if (day != null)
                    SettingTile(
                      icon: Icons.today_rounded,
                      title: '${TimeFmt.dateShort(day.date)} only',
                      subtitle: todayChoice == null ? 'As usual' : mosqueChoiceLabel(c, todayChoice),
                      onTap: () => showMosqueChoiceSheet(context, prayer: prayer, date: day.date),
                    ),
                ] else ...[
                  SettingTile(
                    icon: Icons.mosque_outlined,
                    title: 'Mosque for ${prayer.label}',
                    subtitle: usualMosqueLabel(c, prayer),
                    onTap: () => showMosqueChoiceSheet(context, prayer: prayer),
                  ),
                  SettingTile(
                    icon: Icons.today_rounded,
                    title: 'Today only',
                    subtitle: todayChoice == null ? 'As usual' : mosqueChoiceLabel(c, todayChoice),
                    onTap: () => showMosqueChoiceSheet(context, prayer: prayer, date: today),
                  ),
                ],
              ]),
              SettingsGroup(title: 'Advanced', children: [
                if (c.mosques.length > 1) ...[
                  SwitchTile(
                    icon: Icons.hub_outlined,
                    title: 'Alert for all my mosques',
                    subtitle: 'The jamat options above also apply to your other mosques. Alerts at the same '
                        'minute are combined, and the other mosques arrive as notifications.',
                    value: a.allMosques,
                    onChanged: (v) => _set(a.copyWith(allMosques: v)),
                  ),
                  if (a.allMosques)
                    for (final m in c.mosques)
                      _MosqueCheck(
                        name: m.name,
                        // The planned mosque always alerts; the others can be left out.
                        planned: jamaah?.mosque?.id == m.id,
                        detail: day == null ? null : 'Jamat ${fmt(c.iqamahFor(day, prayer, m)!)}',
                        included: !a.skipMosques.contains(m.id),
                        onChanged: (v) => _set(a.copyWith(
                          skipMosques: v ? (a.skipMosques.where((id) => id != m.id).toList()) : [...a.skipMosques, m.id],
                        )),
                      ),
                ],
                SwitchTile(
                  icon: Icons.notifications_active_outlined,
                  title: 'Reminders use the alert style',
                  subtitle: 'Off: a reminder is a notification whenever a ring time is also chosen',
                  value: a.fullReminders,
                  onChanged: (v) => _set(a.copyWith(fullReminders: v)),
                ),
              ]),
            ],
            const SectionHeader('Custom message'),
            TextField(
              controller: _msg,
              maxLines: 3,
              maxLength: 200,
              decoration: const InputDecoration(hintText: 'Shown in the notification / alarm screen (leave empty for default)'),
              onChanged: (v) => _set(a.copyWith(message: v)),
            ),
          ],
          if (k.prayer != null && day != null) ...[
            const SizedBox(height: 8),
            Text('${k.prayer!.labelOn(day.date)} begins ${isJumuah ? 'on ${TimeFmt.dateShort(day.date)}' : 'today'} at ${fmt(day[k.prayer!])}',
                style: TextStyle(color: cs.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }
}
