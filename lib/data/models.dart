import 'package:flutter/material.dart';

import '../core/calc_methods.dart';
import '../core/prayer_models.dart';

T _enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

int _int(Object? v, int fallback) => v is num ? v.toInt() : fallback;
double _dbl(Object? v, double fallback) => v is num ? v.toDouble() : fallback;
bool _bool(Object? v, bool fallback) => v is bool ? v : fallback;
String _str(Object? v, String fallback) => v is String ? v : fallback;

// ---------------------------------------------------------------------------
// Location
// ---------------------------------------------------------------------------

enum LocationSource { gps, search, manual, ip, mosque }

class LocationInfo {
  final String name;
  final String country;
  final String countryCode;
  final double latitude;
  final double longitude;
  final String timezone;
  final LocationSource source;

  const LocationInfo({
    required this.name,
    required this.country,
    required this.countryCode,
    required this.latitude,
    required this.longitude,
    required this.timezone,
    required this.source,
  });

  String get display => country.isEmpty || name == country ? name : '$name, $country';
  String get coords => '${latitude.toStringAsFixed(4)}°, ${longitude.toStringAsFixed(4)}°';

  LocationInfo copyWith({String? name, String? country, String? countryCode, String? timezone, LocationSource? source}) =>
      LocationInfo(
        name: name ?? this.name,
        country: country ?? this.country,
        countryCode: countryCode ?? this.countryCode,
        latitude: latitude,
        longitude: longitude,
        timezone: timezone ?? this.timezone,
        source: source ?? this.source,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'country': country,
        'cc': countryCode,
        'lat': latitude,
        'lng': longitude,
        'tz': timezone,
        'src': source.name,
      };

  static LocationInfo? fromJson(Object? j) {
    if (j is! Map) return null;
    final lat = j['lat'], lng = j['lng'];
    // A location without usable coordinates is worse than none: the app would
    // silently show times for the wrong place.
    if (lat is! num || lng is! num || lat.abs() > 90 || lng.abs() > 180) return null;
    return LocationInfo(
      name: _str(j['name'], 'My location'),
      country: _str(j['country'], ''),
      countryCode: _str(j['cc'], ''),
      latitude: _dbl(j['lat'], 21.4225),
      longitude: _dbl(j['lng'], 39.8262),
      timezone: _str(j['tz'], ''),
      source: _enumByName(LocationSource.values, j['src'], LocationSource.manual),
    );
  }
}

// ---------------------------------------------------------------------------
// Alerts
// ---------------------------------------------------------------------------

enum AlertStyle {
  off('Off', Icons.notifications_off_outlined),
  notification('Notification', Icons.notifications_active_outlined),
  alarm('Full alarm', Icons.alarm_rounded);

  const AlertStyle(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Built-in sounds. `system` = the device's default alarm tone (Android) or
/// default chime (Windows). `custom` uses [AlertConfig.customSound].
enum AlertSound {
  chime('Soft chime'),
  bells('Gentle bells'),
  dawn('Dawn melody'),
  alarm('Classic alarm'),
  system('System default'),
  silent('Silent'),
  custom('Custom file…');

  const AlertSound(this.label);
  final String label;
}

/// Keys for everything that can raise an alert.
enum AlertKey {
  fajr('Fajr', Icons.nights_stay_rounded),
  sunrise('Sunrise (Fajr ends)', Icons.wb_twilight_rounded),
  dhuhr('Dhuhr', Icons.wb_sunny_rounded),
  asr('Asr', Icons.sunny_snowing),
  maghrib('Maghrib', Icons.wb_twilight),
  isha('Isha', Icons.bedtime_rounded),
  tahajjud('Tahajjud (last third)', Icons.auto_awesome_rounded),
  duha('Ishraq / Duha', Icons.light_mode_rounded),
  suhoor('Sehri / Suhoor', Icons.free_breakfast_rounded),
  forbidden('Prohibited times', Icons.do_not_disturb_on_rounded),
  friday('Friday · Surah al-Kahf', Icons.menu_book_rounded),
  iftar('Iftar', Icons.restaurant_rounded),

  /// Friday's Dhuhr (Jumu'ah) when it has its own alert settings.
  jumuah("Jumu'ah (Friday)", Icons.groups_rounded);

  const AlertKey(this.label, this.icon);
  final String label;
  final IconData icon;

  static AlertKey forPrayer(Prayer p) => switch (p) {
        Prayer.fajr => AlertKey.fajr,
        Prayer.sunrise => AlertKey.sunrise,
        Prayer.dhuhr => AlertKey.dhuhr,
        Prayer.asr => AlertKey.asr,
        Prayer.maghrib => AlertKey.maghrib,
        Prayer.isha => AlertKey.isha,
      };

  bool get isPrayer => (index <= AlertKey.isha.index && this != AlertKey.sunrise) || this == AlertKey.jumuah;
  Prayer? get prayer => switch (this) {
        AlertKey.fajr => Prayer.fajr,
        AlertKey.sunrise => Prayer.sunrise,
        AlertKey.dhuhr || AlertKey.jumuah => Prayer.dhuhr,
        AlertKey.asr => Prayer.asr,
        AlertKey.maghrib => Prayer.maghrib,
        AlertKey.isha => Prayer.isha,
        _ => null,
      };
}

class AlertConfig {
  final AlertStyle style;
  final AlertSound sound;
  final String customSound;
  final bool vibrate;

  /// Reminder N minutes before the time (0 = off). For the five prayers this
  /// is "before azan".
  final int preMinutes;

  // The five prayers can ring at any combination of the times below.

  /// Ring at the azan: the planned mosque's own azan, else the start of the
  /// prayer time.
  final bool atAdhan;

  /// Ring at the jamat of the mosque planned for the prayer.
  final bool atIqamah;

  /// Remind N minutes before that jamat (0 = off).
  final int iqamahReminder;

  /// Ring at a fixed clock time every day (minutes after local midnight).
  final int? customMinutes;

  /// Jamat alerts for every saved mosque, not only the planned one.
  final bool allMosques;

  /// Mosques left out of [allMosques] (ids).
  final List<String> skipMosques;

  /// Reminders use the alert style too (otherwise they are notifications
  /// whenever one of the ring times is also chosen).
  final bool fullReminders;

  /// Custom message shown in the notification / alarm (empty = default).
  final String message;

  const AlertConfig({
    this.style = AlertStyle.notification,
    this.sound = AlertSound.chime,
    this.customSound = '',
    this.vibrate = true,
    this.preMinutes = 0,
    this.atAdhan = true,
    this.atIqamah = false,
    this.iqamahReminder = 0,
    this.customMinutes,
    this.allMosques = false,
    this.skipMosques = const [],
    this.fullReminders = false,
    this.message = '',
  });

  bool get enabled => style != AlertStyle.off;

  AlertConfig copyWith({
    AlertStyle? style,
    AlertSound? sound,
    String? customSound,
    bool? vibrate,
    int? preMinutes,
    bool? atAdhan,
    bool? atIqamah,
    int? iqamahReminder,
    int? customMinutes,
    bool clearCustomTime = false,
    bool? allMosques,
    List<String>? skipMosques,
    bool? fullReminders,
    String? message,
  }) =>
      AlertConfig(
        style: style ?? this.style,
        sound: sound ?? this.sound,
        customSound: customSound ?? this.customSound,
        vibrate: vibrate ?? this.vibrate,
        preMinutes: preMinutes ?? this.preMinutes,
        atAdhan: atAdhan ?? this.atAdhan,
        atIqamah: atIqamah ?? this.atIqamah,
        iqamahReminder: iqamahReminder ?? this.iqamahReminder,
        customMinutes: clearCustomTime ? null : (customMinutes ?? this.customMinutes),
        allMosques: allMosques ?? this.allMosques,
        skipMosques: skipMosques ?? this.skipMosques,
        fullReminders: fullReminders ?? this.fullReminders,
        message: message ?? this.message,
      );

  Map<String, dynamic> toJson() => {
        'style': style.name,
        'sound': sound.name,
        'custom': customSound,
        'vib': vibrate,
        'pre': preMinutes,
        'adhan': atAdhan,
        'iqamah': atIqamah,
        'iqr': iqamahReminder,
        'at': customMinutes,
        'allM': allMosques,
        'skipM': skipMosques,
        'fullR': fullReminders,
        'msg': message,
      };

  static AlertConfig fromJson(Object? j, AlertConfig fallback) {
    if (j is! Map) return fallback;
    final atIqamah = _bool(j['iqamah'], false);
    final at = j['at'];
    return AlertConfig(
      style: _enumByName(AlertStyle.values, j['style'], fallback.style),
      sound: _enumByName(AlertSound.values, j['sound'], fallback.sound),
      customSound: _str(j['custom'], ''),
      vibrate: _bool(j['vib'], fallback.vibrate),
      preMinutes: _int(j['pre'], fallback.preMinutes).clamp(0, 240),
      // Older data had "ring at iqamah instead of adhan" as a single switch.
      atAdhan: _bool(j['adhan'], !atIqamah),
      atIqamah: atIqamah,
      iqamahReminder: _int(j['iqr'], 0).clamp(0, 120),
      customMinutes: at is num ? at.toInt().clamp(0, 24 * 60 - 1) : null,
      allMosques: _bool(j['allM'], false),
      skipMosques: j['skipM'] is List ? (j['skipM'] as List).whereType<String>().toList() : const [],
      fullReminders: _bool(j['fullR'], false),
      message: _str(j['msg'], ''),
    );
  }

  static AlertConfig defaultFor(AlertKey k) => switch (k) {
        AlertKey.fajr => const AlertConfig(style: AlertStyle.alarm, sound: AlertSound.dawn, preMinutes: 0),
        AlertKey.dhuhr || AlertKey.asr || AlertKey.maghrib || AlertKey.isha => const AlertConfig(),
        AlertKey.sunrise => const AlertConfig(style: AlertStyle.notification, preMinutes: 15, sound: AlertSound.chime),
        AlertKey.tahajjud => const AlertConfig(style: AlertStyle.off, sound: AlertSound.bells),
        AlertKey.duha => const AlertConfig(style: AlertStyle.off),
        AlertKey.suhoor => const AlertConfig(style: AlertStyle.alarm, sound: AlertSound.bells, preMinutes: 30),
        AlertKey.forbidden => const AlertConfig(style: AlertStyle.off, sound: AlertSound.silent),
        AlertKey.friday => const AlertConfig(style: AlertStyle.notification, preMinutes: 120),
        AlertKey.iftar => const AlertConfig(style: AlertStyle.notification, preMinutes: 20),
        AlertKey.jumuah => const AlertConfig(iqamahReminder: 30),
      };
}

// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------

enum AppPalette {
  sky('Sky', Color(0xFF0EA5E9)),
  azure('Azure', Color(0xFF2563EB)),
  ocean('Ocean', Color(0xFF0369A1)),
  lagoon('Lagoon', Color(0xFF0891B2)),
  periwinkle('Periwinkle', Color(0xFF4F6BED));

  const AppPalette(this.label, this.seed);
  final String label;
  final Color seed;
}

/// Columns of the monthly timetable, in the order they are shown.
enum TimetableColumn {
  sehri('Sehri', 'Sehri ends'),
  fajr('Fajr', 'Fajr'),
  sunrise('Rise', 'Sunrise'),
  dhuhr('Dhuhr', 'Dhuhr'),
  asr('Asr', 'Asr'),
  sunset('Set', 'Sunset'),
  iftar('Iftar', 'Iftar'),
  maghrib('Maghrib', 'Maghrib'),
  isha('Isha', 'Isha');

  const TimetableColumn(this.short, this.label);

  /// Column heading.
  final String short;
  final String label;

  bool get isSun => this == sunrise || this == sunset;
  bool get isFasting => this == sehri || this == iftar;

  static const defaults = <TimetableColumn>{fajr, sunrise, dhuhr, asr, maghrib, isha};
}

enum DataSource {
  api('Online · Aladhan API', 'Accurate, official tables; cached for offline use'),
  offline('Offline · built-in engine', 'Calculated on-device, works without internet');

  const DataSource(this.label, this.detail);
  final String label;
  final String detail;
}

class AppSettings {
  // Appearance
  final ThemeMode themeMode;
  final AppPalette palette;
  final bool pureBlack;
  final bool use24h;
  final bool showSeconds;
  final bool showArabic;
  final bool dynamicSky;
  final bool haptics;

  /// App-wide text size multiplier (0.85 – 1.3).
  final double textScale;

  // Today screen sections
  final bool showFasting;
  final bool showSunPath;
  final bool showProhibited;
  final bool showExtraTimes;

  /// Columns shown in the monthly timetable.
  final Set<TimetableColumn> timetableColumns;

  // Location
  final LocationInfo? location;
  final bool autoLocation;

  // Calculation
  final DataSource source;
  final int methodId;
  final bool autoMethod;
  final Madhab madhab;
  final HighLatitudeRule highLatRule;
  final Map<Prayer, int> adjustments;
  final int forbiddenSunrise;
  final int forbiddenZawal;
  final int forbiddenSunset;
  final bool showNaflMakruh;
  final int imsakMinutes;
  final int hijriAdjust;
  final bool hijriAfterMaghrib;

  // Alerts
  final Map<AlertKey, AlertConfig> alerts;
  final int snoozeMinutes;
  final int alarmDuration;
  final bool suhoorOnlyRamadan;
  final bool persistentNotification;
  final bool alarmClockMode;

  /// Start alarms quietly and raise the volume over the first 30 seconds.
  final bool fadeInAlarm;

  // Tracker
  final bool trackExtras;
  final bool askAfterPrayer;

  // Windows
  final bool launchAtStartup;
  final bool startMinimized;
  final bool closeToTray;
  final bool popupOnTop;

  final bool onboarded;

  /// The default mosque, used for every prayer that has no choice of its own.
  final String? activeMosqueId;

  /// The usual mosque for individual prayers (overrides the default one).
  final Map<Prayer, MosqueChoice> prayerMosques;

  /// One-off choices for a single date, keyed by `yyyy-MM-dd`.
  final Map<String, Map<Prayer, MosqueChoice>> dayMosques;

  /// Where Jumu'ah is prayed on Fridays: a mosque or a custom jamat time.
  /// Null follows the usual Dhuhr mosque.
  final MosqueChoice? jumuahMosque;

  /// Fridays use the separate Jumu'ah alert ([AlertKey.jumuah]) instead of
  /// the Dhuhr alert.
  final bool jumuahOwnAlert;

  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.palette = AppPalette.sky,
    this.pureBlack = false,
    this.use24h = false,
    this.showSeconds = true,
    this.showArabic = true,
    this.dynamicSky = true,
    this.haptics = true,
    this.textScale = 1.0,
    this.showFasting = true,
    this.showSunPath = true,
    this.showProhibited = true,
    this.showExtraTimes = true,
    this.timetableColumns = TimetableColumn.defaults,
    this.location,
    this.autoLocation = false,
    this.source = DataSource.api,
    this.methodId = 3,
    this.autoMethod = true,
    this.madhab = Madhab.hanafi,
    this.highLatRule = HighLatitudeRule.angleBased,
    this.adjustments = const {},
    this.forbiddenSunrise = 15,
    this.forbiddenZawal = 15,
    this.forbiddenSunset = 15,
    this.showNaflMakruh = true,
    this.imsakMinutes = 10,
    this.hijriAdjust = 0,
    this.hijriAfterMaghrib = false,
    this.alerts = const {},
    this.snoozeMinutes = 5,
    this.alarmDuration = 3,
    this.suhoorOnlyRamadan = true,
    this.persistentNotification = false,
    this.alarmClockMode = true,
    this.fadeInAlarm = false,
    this.trackExtras = true,
    this.askAfterPrayer = true,
    this.launchAtStartup = true,
    this.startMinimized = true,
    this.closeToTray = true,
    this.popupOnTop = true,
    this.onboarded = false,
    this.activeMosqueId,
    this.prayerMosques = const {},
    this.dayMosques = const {},
    this.jumuahMosque,
    this.jumuahOwnAlert = false,
  });

  CalcMethod get method => CalcMethod.byId(methodId);
  AlertConfig alert(AlertKey k) => alerts[k] ?? AlertConfig.defaultFor(k);

  /// The alert that applies to prayer [p] on [date]: on Fridays Dhuhr uses
  /// the Jumu'ah alert when it has its own settings.
  AlertKey alertKeyFor(Prayer p, DateTime date) =>
      p == Prayer.dhuhr && date.weekday == DateTime.friday && jumuahOwnAlert ? AlertKey.jumuah : AlertKey.forPrayer(p);
  int adjust(Prayer p) => adjustments[p] ?? 0;

  AppSettings copyWith({
    ThemeMode? themeMode,
    AppPalette? palette,
    bool? pureBlack,
    bool? use24h,
    bool? showSeconds,
    bool? showArabic,
    bool? dynamicSky,
    bool? haptics,
    double? textScale,
    bool? showFasting,
    bool? showSunPath,
    bool? showProhibited,
    bool? showExtraTimes,
    Set<TimetableColumn>? timetableColumns,
    LocationInfo? location,
    bool? autoLocation,
    DataSource? source,
    int? methodId,
    bool? autoMethod,
    Madhab? madhab,
    HighLatitudeRule? highLatRule,
    Map<Prayer, int>? adjustments,
    int? forbiddenSunrise,
    int? forbiddenZawal,
    int? forbiddenSunset,
    bool? showNaflMakruh,
    int? imsakMinutes,
    int? hijriAdjust,
    bool? hijriAfterMaghrib,
    Map<AlertKey, AlertConfig>? alerts,
    int? snoozeMinutes,
    int? alarmDuration,
    bool? suhoorOnlyRamadan,
    bool? persistentNotification,
    bool? alarmClockMode,
    bool? fadeInAlarm,
    bool? trackExtras,
    bool? askAfterPrayer,
    bool? launchAtStartup,
    bool? startMinimized,
    bool? closeToTray,
    bool? popupOnTop,
    bool? onboarded,
    String? activeMosqueId,
    bool clearActiveMosque = false,
    Map<Prayer, MosqueChoice>? prayerMosques,
    Map<String, Map<Prayer, MosqueChoice>>? dayMosques,
    MosqueChoice? jumuahMosque,
    bool clearJumuahMosque = false,
    bool? jumuahOwnAlert,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        palette: palette ?? this.palette,
        pureBlack: pureBlack ?? this.pureBlack,
        use24h: use24h ?? this.use24h,
        showSeconds: showSeconds ?? this.showSeconds,
        showArabic: showArabic ?? this.showArabic,
        dynamicSky: dynamicSky ?? this.dynamicSky,
        haptics: haptics ?? this.haptics,
        textScale: textScale ?? this.textScale,
        showFasting: showFasting ?? this.showFasting,
        showSunPath: showSunPath ?? this.showSunPath,
        showProhibited: showProhibited ?? this.showProhibited,
        showExtraTimes: showExtraTimes ?? this.showExtraTimes,
        timetableColumns: timetableColumns ?? this.timetableColumns,
        location: location ?? this.location,
        autoLocation: autoLocation ?? this.autoLocation,
        source: source ?? this.source,
        methodId: methodId ?? this.methodId,
        autoMethod: autoMethod ?? this.autoMethod,
        madhab: madhab ?? this.madhab,
        highLatRule: highLatRule ?? this.highLatRule,
        adjustments: adjustments ?? this.adjustments,
        forbiddenSunrise: forbiddenSunrise ?? this.forbiddenSunrise,
        forbiddenZawal: forbiddenZawal ?? this.forbiddenZawal,
        forbiddenSunset: forbiddenSunset ?? this.forbiddenSunset,
        showNaflMakruh: showNaflMakruh ?? this.showNaflMakruh,
        imsakMinutes: imsakMinutes ?? this.imsakMinutes,
        hijriAdjust: hijriAdjust ?? this.hijriAdjust,
        hijriAfterMaghrib: hijriAfterMaghrib ?? this.hijriAfterMaghrib,
        alerts: alerts ?? this.alerts,
        snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
        alarmDuration: alarmDuration ?? this.alarmDuration,
        suhoorOnlyRamadan: suhoorOnlyRamadan ?? this.suhoorOnlyRamadan,
        persistentNotification: persistentNotification ?? this.persistentNotification,
        alarmClockMode: alarmClockMode ?? this.alarmClockMode,
        fadeInAlarm: fadeInAlarm ?? this.fadeInAlarm,
        trackExtras: trackExtras ?? this.trackExtras,
        askAfterPrayer: askAfterPrayer ?? this.askAfterPrayer,
        launchAtStartup: launchAtStartup ?? this.launchAtStartup,
        startMinimized: startMinimized ?? this.startMinimized,
        closeToTray: closeToTray ?? this.closeToTray,
        popupOnTop: popupOnTop ?? this.popupOnTop,
        onboarded: onboarded ?? this.onboarded,
        activeMosqueId: clearActiveMosque ? null : (activeMosqueId ?? this.activeMosqueId),
        prayerMosques: prayerMosques ?? this.prayerMosques,
        dayMosques: dayMosques ?? this.dayMosques,
        jumuahMosque: clearJumuahMosque ? null : (jumuahMosque ?? this.jumuahMosque),
        jumuahOwnAlert: jumuahOwnAlert ?? this.jumuahOwnAlert,
      );

  AppSettings withAlert(AlertKey k, AlertConfig c) => copyWith(alerts: {...alerts, k: c});
  AppSettings withAdjust(Prayer p, int v) => copyWith(adjustments: {...adjustments, p: v});

  /// Sets the usual mosque for [p]; null goes back to the default mosque.
  AppSettings withPrayerMosque(Prayer p, MosqueChoice? c) {
    final m = {...prayerMosques};
    if (c == null) {
      m.remove(p);
    } else {
      m[p] = c;
    }
    return copyWith(prayerMosques: m);
  }

  /// Sets the mosque for [p] on one date only; null goes back to the usual one.
  AppSettings withDayMosque(String dayKey, Prayer p, MosqueChoice? c) {
    final day = <Prayer, MosqueChoice>{...?dayMosques[dayKey]};
    if (c == null) {
      day.remove(p);
    } else {
      day[p] = c;
    }
    final all = {...dayMosques};
    if (day.isEmpty) {
      all.remove(dayKey);
    } else {
      all[dayKey] = day;
    }
    return copyWith(dayMosques: all);
  }

  /// Drops every choice that points at the mosque [id] (it was deleted) and
  /// every one-off choice for a date before [fromDayKey].
  AppSettings withoutMosqueChoices({String? id, String? fromDayKey}) {
    bool keep(MosqueChoice c) => id == null || c.mosqueId != id;
    final jm = jumuahMosque;
    final days = <String, Map<Prayer, MosqueChoice>>{};
    for (final e in dayMosques.entries) {
      if (fromDayKey != null && e.key.compareTo(fromDayKey) < 0) continue;
      final day = {
        for (final x in e.value.entries)
          if (keep(x.value)) x.key: x.value,
      };
      if (day.isNotEmpty) days[e.key] = day;
    }
    return copyWith(
      prayerMosques: {
        for (final x in prayerMosques.entries)
          if (keep(x.value)) x.key: x.value,
      },
      dayMosques: days,
      clearJumuahMosque: jm != null && !keep(jm),
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'palette': palette.name,
        'pureBlack': pureBlack,
        'use24h': use24h,
        'showSeconds': showSeconds,
        'showArabic': showArabic,
        'dynamicSky': dynamicSky,
        'haptics': haptics,
        'textScale': textScale,
        'showFasting': showFasting,
        'showSunPath': showSunPath,
        'showProhibited': showProhibited,
        'showExtraTimes': showExtraTimes,
        'timetableColumns': [for (final col in TimetableColumn.values) if (timetableColumns.contains(col)) col.name],
        'location': location?.toJson(),
        'autoLocation': autoLocation,
        'source': source.name,
        'methodId': methodId,
        'autoMethod': autoMethod,
        'madhab': madhab.name,
        'highLatRule': highLatRule.name,
        'adjustments': {for (final e in adjustments.entries) e.key.name: e.value},
        'forbiddenSunrise': forbiddenSunrise,
        'forbiddenZawal': forbiddenZawal,
        'forbiddenSunset': forbiddenSunset,
        'showNaflMakruh': showNaflMakruh,
        'imsakMinutes': imsakMinutes,
        'hijriAdjust': hijriAdjust,
        'hijriAfterMaghrib': hijriAfterMaghrib,
        'alerts': {for (final e in alerts.entries) e.key.name: e.value.toJson()},
        'snoozeMinutes': snoozeMinutes,
        'alarmDuration': alarmDuration,
        'suhoorOnlyRamadan': suhoorOnlyRamadan,
        'persistentNotification': persistentNotification,
        'alarmClockMode': alarmClockMode,
        'fadeInAlarm': fadeInAlarm,
        'trackExtras': trackExtras,
        'askAfterPrayer': askAfterPrayer,
        'launchAtStartup': launchAtStartup,
        'startMinimized': startMinimized,
        'closeToTray': closeToTray,
        'popupOnTop': popupOnTop,
        'onboarded': onboarded,
        'activeMosqueId': activeMosqueId,
        'prayerMosques': {for (final e in prayerMosques.entries) e.key.name: e.value.toJson()},
        'dayMosques': {
          for (final d in dayMosques.entries) d.key: {for (final e in d.value.entries) e.key.name: e.value.toJson()},
        },
        'jumuahMosque': jumuahMosque?.toJson(),
        'jumuahOwnAlert': jumuahOwnAlert,
      };

  static AppSettings fromJson(Map<String, dynamic> j) {
    const d = AppSettings();
    final adj = <Prayer, int>{};
    final aj = j['adjustments'];
    if (aj is Map) {
      for (final p in Prayer.values) {
        if (aj[p.name] is num) adj[p] = (aj[p.name] as num).toInt();
      }
    }
    final alerts = <AlertKey, AlertConfig>{};
    final al = j['alerts'];
    if (al is Map) {
      for (final k in AlertKey.values) {
        if (al[k.name] != null) alerts[k] = AlertConfig.fromJson(al[k.name], AlertConfig.defaultFor(k));
      }
    }
    Map<Prayer, MosqueChoice> choices(Object? m) {
      final out = <Prayer, MosqueChoice>{};
      if (m is! Map) return out;
      for (final p in Prayer.fard) {
        final c = MosqueChoice.fromJson(m[p.name]);
        if (c != null) out[p] = c;
      }
      return out;
    }

    // An empty or unreadable column list falls back to the standard columns.
    final tc = j['timetableColumns'];
    final columns = <TimetableColumn>{
      if (tc is List)
        for (final col in TimetableColumn.values)
          if (tc.contains(col.name)) col,
    };
    final dayMosques = <String, Map<Prayer, MosqueChoice>>{};
    final dm = j['dayMosques'];
    if (dm is Map) {
      for (final e in dm.entries) {
        final day = choices(e.value);
        if (e.key is String && day.isNotEmpty) dayMosques[e.key as String] = day;
      }
    }
    return AppSettings(
      themeMode: _enumByName(ThemeMode.values, j['themeMode'], d.themeMode),
      palette: _enumByName(AppPalette.values, j['palette'], d.palette),
      pureBlack: _bool(j['pureBlack'], d.pureBlack),
      use24h: _bool(j['use24h'], d.use24h),
      showSeconds: _bool(j['showSeconds'], d.showSeconds),
      showArabic: _bool(j['showArabic'], d.showArabic),
      dynamicSky: _bool(j['dynamicSky'], d.dynamicSky),
      haptics: _bool(j['haptics'], d.haptics),
      textScale: _dbl(j['textScale'], d.textScale).clamp(0.85, 1.3).toDouble(),
      showFasting: _bool(j['showFasting'], d.showFasting),
      showSunPath: _bool(j['showSunPath'], d.showSunPath),
      showProhibited: _bool(j['showProhibited'], d.showProhibited),
      showExtraTimes: _bool(j['showExtraTimes'], d.showExtraTimes),
      timetableColumns: columns.isEmpty ? d.timetableColumns : columns,
      location: LocationInfo.fromJson(j['location']),
      autoLocation: _bool(j['autoLocation'], d.autoLocation),
      source: _enumByName(DataSource.values, j['source'], d.source),
      methodId: _int(j['methodId'], d.methodId),
      autoMethod: _bool(j['autoMethod'], d.autoMethod),
      madhab: _enumByName(Madhab.values, j['madhab'], d.madhab),
      highLatRule: _enumByName(HighLatitudeRule.values, j['highLatRule'], d.highLatRule),
      adjustments: adj,
      forbiddenSunrise: _int(j['forbiddenSunrise'], d.forbiddenSunrise).clamp(5, 30),
      forbiddenZawal: _int(j['forbiddenZawal'], d.forbiddenZawal).clamp(1, 30),
      forbiddenSunset: _int(j['forbiddenSunset'], d.forbiddenSunset).clamp(5, 30),
      showNaflMakruh: _bool(j['showNaflMakruh'], d.showNaflMakruh),
      imsakMinutes: _int(j['imsakMinutes'], d.imsakMinutes).clamp(0, 30),
      hijriAdjust: _int(j['hijriAdjust'], d.hijriAdjust).clamp(-3, 3),
      hijriAfterMaghrib: _bool(j['hijriAfterMaghrib'], d.hijriAfterMaghrib),
      alerts: alerts,
      snoozeMinutes: _int(j['snoozeMinutes'], d.snoozeMinutes).clamp(1, 30),
      alarmDuration: _int(j['alarmDuration'], d.alarmDuration).clamp(1, 30),
      suhoorOnlyRamadan: _bool(j['suhoorOnlyRamadan'], d.suhoorOnlyRamadan),
      persistentNotification: _bool(j['persistentNotification'], d.persistentNotification),
      alarmClockMode: _bool(j['alarmClockMode'], d.alarmClockMode),
      fadeInAlarm: _bool(j['fadeInAlarm'], d.fadeInAlarm),
      trackExtras: _bool(j['trackExtras'], d.trackExtras),
      askAfterPrayer: _bool(j['askAfterPrayer'], d.askAfterPrayer),
      launchAtStartup: _bool(j['launchAtStartup'], d.launchAtStartup),
      startMinimized: _bool(j['startMinimized'], d.startMinimized),
      closeToTray: _bool(j['closeToTray'], d.closeToTray),
      popupOnTop: _bool(j['popupOnTop'], d.popupOnTop),
      onboarded: _bool(j['onboarded'], d.onboarded),
      activeMosqueId: j['activeMosqueId'] is String ? j['activeMosqueId'] as String : null,
      prayerMosques: choices(j['prayerMosques']),
      dayMosques: dayMosques,
      jumuahMosque: MosqueChoice.fromJson(j['jumuahMosque']),
      jumuahOwnAlert: _bool(j['jumuahOwnAlert'], d.jumuahOwnAlert),
    );
  }
}

// ---------------------------------------------------------------------------
// Mosques
// ---------------------------------------------------------------------------

/// Where one prayer is prayed in congregation: at a saved mosque, at a one-off
/// time, or nowhere (no jamat is shown and alerts follow the azan).
class MosqueChoice {
  final String? mosqueId;

  /// A one-off jamat time in minutes after local midnight.
  final int? customMinutes;

  const MosqueChoice.mosque(String id)
      : mosqueId = id,
        customMinutes = null;
  const MosqueChoice.time(int minutes)
      : mosqueId = null,
        customMinutes = minutes;
  const MosqueChoice.none()
      : mosqueId = null,
        customMinutes = null;

  bool get isNone => mosqueId == null && customMinutes == null;

  Map<String, dynamic> toJson() => {'m': mosqueId, 't': customMinutes};

  static MosqueChoice? fromJson(Object? j) {
    if (j is! Map) return null;
    final m = j['m'], t = j['t'];
    if (m is String && m.isNotEmpty) return MosqueChoice.mosque(m);
    if (t is num) return MosqueChoice.time(t.toInt().clamp(0, 24 * 60 - 1));
    return const MosqueChoice.none();
  }

  @override
  bool operator ==(Object other) =>
      other is MosqueChoice && other.mosqueId == mosqueId && other.customMinutes == customMinutes;

  @override
  int get hashCode => Object.hash(mosqueId, customMinutes);
}

/// When a mosque calls the azan: at the calculated prayer time, some minutes
/// after (or before) it, or at a fixed clock time.
enum AzanMode { calculated, offset, fixed }

class AzanRule {
  final AzanMode mode;

  /// Minutes after the calculated time (negative = before it).
  final int offsetMinutes;
  final int fixedMinutes; // minutes after local midnight
  const AzanRule({this.mode = AzanMode.calculated, this.offsetMinutes = 0, this.fixedMinutes = 0});

  bool get isCalculated => mode == AzanMode.calculated;

  AzanRule copyWith({AzanMode? mode, int? offsetMinutes, int? fixedMinutes}) => AzanRule(
        mode: mode ?? this.mode,
        offsetMinutes: offsetMinutes ?? this.offsetMinutes,
        fixedMinutes: fixedMinutes ?? this.fixedMinutes,
      );

  Map<String, dynamic> toJson() => {'mode': mode.name, 'off': offsetMinutes, 'fix': fixedMinutes};
  static AzanRule fromJson(Object? j) => j is Map
      ? AzanRule(
          mode: _enumByName(AzanMode.values, j['mode'], AzanMode.calculated),
          offsetMinutes: _int(j['off'], 0).clamp(-60, 180),
          fixedMinutes: _int(j['fix'], 0).clamp(0, 24 * 60 - 1),
        )
      : const AzanRule();
}

/// When the jamat (congregation) starts: some minutes after the mosque's
/// azan, or at a fixed clock time.
enum IqamahMode { offset, fixed }

class IqamahRule {
  final IqamahMode mode;
  final int offsetMinutes;
  final int fixedMinutes; // minutes after local midnight
  const IqamahRule({this.mode = IqamahMode.offset, this.offsetMinutes = 15, this.fixedMinutes = 0});

  IqamahRule copyWith({IqamahMode? mode, int? offsetMinutes, int? fixedMinutes}) => IqamahRule(
        mode: mode ?? this.mode,
        offsetMinutes: offsetMinutes ?? this.offsetMinutes,
        fixedMinutes: fixedMinutes ?? this.fixedMinutes,
      );

  Map<String, dynamic> toJson() => {'mode': mode.name, 'off': offsetMinutes, 'fix': fixedMinutes};
  static IqamahRule fromJson(Object? j, IqamahRule fb) => j is Map
      ? IqamahRule(
          mode: _enumByName(IqamahMode.values, j['mode'], fb.mode),
          offsetMinutes: _int(j['off'], fb.offsetMinutes),
          fixedMinutes: _int(j['fix'], fb.fixedMinutes),
        )
      : fb;

  static const defaults = {
    Prayer.fajr: IqamahRule(offsetMinutes: 20),
    Prayer.dhuhr: IqamahRule(offsetMinutes: 15),
    Prayer.asr: IqamahRule(offsetMinutes: 15),
    Prayer.maghrib: IqamahRule(offsetMinutes: 5),
    Prayer.isha: IqamahRule(offsetMinutes: 15),
  };
}

class Mosque {
  final String id;
  final String name;
  final String address;
  final double? latitude;
  final double? longitude;
  final Map<Prayer, IqamahRule> iqamah;

  /// The mosque's own azan times (missing = the calculated prayer time).
  final Map<Prayer, AzanRule> azan;

  /// Jumu'ah jamat times in minutes after midnight. The first one is the
  /// jamat you attend; the others are listed for reference.
  final List<int> jumuah;

  /// Jumu'ah azan in minutes after midnight (null = the Dhuhr azan rule).
  final int? jumuahAzan;
  final String notes;
  final int colorIndex;

  const Mosque({
    required this.id,
    required this.name,
    this.address = '',
    this.latitude,
    this.longitude,
    this.iqamah = IqamahRule.defaults,
    this.azan = const {},
    this.jumuah = const [],
    this.jumuahAzan,
    this.notes = '',
    this.colorIndex = 0,
  });

  bool get hasLocation => latitude != null && longitude != null;
  IqamahRule rule(Prayer p) => iqamah[p] ?? IqamahRule.defaults[p] ?? const IqamahRule();
  AzanRule azanRule(Prayer p) => azan[p] ?? const AzanRule();

  Mosque copyWith({
    String? name,
    String? address,
    double? latitude,
    double? longitude,
    bool clearLocation = false,
    Map<Prayer, IqamahRule>? iqamah,
    Map<Prayer, AzanRule>? azan,
    List<int>? jumuah,
    int? jumuahAzan,
    bool clearJumuahAzan = false,
    String? notes,
    int? colorIndex,
  }) =>
      Mosque(
        id: id,
        name: name ?? this.name,
        address: address ?? this.address,
        latitude: clearLocation ? null : (latitude ?? this.latitude),
        longitude: clearLocation ? null : (longitude ?? this.longitude),
        iqamah: iqamah ?? this.iqamah,
        azan: azan ?? this.azan,
        jumuah: jumuah ?? this.jumuah,
        jumuahAzan: clearJumuahAzan ? null : (jumuahAzan ?? this.jumuahAzan),
        notes: notes ?? this.notes,
        colorIndex: colorIndex ?? this.colorIndex,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'lat': latitude,
        'lng': longitude,
        'iqamah': {for (final e in iqamah.entries) e.key.name: e.value.toJson()},
        'azan': {for (final e in azan.entries) if (!e.value.isCalculated) e.key.name: e.value.toJson()},
        'jumuah': jumuah,
        'jumuahAzan': jumuahAzan,
        'notes': notes,
        'color': colorIndex,
      };

  static Mosque fromJson(Map j) {
    final iq = <Prayer, IqamahRule>{};
    final ij = j['iqamah'];
    for (final p in Prayer.fard) {
      iq[p] = IqamahRule.fromJson(ij is Map ? ij[p.name] : null, IqamahRule.defaults[p]!);
    }
    final az = <Prayer, AzanRule>{};
    final aj = j['azan'];
    if (aj is Map) {
      for (final p in Prayer.fard) {
        final r = AzanRule.fromJson(aj[p.name]);
        if (!r.isCalculated) az[p] = r;
      }
    }
    final ja = j['jumuahAzan'];
    return Mosque(
      id: _str(j['id'], DateTime.now().microsecondsSinceEpoch.toString()),
      name: _str(j['name'], 'Mosque'),
      address: _str(j['address'], ''),
      latitude: j['lat'] is num ? (j['lat'] as num).toDouble() : null,
      longitude: j['lng'] is num ? (j['lng'] as num).toDouble() : null,
      iqamah: iq,
      azan: az,
      jumuah: (j['jumuah'] is List) ? (j['jumuah'] as List).whereType<num>().map((e) => e.toInt()).toList() : const [],
      jumuahAzan: ja is num ? ja.toInt().clamp(0, 24 * 60 - 1) : null,
      notes: _str(j['notes'], ''),
      colorIndex: _int(j['color'], 0),
    );
  }
}

// ---------------------------------------------------------------------------
// Tracker
// ---------------------------------------------------------------------------

enum PrayerStatus {
  none('Not marked', Icons.radio_button_unchecked, Color(0xFF94A3B8)),
  jamaah('In jamat', Icons.groups_rounded, Color(0xFF0EA5E9)),
  onTime('On time', Icons.check_circle_rounded, Color(0xFF22C55E)),
  late('Late', Icons.schedule_rounded, Color(0xFFF59E0B)),
  qada('Made up (qada)', Icons.replay_circle_filled_rounded, Color(0xFF8B5CF6)),
  missed('Missed', Icons.cancel_rounded, Color(0xFFEF4444));

  const PrayerStatus(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;

  bool get prayed => this == jamaah || this == onTime || this == late || this == qada;
}

/// One day in the Sawm (fasting) log.
enum FastStatus {
  none('Not marked', Icons.radio_button_unchecked, Color(0xFF94A3B8)),
  planned('Planning to fast', Icons.event_available_rounded, Color(0xFF0EA5E9)),
  fasted('Fasted', Icons.check_circle_rounded, Color(0xFF22C55E)),
  qada('Fasted · make-up (qada)', Icons.replay_circle_filled_rounded, Color(0xFF8B5CF6)),
  missed('Missed', Icons.cancel_rounded, Color(0xFFEF4444)),
  excused('Excused (travel, illness…)', Icons.healing_rounded, Color(0xFFF59E0B));

  const FastStatus(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;

  /// A fast was kept that day.
  bool get kept => this == fasted || this == qada;

  /// A fast is kept or intended, so Sehri / Iftar reminders apply.
  bool get fasting => kept || this == planned;

  /// A Ramadan fast that still has to be made up.
  bool get owed => this == missed || this == excused;
}

enum ExtraDeed {
  witr('Witr'),
  tahajjud('Tahajjud'),
  duha('Duha'),
  sunnah('Sunnah rawatib'),
  quran('Quran'),
  fast('Fasting');

  const ExtraDeed(this.label);
  final String label;
}

class DayRecord {
  final Map<Prayer, PrayerStatus> prayers;
  final Set<ExtraDeed> extras;
  const DayRecord({this.prayers = const {}, this.extras = const {}});

  PrayerStatus status(Prayer p) => prayers[p] ?? PrayerStatus.none;
  int get prayedCount => Prayer.fard.where((p) => status(p).prayed).length;
  bool get isEmpty => prayers.values.every((s) => s == PrayerStatus.none) && extras.isEmpty;

  DayRecord withStatus(Prayer p, PrayerStatus s) => DayRecord(prayers: {...prayers, p: s}, extras: extras);
  DayRecord toggleExtra(ExtraDeed e) =>
      DayRecord(prayers: prayers, extras: extras.contains(e) ? ({...extras}..remove(e)) : {...extras, e});

  Map<String, dynamic> toJson() => {
        'p': {for (final e in prayers.entries) if (e.value != PrayerStatus.none) e.key.name: e.value.name},
        'x': extras.map((e) => e.name).toList(),
      };

  static DayRecord fromJson(Object? j) {
    if (j is! Map) return const DayRecord();
    final p = <Prayer, PrayerStatus>{};
    final pj = j['p'];
    if (pj is Map) {
      for (final pr in Prayer.fard) {
        final s = pj[pr.name];
        if (s != null) p[pr] = _enumByName(PrayerStatus.values, s, PrayerStatus.none);
      }
    }
    final x = <ExtraDeed>{};
    if (j['x'] is List) {
      for (final n in j['x'] as List) {
        for (final e in ExtraDeed.values) {
          if (e.name == n) x.add(e);
        }
      }
    }
    return DayRecord(prayers: p, extras: x);
  }
}
