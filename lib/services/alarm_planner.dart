import 'package:timezone/timezone.dart' as tz;

import '../core/prayer_models.dart';
import '../data/models.dart';

class AlarmEvent {
  final int id;
  final DateTime at; // UTC
  final AlertKey key;
  final String title;
  final String body;
  final AlertStyle style;
  final AlertSound sound;
  final String customSound;
  final bool vibrate;
  final String heading; // big label on the alarm screen, e.g. "Fajr"
  final String timeLabel;

  const AlarmEvent({
    required this.id,
    required this.at,
    required this.key,
    required this.title,
    required this.body,
    required this.style,
    required this.sound,
    required this.customSound,
    required this.vibrate,
    required this.heading,
    required this.timeLabel,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'at': at.millisecondsSinceEpoch,
        'key': key.name,
        'title': title,
        'body': body,
        'style': style.name,
        'sound': sound.name,
        'custom': customSound,
        'vibrate': vibrate,
        'heading': heading,
        'time': timeLabel,
      };
}

class IqamahCalc {
  /// Iqamah (congregation) time at [mosque] for prayer [p] on [day].
  static DateTime? time(Mosque? mosque, PrayerDay day, Prayer p, TimeZoneHelper tzh) {
    if (mosque == null || !p.isFard) return null;
    final adhan = day[p];
    // Build the wall-clock time directly (not midnight + minutes) so it stays
    // correct on days when the clocks change.
    DateTime atLocal(int minutes) =>
        tz.TZDateTime(tzh.location, day.date.year, day.date.month, day.date.day, (minutes ~/ 60) % 24, minutes % 60).toUtc();
    if (p == Prayer.dhuhr && day.isFriday && mosque.jumuah.isNotEmpty) {
      final t = atLocal(mosque.jumuah.first);
      return t.isBefore(adhan) ? adhan : t;
    }
    final r = mosque.rule(p);
    if (r.mode == IqamahMode.fixed) {
      final t = atLocal(r.fixedMinutes);
      return t.isBefore(adhan) ? adhan : t;
    }
    return adhan.add(Duration(minutes: r.offsetMinutes));
  }
}

class AlarmPlanner {
  static const _defaultMessages = {
    AlertKey.fajr: 'Prayer is better than sleep. As-salatu khayrun min an-nawm.',
    AlertKey.dhuhr: 'Come to prayer, come to success.',
    AlertKey.asr: 'Guard the middle prayer — do not let Asr slip away.',
    AlertKey.maghrib: 'The sun has set. Hasten to Maghrib.',
    AlertKey.isha: 'End your day with Isha and Witr.',
  };

  static List<AlarmEvent> plan({
    required List<PrayerDay> days,
    required AppSettings s,
    required Mosque? mosque,
    required TimeZoneHelper tzh,
    required String place,
    DateTime? nowUtc,
  }) {
    final now = nowUtc ?? DateTime.now().toUtc();
    final out = <AlarmEvent>[];
    String fmt(DateTime utc) => TimeFmt.hm(tzh.local(utc), h24: s.use24h);

    for (var di = 0; di < days.length; di++) {
      final day = days[di];
      var slot = 0;
      void add(AlertKey key, DateTime at, String title, String body, AlertConfig c,
          {required String heading, bool forceNotification = false}) {
        slot++;
        if (!at.isAfter(now)) return;
        out.add(AlarmEvent(
          id: 100000 + di * 40 + slot,
          at: at,
          key: key,
          title: title,
          body: body,
          style: forceNotification ? AlertStyle.notification : c.style,
          sound: forceNotification && c.style == AlertStyle.alarm ? AlertSound.chime : c.sound,
          customSound: c.customSound,
          vibrate: c.vibrate,
          heading: heading,
          timeLabel: fmt(at),
        ));
      }

      // Five daily prayers.
      for (final key in [AlertKey.fajr, AlertKey.dhuhr, AlertKey.asr, AlertKey.maghrib, AlertKey.isha]) {
        final c = s.alert(key);
        final p = key.prayer!;
        final name = p.labelOn(day.date);
        final adhan = day[p];
        final iqamah = IqamahCalc.time(mosque, day, p, tzh);
        if (!c.enabled) {
          slot += 3;
          continue;
        }
        final useIqamah = c.atIqamah && iqamah != null;
        final mainAt = useIqamah ? iqamah : adhan;
        if (c.preMinutes > 0) {
          add(key, mainAt.subtract(Duration(minutes: c.preMinutes)), '$name in ${c.preMinutes} minutes',
              '${useIqamah ? 'Iqamah at ${mosque!.name}' : '$name begins'} at ${fmt(mainAt)}', c,
              heading: name, forceNotification: true);
        } else {
          slot++;
        }
        if (iqamah != null && c.iqamahReminder > 0 && !useIqamah) {
          add(key, iqamah.subtract(Duration(minutes: c.iqamahReminder)), 'Iqamah in ${c.iqamahReminder} min · ${mosque!.name}',
              '$name jama\'ah at ${fmt(iqamah)}', c,
              heading: name, forceNotification: true);
        } else {
          slot++;
        }
        final msg = c.message.trim().isNotEmpty ? c.message.trim() : (_defaultMessages[key] ?? '');
        add(
          key,
          mainAt,
          useIqamah ? 'Iqamah · $name at ${mosque!.name}' : "It's time for $name",
          '${fmt(mainAt)} · $place\n$msg',
          c,
          heading: name,
        );
      }

      // Sunrise: end of Fajr.
      {
        final c = s.alert(AlertKey.sunrise);
        final sunrise = day[Prayer.sunrise];
        if (c.enabled) {
          if (c.preMinutes > 0) {
            add(AlertKey.sunrise, sunrise.subtract(Duration(minutes: c.preMinutes)), 'Fajr ends in ${c.preMinutes} minutes',
                c.message.isNotEmpty ? c.message : 'Sunrise at ${fmt(sunrise)} — pray Fajr now if you haven\'t yet.', c,
                heading: 'Fajr ending');
          } else {
            add(AlertKey.sunrise, sunrise, 'Sunrise · Fajr time has ended',
                c.message.isNotEmpty ? c.message : 'Prayer is prohibited until ${fmt(day.ishraq)}. Ishraq begins after.', c,
                heading: 'Sunrise');
          }
        } else {
          slot++;
        }
      }

      // Tahajjud (start of the last third of the night that *follows* this day).
      {
        final c = s.alert(AlertKey.tahajjud);
        if (c.enabled) {
          add(AlertKey.tahajjud, day.lastThird, 'Last third of the night',
              c.message.isNotEmpty ? c.message : 'The best time for Tahajjud and du\'a. Our Lord descends to the lowest heaven.', c,
              heading: 'Tahajjud');
        } else {
          slot++;
        }
      }

      // Ishraq / Duha.
      {
        final c = s.alert(AlertKey.duha);
        if (c.enabled) {
          add(AlertKey.duha, day.ishraq.add(Duration(minutes: c.preMinutes)), 'Ishraq / Duha time',
              c.message.isNotEmpty ? c.message : 'Duha may be prayed until ${fmt(day.duhaEnd)}.', c,
              heading: 'Duha');
        } else {
          slot++;
        }
      }

      // Suhoor.
      {
        final c = s.alert(AlertKey.suhoor);
        final ramadanOk = !s.suhoorOnlyRamadan || day.hijri.isRamadan;
        if (c.enabled && ramadanOk) {
          if (c.preMinutes > 0) {
            add(AlertKey.suhoor, day.imsak.subtract(Duration(minutes: c.preMinutes)), 'Suhoor time',
                c.message.isNotEmpty ? c.message : '${c.preMinutes} minutes left until Imsak at ${fmt(day.imsak)}.', c,
                heading: 'Suhoor');
          } else {
            slot++;
          }
          add(AlertKey.suhoor, day.imsak, 'Imsak · stop eating', 'Fajr begins at ${fmt(day[Prayer.fajr])}.', c,
              heading: 'Imsak', forceNotification: true);
        } else {
          slot += 2;
        }
      }

      // Prohibited windows.
      {
        final c = s.alert(AlertKey.forbidden);
        for (final w in day.forbidden) {
          if (c.enabled) {
            add(AlertKey.forbidden, w.start, 'Prohibited time · ${w.title}', 'Avoid starting a prayer until ${fmt(w.end)}.', c,
                heading: 'Prohibited', forceNotification: true);
          } else {
            slot++;
          }
        }
      }

      // Friday reminder.
      {
        final c = s.alert(AlertKey.friday);
        if (c.enabled && day.isFriday) {
          final jumuah = IqamahCalc.time(mosque, day, Prayer.dhuhr, tzh) ?? day[Prayer.dhuhr];
          add(AlertKey.friday, jumuah.subtract(Duration(minutes: c.preMinutes)), 'Jumu\'ah Mubarak',
              c.message.isNotEmpty
                  ? c.message
                  : 'Read Surah al-Kahf and send salawat upon the Prophet ﷺ. Jumu\'ah at ${fmt(jumuah)}.',
              c,
              heading: "Jumu'ah");
        } else {
          slot++;
        }
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  /// Compact day list for the Android widget / persistent notification.
  static List<Map<String, dynamic>> widgetDays(List<PrayerDay> days, AppSettings s, TimeZoneHelper tzh) => [
        for (final d in days)
          {
            'date': TimeFmt.key(d.date),
            'hijri': d.hijri.toString(),
            'times': [
              for (final p in Prayer.values)
                {
                  'name': p.labelOn(d.date),
                  'at': d[p].millisecondsSinceEpoch,
                  'label': TimeFmt.hm(tzh.local(d[p]), h24: s.use24h),
                  'fard': p.isFard,
                },
            ],
          },
      ];
}
