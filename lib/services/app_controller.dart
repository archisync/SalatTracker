import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/calc_methods.dart';
import '../core/hijri.dart';
import '../core/prayer_models.dart';
import '../data/models.dart';
import 'alarm_planner.dart';
import 'api_service.dart';
import 'platform_bridge.dart';
import 'prayer_repository.dart';

/// Snapshot of where we are in the prayer day.
class PrayerMoment {
  final Prayer? current;
  final DateTime? currentStart;
  final DateTime? currentEnd;
  final Prayer next;
  final DateTime nextAt;
  final PrayerDay nextDay;
  final TimeWindow? forbidden;
  final double progress;

  const PrayerMoment({
    required this.current,
    required this.currentStart,
    required this.currentEnd,
    required this.next,
    required this.nextAt,
    required this.nextDay,
    required this.forbidden,
    required this.progress,
  });
}

class TasbihState {
  final int count;
  final int target;
  final int dhikr;
  final int lifetime;
  final bool afterPrayerMode;
  const TasbihState({this.count = 0, this.target = 33, this.dhikr = 0, this.lifetime = 0, this.afterPrayerMode = false});

  TasbihState copyWith({int? count, int? target, int? dhikr, int? lifetime, bool? afterPrayerMode}) => TasbihState(
        count: count ?? this.count,
        target: target ?? this.target,
        dhikr: dhikr ?? this.dhikr,
        lifetime: lifetime ?? this.lifetime,
        afterPrayerMode: afterPrayerMode ?? this.afterPrayerMode,
      );

  Map<String, dynamic> toJson() =>
      {'count': count, 'target': target, 'dhikr': dhikr, 'lifetime': lifetime, 'apm': afterPrayerMode};
  static TasbihState fromJson(Object? j) => j is Map
      ? TasbihState(
          count: (j['count'] as num?)?.toInt() ?? 0,
          target: (j['target'] as num?)?.toInt() ?? 33,
          dhikr: (j['dhikr'] as num?)?.toInt() ?? 0,
          lifetime: (j['lifetime'] as num?)?.toInt() ?? 0,
          afterPrayerMode: j['apm'] == true,
        )
      : const TasbihState();
}

class AppController extends ChangeNotifier {
  AppController._(this._prefs, this.api)
      : repo = PrayerRepository(_prefs, api);

  final SharedPreferences _prefs;
  final ApiService api;
  final PrayerRepository repo;

  static const _kSettings = 'settings_v1';
  static const _kMosques = 'mosques_v1';
  static const _kTracker = 'tracker_v1';
  static const _kQada = 'qada_v1';
  static const _kTasbih = 'tasbih_v1';
  static const _kSawm = 'sawm_v1';
  static const _kLastSync = 'last_sync_v1';
  static const backupVersion = 1;

  AppSettings settings = const AppSettings();
  List<Mosque> mosques = [];
  Map<String, DayRecord> tracker = {};
  Map<Prayer, int> qada = {};
  TasbihState tasbih = const TasbihState();

  /// The fasting log, keyed by `yyyy-MM-dd`.
  Map<String, FastStatus> sawm = {};

  /// Fasts still owed from before the log was kept (added to the count).
  int sawmOwedExtra = 0;
  String deviceTimezone = 'UTC';

  late TimeZoneHelper tzh;
  PrayerDay? yesterday;
  PrayerDay? today;
  PrayerDay? tomorrow;

  bool syncing = false;
  String? syncError;
  DateTime? lastSync;

  /// Ticks once per second (UTC). Widgets showing countdowns listen to this
  /// instead of rebuilding the whole tree.
  final ValueNotifier<DateTime> clock = ValueNotifier(DateTime.now().toUtc());

  /// Alarm currently ringing inside the app (Windows, or Android test).
  final ValueNotifier<AlarmEvent?> ringing = ValueNotifier(null);

  Timer? _ticker;
  Timer? _scheduleDebounce;
  Timer? _autoStop;
  Timer? _fadeIn;
  bool _resyncPending = false;
  List<AlarmEvent> _events = [];
  // Snoozed alarms live outside [_events] so a reschedule cannot drop them.
  final List<AlarmEvent> _snoozed = [];
  // Keyed by id + time: ids are positional within the rolling day window.
  final Set<String> _fired = {};
  DateTime? _lastOnlineAttempt;

  bool get hasLocation => settings.location != null;

  Mosque? mosqueById(String? id) {
    if (id == null) return null;
    for (final m in mosques) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// The default mosque: used for every prayer without a choice of its own.
  Mosque? get activeMosque => mosqueById(settings.activeMosqueId);

  // -------------------------------------------------------------------------
  // Startup
  // -------------------------------------------------------------------------

  static Future<AppController> create() async {
    final prefs = await SharedPreferences.getInstance();
    final c = AppController._(prefs, ApiService());
    await c._init();
    return c;
  }

  Future<void> _init() async {
    tzdata.initializeTimeZones();
    try {
      deviceTimezone = (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(deviceTimezone));
    } catch (_) {
      deviceTimezone = 'UTC';
    }
    tzh = TimeZoneHelper.forName(deviceTimezone);
    _load();
    // Discard settings and credentials left by the retired backup provider.
    for (final key in const ['gdrive_v1', 'gdrive_desktop_token_v1']) {
      if (_prefs.containsKey(key)) await _prefs.remove(key);
    }
    _rebuildDays();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    if (Platform.isWindows) {
      WindowsBridge.init();
      WindowsBridge.trayActions.listen(_onTrayAction);
      unawaited(_applyWindowsSettings());
    }
    _scheduleAlarms(immediate: true);
    unawaited(syncOnline());
    if (settings.autoLocation && settings.location?.source == LocationSource.gps) {
      unawaited(useDeviceLocation(silent: true));
    }
  }

  void _load() {
    try {
      final s = _prefs.getString(_kSettings);
      if (s != null) settings = AppSettings.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {}
    try {
      final m = _prefs.getString(_kMosques);
      if (m != null) mosques = (jsonDecode(m) as List).whereType<Map>().map(Mosque.fromJson).toList();
    } catch (_) {}
    try {
      final t = _prefs.getString(_kTracker);
      if (t != null) {
        tracker = {
          for (final e in (jsonDecode(t) as Map).entries)
            if (_isDayKey(e.key)) e.key as String: DayRecord.fromJson(e.value),
        };
      }
    } catch (_) {}
    try {
      final q = _prefs.getString(_kQada);
      if (q != null) {
        final j = jsonDecode(q) as Map;
        qada = {for (final p in Prayer.fard) if (j[p.name] is num) p: (j[p.name] as num).toInt()};
      }
    } catch (_) {}
    // One-off mosque choices for days that have passed are no longer needed.
    final now = DateTime.now();
    settings = settings.withoutMosqueChoices(fromDayKey: TimeFmt.key(DateTime(now.year, now.month, now.day - 2)));
    tasbih = TasbihState.fromJson(_tryDecode(_prefs.getString(_kTasbih)));
    _readSawm(_tryDecode(_prefs.getString(_kSawm)));
    final ls = _prefs.getInt(_kLastSync);
    if (ls != null) lastSync = DateTime.fromMillisecondsSinceEpoch(ls);
  }

  static final _dayKey = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static bool _isDayKey(Object? k) => k is String && _dayKey.hasMatch(k);

  static Object? _tryDecode(String? s) {
    if (s == null) return null;
    try {
      return jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  bool _disposed = false;

  /// Async work (sync, scheduling) may finish after the controller is gone.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _scheduleDebounce?.cancel();
    _autoStop?.cancel();
    _fadeIn?.cancel();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Days & moments
  // -------------------------------------------------------------------------

  void _rebuildDays() {
    final loc = settings.location;
    if (loc == null) {
      today = yesterday = tomorrow = null;
      return;
    }
    tzh = TimeZoneHelper.forName(loc.timezone.isEmpty ? deviceTimezone : loc.timezone);
    final d = tzh.today();
    today = repo.build(settings, loc, tzh, d);
    yesterday = repo.build(settings, loc, tzh, DateTime(d.year, d.month, d.day - 1));
    tomorrow = repo.build(settings, loc, tzh, DateTime(d.year, d.month, d.day + 1));
  }

  PrayerDay? dayFor(DateTime localDate) {
    final loc = settings.location;
    if (loc == null) return null;
    return repo.build(settings, loc, tzh, localDate);
  }

  List<PrayerDay> daysFrom(DateTime start, int count) {
    final loc = settings.location;
    if (loc == null) return const [];
    return [for (var i = 0; i < count; i++) repo.build(settings, loc, tzh, DateTime(start.year, start.month, start.day + i))];
  }

  PrayerMoment? momentAt(DateTime now) {
    final t = today, y = yesterday, tm = tomorrow;
    if (t == null || y == null || tm == null) return null;
    final seq = <(Prayer, DateTime, PrayerDay)>[
      (Prayer.isha, y[Prayer.isha], y),
      for (final p in Prayer.values) (p, t[p], t),
      (Prayer.fajr, tm[Prayer.fajr], tm),
      (Prayer.sunrise, tm[Prayer.sunrise], tm),
    ];
    Prayer? current;
    DateTime? start;
    DateTime? end;
    for (var i = 0; i < seq.length - 1; i++) {
      if (!now.isBefore(seq[i].$2) && now.isBefore(seq[i + 1].$2)) {
        // Between sunrise and Dhuhr there is no obligatory prayer (Duha period).
        current = seq[i].$1 == Prayer.sunrise ? null : seq[i].$1;
        start = seq[i].$2;
        end = seq[i + 1].$2;
        break;
      }
    }
    final next = seq.firstWhere((e) => e.$2.isAfter(now) && e.$1 != Prayer.sunrise, orElse: () => seq.last);
    final from = start ?? y[Prayer.isha];
    final total = next.$2.difference(from).inSeconds;
    final done = now.difference(from).inSeconds;
    return PrayerMoment(
      current: current,
      currentStart: start,
      currentEnd: end,
      next: next.$1,
      nextAt: next.$2,
      nextDay: next.$3,
      forbidden: t.forbiddenAt(now) ?? tm.forbiddenAt(now),
      progress: total <= 0 ? 0 : (done / total).clamp(0.0, 1.0),
    );
  }

  HijriDate get hijriNow {
    final t = today;
    if (t == null) return HijriDate.fromGregorian(DateTime.now(), adjustDays: settings.hijriAdjust);
    if (settings.hijriAfterMaghrib && clock.value.isAfter(t[Prayer.maghrib]) && tomorrow != null) {
      return tomorrow!.hijri;
    }
    return t.hijri;
  }

  void _tick() {
    final now = DateTime.now().toUtc();
    clock.value = now;
    final t = today;
    if (t != null && settings.location != null) {
      final localToday = tzh.today(now);
      if (localToday != t.date) {
        _rebuildDays();
        _scheduleAlarms();
        notifyListeners();
        // A long-running instance (e.g. in the Windows tray) eventually runs
        // past the cached months; this is a no-op while they are still cached.
        unawaited(syncOnline());
      }
    }
    if (Platform.isWindows) _checkWindowsAlarms(now);
    // Retry online sync every 30 minutes if it previously failed. `force`
    // clears the failure memo, otherwise the retry would skip every month.
    if (syncError != null &&
        settings.source == DataSource.api &&
        (_lastOnlineAttempt == null || now.difference(_lastOnlineAttempt!) > const Duration(minutes: 30))) {
      unawaited(syncOnline(force: true));
    }
  }

  // -------------------------------------------------------------------------
  // Settings & persistence
  // -------------------------------------------------------------------------

  Future<void> updateSettings(AppSettings Function(AppSettings s) fn, {bool reschedule = true}) async {
    final old = settings;
    settings = fn(settings);
    await _prefs.setString(_kSettings, jsonEncode(settings.toJson()));
    final calcChanged = old.methodId != settings.methodId ||
        old.madhab != settings.madhab ||
        old.highLatRule != settings.highLatRule ||
        old.source != settings.source ||
        old.location?.latitude != settings.location?.latitude ||
        old.location?.longitude != settings.location?.longitude;
    _rebuildDays();
    notifyListeners();
    if (reschedule) _scheduleAlarms();
    if (calcChanged) {
      repo.clearFailures();
      unawaited(syncOnline());
    }
    if (Platform.isWindows &&
        (old.launchAtStartup != settings.launchAtStartup ||
            old.startMinimized != settings.startMinimized ||
            old.closeToTray != settings.closeToTray)) {
      unawaited(_applyWindowsSettings());
    }
  }

  Future<void> _applyWindowsSettings() async {
    await WindowsBridge.setLaunchAtStartup(settings.launchAtStartup, settings.startMinimized);
    await WindowsBridge.setCloseToTray(settings.closeToTray);
  }

  Future<void> syncOnline({bool force = false}) async {
    final loc = settings.location;
    if (loc == null || settings.source != DataSource.api) {
      if (syncError != null) {
        syncError = null;
        notifyListeners();
      }
      return;
    }
    if (force) repo.clearFailures();
    if (syncing) {
      // Settings changed while a download was running: run again afterwards
      // so the new method/location is not left on offline values.
      _resyncPending = true;
      return;
    }
    syncing = true;
    _lastOnlineAttempt = DateTime.now().toUtc();
    notifyListeners();
    try {
      final from = tzh.today();
      final used = settings;
      final changed = await repo.ensureOnline(used, loc, DateTime(from.year, from.month, from.day - 1), 35);
      final t = repo.build(used, loc, tzh, from);
      syncError = t.fromApi ? null : 'Could not reach the prayer-times server. Using offline calculation.';
      if (t.fromApi) {
        lastSync = DateTime.now();
        await _prefs.setInt(_kLastSync, lastSync!.millisecondsSinceEpoch);
      }
      if (changed) {
        _rebuildDays();
        _scheduleAlarms();
      }
    } catch (e) {
      syncError = 'Could not update prayer times. Using offline calculation.';
    } finally {
      syncing = false;
      notifyListeners();
      if (_resyncPending) {
        _resyncPending = false;
        unawaited(syncOnline());
      }
    }
  }

  Future<void> clearCacheAndResync() async {
    await repo.clearCache();
    _rebuildDays();
    notifyListeners();
    await syncOnline(force: true);
  }

  // -------------------------------------------------------------------------
  // Location
  // -------------------------------------------------------------------------

  Future<void> setLocation(LocationInfo loc) async {
    var l = loc;
    if (l.timezone.isEmpty) {
      String? zone;
      if (l.source == LocationSource.gps) {
        zone = deviceTimezone;
      } else {
        try {
          zone = await api.timezoneFor(l.latitude, l.longitude);
        } catch (_) {}
      }
      l = l.copyWith(timezone: zone ?? deviceTimezone);
    }
    await updateSettings((s) => s.copyWith(
          location: l,
          methodId: s.autoMethod && l.countryCode.isNotEmpty ? CalcMethod.suggestForCountry(l.countryCode) : null,
        ));
  }

  /// Uses GPS (or Windows location services), falling back to IP geolocation.
  /// Returns an error message, or null on success.
  Future<String?> useDeviceLocation({bool silent = false}) async {
    Position? pos;
    String? err;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        err = 'Location services are turned off.';
      } else {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied && !silent) perm = await Geolocator.requestPermission();
        if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
          err = 'Location permission was denied.';
        } else {
          pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 20)),
          ).catchError((_) async => (await Geolocator.getLastKnownPosition())!);
        }
      }
    } catch (e) {
      err ??= 'Could not get a location fix.';
    }

    if (pos == null) {
      if (silent) return err;
      try {
        final ip = await api.ipLocation();
        if (ip != null) {
          await setLocation(ip);
          return null;
        }
      } catch (_) {}
      return err ?? 'Could not determine your location.';
    }

    final old = settings.location;
    if (silent && old != null && Geolocator.distanceBetween(old.latitude, old.longitude, pos.latitude, pos.longitude) < 3000) {
      return null;
    }
    var name = 'My location', country = '', cc = '';
    try {
      final r = await api.reverseGeocode(pos.latitude, pos.longitude);
      if (r != null) (name, country, cc) = r;
    } catch (_) {}
    await setLocation(LocationInfo(
      name: name,
      country: country,
      countryCode: cc,
      latitude: pos.latitude,
      longitude: pos.longitude,
      timezone: deviceTimezone,
      source: LocationSource.gps,
    ));
    return null;
  }

  // -------------------------------------------------------------------------
  // Mosques
  // -------------------------------------------------------------------------

  Future<void> _saveMosques() => _prefs.setString(_kMosques, jsonEncode(mosques.map((m) => m.toJson()).toList()));

  Future<void> saveMosque(Mosque m) async {
    final i = mosques.indexWhere((x) => x.id == m.id);
    if (i >= 0) {
      mosques[i] = m;
    } else {
      mosques.add(m);
    }
    await _saveMosques();
    if (settings.activeMosqueId == null) {
      await updateSettings((s) => s.copyWith(activeMosqueId: m.id));
    } else {
      notifyListeners();
      _scheduleAlarms();
    }
  }

  Future<void> deleteMosque(String id) async {
    mosques.removeWhere((m) => m.id == id);
    await _saveMosques();
    final wasDefault = settings.activeMosqueId == id;
    final next = mosques.isEmpty ? null : mosques.first.id;
    // Also forgets every per-prayer / per-day choice that used this mosque.
    await updateSettings((s) {
      final cleaned = s.withoutMosqueChoices(id: id);
      if (!wasDefault) return cleaned;
      return next == null ? cleaned.copyWith(clearActiveMosque: true) : cleaned.copyWith(activeMosqueId: next);
    });
  }

  /// [newIndex] is already adjusted for the removed item (onReorderItem).
  Future<void> reorderMosques(int oldIndex, int newIndex) async {
    final m = mosques.removeAt(oldIndex);
    mosques.insert(newIndex, m);
    await _saveMosques();
    notifyListeners();
  }

  Future<void> setActiveMosque(String? id) =>
      updateSettings((s) => id == null ? s.copyWith(clearActiveMosque: true) : s.copyWith(activeMosqueId: id));

  /// Chooses where [prayer] (every prayer when null) is prayed: as the usual
  /// choice when [date] is null, otherwise for that date only. A null [choice]
  /// goes back to the default mosque / the usual choice.
  Future<void> setMosqueChoice({Prayer? prayer, DateTime? date, MosqueChoice? choice}) => updateSettings((s) {
        var out = s;
        for (final p in prayer == null ? Prayer.fard : [prayer]) {
          out = date == null ? out.withPrayerMosque(p, choice) : out.withDayMosque(TimeFmt.key(date), p, choice);
        }
        return out;
      });

  /// The congregation planned for prayer [p] on [day], if any.
  Jamaah? jamaahFor(PrayerDay day, Prayer p) => IqamahCalc.resolve(settings, mosques, day, p, tzh);

  /// Jamat time at [mosque], or at the mosque planned for the prayer.
  DateTime? iqamahFor(PrayerDay day, Prayer p, [Mosque? mosque]) =>
      mosque != null ? IqamahCalc.time(mosque, day, p, tzh) : jamaahFor(day, p)?.at;

  /// Azan time at [mosque] (its own azan, else the calculated time).
  DateTime azanFor(PrayerDay day, Prayer p, Mosque mosque) => IqamahCalc.azan(mosque, day, p, tzh);

  /// The next Friday from today (today itself when it is a Friday).
  DateTime get nextFriday {
    final d = tzh.today();
    return DateTime(d.year, d.month, d.day + (DateTime.friday - d.weekday + 7) % 7);
  }

  /// Every alert planned for prayer [p] on [day], earliest first (empty when
  /// its alert is off).
  List<PrayerAlert> alertsFor(PrayerDay day, Prayer p) =>
      AlarmPlanner.prayerAlerts(s: settings, mosques: mosques, day: day, p: p, tzh: tzh);

  String nextMosqueName() {
    var n = mosques.length + 1;
    while (mosques.any((m) => m.name == 'Mosque $n')) {
      n++;
    }
    return 'Mosque $n';
  }

  // -------------------------------------------------------------------------
  // Tracker, qada & tasbih
  // -------------------------------------------------------------------------

  DayRecord record(DateTime date) => tracker[TimeFmt.key(date)] ?? const DayRecord();

  Future<void> _saveTracker() =>
      _prefs.setString(_kTracker, jsonEncode({for (final e in tracker.entries) if (!e.value.isEmpty) e.key: e.value.toJson()}));

  Future<void> setStatus(DateTime date, Prayer p, PrayerStatus s) async {
    final k = TimeFmt.key(date);
    final before = record(date).status(p);
    tracker[k] = record(date).withStatus(p, s);
    // Keep the qada counter in sync: a missed prayer adds one; making it up removes one.
    if (s == PrayerStatus.missed && before != PrayerStatus.missed) {
      qada[p] = (qada[p] ?? 0) + 1;
    } else if (before == PrayerStatus.missed && s != PrayerStatus.missed) {
      qada[p] = ((qada[p] ?? 0) - 1).clamp(0, 1 << 30);
    }
    await _saveTracker();
    await _saveQada();
    notifyListeners();
  }

  /// A prayer can only be marked once its time has begun.
  bool canMark(DateTime date, Prayer p) {
    final today = tzh.today();
    if (date.isAfter(today)) return false;
    if (date.isBefore(today)) return true;
    final t = this.today;
    return t == null || !t[p].isAfter(DateTime.now().toUtc());
  }

  /// Marks every still-unmarked prayer of [date] that has already begun.
  Future<int> markAllPrayed(DateTime date, PrayerStatus s) async {
    var rec = record(date);
    var n = 0;
    for (final p in Prayer.fard) {
      if (rec.status(p) == PrayerStatus.none && canMark(date, p)) {
        rec = rec.withStatus(p, s);
        n++;
      }
    }
    if (n == 0) return 0;
    tracker[TimeFmt.key(date)] = rec;
    await _saveTracker();
    notifyListeners();
    return n;
  }

  /// The most recent prayer that began at least 20 minutes ago, if it has not
  /// been marked yet ("Did you pray …?" prompt on the Today screen).
  ({DateTime date, Prayer prayer})? pendingPrompt(DateTime now) {
    if (!settings.askAfterPrayer) return null;
    final t = today, y = yesterday;
    if (t == null || y == null) return null;
    final cutoff = now.subtract(const Duration(minutes: 20));
    for (final p in Prayer.fard.reversed) {
      if (!t[p].isAfter(cutoff)) {
        return record(t.date).status(p) == PrayerStatus.none ? (date: t.date, prayer: p) : null;
      }
    }
    // Before today's Fajr: last night's Isha.
    return record(y.date).status(Prayer.isha) == PrayerStatus.none ? (date: y.date, prayer: Prayer.isha) : null;
  }

  Future<void> toggleExtra(DateTime date, ExtraDeed e) async {
    tracker[TimeFmt.key(date)] = record(date).toggleExtra(e);
    await _saveTracker();
    notifyListeners();
  }

  Future<void> _saveQada() => _prefs.setString(_kQada, jsonEncode({for (final e in qada.entries) e.key.name: e.value}));

  Future<void> changeQada(Prayer p, int delta) async {
    qada[p] = ((qada[p] ?? 0) + delta).clamp(0, 100000);
    await _saveQada();
    notifyListeners();
  }

  Future<void> setQada(Prayer p, int value) async {
    qada[p] = value.clamp(0, 100000);
    await _saveQada();
    notifyListeners();
  }

  /// Consecutive days (ending today, or yesterday if today is incomplete)
  /// with all five prayers prayed.
  int get streak {
    var d = tzh.today();
    if (record(d).prayedCount < 5) d = DateTime(d.year, d.month, d.day - 1);
    var n = 0;
    while (record(d).prayedCount == 5) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  int get bestStreak {
    final keys = tracker.keys.toList()..sort();
    var best = 0, run = 0;
    DateTime? prev;
    for (final k in keys) {
      // UTC dates: consecutive local midnights are 23/25 h apart on DST days.
      final d = DateTime.tryParse('${k}T00:00:00Z');
      if (d == null) continue;
      if (tracker[k]!.prayedCount == 5) {
        run = (prev != null && d.difference(prev).inDays == 1) ? run + 1 : 1;
        prev = d;
        if (run > best) best = run;
      } else {
        run = 0;
        prev = null;
      }
    }
    return best;
  }

  Future<void> updateTasbih(TasbihState t) async {
    tasbih = t;
    await _prefs.setString(_kTasbih, jsonEncode(t.toJson()));
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Sawm (fasting) log
  // -------------------------------------------------------------------------

  Map<String, dynamic> _sawmJson() => {
        'days': {for (final e in sawm.entries) if (e.value != FastStatus.none) e.key: e.value.name},
        'extra': sawmOwedExtra,
      };

  void _readSawm(Object? j) {
    sawm = {};
    sawmOwedExtra = 0;
    if (j is! Map) return;
    final days = j['days'];
    if (days is Map) {
      for (final e in days.entries) {
        if (!_isDayKey(e.key)) continue;
        for (final s in FastStatus.values) {
          if (s.name == e.value && s != FastStatus.none) sawm[e.key as String] = s;
        }
      }
    }
    final extra = j['extra'];
    if (extra is num) sawmOwedExtra = extra.toInt().clamp(0, 10000);
  }

  Future<void> _saveSawm() => _prefs.setString(_kSawm, jsonEncode(_sawmJson()));

  FastStatus fast(DateTime date) => sawm[TimeFmt.key(date)] ?? FastStatus.none;

  bool isRamadan(DateTime date) => HijriDate.fromGregorian(date, adjustDays: settings.hijriAdjust).isRamadan;

  Future<void> setFast(DateTime date, FastStatus status) async {
    final k = TimeFmt.key(date);
    if (status == FastStatus.none) {
      sawm.remove(k);
    } else {
      sawm[k] = status;
    }
    await _saveSawm();
    notifyListeners();
    // Planned fast days decide where the Sehri / Iftar reminders ring.
    _scheduleAlarms();
  }

  Future<void> setSawmOwedExtra(int value) async {
    sawmOwedExtra = value.clamp(0, 10000);
    await _saveSawm();
    notifyListeners();
  }

  /// Ramadan fasts still to be made up: the ones logged as missed or excused,
  /// plus the older ones entered by hand, minus the make-up fasts kept.
  int get fastsOwed {
    var owed = sawmOwedExtra;
    for (final e in sawm.entries) {
      if (e.value.owed) owed++;
      if (e.value == FastStatus.qada) owed--;
    }
    return owed < 0 ? 0 : owed;
  }

  /// Dates the user fasts or plans to fast (for the reminders).
  Set<String> get _fastDays => {
        for (final e in sawm.entries)
          if (e.value.fasting) e.key,
      };

  // -------------------------------------------------------------------------
  // Alarms
  // -------------------------------------------------------------------------

  void _scheduleAlarms({bool immediate = false}) {
    _scheduleDebounce?.cancel();
    if (immediate) {
      unawaited(_doSchedule());
    } else {
      _scheduleDebounce = Timer(const Duration(milliseconds: 700), () => unawaited(_doSchedule()));
    }
  }

  Future<void> rescheduleNow() => _doSchedule();

  Future<void> _doSchedule() async {
    final loc = settings.location;
    if (loc == null) {
      _events = [];
      await AndroidBridge.cancelAll();
      notifyListeners();
      return;
    }
    final start = tzh.today();
    final days = daysFrom(DateTime(start.year, start.month, start.day - 1), Platform.isAndroid ? 31 : 3);
    _events = AlarmPlanner.plan(days: days, s: settings, mosques: mosques, tzh: tzh, place: loc.name, fastDays: _fastDays);
    if (Platform.isAndroid) {
      await AndroidBridge.schedule({
        'events': _events.take(600).map((e) => e.toJson()).toList(),
        'days': AlarmPlanner.widgetDays(days, settings, tzh),
        'place': loc.display,
        'config': {
          'snooze': settings.snoozeMinutes,
          'duration': settings.alarmDuration,
          'persistent': settings.persistentNotification,
          'alarmClock': settings.alarmClockMode,
          'fadeIn': settings.fadeInAlarm,
          'h24': settings.use24h,
        },
      });
    } else if (Platform.isWindows) {
      _updateTray();
    }
    // Lets the "Coming up" list refresh once the new plan is in place.
    notifyListeners();
  }

  void _updateTray() {
    final m = momentAt(DateTime.now().toUtc());
    if (m == null) return;
    final label = '${m.next.labelOn(m.nextDay.date)} at ${TimeFmt.hm(tzh.local(m.nextAt), h24: settings.use24h)}';
    unawaited(WindowsBridge.setTrayInfo('Salat Tracker · Next: $label', 'Next: $label', ringing.value != null));
  }

  int _trayCounter = 0;

  void _checkWindowsAlarms(DateTime now) {
    if (++_trayCounter % 30 == 0) _updateTray();
    _snoozed.removeWhere((e) => now.difference(e.at) > const Duration(minutes: 5));
    final due = [..._events.takeWhile((e) => !e.at.isAfter(now)), ..._snoozed.where((e) => !e.at.isAfter(now))];
    for (final e in due) {
      final key = '${e.id}@${e.at.millisecondsSinceEpoch}';
      if (!_fired.add(key)) continue;
      if (_fired.length > 500) _fired.remove(_fired.first);
      // Ignore events that are more than 3 minutes old (e.g. after sleep).
      if (now.difference(e.at) > const Duration(minutes: 3)) continue;
      unawaited(fireAlarm(e));
    }
  }

  String _windowsSoundPath(AlarmEvent e) {
    switch (e.sound) {
      case AlertSound.silent:
        return '';
      case AlertSound.system:
        return 'system';
      case AlertSound.custom:
        return e.customSound.isNotEmpty ? e.customSound : WindowsBridge.assetPath('assets/sounds/chime.wav');
      default:
        return WindowsBridge.assetPath('assets/sounds/${e.sound.name}.wav');
    }
  }

  /// Shows an alarm inside the app (Windows) and plays its sound.
  Future<void> fireAlarm(AlarmEvent e) async {
    if (Platform.isAndroid) {
      await AndroidBridge.testAlarm(e.toJson());
      return;
    }
    final sound = _windowsSoundPath(e);
    await WindowsBridge.notify(e.title, e.body.split('\n').first);
    if (e.style == AlertStyle.alarm) {
      ringing.value = e;
      await WindowsBridge.bringToFront(topmost: settings.popupOnTop);
      _fadeIn?.cancel();
      if (sound.isNotEmpty) {
        await WindowsBridge.playSound(sound, loop: true);
        if (settings.fadeInAlarm && sound != 'system') {
          // Start quietly and reach full volume after about 30 seconds.
          await WindowsBridge.setVolume(150);
          var step = 0;
          _fadeIn = Timer.periodic(const Duration(seconds: 3), (t) {
            step++;
            unawaited(WindowsBridge.setVolume((150 + step * 85).clamp(0, 1000)));
            if (step >= 10) t.cancel();
          });
        }
      }
      _autoStop?.cancel();
      _autoStop = Timer(Duration(minutes: settings.alarmDuration.clamp(1, 30)), () => stopAlarm());
      _updateTray();
    } else if (sound.isNotEmpty) {
      await WindowsBridge.playSound(sound);
    }
  }

  Future<void> stopAlarm() async {
    _autoStop?.cancel();
    _fadeIn?.cancel();
    ringing.value = null;
    await WindowsBridge.stopSound();
    await WindowsBridge.setAlwaysOnTop(false);
    _updateTray();
  }

  Future<void> snoozeAlarm() async {
    final e = ringing.value;
    await stopAlarm();
    if (e == null) return;
    final snoozed = AlarmEvent(
      id: e.id + 7000000 + DateTime.now().second,
      at: DateTime.now().toUtc().add(Duration(minutes: settings.snoozeMinutes)),
      key: e.key,
      title: e.title,
      body: e.body,
      style: e.style,
      sound: e.sound,
      customSound: e.customSound,
      vibrate: e.vibrate,
      heading: e.heading,
      timeLabel: e.timeLabel,
    );
    _snoozed.add(snoozed);
    notifyListeners();
  }

  void _onTrayAction(String action) {
    switch (action) {
      case 'stopAlarm':
        unawaited(stopAlarm());
      case 'testAlarm':
        unawaited(testAlarm(AlertKey.fajr));
    }
  }

  Future<void> testAlarm(AlertKey key) async {
    final c = settings.alert(key);
    final now = DateTime.now().toUtc();
    final e = AlarmEvent(
      id: 999999,
      at: now,
      key: key,
      title: 'Test · ${key.label}',
      body: c.message.isNotEmpty ? c.message : 'This is how your ${key.label} alert will look and sound.',
      style: c.style == AlertStyle.off ? AlertStyle.alarm : c.style,
      sound: c.sound,
      customSound: c.customSound,
      vibrate: c.vibrate,
      heading: key == AlertKey.jumuah ? "Jumu'ah" : (key.prayer?.label ?? key.label),
      timeLabel: TimeFmt.hm(tzh.local(now), h24: settings.use24h),
    );
    await fireAlarm(e);
  }

  List<AlarmEvent> get upcomingEvents {
    final now = DateTime.now().toUtc();
    return [..._events, ..._snoozed].where((e) => e.at.isAfter(now)).toList()..sort((a, b) => a.at.compareTo(b.at));
  }

  // -------------------------------------------------------------------------
  // Backup & restore
  // -------------------------------------------------------------------------

  Map<String, dynamic> _backupData() => {
        'settings': settings.toJson(),
        'mosques': mosques.map((m) => m.toJson()).toList(),
        'tracker': {for (final e in tracker.entries) if (!e.value.isEmpty) e.key: e.value.toJson()},
        'qada': {for (final e in qada.entries) e.key.name: e.value},
        'tasbih': tasbih.toJson(),
        'sawm': _sawmJson(),
      };

  String exportJson() => const JsonEncoder.withIndent('  ').convert({
        'app': 'SalatTracker',
        'backupVersion': backupVersion,
        'exportedAt': DateTime.now().toIso8601String(),
        ..._backupData(),
      });

  String get backupFileName {
    final d = DateTime.now();
    return 'salat-tracker-backup-${TimeFmt.key(d)}.json';
  }

  /// Restores a backup produced by [exportJson]. Throws [FormatException] on
  /// invalid input. Nothing is changed unless the whole file parses.
  Future<void> importJson(String text) async {
    final j = jsonDecode(text);
    if (j is! Map || j['app'] != 'SalatTracker' || j['settings'] is! Map) {
      throw const FormatException('This file is not a Salat Tracker backup.');
    }
    final newSettings = AppSettings.fromJson(Map<String, dynamic>.from(j['settings'] as Map)).copyWith(onboarded: true);
    final newMosques = (j['mosques'] is List) ? (j['mosques'] as List).whereType<Map>().map(Mosque.fromJson).toList() : <Mosque>[];
    final newTracker = <String, DayRecord>{};
    if (j['tracker'] is Map) {
      for (final e in (j['tracker'] as Map).entries) {
        if (_isDayKey(e.key)) newTracker[e.key as String] = DayRecord.fromJson(e.value);
      }
    }
    final newQada = <Prayer, int>{};
    if (j['qada'] is Map) {
      for (final p in Prayer.fard) {
        final v = (j['qada'] as Map)[p.name];
        if (v is num) newQada[p] = v.toInt().clamp(0, 100000);
      }
    }
    mosques = newMosques;
    tracker = newTracker;
    qada = newQada;
    tasbih = TasbihState.fromJson(j['tasbih']);
    _readSawm(j['sawm']);
    await _saveSawm();
    await _saveMosques();
    await _saveTracker();
    await _saveQada();
    await _prefs.setString(_kTasbih, jsonEncode(tasbih.toJson()));
    await updateSettings((_) => newSettings);
  }

  /// Saves a backup file via the native save dialog. Returns true on success.
  Future<bool> exportToFile() async {
    final data = exportJson();
    if (Platform.isAndroid) return AndroidBridge.saveFile(backupFileName, data);
    if (Platform.isWindows) return WindowsBridge.saveFile(backupFileName, data);
    return false;
  }

  /// Opens a backup file via the native open dialog. Returns false if the user
  /// cancelled; throws on invalid content.
  Future<bool> importFromFile() async {
    String? text;
    if (Platform.isAndroid) text = await AndroidBridge.openFile();
    if (Platform.isWindows) text = await WindowsBridge.openFile();
    if (text == null) return false;
    await importJson(text);
    return true;
  }

  Future<void> resetAll() async {
    await _prefs.clear();
    settings = const AppSettings();
    mosques = [];
    tracker = {};
    qada = {};
    tasbih = const TasbihState();
    sawm = {};
    sawmOwedExtra = 0;
    syncError = null;
    lastSync = null;
    _snoozed.clear();
    await repo.clearCache();
    _rebuildDays();
    _scheduleAlarms(immediate: true);
    notifyListeners();
  }
}
