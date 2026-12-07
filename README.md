<p align="center">
  <img src="docs/assets/logo.png" width="96" height="96" alt="Salat Tracker app icon">
</p>

<h1 align="center">Salat Tracker</h1>

<p align="center">
  Prayer times, mosque schedules and fasting reminders for Android and Windows.
</p>

<p align="center">
  <a href="../../releases"><strong>Download</strong></a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#getting-started">User guide</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="#github-pages">Project website</a>
</p>

<p align="center">
  <a href="docs/assets/screenshots/windows-today.png"><img src="docs/assets/screenshots/windows-today.png" width="920" alt="Salat Tracker on Windows showing the next prayer countdown with separate azan and jamat times"></a>
</p>

Salat Tracker puts the calculated prayer time and your mosque’s jamat time on the same screen. Use your regular mosque for Fajr, pick another for Jumu’ah, or set a reminder ten minutes before jamat. After you set a location, the app can calculate prayer times offline.

## Download

Download a published build from [GitHub Releases](../../releases).

| Platform | File to download | Requirements |
| --- | --- | --- |
| **Android** | `SalatTracker-vX.Y.Z.apk` | Android 7.0 or later |
| **Windows** | `SalatTracker-Setup-vX.Y.Z.exe` | 64-bit Windows 10 version 1809 or later, or Windows 11 |

**Android.** Open the downloaded APK. Android may ask you to allow your browser or file manager to install apps. If a previous version was signed with a different certificate, export a backup first. Then uninstall the old version, install the new APK, and restore the backup. Later APKs signed by the same publisher can update that installation in place.

**Windows.** Run the setup file. In **Settings → Windows integration**, choose whether the app starts with Windows and whether closing its window leaves it in the tray for reminders.

### Update the app

On Android and Windows, open **Settings → App updates → Check for updates**. Choose **Download update** to fetch the package directly from GitHub, then choose **Install update** after verification. On Android, if prompted, allow installs from Salat Tracker, return to the app, and tap **Install update** again.

## Screenshots

<p align="center">
  <a href="docs/assets/screenshots/android-today.png"><img src="docs/assets/screenshots/android-today.png" width="23%" alt="Android Today screen"></a>
  <a href="docs/assets/screenshots/android-mosques.png"><img src="docs/assets/screenshots/android-mosques.png" width="23%" alt="Android mosque schedules"></a>
  <a href="docs/assets/screenshots/android-sawm.png"><img src="docs/assets/screenshots/android-sawm.png" width="23%" alt="Android Sehri and Iftar reminders"></a>
  <a href="docs/assets/screenshots/android-more.png"><img src="docs/assets/screenshots/android-more.png" width="23%" alt="Android shortcuts to timetable, Qibla and Tasbih"></a>
</p>

<details>
<summary>More Android and Windows screenshots</summary>

| Windows timetable | Windows mosque schedules |
| --- | --- |
| [![Monthly prayer timetable](docs/assets/screenshots/windows-timetable.png)](docs/assets/screenshots/windows-timetable.png) | [![Mosque settings and jamat times](docs/assets/screenshots/windows-mosques.png)](docs/assets/screenshots/windows-mosques.png) |

| Windows Tasbih | Windows settings |
| --- | --- |
| [![Tasbih counter](docs/assets/screenshots/windows-tasbih.png)](docs/assets/screenshots/windows-tasbih.png) | [![Calculation and Friday settings](docs/assets/screenshots/windows-settings.png)](docs/assets/screenshots/windows-settings.png) |

[![Android prayer tracker](docs/assets/screenshots/android-tracker.png)](docs/assets/screenshots/android-tracker.png)

</details>

## Getting started

1. **Choose your location.** Search for a city, use device location, or enter coordinates under **Settings → Location**.
2. **Check the calculation.** Open **Settings → Calculation & madhab**. Pick a calculation method and the Asr rule you follow, then compare the result with your mosque’s timetable. Use **Manual adjustments** for small local offsets.
3. **Add your mosque.** Under **Mosques**, enter azan and jamat times. Azan can follow the calculation, use an offset, or use a fixed time. Jamat can be fixed or follow azan by a number of minutes. The default mosque fills in the schedule unless you pick a different one for a prayer or date.
4. **Test a reminder.** In **Settings → Alarms & notifications**, choose a prayer, alert type and time. On Android, check notifications and exact alarms in **Background & battery**, then run **Test full alarm now**.

### Friday, fasting and tracking

- Use **Settings → Jumu’ah (Friday)** to pick a mosque or set a different Friday time. A mosque can have more than one Friday congregation.
- Open **Sawm** for Sehri, Iftar, fasting days and qada. Set reminders for Ramadan and for dates you mark as fasting.
- Use **Tracker** for prayer history, streaks and qada. **Tasbih** includes presets and after-prayer mode. The **Qibla** compass is available on Android devices with the required sensors.
- **Today** shows sunrise, zawal and sunset windows. Review the settings if your local practice uses different margins. You can also adjust the displayed Hijri date.

### Local backups

Go to **Settings → Backup & restore → Export to file**. The JSON file contains your settings, alarms, mosques, tracker history, qada, fasting records and tasbih data. Save a copy before replacing your phone or uninstalling the app.

Choose **Import from file** to restore a JSON backup, including one downloaded separately from an older version. Importing replaces the data currently in the app. You can also copy and restore a backup using the clipboard.

The app has no accounts, ads or analytics. Prayer and fasting records stay on the device unless you export them. Online timetables and location lookups use third-party services. Manual update checks and downloads use GitHub. For offline use, enter your location and select offline calculation.

## Build from source

Use Flutter 3.47.8 with Dart 3.13.7. Android builds require an SDK and a JDK. Windows builds require Visual Studio with **Desktop development with C++**. Check your setup with `flutter doctor -v`.

```sh
flutter pub get
flutter analyze lib test
flutter test
flutter devices
flutter run -d <device-id>
```

Use the [local release guide](compiler/README.md) to make a signed Android APK or a Windows installer. Publish release packages separately from the source. Keep your signing key, credentials and personal backups out of Git.

The Flutter app and offline calculation engine live in `lib/`. Native alarms and platform integration live under `android/` and `windows/`. Tests live in `test/`.

## GitHub Pages

The project site lives in [`docs/`](docs/). On GitHub, open **Settings → Pages**, choose **Deploy from a branch**, and select **main → /docs**. The folder contains static HTML, CSS and JavaScript. It can also be previewed locally with `python -m http.server --directory docs 8000`.

On a `github.io` address, the site derives the project’s source and release links from that address. If you use a custom domain, set a `repository` meta tag in [`docs/index.html`](docs/index.html) with the public GitHub repository URL as its content.

## Report a problem

Open a [GitHub issue](../../issues) with the app version, platform, and steps to reproduce. For a timing report, include the date, approximate city, calculation method and both the expected and displayed times. For an alarm report, say whether the device was locked and whether the test alarm worked. Crop screenshots to the relevant screen and leave out personal records and backups.

## Credits and license

Salat Tracker is available under the [MIT License](LICENSE). The offline engine uses formulas from PrayTimes and a seasonal twilight model from the Moonsighting Committee. Aladhan provides online prayer timetables. Open-Meteo provides city search and time zones. BigDataCloud and OpenStreetMap Nominatim provide reverse geocoding, and ipwho.is provides the optional IP-based location lookup.

Poppins and Amiri are distributed under the SIL Open Font License. See [`assets/fonts/`](assets/fonts/).
