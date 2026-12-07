// Thin Dart wrappers around the native Android (Kotlin) and Windows (C++)
// code that lives in android/app/src/main/kotlin and windows/runner.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class AndroidPermissions {
  final bool notifications;
  final bool exactAlarms;
  final bool batteryUnrestricted;
  final bool fullScreen;
  const AndroidPermissions({
    this.notifications = true,
    this.exactAlarms = true,
    this.batteryUnrestricted = true,
    this.fullScreen = true,
  });
  bool get allGood => notifications && exactAlarms && batteryUnrestricted && fullScreen;
}

class AndroidBridge {
  static const _ch = MethodChannel('salat_tracker/android');
  static const _compass = EventChannel('salat_tracker/compass');

  static Future<T?> _call<T>(String m, [Object? args]) async {
    if (!Platform.isAndroid) return null;
    try {
      return await _ch.invokeMethod<T>(m, args);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> schedule(Map<String, dynamic> payload) => _call('schedule', payload);
  static Future<void> cancelAll() => _call('cancelAll');
  static Future<void> testAlarm(Map<String, dynamic> event) => _call('testAlarm', event);

  static Future<AndroidPermissions> permissions() async {
    final m = await _call<Map>('permissions');
    if (m == null) return const AndroidPermissions();
    return AndroidPermissions(
      notifications: m['notifications'] == true,
      exactAlarms: m['exactAlarms'] == true,
      batteryUnrestricted: m['battery'] == true,
      fullScreen: m['fullScreen'] == true,
    );
  }

  static Future<bool> requestNotifications() async => (await _call<bool>('requestNotifications')) ?? false;
  static Future<void> requestBatteryExemption() => _call('requestBattery');
  static Future<void> openExactAlarmSettings() => _call('openExactAlarm');
  static Future<void> openFullScreenSettings() => _call('openFullScreen');
  static Future<void> openNotificationSettings() => _call('openNotificationSettings');
  static Future<void> openAppSettings() => _call('openAppSettings');
  static Future<bool> openAutostartSettings() async => (await _call<bool>('openAutostart')) ?? false;
  static Future<bool> hasCompass() async => (await _call<bool>('hasCompass')) ?? false;

  /// Whether this kind of device can have a compass at all. Laptops and
  /// desktops have no magnetometer, so the Qibla compass is Android-only.
  static bool get compassAvailable => Platform.isAndroid;

  /// Lets the user pick an alarm/ringtone or an audio file. Returns (uri, title).
  static Future<(String, String)?> pickSound({bool file = false}) async {
    final m = await _call<Map>('pickSound', {'source': file ? 'file' : 'ringtone'});
    if (m == null || m['uri'] == null) return null;
    return (m['uri'] as String, (m['title'] as String?) ?? 'Custom sound');
  }

  /// Saves [content] to a user-chosen file (Storage Access Framework).
  static Future<bool> saveFile(String fileName, String content) async =>
      (await _call<bool>('saveFile', {'name': fileName, 'content': content})) ?? false;

  /// Lets the user open a file; returns its text content.
  static Future<String?> openFile() => _call<String>('openFile');

  static Future<String?> updateCachePath() => _call<String>('updateCachePath');
  static Future<String?> openUpdateInstaller(String path) => _call<String>('openUpdateInstaller', {'path': path});

  /// Compass heading in degrees (0 = north) plus sensor accuracy 0..3.
  /// Passing the coordinates lets the native side correct for magnetic
  /// declination, so the heading is relative to true north like the Qibla
  /// bearing.
  static Stream<(double, int)> compass({double? latitude, double? longitude}) => _compass
      .receiveBroadcastStream(latitude == null || longitude == null ? null : {'lat': latitude, 'lng': longitude})
      .map((e) => ((e['azimuth'] as num).toDouble(), (e['accuracy'] as num?)?.toInt() ?? 3));
}

class WindowsBridge {
  static const _ch = MethodChannel('salat_tracker/windows');
  static final _trayActions = StreamController<String>.broadcast();
  static bool _initialized = false;

  static Stream<String> get trayActions => _trayActions.stream;

  static void init() {
    if (_initialized || !Platform.isWindows) return;
    _initialized = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'tray') _trayActions.add(call.arguments as String);
      return null;
    });
  }

  static Future<T?> _call<T>(String m, [Object? args]) async {
    if (!Platform.isWindows) return null;
    try {
      return await _ch.invokeMethod<T>(m, args);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> setLaunchAtStartup(bool enabled, bool minimized) =>
      _call('setLaunchAtStartup', {'enabled': enabled, 'minimized': minimized});
  static Future<bool> isLaunchAtStartup() async => (await _call<bool>('isLaunchAtStartup')) ?? false;
  static Future<bool> launchedMinimized() async => (await _call<bool>('launchedMinimized')) ?? false;
  static Future<void> setCloseToTray(bool v) => _call('setCloseToTray', v);
  static Future<void> showWindow() => _call('show');
  static Future<void> bringToFront({bool topmost = false}) => _call('bringToFront', topmost);
  static Future<void> setAlwaysOnTop(bool v) => _call('setAlwaysOnTop', v);
  static Future<void> playSound(String path, {bool loop = false}) => _call('playSound', {'path': path, 'loop': loop});
  static Future<void> stopSound() => _call('stopSound');

  /// Volume of the currently open alarm sound, 0–1000.
  static Future<void> setVolume(int volume) => _call('setVolume', volume);
  static Future<void> notify(String title, String body) => _call('notify', {'title': title, 'body': body});
  static Future<void> setTrayInfo(String tooltip, String nextLabel, bool ringing) =>
      _call('setTrayInfo', {'tooltip': tooltip, 'next': nextLabel, 'ringing': ringing});
  static Future<void> setTitleBar(int argb, bool dark) => _call('setTitleBar', {'color': argb, 'dark': dark});
  static Future<String?> pickAudioFile() => _call<String>('pickAudio');
  static Future<bool> saveFile(String fileName, String content) async =>
      (await _call<bool>('saveFile', {'name': fileName, 'content': content})) ?? false;
  static Future<String?> openFile() => _call<String>('openFile');
  static Future<bool> openUpdateInstaller(String path) async =>
      (await _call<bool>('openUpdateInstaller', {'path': path})) ?? false;
  static Future<void> quit() => _call('quit');

  /// Absolute path of a bundled asset (sounds) next to the executable.
  static String assetPath(String asset) {
    final dir = File(Platform.resolvedExecutable).parent.path;
    return '$dir\\data\\flutter_assets\\${asset.replaceAll('/', '\\')}';
  }
}
