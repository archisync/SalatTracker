// Hijri (Islamic) calendar conversion using the tabular (Kuwaiti) algorithm.
// The result can differ by ±1 day from local moon sighting, so the app exposes
// a user adjustment of up to ±3 days.
class HijriDate {
  final int year;
  final int month;
  final int day;

  const HijriDate(this.year, this.month, this.day);

  static const monthNames = [
    'Muharram',
    'Safar',
    "Rabi' al-Awwal",
    "Rabi' al-Thani",
    'Jumada al-Ula',
    'Jumada al-Akhirah',
    'Rajab',
    "Sha'ban",
    'Ramadan',
    'Shawwal',
    "Dhu al-Qi'dah",
    'Dhu al-Hijjah',
  ];

  static const monthNamesAr = [
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];

  String get monthName => monthNames[month - 1];
  String get monthNameAr => monthNamesAr[month - 1];

  bool get isRamadan => month == 9;

  @override
  String toString() => '$day $monthName $year AH';

  /// Converts a civil date (only Y/M/D are used) to Hijri, shifted by
  /// [adjustDays].
  static HijriDate fromGregorian(DateTime date, {int adjustDays = 0}) {
    final d = DateTime.utc(date.year, date.month, date.day).add(Duration(days: adjustDays));
    final a = (14 - d.month) ~/ 12;
    final y = d.year + 4800 - a;
    final m = d.month + 12 * a - 3;
    final jdn = d.day + (153 * m + 2) ~/ 5 + 365 * y + y ~/ 4 - y ~/ 100 + y ~/ 400 - 32045;

    var l = jdn - 1948440 + 10632;
    final n = (l - 1) ~/ 10631;
    l = l - 10631 * n + 354;
    final j = ((10985 - l) ~/ 5316) * ((50 * l) ~/ 17719) + (l ~/ 5670) * ((43 * l) ~/ 15238);
    l = l - ((30 - j) ~/ 15) * ((17719 * j) ~/ 50) - (j ~/ 16) * ((15238 * j) ~/ 43) + 29;
    final month = (24 * l) ~/ 709;
    final day = l - (709 * month) ~/ 24;
    final year = 30 * n + j - 30;
    return HijriDate(year, month, day);
  }

  /// Notable days, used for gentle reminders on the Today screen.
  String? get occasion {
    if (month == 1 && day == 1) return 'Islamic New Year';
    if (month == 1 && day == 10) return "Day of 'Ashura";
    if (month == 3 && day == 12) return "12 Rabi' al-Awwal";
    if (month == 7 && day == 27) return "27 Rajab";
    if (month == 8 && day == 15) return "15 Sha'ban";
    if (month == 9 && day == 1) return 'First day of Ramadan';
    if (month == 9 && day >= 21 && day.isOdd) return 'Odd night of the last ten — seek Laylat al-Qadr';
    if (month == 10 && day == 1) return 'Eid al-Fitr';
    if (month == 12 && day == 9) return 'Day of Arafah — fasting recommended';
    if (month == 12 && day == 10) return 'Eid al-Adha';
    if (month == 12 && (day == 11 || day == 12 || day == 13)) return 'Days of Tashreeq';
    if (day == 13 || day == 14 || day == 15) return 'White day — sunnah fast (Ayyam al-Bid)';
    return null;
  }
}
