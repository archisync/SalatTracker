import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/hijri.dart';
import '../core/prayer_engine.dart';
import '../core/prayer_models.dart';
import '../data/models.dart';
import 'api_service.dart';

/// Builds [PrayerDay]s from the Aladhan cache (when online mode is selected and
/// data is available) or from the offline engine, then applies user settings
/// (minute adjustments, forbidden-window lengths, Hijri offset...).
class PrayerRepository {
  PrayerRepository(this._prefs, this._api);
  final SharedPreferences _prefs;
  final ApiService _api;
  final Map<String, Map<String, RawTimes>?> _memory = {};
  final Set<String> _failedRecently = {};

  static const _cachePrefix = 'aladhan_v1:';

  String _monthKey(AppSettings s, LocationInfo loc, int y, int m) =>
      '$_cachePrefix${loc.latitude.toStringAsFixed(3)},${loc.longitude.toStringAsFixed(3)}'
      ':${s.methodId}:${s.madhab.aladhanSchool}:${s.highLatRule.aladhanId}:${s.midnightMode.aladhanId}:$y-$m';

  Map<String, RawTimes>? _cachedMonth(String key) {
    if (_memory.containsKey(key)) return _memory[key];
    final raw = _prefs.getString(key);
    Map<String, RawTimes>? parsed;
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        parsed = {for (final e in j.entries) e.key: _decode(e.value as List)};
      } catch (_) {
        parsed = null;
      }
    }
    _memory[key] = parsed;
    return parsed;
  }

  static List<int> _encode(RawTimes t) => [
        t.imsak, t.fajr, t.sunrise, t.solarNoon, t.dhuhr, t.asr,
        t.sunset, t.maghrib, t.isha, t.midnight, t.firstThird, t.lastThird,
      ].map((d) => d.millisecondsSinceEpoch).toList();

  static RawTimes _decode(List l) {
    DateTime d(int i) => DateTime.fromMillisecondsSinceEpoch((l[i] as num).toInt(), isUtc: true);
    return RawTimes(
      imsak: d(0), fajr: d(1), sunrise: d(2), solarNoon: d(3), dhuhr: d(4), asr: d(5),
      sunset: d(6), maghrib: d(7), isha: d(8), midnight: d(9), firstThird: d(10), lastThird: d(11),
    );
  }

  /// Downloads any missing months covering [from]..[from + days]. Returns true
  /// when new data was stored (callers should rebuild their days).
  Future<bool> ensureOnline(AppSettings s, LocationInfo loc, DateTime from, int days) async {
    if (s.source != DataSource.api) return false;
    final months = <(int, int)>{};
    for (var i = 0; i <= days; i += 1) {
      final d = DateTime(from.year, from.month, from.day + i);
      months.add((d.year, d.month));
    }
    var changed = false;
    final wanted = <String>{};
    for (final (y, m) in months) {
      final key = _monthKey(s, loc, y, m);
      wanted.add(key);
      if (_cachedMonth(key) != null || _failedRecently.contains(key)) continue;
      try {
        final data = await _api.aladhanMonth(
          year: y,
          month: m,
          lat: loc.latitude,
          lng: loc.longitude,
          method: s.methodId,
          school: s.madhab.aladhanSchool,
          latitudeAdjustment: s.highLatRule.aladhanId,
          midnightMode: s.midnightMode.aladhanId,
        );
        if (data.isEmpty) continue;
        _memory[key] = data;
        await _prefs.setString(key, jsonEncode({for (final e in data.entries) e.key: _encode(e.value)}));
        changed = true;
      } catch (_) {
        _failedRecently.add(key);
      }
    }
    await _pruneCache(wanted);
    return changed;
  }

  void clearFailures() => _failedRecently.clear();

  /// Keeps the on-disk cache small: at most 12 cached months. Months in
  /// [keep] (the ones currently in use) are never removed.
  Future<void> _pruneCache(Set<String> keep) async {
    final keys = _prefs.getKeys().where((k) => k.startsWith(_cachePrefix) && !keep.contains(k)).toList();
    final excess = keys.length + keep.length - 12;
    if (excess <= 0) return;
    keys.sort((a, b) => _monthOrder(a).compareTo(_monthOrder(b)));
    for (final k in keys.take(excess)) {
      await _prefs.remove(k);
      _memory.remove(k);
    }
  }

  static int _monthOrder(String key) {
    final ym = key.split(':').last.split('-');
    if (ym.length != 2) return 0;
    return (int.tryParse(ym[0]) ?? 0) * 12 + (int.tryParse(ym[1]) ?? 0);
  }

  Future<void> clearCache() async {
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_cachePrefix)).toList()) {
      await _prefs.remove(k);
    }
    _memory.clear();
    _failedRecently.clear();
  }

  RawTimes _offline(AppSettings s, LocationInfo loc, TimeZoneHelper tzh, DateTime date, bool ramadan) {
    final engine = PrayerEngine(
      loc.latitude,
      loc.longitude,
      EngineParams(
        method: s.method,
        madhab: s.madhab,
        highLatitudeRule: s.highLatRule,
        midnightMode: s.midnightMode,
        ramadan: ramadan,
      ),
    );
    var raw = engine.compute(date.year, date.month, date.day);
    // Align solar date with the civil date in the location's time zone.
    final noonLocal = tzh.local(raw.dhuhr);
    final noonDate = DateTime(noonLocal.year, noonLocal.month, noonLocal.day);
    // Compare as UTC dates: local DateTimes can be 23/25 h apart across a DST
    // change, which would truncate to the wrong number of days.
    final diff = DateTime.utc(date.year, date.month, date.day)
        .difference(DateTime.utc(noonDate.year, noonDate.month, noonDate.day))
        .inDays;
    if (diff != 0) {
      final d = DateTime(date.year, date.month, date.day + diff);
      raw = engine.compute(d.year, d.month, d.day);
    }
    return raw;
  }

  PrayerDay build(AppSettings s, LocationInfo loc, TimeZoneHelper tzh, DateTime date) {
    final hijri = HijriDate.fromGregorian(date, adjustDays: s.hijriAdjust);
    RawTimes? raw;
    var fromApi = false;
    if (s.source == DataSource.api) {
      final month = _cachedMonth(_monthKey(s, loc, date.year, date.month));
      raw = month?[TimeFmt.key(date)];
      fromApi = raw != null;
    }
    raw ??= _offline(s, loc, tzh, date, hijri.isRamadan);

    DateTime adj(DateTime t, Prayer p) => t.add(Duration(minutes: s.adjust(p)));
    final times = {
      Prayer.fajr: adj(raw.fajr, Prayer.fajr),
      Prayer.sunrise: adj(raw.sunrise, Prayer.sunrise),
      Prayer.dhuhr: adj(raw.dhuhr, Prayer.dhuhr),
      Prayer.asr: adj(raw.asr, Prayer.asr),
      Prayer.maghrib: adj(raw.maghrib, Prayer.maghrib),
      Prayer.isha: adj(raw.isha, Prayer.isha),
    };
    final sunrise = times[Prayer.sunrise]!;
    final sunset = raw.sunset;
    final noon = raw.solarNoon;
    Duration mins(int m) => Duration(minutes: m);

    final forbidden = <TimeWindow>[
      TimeWindow(
        'Sunrise',
        'From sunrise until the sun has risen a spear\'s length. No prayer (fard or nafl) may begin.',
        sunrise,
        sunrise.add(mins(s.forbiddenSunrise)),
        WindowKind.forbidden,
      ),
      TimeWindow(
        'Zawal (zenith)',
        'When the sun is at its highest point until it begins to decline. Dhuhr starts after this.',
        noon.subtract(mins(s.forbiddenZawal)),
        noon,
        WindowKind.forbidden,
      ),
      TimeWindow(
        'Sunset',
        'When the sun turns pale/yellow until it sets. Hanafis allow only the same day\'s Asr, if not yet prayed.',
        sunset.subtract(mins(s.forbiddenSunset)),
        sunset,
        WindowKind.forbidden,
      ),
    ];
    final makruh = <TimeWindow>[
      TimeWindow(
        'After Fajr',
        'After praying Fajr until sunrise: voluntary (nafl) prayers are disliked. Missed fard prayers may be made up.',
        times[Prayer.fajr]!,
        sunrise,
        WindowKind.makruhNafl,
      ),
      TimeWindow(
        'After Asr',
        'After praying Asr until sunset: voluntary (nafl) prayers are disliked. Missed fard prayers may be made up.',
        times[Prayer.asr]!,
        sunset.subtract(mins(s.forbiddenSunset)),
        WindowKind.makruhNafl,
      ),
    ];

    return PrayerDay(
      date: date,
      times: times,
      imsak: times[Prayer.fajr]!.subtract(mins(s.imsakMinutes)),
      sunset: sunset,
      solarNoon: noon,
      midnight: raw.midnight,
      firstThird: raw.firstThird,
      lastThird: raw.lastThird,
      ishraq: sunrise.add(mins(s.forbiddenSunrise)),
      duhaBest: sunrise.add(Duration(milliseconds: sunset.difference(sunrise).inMilliseconds ~/ 4)),
      duhaEnd: noon.subtract(mins(s.forbiddenZawal)),
      forbidden: forbidden,
      makruhNafl: makruh,
      hijri: hijri,
      fromApi: fromApi,
    );
  }
}
