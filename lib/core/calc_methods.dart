// Calculation methods, schools of jurisprudence (madhab) and related options.
//
// Method ids intentionally match the Aladhan API (`method=` parameter) so the
// same setting drives both the online source and the offline engine.

/// School of jurisprudence. The only *calculation* difference between the
/// Sunni schools is the start of Asr:
///  * Hanafi: when an object's shadow is twice its length (plus the noon shadow).
///  * Shafi'i, Maliki, Hanbali and Ahl al-Hadith: when the shadow equals the
///    object's length (plus the noon shadow). Ahl al-Hadith follow the hadith of
///    Jibril's imamate (Abu Dawud 393, Tirmidhi 149), i.e. the single shadow.
///  * Ja'fari (Shia Ithna-Ashari) also uses a single shadow, and usually the
///    Leva Institute (Qum) or Tehran method with a later Maghrib.
enum Madhab {
  hanafi('Hanafi', 'حنفي', 2),
  shafii("Shafi'i", 'شافعي', 1),
  maliki('Maliki', 'مالكي', 1),
  hanbali('Hanbali', 'حنبلي', 1),
  ahlHadith('Ahl al-Hadith', 'أهل الحديث', 1),
  jafari("Ja'fari", 'جعفري', 1);

  const Madhab(this.label, this.arabic, this.asrShadowFactor);
  final String label;
  final String arabic;

  /// Shadow length multiplier that marks the start of Asr.
  final int asrShadowFactor;

  /// Aladhan `school` parameter: 0 = standard (shadow x1), 1 = Hanafi (x2).
  int get aladhanSchool => asrShadowFactor == 2 ? 1 : 0;

  String get asrRule => asrShadowFactor == 2
      ? 'Asr begins when a shadow is twice an object\'s length (Mithl II)'
      : 'Asr begins when a shadow equals an object\'s length (Mithl I)';

  String get description => switch (this) {
        Madhab.hanafi =>
          'Followers of Imam Abu Hanifa. Later Asr (double shadow). Isha is often '
              'calculated after the white twilight disappears, so an 18° method '
              '(e.g. Karachi) is common.',
        Madhab.shafii =>
          "Followers of Imam al-Shafi'i. Asr at single shadow length (the majority view).",
        Madhab.maliki =>
          'Followers of Imam Malik. Asr at single shadow length (the majority view).',
        Madhab.hanbali =>
          'Followers of Imam Ahmad ibn Hanbal. Asr at single shadow length (the majority view).',
        Madhab.ahlHadith =>
          'Ahl al-Hadith (Ahl-e-Hadith) follow the hadith directly; Asr at single '
              'shadow length, per the hadith of Jibril leading the Prophet ﷺ in prayer.',
        Madhab.jafari =>
          "Shia Ithna-Ashari. Asr at single shadow; pair with the Ja'fari (Qum) or "
              'Tehran method for a later Maghrib.',
      };
}

/// How Fajr/Isha are estimated where twilight never fully ends (high latitudes).
enum HighLatitudeRule {
  none('None', 0),
  middleOfNight('Middle of the night', 1),
  oneSeventh('One-seventh of the night', 2),
  angleBased('Angle-based (recommended)', 3);

  const HighLatitudeRule(this.label, this.aladhanId);
  final String label;
  final int aladhanId;
}

enum MidnightMode {
  standard('Standard (sunset to sunrise)', 0),
  jafari("Ja'fari (sunset to Fajr)", 1);

  const MidnightMode(this.label, this.aladhanId);
  final String label;
  final int aladhanId;
}

class CalcMethod {
  final int id;
  final String name;
  final String region;
  final double fajrAngle;
  final double? ishaAngle;
  final int? ishaMinutes;
  final double? maghribAngle;
  final int maghribMinutes;
  final int dhuhrMinutes;
  final bool jafariMidnight;
  final bool moonsighting;

  const CalcMethod({
    required this.id,
    required this.name,
    required this.region,
    required this.fajrAngle,
    this.ishaAngle,
    this.ishaMinutes,
    this.maghribAngle,
    this.maghribMinutes = 0,
    this.dhuhrMinutes = 0,
    this.jafariMidnight = false,
    this.moonsighting = false,
  });

  String get summary {
    final isha = ishaMinutes != null ? '$ishaMinutes min after Maghrib' : '${_n(ishaAngle!)}°';
    return 'Fajr ${_n(fajrAngle)}° · Isha $isha';
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  static const List<CalcMethod> all = [
    CalcMethod(id: 3, name: 'Muslim World League', region: 'Europe, Far East, worldwide', fajrAngle: 18, ishaAngle: 17),
    CalcMethod(id: 1, name: 'University of Islamic Sciences, Karachi', region: 'Pakistan, India, Bangladesh, Afghanistan', fajrAngle: 18, ishaAngle: 18),
    CalcMethod(id: 2, name: 'Islamic Society of North America (ISNA)', region: 'USA, Canada', fajrAngle: 15, ishaAngle: 15),
    CalcMethod(id: 15, name: 'Moonsighting Committee Worldwide', region: 'UK, North America (seasonal)', fajrAngle: 18, ishaAngle: 18, moonsighting: true),
    CalcMethod(id: 4, name: 'Umm al-Qura University, Makkah', region: 'Saudi Arabia', fajrAngle: 18.5, ishaMinutes: 90),
    CalcMethod(id: 5, name: 'Egyptian General Authority of Survey', region: 'Egypt, Africa, Levant', fajrAngle: 19.5, ishaAngle: 17.5),
    CalcMethod(id: 8, name: 'Gulf Region', region: 'Gulf states', fajrAngle: 19.5, ishaMinutes: 90),
    CalcMethod(id: 16, name: 'Dubai', region: 'United Arab Emirates', fajrAngle: 18.2, ishaAngle: 18.2),
    CalcMethod(id: 9, name: 'Kuwait', region: 'Kuwait', fajrAngle: 18, ishaAngle: 17.5),
    CalcMethod(id: 10, name: 'Qatar', region: 'Qatar', fajrAngle: 18, ishaMinutes: 90),
    CalcMethod(id: 23, name: 'Ministry of Awqaf, Jordan', region: 'Jordan', fajrAngle: 18, ishaAngle: 18, maghribMinutes: 5),
    CalcMethod(id: 13, name: 'Diyanet İşleri Başkanlığı', region: 'Turkey', fajrAngle: 18, ishaAngle: 17),
    CalcMethod(id: 17, name: 'JAKIM', region: 'Malaysia', fajrAngle: 20, ishaAngle: 18),
    CalcMethod(id: 11, name: 'Majlis Ugama Islam Singapura', region: 'Singapore, Brunei', fajrAngle: 20, ishaAngle: 18),
    CalcMethod(id: 20, name: 'Kementerian Agama (KEMENAG)', region: 'Indonesia', fajrAngle: 20, ishaAngle: 18),
    CalcMethod(id: 12, name: 'Union des Organisations Islamiques de France', region: 'France', fajrAngle: 12, ishaAngle: 12),
    CalcMethod(id: 14, name: 'Spiritual Administration of Muslims of Russia', region: 'Russia', fajrAngle: 16, ishaAngle: 15),
    CalcMethod(id: 18, name: 'Tunisia', region: 'Tunisia', fajrAngle: 18, ishaAngle: 18),
    CalcMethod(id: 19, name: 'Algeria', region: 'Algeria', fajrAngle: 18, ishaAngle: 17),
    CalcMethod(id: 21, name: 'Morocco', region: 'Morocco', fajrAngle: 19, ishaAngle: 17),
    CalcMethod(id: 22, name: 'Comunidade Islâmica de Lisboa', region: 'Portugal', fajrAngle: 18, ishaMinutes: 77, maghribMinutes: 3),
    CalcMethod(id: 7, name: 'Institute of Geophysics, Tehran', region: 'Iran (Shia)', fajrAngle: 17.7, ishaAngle: 14, maghribAngle: 4.5, jafariMidnight: true),
    CalcMethod(id: 0, name: "Shia Ithna-Ashari (Leva Institute, Qum)", region: 'Shia communities', fajrAngle: 16, ishaAngle: 14, maghribAngle: 4, jafariMidnight: true),
  ];

  static CalcMethod byId(int id) => all.firstWhere((m) => m.id == id, orElse: () => all.first);

  /// Sensible default method for an ISO 3166 alpha-2 country code.
  static int suggestForCountry(String? cc) {
    switch ((cc ?? '').toUpperCase()) {
      case 'PK':
      case 'IN':
      case 'BD':
      case 'AF':
      case 'NP':
      case 'LK':
        return 1;
      case 'US':
      case 'CA':
        return 2;
      case 'GB':
      case 'IE':
        return 15;
      case 'SA':
      case 'YE':
        return 4;
      case 'EG':
      case 'SD':
      case 'LY':
      case 'SY':
      case 'LB':
      case 'PS':
        return 5;
      case 'IR':
        return 7;
      case 'AE':
        return 16;
      case 'OM':
      case 'BH':
        return 8;
      case 'KW':
        return 9;
      case 'QA':
        return 10;
      case 'JO':
        return 23;
      case 'TR':
        return 13;
      case 'MY':
        return 17;
      case 'SG':
      case 'BN':
        return 11;
      case 'ID':
        return 20;
      case 'FR':
        return 12;
      case 'RU':
        return 14;
      case 'TN':
        return 18;
      case 'DZ':
        return 19;
      case 'MA':
        return 21;
      case 'PT':
        return 22;
      default:
        return 3;
    }
  }
}
