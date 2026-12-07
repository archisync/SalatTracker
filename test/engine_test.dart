import 'package:flutter_test/flutter_test.dart';
import 'package:salat_tracker/core/calc_methods.dart';
import 'package:salat_tracker/core/hijri.dart';
import 'package:salat_tracker/core/prayer_engine.dart';
import 'package:salat_tracker/core/qibla.dart';

String hm(DateTime utc, int offsetHours) {
  final t = utc.add(Duration(hours: offsetHours));
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

int minutesOf(String s) => int.parse(s.split(':')[0]) * 60 + int.parse(s.split(':')[1]);

void expectClose(String actual, String expected, {int tolerance = 1, String? label}) {
  final diff = (minutesOf(actual) - minutesOf(expected)).abs();
  expect(diff <= tolerance, isTrue, reason: '$label: got $actual expected $expected');
}

void main() {
  test('Dhaka, Karachi method, Hanafi matches Aladhan (12 Nov 2026)', () {
    final engine = PrayerEngine(23.81, 90.41, EngineParams(method: CalcMethod.byId(1), madhab: Madhab.hanafi));
    final t = engine.compute(2026, 11, 12);
    // Reference values from api.aladhan.com for the same inputs.
    expectClose(hm(t.fajr, 6), '04:53', label: 'fajr');
    expectClose(hm(t.sunrise, 6), '06:11', label: 'sunrise');
    expectClose(hm(t.dhuhr, 6), '11:42', label: 'dhuhr');
    expectClose(hm(t.asr, 6), '15:38', label: 'asr');
    expectClose(hm(t.maghrib, 6), '17:14', label: 'maghrib');
    expectClose(hm(t.isha, 6), '18:32', label: 'isha');
    expectClose(hm(t.midnight, 6), '23:42', label: 'midnight');
    expectClose(hm(t.lastThird, 6), '01:52', label: 'lastThird');
  });

  test('Hanafi Asr is later than standard Asr', () {
    final h = PrayerEngine(23.81, 90.41, EngineParams(method: CalcMethod.byId(1), madhab: Madhab.hanafi)).compute(2026, 11, 12);
    final s = PrayerEngine(23.81, 90.41, EngineParams(method: CalcMethod.byId(1), madhab: Madhab.ahlHadith)).compute(2026, 11, 12);
    expect(h.asr.isAfter(s.asr), isTrue);
    expect(h.dhuhr, s.dhuhr);
  });

  test('London, Moonsighting Committee matches Aladhan', () {
    final engine = PrayerEngine(51.5, -0.12, EngineParams(method: CalcMethod.byId(15), madhab: Madhab.shafii));
    final t = engine.compute(2026, 11, 12);
    expectClose(hm(t.fajr, 0), '05:35', tolerance: 2, label: 'fajr');
    expectClose(hm(t.sunrise, 0), '07:13', label: 'sunrise');
    expectClose(hm(t.dhuhr, 0), '11:45', label: 'dhuhr');
    expectClose(hm(t.asr, 0), '13:54', tolerance: 2, label: 'asr');
    expectClose(hm(t.maghrib, 0), '16:15', label: 'maghrib');
    expectClose(hm(t.isha, 0), '17:45', tolerance: 2, label: 'isha');
  });

  test('High latitude summer never yields NaN', () {
    final engine = PrayerEngine(64.1, -21.9, EngineParams(method: CalcMethod.byId(3), madhab: Madhab.shafii));
    final t = engine.compute(2026, 6, 21);
    expect(t.fajr.isBefore(t.sunrise), isTrue);
    expect(t.isha.isAfter(t.maghrib), isTrue);
  });

  test('Polar day with an interval-based Isha method does not throw', () {
    // Svalbard in June: no sunset. Umm al-Qura derives Isha from Maghrib, which
    // used to propagate a NaN into the DateTime conversion.
    final engine = PrayerEngine(78.22, 15.65, EngineParams(method: CalcMethod.byId(4), madhab: Madhab.shafii));
    final t = engine.compute(2026, 6, 21);
    expect(t.fajr.isBefore(t.sunrise), isTrue);
    expect(t.isha.isAfter(t.maghrib), isTrue);
  });

  test('Hijri date (tabular) is within a day of Umm al-Qura', () {
    final h = HijriDate.fromGregorian(DateTime(2026, 11, 12));
    expect(h.year, 1448);
    expect(h.month, 6);
    expect((h.day - 2).abs() <= 1, isTrue);
  });

  test('Qibla from Dhaka is ~277°', () {
    final q = Qibla.bearing(23.81, 90.41);
    expect(q, closeTo(277.5, 1.5));
  });
}
