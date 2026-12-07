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

/// The congregation (jamat) a prayer is planned for on one day.
class Jamaah {
  final DateTime at; // UTC

  /// The azan before it: the mosque's own azan, else the calculated time.
  final DateTime azan; // UTC

  /// Mosque name, or "Custom time" for a one-off time.
  final String place;
  final Mosque? mosque;

  /// Chosen for this date only (not the usual mosque for the prayer).
  final bool dayOnly;

  const Jamaah({required this.at, required this.azan, required this.place, this.mosque, this.dayOnly = false});
}

class IqamahCalc {
  // Builds the wall-clock time directly (not midnight + minutes) so it stays
  // correct on days when the clocks change.
  static DateTime _atLocal(TimeZoneHelper tzh, DateTime date, int minutes) => DateTime.fromMillisecondsSinceEpoch(
        tz.TZDateTime(tzh.location, date.year, date.month, date.day, (minutes ~/ 60) % 24, minutes % 60).millisecondsSinceEpoch,
        isUtc: true,
      );

  /// Azan at [mosque] for prayer [p] on [day]: the mosque's own azan time,
  /// else the calculated prayer time. A fixed time that falls before the
  /// prayer time has begun (e.g. after the seasons changed) moves to it.
  static DateTime azan(Mosque? mosque, PrayerDay day, Prayer p, TimeZoneHelper tzh) {
    final start = day[p];
    if (mosque == null || !p.isFard) return start;
    if (p == Prayer.dhuhr && day.isFriday && mosque.jumuahAzan != null) {
      final t = _atLocal(tzh, day.date, mosque.jumuahAzan!);
      return t.isBefore(start) ? start : t;
    }
    final r = mosque.azanRule(p);
    DateTime notBeforeStart(DateTime t) => t.isBefore(start) ? start : t;
    return switch (r.mode) {
      AzanMode.calculated => start,
      AzanMode.offset => start.add(Duration(minutes: r.offsetMinutes)),
      AzanMode.fixed => notBeforeStart(_atLocal(tzh, day.date, r.fixedMinutes)),
    };
  }

  /// Jamat (congregation) time at [mosque] for prayer [p] on [day]. Never
  /// earlier than the mosque's azan.
  static DateTime? time(Mosque? mosque, PrayerDay day, Prayer p, TimeZoneHelper tzh) {
    if (mosque == null || !p.isFard) return null;
    final az = azan(mosque, day, p, tzh);
    if (p == Prayer.dhuhr && day.isFriday && mosque.jumuah.isNotEmpty) {
      final t = _atLocal(tzh, day.date, mosque.jumuah.first);
      return t.isBefore(az) ? az : t;
    }
    final r = mosque.rule(p);
    if (r.mode == IqamahMode.fixed) {
      final t = _atLocal(tzh, day.date, r.fixedMinutes);
      return t.isBefore(az) ? az : t;
    }
    return az.add(Duration(minutes: r.offsetMinutes));
  }

  /// Where and when prayer [p] is prayed in congregation on [day]: the choice
  /// made for that date, else (on Fridays) the Jumu'ah choice, else the usual
  /// mosque for the prayer, else the default mosque. Null when no mosque
  /// applies.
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
    final jumuahChoice = p == Prayer.dhuhr && day.isFriday ? s.jumuahMosque : null;
    final choice = dayChoice ?? jumuahChoice ?? s.prayerMosques[p];
    final dayOnly = dayChoice != null;
    if (choice != null && choice.customMinutes != null) {
      // A custom time is taken as typed, even before the azan (e.g. when
      // combining prayers on a journey).
      return Jamaah(
        at: _atLocal(tzh, day.date, choice.customMinutes!),
        azan: day[p],
        place: 'Custom time',
        dayOnly: dayOnly,
      );
    }
    if (choice != null && choice.isNone) return null;
    // A choice that points at a deleted mosque falls back to the default one.
    final mosque = byId(choice?.mosqueId) ?? byId(s.activeMosqueId);
    final at = time(mosque, day, p, tzh);
    if (mosque == null || at == null) return null;
    return Jamaah(at: at, azan: azan(mosque, day, p, tzh), place: mosque.name, mosque: mosque, dayOnly: dayOnly);
  }
}

enum PrayerAlertKind { beforeAdhan, adhan, beforeIqamah, iqamah, custom }

/// One alert planned for an obligatory prayer on one day.
class PrayerAlert {
  final PrayerAlertKind kind;
  final DateTime at; // UTC

  /// Rings with the configured alert style; otherwise it is a notification.
  final bool full;

  /// Minutes before the azan / jamat (reminders only).
  final int minutes;

  /// The jamat this alert belongs to (jamat kinds only).
  final DateTime? iqamah;

  /// Where that jamat is held; several mosques when their times coincide.
  final List<String> places;

  const PrayerAlert({required this.kind, required this.at, required this.full, this.minutes = 0, this.iqamah, this.places = const []});

  String get where => places.join(', ');

  /// Short description for lists ("Azan", "10 min before jamat · Mosque 1").
  String get label {
    final mosque = places.isEmpty ? '' : ' · $where';
    return switch (kind) {
      PrayerAlertKind.beforeAdhan => '$minutes min before azan',
      PrayerAlertKind.adhan => 'Azan',
      PrayerAlertKind.beforeIqamah => '$minutes min before jamat$mosque',
      PrayerAlertKind.iqamah => 'Jamat$mosque',
      PrayerAlertKind.custom => 'Custom time',
    };
  }

  PrayerAlert _with({bool? full, List<String>? places}) => PrayerAlert(
        kind: kind,
        at: at,
        full: full ?? this.full,
        minutes: minutes,
        iqamah: iqamah,
        places: places ?? this.places,
      );
}

class AlarmPlanner {
  // Event ids are positional: 100000 + day * [_slotsPerDay] + slot. Each of
  // the five prayers owns [_slotsPerPrayer] slots; the other alerts follow.
  static const _slotsPerPrayer = 30;
  static const _slotsPerDay = 200;

  static const _defaultMessages = {
    AlertKey.fajr: 'Prayer is better than sleep. As-salatu khayrun min an-nawm.',
    AlertKey.dhuhr: 'Come to prayer, come to success.',
    AlertKey.asr: 'Guard the middle prayer — do not let Asr slip away.',
    AlertKey.maghrib: 'The sun has set. Hasten to Maghrib.',
    AlertKey.isha: 'End your day with Isha and Witr.',
    AlertKey.jumuah: "Hasten to the remembrance of Allah — Jumu'ah is near.",
  };

  /// Every alert for prayer [p] on [day], earliest first (empty when its
  /// alert is off). The prayer's settings (the Jumu'ah ones on Fridays, when
  /// Jumu'ah has its own) choose any combination of:
  ///
  /// * a reminder before the azan,
  /// * the azan itself (the planned mosque's azan, else the prayer time),
  /// * the jamat of the mosque planned for the prayer,
  /// * a reminder before that jamat,
  /// * a fixed clock time.
  ///
  /// With "all mosques" the two jamat alerts are repeated for the other
  /// saved mosques. The chosen ring times use the alert style; reminders are
  /// notifications unless they are all there is (or the user asked otherwise),
  /// and so are the alerts for mosques other than the planned one.
  static List<PrayerAlert> prayerAlerts({
    required AppSettings s,
    required List<Mosque> mosques,
    required PrayerDay day,
    required Prayer p,
    required TimeZoneHelper tzh,
  }) {
    if (!p.isFard) return const [];
    final c = s.alert(s.alertKeyFor(p, day.date));
    if (!c.enabled) return const [];
    final jamaah = IqamahCalc.resolve(s, mosques, day, p, tzh);
    final adhan = jamaah?.azan ?? day[p];

    // The congregations to alert for: the planned one first.
    final congregations = <(DateTime, String)>[];
    if (jamaah != null) {
      congregations.add((jamaah.at, jamaah.place));
      if (c.allMosques) {
        for (final m in mosques) {
          if (m.id == jamaah.mosque?.id || c.skipMosques.contains(m.id)) continue;
          final t = IqamahCalc.time(m, day, p, tzh);
          if (t != null) congregations.add((t, m.name));
        }
      }
    }

    final custom = c.customMinutes;
    // Never leave a prayer silent because no congregation is planned that
    // day: alerts that depend on a jamat then fall back to the azan.
    final iqamahOnly = !c.atAdhan && custom == null && (c.atIqamah || c.iqamahReminder > 0);
    final atAdhan = c.atAdhan || (iqamahOnly && jamaah == null);
    final hasRing = atAdhan || custom != null || (c.atIqamah && jamaah != null);
    final loudReminders = c.fullReminders || !hasRing;

    final out = <PrayerAlert>[];
    if (c.preMinutes > 0) {
      out.add(PrayerAlert(
        kind: PrayerAlertKind.beforeAdhan,
        at: adhan.subtract(Duration(minutes: c.preMinutes)),
        full: loudReminders,
        minutes: c.preMinutes,
      ));
    }
    if (atAdhan) out.add(PrayerAlert(kind: PrayerAlertKind.adhan, at: adhan, full: true));
    if (custom != null) {
      out.add(PrayerAlert(kind: PrayerAlertKind.custom, at: IqamahCalc._atLocal(tzh, day.date, custom), full: true));
    }
    for (var i = 0; i < congregations.length; i++) {
      final (at, place) = congregations[i];
      final planned = i == 0;
      if (c.atIqamah) {
        out.add(PrayerAlert(kind: PrayerAlertKind.iqamah, at: at, full: planned, iqamah: at, places: [place]));
      }
      if (c.iqamahReminder > 0) {
        out.add(PrayerAlert(
          kind: PrayerAlertKind.beforeIqamah,
          at: at.subtract(Duration(minutes: c.iqamahReminder)),
          full: loudReminders && planned,
          minutes: c.iqamahReminder,
          iqamah: at,
          places: [place],
        ));
      }
    }
    return _mergeSameTime(out);
  }

  /// Alerts falling on the same minute become one: the same kind at several
  /// mosques is merged into a single alert naming them all; otherwise the
  /// more important one stays (a ring over a reminder, the jamat first).
  static List<PrayerAlert> _mergeSameTime(List<PrayerAlert> alerts) {
    const rank = [
      PrayerAlertKind.iqamah,
      PrayerAlertKind.adhan,
      PrayerAlertKind.custom,
      PrayerAlertKind.beforeIqamah,
      PrayerAlertKind.beforeAdhan,
    ];
    final byTime = <int, PrayerAlert>{};
    for (final a in alerts) {
      final t = a.at.millisecondsSinceEpoch;
      final b = byTime[t];
      if (b == null) {
        byTime[t] = a;
      } else if (a.kind == b.kind) {
        byTime[t] = b._with(full: a.full || b.full, places: [...b.places, ...a.places]);
      } else {
        final aWins = a.full != b.full ? a.full : rank.indexOf(a.kind) < rank.indexOf(b.kind);
        byTime[t] = (aWins ? a : b)._with(full: a.full || b.full);
      }
    }
    return byTime.values.toList()..sort((a, b) => a.at.compareTo(b.at));
  }

  static List<AlarmEvent> plan({
    required List<PrayerDay> days,
    required AppSettings s,
    required List<Mosque> mosques,
    required TimeZoneHelper tzh,
    required String place,

    /// Dates (`yyyy-MM-dd`) the user fasts or plans to fast, for the Sehri and
    /// Iftar reminders outside Ramadan.
    Set<String> fastDays = const {},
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
          id: 100000 + di * _slotsPerDay + slot,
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

      // Sehri / Iftar reminders apply every day, or only in Ramadan and on
      // the days marked as fasting in the Sawm log.
      final fastingDay = !s.suhoorOnlyRamadan || day.hijri.isRamadan || fastDays.contains(TimeFmt.key(day.date));

      // Five daily prayers: each has its own block of ids.
      for (var k = 0; k < Prayer.fard.length; k++) {
        final p = Prayer.fard[k];
        final key = s.alertKeyFor(p, day.date);
        final c = s.alert(key);
        final name = p.labelOn(day.date);
        final jamaah = IqamahCalc.resolve(s, mosques, day, p, tzh);
        final adhan = jamaah?.azan ?? day[p];
        final msg = c.message.trim().isNotEmpty ? c.message.trim() : (_defaultMessages[key] ?? '');
        slot = k * _slotsPerPrayer;
        for (final a in prayerAlerts(s: s, mosques: mosques, day: day, p: p, tzh: tzh).take(_slotsPerPrayer)) {
          final String title;
          final String body;
          switch (a.kind) {
            case PrayerAlertKind.beforeAdhan:
              title = '$name azan in ${a.minutes} minutes';
              body = 'Azan at ${fmt(adhan)}${jamaah == null ? '' : ' · jamat ${fmt(jamaah.at)} at ${jamaah.place}'}';
            case PrayerAlertKind.adhan:
              title = "It's time for $name";
              body = '${jamaah == null ? 'Azan ${fmt(adhan)} · $place' : 'Azan ${fmt(adhan)} · jamat ${fmt(jamaah.at)} at ${jamaah.place}'}\n$msg';
            case PrayerAlertKind.custom:
              title = '$name · ${fmt(a.at)}';
              body = '${jamaah == null ? 'Azan ${fmt(adhan)} · $place' : 'Jamat ${fmt(jamaah.at)} at ${jamaah.place}'}\n$msg';
            case PrayerAlertKind.beforeIqamah:
              title = 'Jamat in ${a.minutes} min · ${a.where}';
              body = '$name jamat at ${fmt(a.iqamah ?? a.at)}';
            case PrayerAlertKind.iqamah:
              title = 'Jamat · $name at ${a.where}';
              body = '${fmt(a.at)} · $place\n$msg';
          }
          add(key, a.at, title, body, c, heading: name, forceNotification: !a.full);
        }
      }
      slot = Prayer.fard.length * _slotsPerPrayer;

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
        if (c.enabled && fastingDay) {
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

      // Iftar: a reminder to prepare, then the moment itself.
      {
        final c = s.alert(AlertKey.iftar);
        final iftar = day[Prayer.maghrib];
        if (c.enabled && fastingDay) {
          if (c.preMinutes > 0) {
            add(AlertKey.iftar, iftar.subtract(Duration(minutes: c.preMinutes)), 'Iftar in ${c.preMinutes} minutes',
                c.message.isNotEmpty ? c.message : 'Time to prepare — Iftar is at ${fmt(iftar)}.', c,
                heading: 'Iftar soon');
          } else {
            slot++;
          }
          // The Maghrib alert already rings at this minute when it is set to
          // the azan (at the calculated time), so a second one would only be
          // noise.
          final maghrib = s.alert(AlertKey.maghrib);
          final maghribAzan = IqamahCalc.resolve(s, mosques, day, Prayer.maghrib, tzh)?.azan ?? iftar;
          if (maghrib.enabled && maghrib.atAdhan && maghribAzan == iftar) {
            slot++;
          } else {
            add(AlertKey.iftar, iftar, 'Iftar time', 'Maghrib has begun — you may break your fast.', c,
                heading: 'Iftar', forceNotification: true);
          }
        } else {
          slot += 2;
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
