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

/// The congregation a prayer is planned for on one day.
class Jamaah {
  final DateTime at; // UTC

  /// Mosque name, or "Custom time" for a one-off time.
  final String place;
  final Mosque? mosque;

  /// Chosen for this date only (not the usual mosque for the prayer).
  final bool dayOnly;

  const Jamaah({required this.at, required this.place, this.mosque, this.dayOnly = false});
}

class IqamahCalc {
  // Builds the wall-clock time directly (not midnight + minutes) so it stays
  // correct on days when the clocks change.
  static DateTime _atLocal(TimeZoneHelper tzh, DateTime date, int minutes) => DateTime.fromMillisecondsSinceEpoch(
        tz.TZDateTime(tzh.location, date.year, date.month, date.day, (minutes ~/ 60) % 24, minutes % 60).millisecondsSinceEpoch,
        isUtc: true,
      );

  /// Iqamah (congregation) time at [mosque] for prayer [p] on [day].
  static DateTime? time(Mosque? mosque, PrayerDay day, Prayer p, TimeZoneHelper tzh) {
    if (mosque == null || !p.isFard) return null;
    final adhan = day[p];
    if (p == Prayer.dhuhr && day.isFriday && mosque.jumuah.isNotEmpty) {
      final t = _atLocal(tzh, day.date, mosque.jumuah.first);
      return t.isBefore(adhan) ? adhan : t;
    }
    final r = mosque.rule(p);
    if (r.mode == IqamahMode.fixed) {
      final t = _atLocal(tzh, day.date, r.fixedMinutes);
      return t.isBefore(adhan) ? adhan : t;
    }
    return adhan.add(Duration(minutes: r.offsetMinutes));
  }

  /// Where and when prayer [p] is prayed in congregation on [day]: the choice
  /// made for that date, else the usual mosque for the prayer, else the
  /// default mosque. Null when no mosque applies.
  static Jamaah? resolve(AppSettings s, List<Mosque> mosques, PrayerDay day, Prayer p, TimeZoneHelper tzh) {
    if (!p.isFard) return null;
    Mosque? byId(String? id) {
      if (id == null) return null;
      for (final m in mosques) {
        if (m.id == id) return m;
      }
      return null;
    }

    final dayChoice = s.dayMosques[TimeFmt.key(day.date)]?[p];
    final choice = dayChoice ?? s.prayerMosques[p];
    final dayOnly = dayChoice != null;
    if (choice != null && choice.customMinutes != null) {
      // A one-off time is taken as typed, even before the adhan (e.g. when
      // combining prayers on a journey).
      return Jamaah(at: _atLocal(tzh, day.date, choice.customMinutes!), place: 'Custom time', dayOnly: dayOnly);
    }
    if (choice != null && choice.isNone) return null;
    // A choice that points at a deleted mosque falls back to the default one.
    final mosque = byId(choice?.mosqueId) ?? byId(s.activeMosqueId);
    final at = time(mosque, day, p, tzh);
    if (mosque == null || at == null) return null;
    return Jamaah(at: at, place: mosque.name, mosque: mosque, dayOnly: dayOnly);
  }
}

/// When the alerts for one obligatory prayer fire.
class PrayerAlertTimes {
  /// The alert itself (alarm or notification).
  final DateTime main;

  /// [main] is tied to the iqamah rather than the adhan.
  final bool atIqamah;

  /// Minutes before iqamah that [main] rings (0 = at the iqamah / adhan).
  final int leadMinutes;

  /// "Reminder before": a notification ahead of [main].
  final DateTime? early;

  /// "Remind before iqamah" as a separate notification (adhan-based alerts).
  final DateTime? beforeIqamah;

  const PrayerAlertTimes({required this.main, this.atIqamah = false, this.leadMinutes = 0, this.early, this.beforeIqamah});

  /// Every alert time that is not the adhan itself, earliest first.
  List<DateTime> remindersExcept(DateTime adhan) {
    final out = <DateTime>[];
    for (final t in [early, beforeIqamah, main]) {
      if (t == null || t.isAtSameMomentAs(adhan) || out.any((o) => o.isAtSameMomentAs(t))) continue;
      out.add(t);
    }
    out.sort();
    return out;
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

  /// Alert times for a prayer with config [c], or null when its alert is off.
  ///
  /// * Adhan-based: rings at the adhan; "remind before iqamah" is an extra
  ///   notification.
  /// * Iqamah-based: rings at the iqamah, or — when "remind before iqamah" is
  ///   set — that many minutes before it instead.
  static PrayerAlertTimes? prayerAlerts(AlertConfig c, DateTime adhan, Jamaah? jamaah) {
    if (!c.enabled) return null;
    final ringAt = c.atIqamah ? jamaah : null;
    final lead = ringAt == null ? 0 : c.iqamahReminder;
    final main = ringAt == null ? adhan : ringAt.at.subtract(Duration(minutes: lead));
    DateTime? beforeIqamah;
    if (ringAt == null && jamaah != null && c.iqamahReminder > 0) {
      final t = jamaah.at.subtract(Duration(minutes: c.iqamahReminder));
      // Skip it when it would ring together with the main alert.
      if (!t.isAtSameMomentAs(main)) beforeIqamah = t;
    }
    return PrayerAlertTimes(
      main: main,
      atIqamah: ringAt != null,
      leadMinutes: lead,
      early: c.preMinutes > 0 ? main.subtract(Duration(minutes: c.preMinutes)) : null,
      beforeIqamah: beforeIqamah,
    );
  }

  static List<AlarmEvent> plan({
    required List<PrayerDay> days,
    required AppSettings s,
    required List<Mosque> mosques,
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
        final jamaah = IqamahCalc.resolve(s, mosques, day, p, tzh);
        final times = prayerAlerts(c, adhan, jamaah);
        if (times == null) {
          slot += 3;
          continue;
        }
        final mainAt = times.main;
        final early = times.early;
        if (early != null) {
          final what = !times.atIqamah
              ? '$name begins at ${fmt(adhan)}'
              : times.leadMinutes > 0
                  ? 'Iqamah at ${jamaah!.place} is at ${fmt(jamaah.at)}'
                  : 'Iqamah at ${jamaah!.place} at ${fmt(mainAt)}';
          add(key, early, times.leadMinutes > 0 ? '$name reminder' : '$name in ${c.preMinutes} minutes', what, c,
              heading: name, forceNotification: true);
        } else {
          slot++;
        }
        final beforeIqamah = times.beforeIqamah;
        if (beforeIqamah != null) {
          add(key, beforeIqamah, 'Iqamah in ${c.iqamahReminder} min · ${jamaah!.place}', '$name jama\'ah at ${fmt(jamaah.at)}', c,
              heading: name, forceNotification: true);
        } else {
          slot++;
        }
        final msg = c.message.trim().isNotEmpty ? c.message.trim() : (_defaultMessages[key] ?? '');
        final String title;
        final String where;
        if (!times.atIqamah) {
          title = "It's time for $name";
          where = jamaah == null ? '${fmt(mainAt)} · $place' : '${fmt(mainAt)} · iqamah ${fmt(jamaah.at)} at ${jamaah.place}';
        } else if (times.leadMinutes > 0) {
          title = '$name iqamah in ${times.leadMinutes} min · ${jamaah!.place}';
          where = 'Jama\'ah at ${fmt(jamaah.at)} · $place';
        } else {
          title = 'Iqamah · $name at ${jamaah!.place}';
          where = '${fmt(mainAt)} · $place';
        }
        add(key, mainAt, title, '$where\n$msg', c, heading: name);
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
            add(AlertKey.suhoor, day.imsak.subtract(Duration(minutes: c.preMinutes)), 'Sehri time',
                c.message.isNotEmpty ? c.message : '${c.preMinutes} minutes left — Sehri ends at ${fmt(day.imsak)}.', c,
                heading: 'Sehri');
          } else {
            slot++;
          }
          add(AlertKey.suhoor, day.imsak, 'Sehri ends · stop eating', 'Fajr begins at ${fmt(day[Prayer.fajr])}.', c,
              heading: 'Sehri ends', forceNotification: true);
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
          final jumuah = IqamahCalc.resolve(s, mosques, day, Prayer.dhuhr, tzh)?.at ?? day[Prayer.dhuhr];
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
