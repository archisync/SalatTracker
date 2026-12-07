import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

const projectUrl = String.fromEnvironment(
  'REPO_URL',
  defaultValue: 'https://github.com/archisync/SalatTracker',
);

enum UpdatePlatform {
  android('SalatTracker-v', '.apk'),
  windows('SalatTracker-Setup-v', '.exe');

  const UpdatePlatform(this.prefix, this.extension);
  final String prefix;
  final String extension;
}

class UpdateException implements Exception {
  const UpdateException(this.message);
  final String message;
}

class AppUpdate {
  const AppUpdate._({
    required this.version,
    required this.name,
    required this.url,
    required this.size,
    required this.digest,
  });

  final String version;
  final String name;
  final Uri url;
  final int size;
  final String digest;
}

typedef _Version = ({int major, int minor, int patch});

final _releaseVersion = RegExp(
  r'^v?(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$',
);
final _repoPart = RegExp(r'^[A-Za-z0-9_.-]+$');
final _sha256 = RegExp(r'^sha256:([A-Fa-f0-9]{64})$');
const _maxPackageSize = 1024 * 1024 * 1024;

_Version? _parseVersion(String version) {
  final match = _releaseVersion.firstMatch(version);
  if (match == null) return null;
  return (
    major: int.parse(match[1]!),
    minor: int.parse(match[2]!),
    patch: int.parse(match[3]!),
  );
}

int _compareVersions(_Version left, _Version right) {
  final major = left.major.compareTo(right.major);
  if (major != 0) return major;
  final minor = left.minor.compareTo(right.minor);
  return minor != 0 ? minor : left.patch.compareTo(right.patch);
}

bool _isHttps(Uri url) =>
    url.scheme == 'https' && url.port == 443 && url.userInfo.isEmpty;

class GitHubUpdates {
  GitHubUpdates(
    this._client, {
    required this.platform,
    String repository = projectUrl,
  }) : _repository = Uri.tryParse(repository);

  final http.Client _client;
  final UpdatePlatform platform;
  final Uri? _repository;

  static const _requestTimeout = Duration(seconds: 20);
  static const _downloadHosts = {
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
    'github-releases.githubusercontent.com',
  };

  /// Selects the highest newer stable release that has this platform's package.
  Future<AppUpdate?> check(String installedVersion) async {
    final current = _parseVersion(installedVersion.split('+').first);
    if (current == null) {
      throw const UpdateException('This build has no release version.');
    }

    final repo = _repository;
    final parts = repo?.pathSegments.where((part) => part.isNotEmpty).toList();
    if (repo == null ||
        !_isHttps(repo) ||
        repo.host != 'github.com' ||
        repo.hasQuery ||
        repo.hasFragment ||
        parts == null ||
        parts.length != 2 ||
        !parts.every(
          (part) => _repoPart.hasMatch(part) && part != '.' && part != '..',
        )) {
      throw const UpdateException(
        'This build has no valid GitHub release repository.',
      );
    }

    final project = parts[1].replaceFirst(
      RegExp(r'\.git$', caseSensitive: false),
      '',
    );
    if (project.isEmpty || project == '.' || project == '..') {
      throw const UpdateException(
        'This build has no valid GitHub release repository.',
      );
    }
    final endpoint = Uri.https(
      'api.github.com',
      '/repos/${parts[0]}/$project/releases',
      {'per_page': '30'},
    );
    final request = http.Request('GET', endpoint)
      ..followRedirects = false
      ..headers['Accept'] = 'application/vnd.github+json'
      ..headers['User-Agent'] = 'SalatTracker';
    final response = await _client.send(request).timeout(_requestTimeout);
    final body = await response.stream.bytesToString().timeout(_requestTimeout);
    if (response.statusCode == 403 || response.statusCode == 429) {
      throw const UpdateException(
        'GitHub is limiting update checks. Try again later.',
      );
    }
    if (response.statusCode != 200) {
      throw const UpdateException(
        'Could not read this project’s GitHub releases.',
      );
    }

    final releases = jsonDecode(body);
    if (releases is! List) {
      throw const UpdateException(
        'GitHub returned an unexpected release list.',
      );
    }
    AppUpdate? update;
    var latest = current;
    for (final release in releases.whereType<Map>()) {
      final tag = release['tag_name'];
      final assets = release['assets'];
      if (release['draft'] != false ||
          release['prerelease'] != false ||
          tag is! String ||
          assets is! List) {
        continue;
      }
      final version = _parseVersion(tag);
      if (version == null || _compareVersions(version, latest) <= 0) continue;
      final versionName = '${version.major}.${version.minor}.${version.patch}';
      final name = '${platform.prefix}$versionName${platform.extension}';
      for (final asset in assets.whereType<Map>()) {
        if (asset['name'] != name || asset['state'] != 'uploaded') continue;
        final size = asset['size'];
        final digest = _sha256.firstMatch(
          asset['digest'] is String ? asset['digest'] as String : '',
        )?[1];
        final url = Uri.tryParse(
          asset['browser_download_url'] is String
              ? asset['browser_download_url'] as String
              : '',
        );
        if (size is! int ||
            size <= 0 ||
            size > _maxPackageSize ||
            digest == null ||
            url == null ||
            !_isHttps(url)) {
          continue;
        }
        final path = url.pathSegments;
        if (url.host != 'github.com' ||
            url.hasQuery ||
            url.hasFragment ||
            path.length != 6 ||
            path[0].toLowerCase() != parts[0].toLowerCase() ||
            path[1].toLowerCase() != project.toLowerCase() ||
            path[2] != 'releases' ||
            path[3] != 'download' ||
            path[4] != tag ||
            path[5] != name) {
          continue;
        }
        update = AppUpdate._(
          version: versionName,
          name: name,
          url: url,
          size: size,
          digest: digest.toLowerCase(),
        );
        latest = version;
        break;
      }
    }
    return update;
  }

  Future<File> download(
    AppUpdate update,
    Directory root, {
    required void Function(double) onProgress,
  }) async {
    await root.create(recursive: true);
    final directory = await root.createTemp('salattracker-update-');
    final file = File(
      '${directory.path}${Platform.pathSeparator}${update.name}',
    );
    try {
      final response = await _openDownload(update.url);
      var received = 0;
      final sink = file.openWrite();
      try {
        await sink.addStream(
          response.stream.timeout(_requestTimeout).map((chunk) {
            received += chunk.length;
            if (received > update.size) {
              throw const UpdateException(
                'The download is larger than the GitHub release file.',
              );
            }
            onProgress(received / update.size);
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
      await verify(file, update);
      return file;
    } catch (_) {
      try {
        if (await file.exists()) await file.delete();
        await directory.delete();
      } on FileSystemException {
        // Preserve the error that prevented the download from completing.
      }
      rethrow;
    }
  }

  /// Check the bytes again before passing the installer to the system.
  Future<void> verify(File file, AppUpdate update) async {
    if (!await file.exists() ||
        await file.length() != update.size ||
        (await sha256.bind(file.openRead()).first).toString() !=
            update.digest) {
      throw const UpdateException(
        'The file could not be verified. Download the update again.',
      );
    }
  }

  Future<http.StreamedResponse> _openDownload(Uri url) async {
    for (var redirects = 0; redirects <= 4; redirects++) {
      final request = http.Request('GET', url)..followRedirects = false;
      final response = await _client.send(request).timeout(_requestTimeout);
      if (response.statusCode == 200) return response;

      final location = response.headers['location'];
      await response.stream.listen(null).cancel();
      if (location == null ||
          !const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        break;
      }
      final next = url.resolve(location);
      if (!_isHttps(next) || !_downloadHosts.contains(next.host)) {
        throw const UpdateException(
          'GitHub returned an unexpected download address.',
        );
      }
      url = next;
    }
    throw const UpdateException(
      'The release file could not be downloaded from GitHub.',
    );
  }
}
