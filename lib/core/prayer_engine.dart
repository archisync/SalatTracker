// Offline prayer-time engine. Produces UTC instants for a given civil date and
// coordinate. Used directly in offline mode and as an automatic fallback when
// the online API is unreachable.
import 'dart:math' as math;

import 'astronomy.dart';
import 'calc_methods.dart';

class EngineParams {
  final CalcMethod method;
  final Madhab madhab;
  final HighLatitudeRule highLatitudeRule;
  final MidnightMode midnightMode;
  final double elevation;

  /// Umm al-Qura uses 120 minutes for Isha during Ramadan.
  final bool ramadan;

  const EngineParams({
    required this.method,
    required this.madhab,
    this.highLatitudeRule = HighLatitudeRule.angleBased,
    this.midnightMode = MidnightMode.standard,
    this.elevation = 0,
    this.ramadan = false,
  });
}

/// Raw astronomical prayer times as UTC instants (before user adjustments).
class RawTimes {
  final DateTime imsak;
  final DateTime fajr;
  final DateTime sunrise;
  final DateTime solarNoon;
  final DateTime dhuhr;
  final DateTime asr;
  final DateTime sunset;
  final DateTime maghrib;
  final DateTime isha;
  final DateTime midnight;
  final DateTime firstThird;
  final DateTime lastThird;

  const RawTimes({
    required this.imsak,
    required this.fajr,
    required this.sunrise,
    required this.solarNoon,
    required this.dhuhr,
    required this.asr,
    required this.sunset,
    required this.maghrib,
    required this.isha,
    required this.midnight,
    required this.firstThird,
    required this.lastThird,
  });
}

class _Hours {
  double fajr, sunrise, noon, dhuhr, asr, sunset, maghrib, isha;
  _Hours(this.fajr, this.sunrise, this.noon, this.dhuhr, this.asr, this.sunset, this.maghrib, this.isha);
}

class PrayerEngine {
  final double latitude;
  final double longitude;
  final EngineParams params;

  const PrayerEngine(this.latitude, this.longitude, this.params);

  /// Computes times for the *solar* date [y]-[m]-[d] at this location.
  RawTimes compute(int y, int m, int d) {
    final today = _hoursFor(y, m, d);
    final next = DateTime.utc(y, m, d).add(const Duration(days: 1));
    final tomorrow = _hoursFor(next.year, next.month, next.day);

    final base = DateTime.utc(y, m, d);
    DateTime at(double h) => _round(base.add(Duration(milliseconds: (h * 3600000).round())));

    final sunset = today.sunset;
    final nightEnd = params.midnightMode == MidnightMode.jafari || params.method.jafariMidnight
        ? tomorrow.fajr + 24
        : tomorrow.sunrise + 24;
    final night = (tomorrow.sunrise + 24) - sunset;

    final fajr = at(today.fajr);
    return RawTimes(
      imsak: fajr.subtract(const Duration(minutes: 10)),
      fajr: fajr,
      sunrise: at(today.sunrise),
      solarNoon: at(today.noon),
      dhuhr: at(today.dhuhr),
      asr: at(today.asr),
      sunset: at(today.sunset),
      maghrib: at(today.maghrib),
      isha: at(today.isha),
      midnight: at(sunset + (nightEnd - sunset) / 2),
      firstThird: at(sunset + night / 3),
      lastThird: at(sunset + night * 2 / 3),
    );
  }

  static DateTime _round(DateTime t) {
    final ms = t.millisecondsSinceEpoch;
    const minute = 60000;
    return DateTime.fromMillisecondsSinceEpoch(((ms + minute ~/ 2) ~/ minute) * minute, isUtc: true);
  }

  /// All values are hours from 00:00 UTC of the given date.
  _Hours _hoursFor(int y, int m, int d) {
    final jd = julianDay(y, m, d) - longitude / (15 * 24);
    final method = params.method;
    final riseSet = 0.833 + 0.0347 * (params.elevation <= 0 ? 0 : math.sqrt(params.elevation));

    double midDay(double t) => fixHour(12 - sunPosition(jd + t).equationOfTime);

    double sunAngleTime(double angle, double t, {bool ccw = false}) {
      final decl = sunPosition(jd + t).declination;
      final noon = midDay(t);
      final x = (-dsin(angle) - dsin(decl) * dsin(latitude)) / (dcos(decl) * dcos(latitude));
      if (x < -1 || x > 1) return double.nan;
      final tt = darccos(x) / 15.0;
      return noon + (ccw ? -tt : tt);
    }

    double asrTime(int factor, double t) {
      final decl = sunPosition(jd + t).declination;
      final angle = -darccot(factor + dtan((latitude - decl).abs()));
      return sunAngleTime(angle, t);
    }

    // Local-solar-time hours, refined over two iterations.
    var h = _Hours(5, 6, 12, 12, 13, 18, 18, 18);
    for (var i = 0; i < 2; i++) {
      double p(double v) => (v.isNaN ? 12 : v) / 24;
      final noon = midDay(p(h.noon));
      h = _Hours(
        sunAngleTime(method.fajrAngle, p(h.fajr), ccw: true),
        sunAngleTime(riseSet, p(h.sunrise), ccw: true),
        noon,
        noon,
        asrTime(params.madhab.asrShadowFactor, p(h.asr)),
        sunAngleTime(riseSet, p(h.sunset)),
        method.maghribAngle != null ? sunAngleTime(method.maghribAngle!, p(h.maghrib)) : sunAngleTime(riseSet, p(h.sunset)),
        method.ishaAngle != null ? sunAngleTime(method.ishaAngle!, p(h.isha)) : double.nan,
      );
    }

    // Polar day/night: no sunrise or sunset. Fall back to a nominal day so the
    // app keeps working (times will be flagged by being equal to noon ± 6h).
    // This must happen before the fixed-minute rules below, otherwise a NaN
    // sunset would leak into Maghrib/Isha for interval-based methods.
    final polar = h.sunrise.isNaN || h.sunset.isNaN;
    if (polar) {
      h.sunrise = h.noon - 6;
      h.sunset = h.noon + 6;
    }

    // Fixed-minute rules.
    if (method.maghribAngle == null) {
      h.maghrib = h.sunset + method.maghribMinutes / 60.0;
    } else if (polar && h.maghrib.isNaN) {
      h.maghrib = h.sunset;
    }
    if (method.ishaAngle == null) {
      final mins = (params.ramadan && method.id == 4) ? 120 : (method.ishaMinutes ?? 90);
      h.isha = h.maghrib + mins / 60.0;
    }
    h.dhuhr = h.noon + method.dhuhrMinutes / 60.0;
    if (h.asr.isNaN) h.asr = h.noon + (h.sunset - h.noon) / 2;

    _adjustHighLatitudes(h, y, m, d);

    // Convert local solar hours to hours from 00:00 UTC.
    final lngH = longitude / 15.0;
    return _Hours(h.fajr - lngH, h.sunrise - lngH, h.noon - lngH, h.dhuhr - lngH, h.asr - lngH, h.sunset - lngH,
        h.maghrib - lngH, h.isha - lngH);
  }

  void _adjustHighLatitudes(_Hours h, int y, int m, int d) {
    final method = params.method;
    final night = (h.sunrise + 24) - h.sunset;

    if (method.moonsighting && latitude.abs() < 55) {
      final doy = DateTime.utc(y, m, d).difference(DateTime.utc(y, 1, 1)).inDays + 1;
      final safeFajr = h.sunrise - _seasonalMorning(doy, y) / 60.0;
      if (h.fajr.isNaN || safeFajr > h.fajr) h.fajr = safeFajr;
      final safeIsha = h.sunset + _seasonalEvening(doy, y) / 60.0;
      if (h.isha.isNaN || safeIsha < h.isha) h.isha = safeIsha;
      return;
    }

    var rule = params.highLatitudeRule;
    if (method.moonsighting) rule = HighLatitudeRule.oneSeventh;
    final needsFallback = h.fajr.isNaN || h.isha.isNaN || h.maghrib.isNaN;
    if (rule == HighLatitudeRule.none && !needsFallback) return;
    if (rule == HighLatitudeRule.none) rule = HighLatitudeRule.angleBased;

    double portion(double angle) => switch (rule) {
          HighLatitudeRule.middleOfNight => 0.5,
          HighLatitudeRule.oneSeventh => 1 / 7,
          _ => angle / 60.0,
        };

    final fajrPortion = portion(method.fajrAngle) * night;
    if (h.fajr.isNaN || (h.sunrise - h.fajr) > fajrPortion) h.fajr = h.sunrise - fajrPortion;

    if (method.ishaAngle != null) {
      final ishaPortion = portion(method.ishaAngle!) * night;
      if (h.isha.isNaN || (h.isha - h.sunset) > ishaPortion) h.isha = h.sunset + ishaPortion;
    }
    if (method.maghribAngle != null) {
      final mPortion = portion(method.maghribAngle!) * night;
      if (h.maghrib.isNaN || (h.maghrib - h.sunset) > mPortion) h.maghrib = h.sunset + mPortion;
    }
    // Last line of defence: never hand a NaN to the caller (it would throw
    // when converted to a DateTime).
    if (h.fajr.isNaN) h.fajr = h.sunrise - 1.5;
    if (h.maghrib.isNaN) h.maghrib = h.sunset;
    if (h.isha.isNaN) h.isha = h.maghrib + 1.5;
  }

  // Moonsighting Committee (Khalid Shaukat) seasonal twilight, in minutes.
  int _daysSinceSolstice(int dayOfYear, int year) {
    final leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
    final daysInYear = leap ? 366 : 365;
    if (latitude >= 0) {
      var d = dayOfYear + 10;
      if (d >= daysInYear) d -= daysInYear;
      return d;
    }
    var d = dayOfYear - (leap ? 173 : 172);
    if (d < 0) d += daysInYear;
    return d;
  }

  double _seasonal(double a, double b, double c, double dd, int dyy) {
    if (dyy < 91) return a + (b - a) / 91 * dyy;
    if (dyy < 137) return b + (c - b) / 46 * (dyy - 91);
    if (dyy < 183) return c + (dd - c) / 46 * (dyy - 137);
    if (dyy < 229) return dd + (c - dd) / 46 * (dyy - 183);
    if (dyy < 275) return c + (b - c) / 46 * (dyy - 229);
    return b + (a - b) / 91 * (dyy - 275);
  }

  double _seasonalMorning(int doy, int year) {
    final lat = latitude.abs();
    return _seasonal(75 + 28.65 / 55 * lat, 75 + 19.44 / 55 * lat, 75 + 32.74 / 55 * lat, 75 + 48.10 / 55 * lat,
        _daysSinceSolstice(doy, year));
  }

  double _seasonalEvening(int doy, int year) {
    final lat = latitude.abs();
    return _seasonal(75 + 25.60 / 55 * lat, 75 + 2.050 / 55 * lat, 75 - 9.21 / 55 * lat, 75 + 6.14 / 55 * lat,
        _daysSinceSolstice(doy, year));
  }
}
