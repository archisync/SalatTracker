// Solar position math used by the offline prayer-time engine.
//
// Based on the well-known algorithms published by PrayTimes.org
// (Hamid Zarrabi-Zadeh) and the U.S. Naval Observatory's approximate
// solar coordinates, which are also what the Aladhan API uses. Accuracy is
// typically within one minute for latitudes below ~60°.
import 'dart:math' as math;

double dtr(double d) => d * math.pi / 180.0;
double rtd(double r) => r * 180.0 / math.pi;

double dsin(double d) => math.sin(dtr(d));
double dcos(double d) => math.cos(dtr(d));
double dtan(double d) => math.tan(dtr(d));
double darcsin(double x) => rtd(math.asin(x));
double darccos(double x) => rtd(math.acos(x));
double darctan2(double y, double x) => rtd(math.atan2(y, x));
double darccot(double x) => rtd(math.atan(1 / x));

double fix(double a, double b) {
  final r = a - b * (a / b).floorToDouble();
  return r < 0 ? r + b : r;
}

double fixAngle(double a) => fix(a, 360);
double fixHour(double a) => fix(a, 24);

/// Julian day number for a Gregorian calendar date (at 0h UT).
double julianDay(int year, int month, int day) {
  if (month <= 2) {
    year -= 1;
    month += 12;
  }
  final a = (year / 100).floor();
  final b = 2 - a + (a / 4).floor();
  return (365.25 * (year + 4716)).floorToDouble() +
      (30.6001 * (month + 1)).floorToDouble() +
      day +
      b -
      1524.5;
}

class SunPosition {
  final double declination;
  final double equationOfTime;
  const SunPosition(this.declination, this.equationOfTime);
}

/// Sun declination (degrees) and equation of time (hours) at Julian day [jd].
SunPosition sunPosition(double jd) {
  final d = jd - 2451545.0;
  final g = fixAngle(357.529 + 0.98560028 * d);
  final q = fixAngle(280.459 + 0.98564736 * d);
  final l = fixAngle(q + 1.915 * dsin(g) + 0.020 * dsin(2 * g));
  final e = 23.439 - 0.00000036 * d;
  final ra = darctan2(dcos(e) * dsin(l), dcos(l)) / 15.0;
  final eqt = q / 15.0 - fixHour(ra);
  final decl = darcsin(dsin(e) * dsin(l));
  return SunPosition(decl, eqt);
}
