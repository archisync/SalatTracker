import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../../../services/app_updates.dart';
import '../../../services/platform_bridge.dart';
import '../../widgets/common.dart';

class UpdatesSettingsPage extends StatefulWidget {
  const UpdatesSettingsPage({super.key});

  @override
  State<UpdatesSettingsPage> createState() => _UpdatesSettingsPageState();
}

class _UpdatesSettingsPageState extends State<UpdatesSettingsPage> {
  final _client = http.Client();
  late final _platform = Platform.isAndroid
      ? UpdatePlatform.android
      : UpdatePlatform.windows;
  late final _updater = GitHubUpdates(_client, platform: _platform);
  String? _installedVersion;
  String? _status;
  AppUpdate? _update;
  File? _installer;
  double? _progress;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_readVersion());
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  Future<void> _readVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _installedVersion = info.version);
    } catch (_) {
      if (mounted) {
        setState(
          () => _status = 'The installed app version could not be read.',
        );
      }
    }
  }

  Future<void> _run(Future<void> Function() action, String fallback) async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await action();
    } on UpdateException catch (error) {
      if (mounted) setState(() => _status = error.message);
    } catch (_) {
      if (mounted) setState(() => _status = fallback);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _check() => _run(() async {
    setState(() {
      _update = null;
      _installer = null;
    });
    final update = await _updater.check(_installedVersion!);
    if (!mounted) return;
    setState(() {
      _update = update;
      _status = update == null
          ? 'No newer release is available for this device.'
          : 'Version ${update.version} is available.';
    });
  }, 'Could not check for updates. Check your connection and try again.');

  Future<void> _download(AppUpdate update) => _run(
    () async {
      final cachePath = Platform.isAndroid
          ? await AndroidBridge.updateCachePath()
          : Directory.systemTemp.path;
      if (cachePath == null) {
        throw const UpdateException('The update folder could not be opened.');
      }
      if (!mounted) return;
      setState(() => _progress = 0);
      final installer = await _updater.download(
        update,
        Directory(cachePath),
        onProgress: (progress) {
          if (!mounted ||
              (_progress != null &&
                  (progress - _progress!).abs() < .01 &&
                  progress != 1)) {
            return;
          }
          setState(() => _progress = progress);
        },
      );
      if (!mounted) return;
      setState(() {
        _installer = installer;
        _status =
            'Download verified. Open the system installer when you are ready.';
      });
    },
    'Could not save the update. Check your connection and available storage, then try again.',
  );

  Future<void> _install(AppUpdate update, File installer) => _run(() async {
    try {
      await _updater.verify(installer, update);
    } on UpdateException {
      if (mounted) setState(() => _installer = null);
      rethrow;
    }
    if (!mounted) return;
    if (Platform.isAndroid) {
      final result = await AndroidBridge.openUpdateInstaller(installer.path);
      if (!mounted) return;
      if (result == 'permission') {
        setState(
          () => _status = 'Allow installs from Salat Tracker, return here, and tap Install update again.',
        );
        return;
      }
      if (result == 'wrongPackage') {
        throw const UpdateException(
          'This APK does not match the installed app or is an older build.',
        );
      }
      if (result != 'opened') {
        throw const UpdateException(
          'Android could not open the update installer.',
        );
      }
    } else {
      // Mark the downloaded executable as Internet-origin for Windows.
      await File('${installer.path}:Zone.Identifier')
          .writeAsString('[ZoneTransfer]\r\nZoneId=3\r\n');
      if (!mounted) return;
      if (!await WindowsBridge.openUpdateInstaller(installer.path)) {
        throw const UpdateException(
          'Windows could not open the update installer.',
        );
      }
    }
    if (mounted) {
      setState(() => _status = 'Follow the prompts in the system installer.');
    }
  }, 'Could not open the downloaded update. Check for updates and try again.');

  @override
  Widget build(BuildContext context) {
    final update = _update;
    final installer = _installer;
    final progress = _progress;
    return Scaffold(
      appBar: AppBar(title: const Text('App updates')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, scrollBottomPadding(context)),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _installedVersion == null
                      ? 'Installed version'
                      : 'Installed version $_installedVersion',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Check GitHub Releases for a newer version of Salat Tracker.',
                ),
                const SizedBox(height: 12),
                if (progress != null) ...[
                  LinearProgressIndicator(
                    value: progress,
                    semanticsLabel: 'Downloading update',
                  ),
                  const SizedBox(height: 8),
                  Text('Downloading ${(progress * 100).round()}%'),
                ] else if (_busy) ...[
                  const LinearProgressIndicator(
                    semanticsLabel: 'Working on the update',
                  ),
                  const SizedBox(height: 8),
                ],
                if (_status != null)
                  Semantics(liveRegion: true, child: Text(_status!)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: _busy || _installedVersion == null
                          ? null
                          : _check,
                      child: const Text('Check for updates'),
                    ),
                    if (update != null)
                      FilledButton.icon(
                        onPressed: _busy
                            ? null
                            : installer == null
                            ? () => _download(update)
                            : () => _install(update, installer),
                        icon: Icon(
                          installer == null
                              ? Icons.download_outlined
                              : Icons.system_update_outlined,
                        ),
                        label: Text(
                          installer == null
                              ? 'Download update'
                              : 'Install update',
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
