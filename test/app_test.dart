import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salat_tracker/app.dart';
import 'package:salat_tracker/core/prayer_models.dart';
import 'package:salat_tracker/data/models.dart';
import 'package:salat_tracker/services/alarm_planner.dart';
import 'package:salat_tracker/services/app_controller.dart';
import 'package:salat_tracker/ui/screens/settings/alerts_settings.dart';
import 'package:salat_tracker/ui/screens/settings/appearance_settings.dart';
import 'package:salat_tracker/ui/screens/settings/backup_settings.dart';
import 'package:salat_tracker/ui/screens/settings/calculation_settings.dart';
import 'package:salat_tracker/ui/screens/settings/jumuah_settings.dart';
import 'package:salat_tracker/ui/screens/settings/location_settings.dart';
import 'package:salat_tracker/ui/screens/settings/system_settings.dart';
import 'package:salat_tracker/ui/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

const dhaka = LocationInfo(
  name: 'Dhaka',
  country: 'Bangladesh',
  countryCode: 'BD',
  latitude: 23.8103,
  longitude: 90.4125,
  timezone: 'Asia/Dhaka',
  source: LocationSource.search,
);

Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File('assets/fonts/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  await load('Poppins', ['Poppins-Regular.ttf', 'Poppins-Medium.ttf', 'Poppins-SemiBold.ttf', 'Poppins-Bold.ttf']);
  await load('Amiri', ['Amiri-Regular.ttf', 'Amiri-Bold.ttf']);
}

Future<AppController> makeController(WidgetTester tester, {
  AppSettings? settings,
  List<Mosque> mosques = const [],
  Map<String, Object> additionalPreferences = const {},
}) async {
  final s = settings ?? const AppSettings(onboarded: true, location: dhaka, source: DataSource.offline);
  SharedPreferences.setMockInitialValues({
    'settings_v1': jsonEncode(s.toJson()),
    'mosques_v1': jsonEncode(mosques.map((m) => m.toJson()).toList()),
    ...additionalPreferences,
  });
  return (await tester.runAsync(AppController.create))!;
}

void main() {
  setUpAll(loadFonts);

  for (final size in const [Size(392, 860), Size(1280, 800)]) {
    for (final dark in [false, true]) {
      testWidgets('renders all main screens at ${size.width.toInt()}px ${dark ? 'dark' : 'light'}', (tester) async {
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);

        final mosque = Mosque(
          id: 'm1',
          name: 'Mosque 1',
          address: 'Gulshan Avenue, Dhaka',
          latitude: 23.79,
          longitude: 90.41,
          jumuah: const [13 * 60 + 30],
        );
        final c = await makeController(
          tester,
          settings: AppSettings(
            onboarded: true,
            location: dhaka,
            source: DataSource.offline,
            activeMosqueId: 'm1',
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          ),
          mosques: [mosque],
        );
        await tester.pumpWidget(SalatTrackerApp(controller: c));
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.textContaining("Today's prayers"), findsOneWidget);
        expect(find.text('Fajr'), findsWidgets);

        // Scroll down Today to lay out every card.
        await tester.scrollUntilVisible(find.text('Prohibited prayer times'), 400, scrollable: find.byType(Scrollable).first);
        expect(find.text('Prohibited prayer times'), findsOneWidget);
        await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -3000));
        await tester.pump(const Duration(milliseconds: 300));

        // Sunrise is not a prayer time: it lives in the sun card, not the list.
        expect(find.text('End of Fajr time'), findsNothing);

        // The Qibla compass is only offered where a compass can exist.
        final qibla = [if (Platform.isAndroid) 'Qibla'];
        if (!Platform.isAndroid) expect(find.text('Qibla'), findsNothing);
        // On phones the Qibla compass is opened from More, not from the bar.
        final labels = size.width >= 840
            ? ['Timetable', 'Mosques', 'Tracker', 'Sawm', ...qibla, 'Tasbih', 'Settings']
            : ['Mosques', 'Tracker', 'Sawm', 'More'];
        for (final l in labels) {
          await tester.tap(find.text(l).last);
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(tester.takeException(), isNull);
        c.dispose();
      });
    }
  }

  testWidgets('settings pages render', (tester) async {
    tester.view.physicalSize = const Size(392, 860) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final c = await makeController(tester);
    for (final page in <Widget>[
      const AppearanceSettingsPage(),
      const LocationSettingsPage(),
      const CalculationSettingsPage(),
      const AdjustmentsPage(),
      const ProhibitedSettingsPage(),
      const HijriSettingsPage(),
      const AlertsSettingsPage(),
      const AlertDetailPage(alertKey: AlertKey.fajr),
      const AlertDetailPage(alertKey: AlertKey.friday),
      const AlertDetailPage(alertKey: AlertKey.jumuah),
      const JumuahSettingsPage(),
      const SystemSettingsPage(),
      const BackupSettingsPage(),
    ]) {
      await tester.pumpWidget(AppScope(controller: c, child: MaterialApp(home: page)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull, reason: page.runtimeType.toString());
    }
    c.dispose();
  });

  testWidgets('onboarding shows when no location', (tester) async {
    final c = await makeController(tester, settings: const AppSettings());
    await tester.pumpWidget(SalatTrackerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Salat Tracker'), findsOneWidget);
    c.dispose();
  });

  testWidgets('backup export/import round-trips all data', (tester) async {
    final c = await makeController(
      tester,
      mosques: [const Mosque(id: 'x', name: 'Mosque 7')],
      additionalPreferences: const {'gdrive_v1': '{}', 'gdrive_desktop_token_v1': '{}'},
    );
    final preferences = (await tester.runAsync(SharedPreferences.getInstance))!;
    expect(preferences.containsKey('gdrive_v1'), isFalse);
    expect(preferences.containsKey('gdrive_desktop_token_v1'), isFalse);
    final day = DateTime(2026, 11, 12);
    await tester.runAsync(() async {
      await c.setStatus(day, Prayer.fajr, PrayerStatus.jamaah);
      await c.setStatus(day, Prayer.asr, PrayerStatus.missed);
      await c.updateSettings((s) => s.copyWith(use24h: true, forbiddenZawal: 7).withAlert(AlertKey.isha, const AlertConfig(message: 'Pray Witr')));
    });
    final json = c.exportJson();
    await tester.runAsync(c.resetAll);
    expect(c.mosques, isEmpty);
    await tester.runAsync(() => c.importJson(json));
    expect(c.mosques.single.name, 'Mosque 7');
    expect(c.record(day).status(Prayer.fajr), PrayerStatus.jamaah);
    expect(c.qada[Prayer.asr], 1);
    expect(c.settings.use24h, isTrue);
    expect(c.settings.forbiddenZawal, 7);
    expect(c.settings.alert(AlertKey.isha).message, 'Pray Witr');
    expect(() => c.importJson('{"hello":1}'), throwsFormatException);
    c.dispose();
  });

  testWidgets('deleting the active mosque falls back to the next one', (tester) async {
    final c = await makeController(
      tester,
      settings: const AppSettings(onboarded: true, location: dhaka, source: DataSource.offline, activeMosqueId: 'a'),
      mosques: [const Mosque(id: 'a', name: 'Mosque A'), const Mosque(id: 'b', name: 'Mosque B')],
    );
    await tester.runAsync(() => c.deleteMosque('a'));
    expect(c.activeMosque?.id, 'b');
    await tester.runAsync(() => c.deleteMosque('b'));
    expect(c.activeMosque, isNull);
    expect(c.settings.activeMosqueId, isNull);
    c.dispose();
  });

  testWidgets('best streak ignores malformed keys and counts consecutive days', (tester) async {
    final c = await makeController(tester);
    final full = {for (final p in Prayer.fard) p: PrayerStatus.onTime};
    c.tracker = {
      '2026-03-28': DayRecord(prayers: full),
      '2026-03-29': DayRecord(prayers: full), // DST change in many zones
      '2026-03-30': DayRecord(prayers: full),
      'not-a-date': DayRecord(prayers: full),
    };
    expect(c.bestStreak, 3);
    c.dispose();
  });

  testWidgets('alarm planner creates future events with iqamah', (tester) async {
    final mosque = Mosque(id: 'm', name: 'Mosque 2', jumuah: const [13 * 60 + 15]);
    final c = await makeController(tester, mosques: [mosque]);
    final days = c.daysFrom(DateTime(2026, 11, 13), 2); // Friday + Saturday
    final s = c.settings
        .copyWith(activeMosqueId: 'm')
        .withAlert(AlertKey.dhuhr, const AlertConfig(iqamahReminder: 10, preMinutes: 5))
        .withAlert(AlertKey.forbidden, const AlertConfig());
    final events = AlarmPlanner.plan(
      days: days,
      s: s,
      mosques: [mosque],
      tzh: c.tzh,
      place: 'Dhaka',
      nowUtc: DateTime.utc(2026, 11, 12),
    );
    expect(events, isNotEmpty);
    expect(events.map((e) => e.id).toSet().length, events.length, reason: 'ids must be unique');
    for (var i = 1; i < events.length; i++) {
      expect(!events[i].at.isBefore(events[i - 1].at), isTrue);
    }
    final jumuahIq = c.tzh.local(IqamahCalc.time(mosque, days.first, Prayer.dhuhr, c.tzh)!);
    expect(jumuahIq.hour * 60 + jumuahIq.minute, 13 * 60 + 15);
    expect(events.any((e) => e.title.startsWith('Jamat in 10 min')), isTrue);
    expect(events.where((e) => e.key == AlertKey.forbidden).length, 6);
    c.dispose();
  });

  testWidgets('each prayer can use its own mosque, and a single day can differ', (tester) async {
    const m1 = Mosque(id: 'm1', name: 'Mosque 1'); // default rules: Dhuhr +15, Isha +15
    const m2 = Mosque(id: 'm2', name: 'Mosque 2', iqamah: {Prayer.dhuhr: IqamahRule(offsetMinutes: 40)});
    final c = await makeController(
      tester,
      settings: const AppSettings(onboarded: true, location: dhaka, source: DataSource.offline, activeMosqueId: 'm1'),
      mosques: [m1, m2],
    );
    final days = c.daysFrom(DateTime(2026, 11, 16), 2); // Monday + Tuesday
    final mon = days[0], tue = days[1];
    Duration afterAdhan(PrayerDay d, Prayer p) => c.jamaahFor(d, p)!.at.difference(d[p]);

    // Nothing chosen: the default mosque everywhere.
    expect(c.jamaahFor(mon, Prayer.dhuhr)!.place, 'Mosque 1');
    expect(afterAdhan(mon, Prayer.dhuhr), const Duration(minutes: 15));

    // Dhuhr is usually prayed at Mosque 2; the other prayers stay at Mosque 1.
    await tester.runAsync(() => c.setMosqueChoice(prayer: Prayer.dhuhr, choice: const MosqueChoice.mosque('m2')));
    expect(c.jamaahFor(mon, Prayer.dhuhr)!.place, 'Mosque 2');
    expect(afterAdhan(tue, Prayer.dhuhr), const Duration(minutes: 40));
    expect(c.jamaahFor(mon, Prayer.isha)!.place, 'Mosque 1');

    // Monday only: Isha at Mosque 2, Asr at a one-off time, Dhuhr nowhere.
    await tester.runAsync(() async {
      await c.setMosqueChoice(prayer: Prayer.isha, date: mon.date, choice: const MosqueChoice.mosque('m2'));
      await c.setMosqueChoice(prayer: Prayer.asr, date: mon.date, choice: const MosqueChoice.time(16 * 60 + 5));
      await c.setMosqueChoice(prayer: Prayer.dhuhr, date: mon.date, choice: const MosqueChoice.none());
    });
    expect(c.jamaahFor(mon, Prayer.isha)!.place, 'Mosque 2');
    expect(c.jamaahFor(mon, Prayer.isha)!.dayOnly, isTrue);
    final asr = c.tzh.local(c.jamaahFor(mon, Prayer.asr)!.at);
    expect(asr.hour * 60 + asr.minute, 16 * 60 + 5);
    expect(c.jamaahFor(mon, Prayer.dhuhr), isNull);
    // Tuesday is untouched.
    expect(c.jamaahFor(tue, Prayer.isha)!.place, 'Mosque 1');
    expect(c.jamaahFor(tue, Prayer.dhuhr)!.place, 'Mosque 2');
    expect(c.jamaahFor(tue, Prayer.asr)!.dayOnly, isFalse);

    // The choices survive a backup round trip.
    final restored = AppSettings.fromJson(jsonDecode(jsonEncode(c.settings.toJson())) as Map<String, dynamic>);
    expect(restored.prayerMosques[Prayer.dhuhr], const MosqueChoice.mosque('m2'));
    expect(restored.dayMosques[TimeFmt.key(mon.date)]![Prayer.asr], const MosqueChoice.time(16 * 60 + 5));
    expect(restored.dayMosques[TimeFmt.key(mon.date)]![Prayer.dhuhr]!.isNone, isTrue);

    // "As usual" removes the one-off choice.
    await tester.runAsync(() => c.setMosqueChoice(prayer: Prayer.isha, date: mon.date));
    expect(c.jamaahFor(mon, Prayer.isha)!.place, 'Mosque 1');

    // Deleting a mosque forgets every choice that used it.
    await tester.runAsync(() => c.deleteMosque('m2'));
    expect(c.settings.prayerMosques, isEmpty);
    expect(c.jamaahFor(tue, Prayer.dhuhr)!.place, 'Mosque 1');
    expect(c.settings.dayMosques[TimeFmt.key(mon.date)]!.keys, containsAll([Prayer.asr, Prayer.dhuhr]));
    c.dispose();
  });

  testWidgets('a prayer rings at any combination of adhan, iqamah, reminders and a custom time', (tester) async {
    const m1 = Mosque(id: 'm', name: 'Mosque 1'); // default rules: Asr +15, Maghrib +5
    const m2 = Mosque(id: 'n', name: 'Mosque 2', iqamah: {Prayer.asr: IqamahRule(offsetMinutes: 25)});
    final c = await makeController(
      tester,
      settings: const AppSettings(onboarded: true, location: dhaka, source: DataSource.offline, activeMosqueId: 'm'),
      mosques: [m1, m2],
    );
    final day = c.daysFrom(DateTime(2026, 11, 16), 1).single; // a Monday
    final adhan = day[Prayer.asr];
    DateTime plus(int minutes) => adhan.add(Duration(minutes: minutes));
    List<AlarmEvent> eventsFor(AlertKey key, AlertConfig cfg, {AppSettings? base}) => AlarmPlanner.plan(
          days: [day],
          s: (base ?? c.settings).withAlert(key, cfg),
          mosques: c.mosques,
          tzh: c.tzh,
          place: 'Dhaka',
          nowUtc: DateTime.utc(2026, 11, 15),
        ).where((e) => e.key == key).toList();
    Map<DateTime, AlertStyle> styles(List<AlarmEvent> events) => {for (final e in events) e.at: e.style};
    const alarm = AlertStyle.alarm, note = AlertStyle.notification;

    // Out of the box: at the adhan only.
    expect(styles(eventsFor(AlertKey.asr, const AlertConfig(style: alarm))), {adhan: alarm});

    // Everything at once. The ring times use the alarm; reminders are notifications.
    final custom = DateTime.utc(2026, 11, 16, 11); // 5:00 PM in Dhaka
    expect(
      styles(eventsFor(
        AlertKey.asr,
        const AlertConfig(style: alarm, atIqamah: true, iqamahReminder: 7, preMinutes: 12, customMinutes: 17 * 60),
      )),
      {plus(-12): note, adhan: alarm, plus(8): note, plus(15): alarm, custom: alarm},
    );

    // Only the reminder before iqamah: it is the alert, so it rings as the alarm.
    expect(styles(eventsFor(AlertKey.asr, const AlertConfig(style: alarm, atAdhan: false, iqamahReminder: 7))), {plus(8): alarm});
    // Only the iqamah.
    expect(styles(eventsFor(AlertKey.asr, const AlertConfig(style: alarm, atAdhan: false, atIqamah: true))), {plus(15): alarm});
    // Reminders can be asked to use the alarm too.
    expect(
      styles(eventsFor(AlertKey.asr, const AlertConfig(style: alarm, preMinutes: 12, fullReminders: true))),
      {plus(-12): alarm, adhan: alarm},
    );

    // No mosque that day: an iqamah-only alert falls back to the adhan.
    final noMosque = c.settings.withDayMosque(TimeFmt.key(day.date), Prayer.asr, const MosqueChoice.none());
    expect(
      styles(eventsFor(AlertKey.asr, const AlertConfig(style: alarm, atAdhan: false, atIqamah: true), base: noMosque)),
      {adhan: alarm},
    );

    // All mosques: Mosque 2 (adhan + 25) is added, as a notification…
    expect(
      styles(eventsFor(AlertKey.asr, const AlertConfig(style: alarm, atAdhan: false, atIqamah: true, allMosques: true))),
      {plus(15): alarm, plus(25): note},
    );
    // …unless it is left out.
    expect(
      styles(eventsFor(
        AlertKey.asr,
        const AlertConfig(style: alarm, atAdhan: false, atIqamah: true, allMosques: true, skipMosques: ['n']),
      )),
      {plus(15): alarm},
    );
    // Two mosques with the same iqamah minute give one alert naming both.
    final maghrib = eventsFor(AlertKey.maghrib, const AlertConfig(atAdhan: false, atIqamah: true, allMosques: true));
    expect(maghrib.single.title, contains('Mosque 1, Mosque 2'));

    // What the Today screen lists for the prayer.
    await tester.runAsync(
        () => c.updateSettings((s) => s.withAlert(AlertKey.asr, const AlertConfig(iqamahReminder: 7, preMinutes: 12))));
    expect([for (final a in c.alertsFor(day, Prayer.asr)) a.at], [plus(-12), adhan, plus(8)]);

    // Settings saved before the options were independent ("at iqamah instead of adhan").
    expect(AlertConfig.fromJson({'iqamah': true}, const AlertConfig()).atAdhan, isFalse);
    expect(AlertConfig.fromJson({'iqamah': false}, const AlertConfig()).atAdhan, isTrue);
    final saved = AlertConfig.fromJson(
      jsonDecode(jsonEncode(const AlertConfig(atAdhan: false, customMinutes: 300, allMosques: true, skipMosques: ['n']).toJson())),
      const AlertConfig(),
    );
    expect([saved.atAdhan, saved.customMinutes, saved.allMosques, saved.skipMosques], [false, 300, true, ['n']]);
    c.dispose();
  });

  testWidgets('sawm log counts fasts to make up and drives the Sehri and Iftar reminders', (tester) async {
    final c = await makeController(tester);
    // Ramadan 1448 falls in February / March 2027.
    final ramadanDay = DateTime(2027, 2, 20);
    expect(c.isRamadan(ramadanDay), isTrue);
    final monday = DateTime(2026, 11, 16);
    expect(c.isRamadan(monday), isFalse);

    await tester.runAsync(() async {
      await c.setFast(ramadanDay, FastStatus.missed);
      await c.setFast(DateTime(2027, 2, 21), FastStatus.excused);
      await c.setSawmOwedExtra(3);
    });
    expect(c.fastsOwed, 5);
    await tester.runAsync(() => c.setFast(monday, FastStatus.qada)); // a make-up fast
    expect(c.fastsOwed, 4);

    // The log is part of the backup.
    final json = c.exportJson();
    await tester.runAsync(c.resetAll);
    expect(c.sawm, isEmpty);
    await tester.runAsync(() => c.importJson(json));
    expect(c.fast(ramadanDay), FastStatus.missed);
    expect(c.fast(monday), FastStatus.qada);
    expect(c.fastsOwed, 4);

    // Outside Ramadan the reminders ring only on days marked as fasting.
    final days = c.daysFrom(monday, 2); // Monday (fasting) + Tuesday
    List<AlarmEvent> plan({Set<String> fastDays = const {}}) => AlarmPlanner.plan(
          days: days,
          s: c.settings
              .withAlert(AlertKey.suhoor, const AlertConfig(preMinutes: 30))
              .withAlert(AlertKey.iftar, const AlertConfig(preMinutes: 20)),
          mosques: const [],
          tzh: c.tzh,
          place: 'Dhaka',
          fastDays: fastDays,
          nowUtc: DateTime.utc(2026, 11, 15),
        ).where((e) => e.key == AlertKey.suhoor || e.key == AlertKey.iftar).toList();
    expect(plan(), isEmpty);
    final events = plan(fastDays: {TimeFmt.key(monday)});
    final mon = days.first;
    expect(events.map((e) => e.at), [
      mon.imsak.subtract(const Duration(minutes: 30)), // Sehri reminder
      mon.imsak, // Sehri ends
      mon[Prayer.maghrib].subtract(const Duration(minutes: 20)), // Iftar preparation
    ]);
    c.dispose();
  });

  testWidgets('prayer sheet on Today offers the mosque and alert shortcuts', (tester) async {
    tester.view.physicalSize = const Size(392, 860) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final c = await makeController(
      tester,
      settings: const AppSettings(onboarded: true, location: dhaka, source: DataSource.offline, activeMosqueId: 'm'),
      mosques: [const Mosque(id: 'm', name: 'Mosque 1')],
    );
    await tester.pumpWidget(SalatTrackerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 500));
    // The first prayer tile (the hero card above it is not an AppCard).
    await tester.tap(find.descendant(of: find.byType(AppCard), matching: find.textContaining('Azan ')).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Change the mosque for this day'), findsOneWidget);
    expect(find.text('When to ring, mosque, sound and message'), findsOneWidget);
    expect(tester.takeException(), isNull);
    c.dispose();
  });

  testWidgets("a mosque's own azan moves its jamat and the azan alarm", (tester) async {
    const mosque = Mosque(
      id: 'm',
      name: 'Mosque 1',
      // Asr: azan 10 min after the prayer time, jamat 15 min after the azan.
      // Isha: azan at a fixed 7:45 PM.
      azan: {Prayer.asr: AzanRule(mode: AzanMode.offset, offsetMinutes: 10), Prayer.isha: AzanRule(mode: AzanMode.fixed, fixedMinutes: 19 * 60 + 45)},
    );
    final c = await makeController(
      tester,
      settings: const AppSettings(onboarded: true, location: dhaka, source: DataSource.offline, activeMosqueId: 'm'),
      mosques: [mosque],
    );
    final day = c.daysFrom(DateTime(2026, 11, 16), 1).single; // a Monday
    final asr = c.jamaahFor(day, Prayer.asr)!;
    expect(asr.azan, day[Prayer.asr].add(const Duration(minutes: 10)));
    expect(asr.at, day[Prayer.asr].add(const Duration(minutes: 25)));
    final isha = c.tzh.local(c.jamaahFor(day, Prayer.isha)!.azan);
    expect(isha.hour * 60 + isha.minute, 19 * 60 + 45);
    // Prayers without an azan rule keep the calculated time.
    expect(c.jamaahFor(day, Prayer.dhuhr)!.azan, day[Prayer.dhuhr]);

    // The "at azan" alarm rings at the mosque's azan.
    final events = AlarmPlanner.plan(
      days: [day],
      s: c.settings.withAlert(AlertKey.asr, const AlertConfig(style: AlertStyle.alarm)),
      mosques: c.mosques,
      tzh: c.tzh,
      place: 'Dhaka',
      nowUtc: DateTime.utc(2026, 11, 15),
    ).where((e) => e.key == AlertKey.asr);
    expect(events.single.at, asr.azan);

    // The rules survive a backup round trip.
    final restored = Mosque.fromJson(jsonDecode(jsonEncode(mosque.toJson())) as Map);
    expect(restored.azanRule(Prayer.asr).offsetMinutes, 10);
    expect(restored.azanRule(Prayer.isha).mode, AzanMode.fixed);
    expect(restored.azanRule(Prayer.fajr).isCalculated, isTrue);
    c.dispose();
  });

  testWidgets("Jumu'ah has its own mosque, custom time and alarm", (tester) async {
    const m1 = Mosque(id: 'm1', name: 'Mosque 1');
    const m2 = Mosque(id: 'm2', name: 'Mosque 2', jumuah: [13 * 60 + 30, 13 * 60], jumuahAzan: 12 * 60 + 45);
    final c = await makeController(
      tester,
      settings: const AppSettings(onboarded: true, location: dhaka, source: DataSource.offline, activeMosqueId: 'm1'),
      mosques: [m1, m2],
    );
    final days = c.daysFrom(DateTime(2026, 11, 19), 2); // Thursday + Friday
    final thu = days[0], fri = days[1];
    int hm(DateTime utc) {
      final l = c.tzh.local(utc);
      return l.hour * 60 + l.minute;
    }

    await tester.runAsync(() => c.updateSettings((s) => s.copyWith(jumuahMosque: const MosqueChoice.mosque('m2'))));
    // Fridays use the Jumu'ah mosque, its Jumu'ah azan and the first (attended) jamat.
    final j = c.jamaahFor(fri, Prayer.dhuhr)!;
    expect(j.place, 'Mosque 2');
    expect(hm(j.azan), 12 * 60 + 45);
    expect(hm(j.at), 13 * 60 + 30);
    // Other days are unchanged.
    expect(c.jamaahFor(thu, Prayer.dhuhr)!.place, 'Mosque 1');

    // A custom Jumu'ah time every Friday.
    await tester.runAsync(() => c.updateSettings((s) => s.copyWith(jumuahMosque: const MosqueChoice.time(14 * 60))));
    expect(hm(c.jamaahFor(fri, Prayer.dhuhr)!.at), 14 * 60);

    // The separate Jumu'ah alarm replaces the Dhuhr alarm on Fridays only.
    List<AlarmEvent> plan(AppSettings s) => AlarmPlanner.plan(
          days: days,
          s: s,
          mosques: c.mosques,
          tzh: c.tzh,
          place: 'Dhaka',
          nowUtc: DateTime.utc(2026, 11, 18),
        );
    final base = c.settings
        .withAlert(AlertKey.dhuhr, const AlertConfig())
        .withAlert(AlertKey.jumuah, const AlertConfig(atAdhan: false, atIqamah: true, iqamahReminder: 20));
    final shared = plan(base);
    expect(shared.where((e) => e.key == AlertKey.jumuah), isEmpty);
    final own = plan(base.copyWith(jumuahOwnAlert: true));
    final jumuah = own.where((e) => e.key == AlertKey.jumuah).map((e) => hm(e.at)).toList();
    expect(jumuah, [14 * 60 - 20, 14 * 60]);
    expect(own.where((e) => e.key == AlertKey.dhuhr).map((e) => c.tzh.local(e.at).day), [thu.date.day]);

    // Saved with the settings, and forgotten when its mosque is deleted.
    final restored = AppSettings.fromJson(jsonDecode(jsonEncode(base.copyWith(jumuahOwnAlert: true).toJson())) as Map<String, dynamic>);
    expect(restored.jumuahMosque, const MosqueChoice.time(14 * 60));
    expect(restored.jumuahOwnAlert, isTrue);
    await tester.runAsync(() async {
      await c.updateSettings((s) => s.copyWith(jumuahMosque: const MosqueChoice.mosque('m2')));
      await c.deleteMosque('m2');
    });
    expect(c.settings.jumuahMosque, isNull);
    c.dispose();
  });
}
