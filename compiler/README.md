# Local release builds on Windows

Run the compiler from the repository root. Double-clicking `compiler\compile.bat` builds both platforms.

```powershell
.\compiler\compile.bat android
.\compiler\compile.bat windows
.\compiler\compile.bat all test
.\compiler\compile.bat android nobump
```

`test` runs the analyzer and tests before packaging. `nobump` keeps the current version and writes to a folder with a `-nobump` suffix. Use the regular build for a release.

## Android signing

Put your release keystore and a file named `keystore.properties` in `%USERPROFILE%\AndroidKeystores`. Android release builds read signing settings from that folder. Ordinary `flutter run` debug builds use Android’s development signing configuration.

Use your keystore’s filename and alias. Save this configuration alongside the key, outside the checkout.

```properties
storeFile=release-key.p12
storePassword=YOUR_KEYSTORE_PASSWORD
keyAlias=YOUR_KEY_ALIAS
```

`storeFile` is relative to that folder in the example. You can add `keyPassword` if it differs from `storePassword` and `storeType` if Gradle needs an explicit format. Use Java properties syntax in this file and escape literal backslashes as `\\`. The compiler stops if it cannot use the release key, and verifies the APK signature before copying the file to the output directory.

For in-place updates, use the same signing certificate as the previous build and a higher Android version code. Use `apksigner verify --print-certs` from Android SDK Build-Tools to inspect the certificate before making the APK public. Anyone with the APK can see the certificate subject, so use project details when creating a new signing certificate. Keep a private backup of the keystore and its passwords.

## Build tools and output

| Tool | Setup |
| --- | --- |
| Flutter 3.47.8 | Downloaded and verified if missing from the build tools folder |
| Android SDK | Install through Android Studio. Configure `ANDROID_HOME` if needed and install SDK Command-line Tools, Platform-Tools, Build-Tools and the requested platform and NDK. Check licenses with `flutter doctor --android-licenses`. |
| Java | The script looks for JDK 21 or 17, Android Studio’s bundled JDK, or `JAVA_HOME`. |
| Visual Studio | Install **Desktop development with C++** for Windows builds. Enable Windows Developer Mode for Flutter’s plugin symlinks. |
| Inno Setup 6 | Used for the Windows installer. The compiler downloads it if needed and checks the installer’s signature. |

The tools folder defaults to a folder named `tools` two levels above the checkout. Set `SALAT_TOOLS` to use a different folder. Use the same checkout path for terminal and IDE builds so Flutter, Gradle and CMake can reuse their caches.

The updater uses the official Salat Tracker GitHub repository by default. When building a fork, set `SALAT_REPO_URL` to its public GitHub repository URL before building. This also sets the project link in **About & guide**.

A successful release writes to `compiler\output\vX.Y.Z\`. The files are `SalatTracker-vX.Y.Z.apk` and `SalatTracker-Setup-vX.Y.Z.exe`, depending on the target. Logs are under `compiler\output\logs\`. Upload the packages you intend to distribute to your release page or download host. Keep the build logs and local configuration private.

### Publish updates on GitHub

1. Use a regular local build. Build both platforms in one run if you want both packages to share a version.
2. Create a public GitHub Release with the tag `vX.Y.Z` from the compiler’s output folder. Attach the APK and Windows setup file to that release with their original names.
3. Publish the release as stable. The apps select the newest matching stable package and verify its GitHub SHA-256 digest before opening the installer.

## Version numbers

The compiler reads `MAJOR.MINOR.PATCH+BUILD` from `pubspec.yaml`. It increments `BUILD` after a successful release and also increments `PATCH` if the app sources differ from the last local build. The release filename uses `MAJOR.MINOR.(PATCH + BUILD)`. Android uses `BUILD` as its internal version code. The build fingerprint lives in ignored local state. Keep the version code above previously distributed APKs when starting a new series or building on a different machine.
