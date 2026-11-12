import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/prayer_models.dart';
import '../../../data/models.dart';
import '../../../services/platform_bridge.dart';
import '../../widgets/common.dart';

class AlertsSettingsPage extends StatelessWidget {
  const AlertsSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = c.settings;
    final cs = Theme.of(context).colorScheme;
    final upcoming = c.upcomingEvents.take(6).toList();

    String summary(AlertKey k) {
      final a = s.alert(k);
      if (!a.enabled) return 'Off';
      final parts = [a.style.label, a.sound == AlertSound.custom ? 'Custom sound' : a.sound.label];
      if (a.preMinutes > 0) parts.add('${a.preMinutes} min before');
      if (k.isPrayer && c.mosques.isNotEmpty) {
        if (a.atIqamah) {
          parts.add(a.iqamahReminder > 0 ? '${a.iqamahReminder} min before iqamah' : 'at iqamah');
        } else if (a.iqamahReminder > 0) {
          parts.add('+ ${a.iqamahReminder} min before iqamah');
        }
      }
      return parts.join(' · ');
    }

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
          ]),
          SettingsGroup(title: 'Extra reminders', children: [
            for (final k in [AlertKey.sunrise, AlertKey.suhoor, AlertKey.tahajjud, AlertKey.duha, AlertKey.forbidden, AlertKey.friday])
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
              title: 'Sehri reminder only in Ramadan',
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
            title: const Text('Audio file (e.g. your favourite adhan MP3)'),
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

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final k = widget.alertKey;
    final a = c.settings.alert(k);
    final h24 = c.settings.use24h;
    String fmt(DateTime t) => TimeFmt.hm(c.tzh.local(t), h24: h24);
    final day = c.today;
    final prayer = k.isPrayer ? k.prayer : null;
    // The mosque planned for this prayer today (per-prayer / per-day choices
    // included), which is what the iqamah options below refer to.
    final jamaah = day == null || prayer == null ? null : c.jamaahFor(day, prayer);
    final hasMosque = c.mosques.isNotEmpty;
    final times = day == null || prayer == null ? null : c.alertTimesFor(day, prayer);
    final earlyAt = times?.early;
    final preLabel = switch (k) {
      AlertKey.sunrise => 'Warn before sunrise',
      AlertKey.suhoor => 'Remind before Sehri ends',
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
            SettingsGroup(title: 'Timing', children: [
              if (supportsPre)
                SettingTile(
                  icon: Icons.timer_outlined,
                  title: preLabel,
                  subtitle: a.preMinutes == 0 ? 'Off' : (earlyAt != null ? 'Today at ${fmt(earlyAt)}' : null),
                  trailing: Stepper2(
                    value: a.preMinutes,
                    min: 0,
                    max: k == AlertKey.friday ? 240 : 120,
                    signed: false,
                    onChanged: (v) => _set(a.copyWith(preMinutes: v)),
                  ),
                ),
              if (k.isPrayer) ...[
                SwitchTile(
                  icon: Icons.groups_rounded,
                  title: 'Ring at iqamah instead of adhan',
                  subtitle: !hasMosque
                      ? 'Add a mosque first'
                      : jamaah == null
                          ? 'No mosque is chosen for ${k.prayer!.label} today'
                          : 'Today: iqamah ${fmt(jamaah.at)} · ${jamaah.place}',
                  value: a.atIqamah && hasMosque,
                  onChanged: hasMosque ? (v) => _set(a.copyWith(atIqamah: v)) : (_) {},
                ),
                if (hasMosque)
                  SettingTile(
                    icon: Icons.directions_walk_rounded,
                    title: 'Remind before iqamah',
                    subtitle: a.iqamahReminder == 0
                        ? 'Off — time to walk to the mosque'
                        : a.atIqamah
                            ? 'Rings this early instead of at iqamah'
                            : 'Extra notification before iqamah',
                    trailing: Stepper2(
                      value: a.iqamahReminder,
                      min: 0,
                      max: 120,
                      signed: false,
                      onChanged: (v) => _set(a.copyWith(iqamahReminder: v)),
                    ),
                  ),
              ],
            ]),
            if (times != null) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  [
                    'Today this rings at ${fmt(times.main)}',
                    if (times.early != null) 'reminder at ${fmt(times.early!)}',
                    if (times.beforeIqamah != null) 'iqamah reminder at ${fmt(times.beforeIqamah!)}',
                  ].join(' · '),
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                ),
              ),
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
          if (k.prayer != null && c.today != null) ...[
            const SizedBox(height: 8),
            Text('${k.prayer!.label} today: ${fmt(c.today![k.prayer!])}', style: TextStyle(color: cs.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }
}
