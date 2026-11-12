import 'package:flutter/material.dart';
import 'package:timezone/timezone.dart' as tz;

import 'hijri.dart';

enum Prayer {
  fajr('Fajr', 'الفجر', Icons.nights_stay_rounded, true),
  sunrise('Sunrise', 'الشروق', Icons.wb_twilight_rounded, false),
  dhuhr('Dhuhr', 'الظهر', Icons.wb_sunny_rounded, true),
  asr('Asr', 'العصر', Icons.sunny_snowing, true),
  maghrib('Maghrib', 'المغرب', Icons.wb_twilight, true),
  isha('Isha', 'العشاء', Icons.bedtime_rounded, true);

  const Prayer(this.label, this.arabic, this.icon, this.isFard);
  final String label;
  final String arabic;
  final IconData icon;
  final bool isFard;

  static const fard = [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha];

  String labelOn(DateTime localDate) =>
      this == Prayer.dhuhr && localDate.weekday == DateTime.friday ? "Jumu'ah" : label;
  String arabicOn(DateTime localDate) =>
      this == Prayer.dhuhr && localDate.weekday == DateTime.friday ? 'الجمعة' : arabic;
}

enum WindowKind { forbidden, makruhNafl }

class TimeWindow {
  final String title;
  final String detail;
  final DateTime start;
  final DateTime end;
  final WindowKind kind;
  const TimeWindow(this.title, this.detail, this.start, this.end, this.kind);

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);
  Duration get length => end.difference(start);
}

/// One calendar day of prayer times at the selected location.
/// All [DateTime] values are UTC instants; convert with [TimeZoneHelper].
class PrayerDay {
  final DateTime date; // local civil date at the location (y/m/d only)
  final Map<Prayer, DateTime> times;
  final DateTime imsak;
  final DateTime sunset;
  final DateTime solarNoon;
  final DateTime midnight;
  final DateTime firstThird;
  final DateTime lastThird;
  final DateTime ishraq;
  final DateTime duhaBest;
  final DateTime duhaEnd;
  final List<TimeWindow> forbidden;
  final List<TimeWindow> makruhNafl;
  final HijriDate hijri;
  final bool fromApi;

  const PrayerDay({
    required this.date,
    required this.times,
    required this.imsak,
    required this.sunset,
    required this.solarNoon,
    required this.midnight,
    required this.firstThird,
    required this.lastThird,
    required this.ishraq,
    required this.duhaBest,
    required this.duhaEnd,
    required this.forbidden,
    required this.makruhNafl,
    required this.hijri,
    required this.fromApi,
  });

  DateTime operator [](Prayer p) => times[p]!;
  bool get isFriday => date.weekday == DateTime.friday;

  TimeWindow? forbiddenAt(DateTime t) {
    for (final w in forbidden) {
      if (w.contains(t)) return w;
    }
    return null;
  }
}

/// Converts UTC instants to the wall-clock time of the selected location.
class TimeZoneHelper {
  final tz.Location location;
  const TimeZoneHelper(this.location);

  static TimeZoneHelper forName(String? name) {
    if (name != null && name.isNotEmpty) {
      try {
        return TimeZoneHelper(tz.getLocation(name));
      } catch (_) {}
    }
    try {
      return TimeZoneHelper(tz.local);
    } catch (_) {
      return TimeZoneHelper(tz.UTC);
    }
  }

  tz.TZDateTime local(DateTime utc) => tz.TZDateTime.from(utc, location);
  DateTime today([DateTime? nowUtc]) {
    final n = local(nowUtc ?? DateTime.now().toUtc());
    return DateTime(n.year, n.month, n.day);
  }
}

class TimeFmt {
  static String hm(DateTime local, {bool h24 = false, bool seconds = false}) {
    final m = local.minute.toString().padLeft(2, '0');
    final s = seconds ? ':${local.second.toString().padLeft(2, '0')}' : '';
    if (h24) return '${local.hour.toString().padLeft(2, '0')}:$m$s';
    final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    return '$h:$m$s ${local.hour < 12 ? 'AM' : 'PM'}';
  }

  /// Compact form without AM/PM, for dense tables.
  static String hmShort(DateTime local, {bool h24 = false}) {
    final m = local.minute.toString().padLeft(2, '0');
    if (h24) return '${local.hour.toString().padLeft(2, '0')}:$m';
    final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    return '$h:$m';
  }

  static String countdown(Duration d, {bool seconds = true}) {
    if (d.isNegative) d = Duration.zero;
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    if (!seconds) {
      if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
      return '${d.inMinutes + (s > 0 ? 1 : 0)} min';
    }
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  static String humanDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h == 0) return '$m min';
    if (m == 0) return '$h h';
    return '$h h $m min';
  }

  static const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const weekdaysShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  static String date(DateTime d) => '${weekdays[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';
  static String dateShort(DateTime d) => '${weekdaysShort[d.weekday - 1]}, ${d.day} ${months[d.month - 1].substring(0, 3)}';
  static String key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
