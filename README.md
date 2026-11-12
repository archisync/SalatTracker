<p align="center">
  <img src="branding/logo-1024.png" width="128" alt="Salat Tracker logo">
</p>

<h1 align="center">Salat Tracker</h1>

<p align="center">
  Beautiful, accurate prayer times with real alarms, your mosques' iqamah times, prohibited-time warnings,
  qibla, tasbih and a gentle prayer tracker — for <b>Android</b> and <b>Windows</b>.
</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇ Download the latest release</b></a>
</p>

---

## Features

### Prayer times
- **Location based** — GPS / Windows location, city search, manual coordinates, or IP fallback; optional auto-update for travellers.
- **Online + offline** — official tables from the free [Aladhan API](https://aladhan.com/prayer-times-api) (cached by month), with a built-in astronomical engine that works with no internet and is verified against Aladhan in unit tests.
- **Every madhab** — Hanafi, Shafi'i, Maliki, Hanbali, **Ahl al-Hadith** and Ja'fari. Hanafi uses the double-shadow Asr; Ahl al-Hadith and the other Sunni schools use the single shadow (hadith of Jibril).
- **23 calculation methods** (MWL, Karachi, ISNA, Umm al-Qura, Egypt, Moonsighting Committee, Diyanet, JAKIM, KEMENAG, Dubai, Gulf, …), chosen automatically by country.
- High-latitude rules, Ja'fari midnight, per-prayer minute adjustments, Imsak offset.
- **Sunrise, sunset, zawal** and the **prohibited windows** (default 15 min each, configurable) on a live sun-path chart, plus the nafl-disliked periods after Fajr and Asr.
- **Sehri & Iftar** card with a live countdown (Iftar = Maghrib, Sehri ends the configurable Imsak margin before Fajr — both from the same source as the prayer times).
- The header card **turns red while prayer is prohibited**.
- **Monthly timetable** with selectable columns (settings icon): Sehri, Fajr, Sunrise, Dhuhr, Asr, Sunset, Iftar, Maghrib, Isha — sunrise/sunset in yellow, Sehri/Iftar in blue.
- Extra times: Imsak, Ishraq/Duha, best Duha time, Islamic midnight, first and last third of the night (Tahajjud).
- Hijri date with ±3-day adjustment and an optional "day starts at Maghrib" mode; Islamic occasions and white days highlighted.

### Alarms & notifications
- Per alert: **Off / Notification / Full alarm**, sound (4 original built-in tones, system sound, or **your own file such as an adhan MP3**), vibration, reminder X minutes before, **custom message**, and a test button.
- Each prayer rings at **any combination** of: the adhan, the iqamah, a reminder before iqamah, a reminder before adhan, and a custom clock time. The same page picks the **mosque for that prayer** (or for today only).
- Optional alerts for **all your mosques** (choose which), with same-minute alerts combined.
- Reminder minutes move one minute at a time, or tap the number to type it. Each prayer on the Today screen shows when its reminder will ring.
- Extra reminders: Fajr ending (before sunrise), Tahajjud, Duha, Sehri/Imsak (Ramadan only, or always), prohibited-time start, Friday Surah al-Kahf.
- Snooze and auto-stop length.
- **Android:** native AlarmManager scheduling (alarm-clock mode), full-screen lock-screen alarm, survives reboot and time-zone changes, persistent next-prayer countdown notification, **home-screen widget**, and one-tap fixes for battery optimisation, exact alarms, full-screen permission and OEM auto-start managers.
- **Windows:** native C++ tray icon, **starts with Windows** (minimised to tray), close-to-tray, Windows toast notifications, and full alarms that ring and pop up **on top of all windows** with your message.

### Mosques
- Unlimited mosques (Mosque 1, Mosque 2, Mosque 3, …), each with iqamah per prayer as **minutes after adhan** or a **fixed time**, multiple Jumu'ah times, location, distance and notes.
- A **default mosque** drives the iqamah times shown on the Today screen and in alarms. Any prayer can have its **own usual mosque**, and any single **date** can be planned differently (another mosque, a one-off jama'ah time, or no mosque) without changing the usual plan.

### Sawm (fasting)
- A **Sawm tab** with today's Sehri and Iftar times and a month calendar to **log fasts by date**: planning to fast, fasted, make-up (qada), missed or excused. Ramadan and sunnah fast days (Mondays, Thursdays, the white days, Arafah, 'Ashura) are highlighted.
- **Sehri reminder** (minutes before Sehri ends) and **Iftar preparation reminder** (minutes before Iftar), ringing in Ramadan and on the days you mark as fasting — or every day.
- A running count of **fasts to make up**.

### Tracker, Qibla & Tasbih
- Mark each prayer as in jama'ah / on time / late / made up / missed; extras (Witr, Tahajjud, Duha, Sunnah, Quran, fasting).
- Streaks, 30-day chart, per-prayer consistency, automatic **qada counter**.
- Qibla compass on Android (fused rotation-vector sensor, alignment haptics), with bearing and distance. Not shown on Windows, where there is no compass sensor.
- Tasbih counter with presets, targets and the 33/33/34 after-prayer mode.

### Look & feel
- Sky-blue design that follows the time of day, light / dark / AMOLED black, 5 blue palettes, 12/24-hour, Arabic names.
- Phone layout with a bottom bar; desktop layout with a navigation rail.

### Your data
- **Make it yours**: text size, which cards appear on Today, a "Did you pray?" prompt after each prayer, and alarms that fade in gently instead of starting at full volume.
- **Export / import** everything (settings, alarms, mosques, tracker history, qada, tasbih) to a local JSON file, using the native file dialog on both Android and Windows, or via the clipboard. Nothing is uploaded; there are no accounts, analytics or ads.

---

## Downloads

Every push and every pull-request update is built by GitHub Actions:

| Platform | File | Requirements |
|---|---|---|
| Android | `SalatTracker-vX.Y.Z.apk` | Universal release APK (arm64, armv7, x86_64), Android 7.0+ |
| Windows | `SalatTracker-Setup-vX.Y.Z.exe` | Installer, 64-bit Windows 10 1809+ (including 22H2 / build 19045) and Windows 11 |

Pull-request builds are attached to the workflow run (Actions → run → Artifacts). Pushes to `main` publish a GitHub Release.

**Versioning:** `MAJOR.MINOR` comes from `pubspec.yaml`; the patch number and Android `versionCode` come from the workflow run number, so every build's version is higher than the last on both platforms. To start a new minor or major series, change `version:` in `pubspec.yaml`.

---

## Setting up the repository

1. Push this project to GitHub. The **Build & Release** workflow runs automatically.
2. **One-time Android signing setup (recommended).** Without it, CI signs each APK with a temporary key, and users must uninstall before updating.
   ```bash
   # needs a JDK (keytool) and the GitHub CLI (gh auth login)
   ./scripts/setup-signing.sh owner/repo        # macOS / Linux / Git Bash
   .\scripts\setup-signing.ps1 -Repo owner/repo # Windows PowerShell
   ```
   This creates `salat-tracker-release.jks` and stores it as the secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`. **Back up the keystore.** You cannot publish updates for existing installs without it.

---

## Project structure

```
lib/
  core/        astronomy, offline prayer engine, methods & madhabs, Hijri, qibla
  data/        settings, mosques, alerts, tracker models (JSON)
  services/    controller, Aladhan/geocoding APIs, repository, alarm planner, platform bridges
  ui/          theme, widgets, screens (today, calendar, mosques, tracker, qibla, tasbih, settings…)
android/app/src/main/kotlin/com/salattracker/app/
  MainActivity.kt      method channels, permissions, file import/export, compass
  AlarmScheduler.kt    AlarmManager scheduling, channels, notifications
  AlarmService.kt      foreground ringing service
  AlarmActivity.kt     full-screen lock-screen alarm
  NextPrayerWidget.kt  home-screen widget
windows/runner/
  native_bridge.cpp    tray, startup, sound (MCI), toasts, file dialogs, foreground/topmost
windows/installer/SalatTracker.iss   Inno Setup installer
.github/workflows/build.yml          CI: analyze, test, APK, installer, release
```

## Developing

```bash
flutter pub get
dart analyze lib test
flutter test
flutter run -d windows   # or an Android device
```

Built with Flutter 3.47.8 (Dart AOT-compiled to native ARM/x64), with platform-native Kotlin and C++ for alarms and system integration.

## Credits

- Prayer times: [Aladhan](https://aladhan.com). Geocoding and time zones: [Open-Meteo](https://open-meteo.com), [BigDataCloud](https://www.bigdatacloud.com), [OpenStreetMap Nominatim](https://nominatim.org). IP location: [ipwho.is](https://ipwho.is).
- Offline algorithm based on [PrayTimes.org](http://praytimes.org) and the Moonsighting Committee's seasonal twilight model.
- Fonts: Poppins and Amiri (SIL Open Font License, see `assets/fonts`).
- Alarm sounds were synthesised for this project and are covered by the project licence.

## License

[MIT](LICENSE)
