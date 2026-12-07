import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:salat_tracker/services/app_updates.dart';

const repository = 'https://github.com/example/salat';
final packageBytes = utf8.encode('test package');
final packageDigest = 'sha256:${sha256.convert(packageBytes)}';

Map<String, Object?> asset(
  String version, {
  bool windows = false,
  String? digest,
  String repo = repository,
}) {
  final name = windows
      ? 'SalatTracker-Setup-v$version.exe'
      : 'SalatTracker-v$version.apk';
  return {
    'name': name,
    'state': 'uploaded',
    'size': packageBytes.length,
    'digest': digest ?? packageDigest,
    'browser_download_url': '$repo/releases/download/v$version/$name',
  };
}

Map<String, Object> release(
  String version,
  List<Map<String, Object?>> assets, {
  bool draft = false,
  bool prerelease = false,
}) => {
  'tag_name': 'v$version',
  'draft': draft,
  'prerelease': prerelease,
  'assets': assets,
};

http.Response metadata(List<Map<String, Object>> releases) => http.Response(
  jsonEncode(releases),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('chooses the latest stable update for each platform in numeric version order', () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'api.github.com');
      expect(request.url.path, '/repos/example/salat/releases');
      return metadata([
        release('1.11.0', [asset('1.11.0')], prerelease: true),
        release('1.10.9', [asset('1.10.9')], draft: true),
        release('1.10.2', [asset('1.10.2'), asset('1.10.2', windows: true)]),
        release('1.9.10', [asset('1.9.10')]),
        release('1.10.3', [asset('1.10.3', windows: true)]),
      ]);
    });
    addTearDown(client.close);
    final android = GitHubUpdates(
      client,
      platform: UpdatePlatform.android,
      repository: repository,
    );
    final windows = GitHubUpdates(
      client,
      platform: UpdatePlatform.windows,
      repository: repository,
    );
    expect(
      (await android.check('1.9.9+108'))?.name,
      'SalatTracker-v1.10.2.apk',
    );
    expect(
      (await windows.check('1.9.9'))?.name,
      'SalatTracker-Setup-v1.10.3.exe',
    );
    expect(await windows.check('1.10.3'), isNull);
  });

  test('ignores packages without a digest and packages from a different repository', () async {
    final client = MockClient(
      (_) async => metadata([
        release('1.1.1', [asset('1.1.1', digest: '')]),
        release('1.1.2', [
          asset('1.1.2', repo: 'https://github.com/another/salat'),
        ]),
        release('1.1.3', [
          asset('1.1.3', repo: 'http://github.com/example/salat'),
        ]),
      ]),
    );
    addTearDown(client.close);
    final updates = GitHubUpdates(
      client,
      platform: UpdatePlatform.android,
      repository: repository,
    );
    expect(await updates.check('1.0.0'), isNull);
  });

  test('downloads from GitHub’s asset host and verifies the installer before handoff', () async {
    final root = await Directory.systemTemp.createTemp('salat-updater-test-');
    addTearDown(() => root.delete(recursive: true));
    final requestedHosts = <String>[];
    final client = MockClient((request) async {
      final host = request.url.host;
      requestedHosts.add(host);
      if (host == 'api.github.com') {
        return metadata([
          release('1.1.0', [asset('1.1.0', windows: true)]),
        ]);
      }
      if (host == 'github.com') {
        return http.Response(
          '',
          302,
          headers: {
            'location': 'https://release-assets.githubusercontent.com/download',
          },
        );
      }
      return http.Response.bytes(packageBytes, 200);
    });
    addTearDown(client.close);
    final updates = GitHubUpdates(
      client,
      platform: UpdatePlatform.windows,
      repository: repository,
    );
    final update = (await updates.check('1.0.0'))!;
    final progress = <double>[];
    final installer = await updates.download(
      update,
      root,
      onProgress: progress.add,
    );
    expect(requestedHosts, [
      'api.github.com',
      'github.com',
      'release-assets.githubusercontent.com',
    ]);
    expect(await installer.readAsBytes(), packageBytes);
    expect(progress.last, 1);
    await installer.writeAsString('fake package');
    await expectLater(
      updates.verify(installer, update),
      throwsA(isA<UpdateException>()),
    );
  });

  test('rejects invalid package hashes and untrusted redirects without leaving a partial file', () async {
    final root = await Directory.systemTemp.createTemp('salat-updater-test-');
    addTearDown(() => root.delete(recursive: true));
    var invalidRedirect = false;
    final client = MockClient((request) async {
      if (request.url.host == 'api.github.com') {
        return metadata([
          release('1.1.0', [asset('1.1.0')]),
        ]);
      }
      expect(request.url.host, 'github.com');
      return invalidRedirect
          ? http.Response(
              '',
              302,
              headers: {
                'location': 'https://release-assets.githubusercontent.com.invalid/installer',
              },
            )
          : http.Response('fake package', 200);
    });
    addTearDown(client.close);
    final updates = GitHubUpdates(
      client,
      platform: UpdatePlatform.android,
      repository: repository,
    );
    final update = (await updates.check('1.0.0'))!;
    await expectLater(
      updates.download(update, root, onProgress: (_) {}),
      throwsA(isA<UpdateException>()),
    );
    expect(await root.list().toList(), isEmpty);
    invalidRedirect = true;
    await expectLater(
      updates.download(update, root, onProgress: (_) {}),
      throwsA(isA<UpdateException>()),
    );
    expect(await root.list().toList(), isEmpty);
  });
}
