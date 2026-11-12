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

Future<AppController> makeController(WidgetTester tester, {AppSettings? settings, List<Mosque> mosques = const []}) async {
  final s = settings ?? const AppSettings(onboarded: true, location: dhaka, source: DataSource.offline);
  SharedPreferences.setMockInitialValues({
    'settings_v1': jsonEncode(s.toJson()),
    'mosques_v1': jsonEncode(mosques.map((m) => m.toJson()).toList()),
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

        final labels = size.width >= 840
            ? ['Timetable', 'Mosques', 'Tracker', 'Qibla', 'Tasbih', 'Settings']
            : ['Mosques', 'Tracker', 'Qibla', 'More'];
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
    final c = await makeController(tester, mosques: [const Mosque(id: 'x', name: 'Mosque 7')]);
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
        .withAlert(AlertKey.dhuhr, const AlertConfig(iqamahReminder: 10, preMinutes: 5))
        .withAlert(AlertKey.forbidden, const AlertConfig());
    final events = AlarmPlanner.plan(
      days: days,
      s: s,
      mosque: mosque,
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
    expect(events.any((e) => e.title.startsWith('Iqamah in 10 min')), isTrue);
    expect(events.where((e) => e.key == AlertKey.forbidden).length, 6);
    c.dispose();
  });
}
