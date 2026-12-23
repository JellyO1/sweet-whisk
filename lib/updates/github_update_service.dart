import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/app_exception.dart';
import 'update_service.dart';

/// Reads the latest stable release from the public GitHub repository, downloads
/// the universal Android APK to the app cache and verifies its checksum.
class GithubUpdateService implements UpdateService {
  GithubUpdateService({
    this.repository = kUpdateRepository,
    http.Client? client,
    Future<Directory> Function()? cacheDirectoryProvider,
    Duration timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _cacheDirectoryProvider = cacheDirectoryProvider ?? _defaultCacheDir,
       _timeout = timeout;

  final String repository;
  final http.Client _client;
  final bool _ownsClient;
  final Future<Directory> Function() _cacheDirectoryProvider;
  final Duration _timeout;

  static Future<Directory> _defaultCacheDir() async {
    final temp = await getTemporaryDirectory();
    return Directory(p.join(temp.path, 'updates'));
  }

  @override
  Future<AppUpdate?> checkForUpdate({required String currentVersion}) async {
    final uri = Uri.https(
      'api.github.com',
      '/repos/$repository/releases/latest',
    );
    http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
              'User-Agent': 'SweetWhisk/$currentVersion (Android)',
            },
          )
          .timeout(_timeout);
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('update_network');
    }

    if (response.statusCode == 404) return null;
    if (response.statusCode == 429 || response.statusCode == 403) {
      throw const AppException('update_rate_limited');
    }
    if (response.statusCode != 200) {
      throw const AppException('update_server');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const AppException('update_invalid_release');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const AppException('update_invalid_release');
    }
    return parseLatestRelease(
      decoded,
      currentVersion: currentVersion,
      repository: repository,
    );
  }

  @override
  Future<String> downloadUpdate(
    AppUpdate update, {
    required UpdateProgressCallback onProgress,
  }) async {
    final expectedChecksum = await _fetchChecksum(update);
    final apkUri = Uri.tryParse(update.apkUrl);
    if (apkUri == null) {
      throw const AppException('update_invalid_release');
    }

    Directory dir;
    try {
      dir = await _cacheDirectoryProvider();
      await dir.create(recursive: true);
    } catch (_) {
      throw const AppException('update_storage');
    }

    final safeVersion = update.versionName.replaceAll(
      RegExp(r'[^0-9A-Za-z._-]'),
      '_',
    );
    final target = File(p.join(dir.path, 'SweetWhisk-$safeVersion.apk'));
    final part = File('${target.path}.part');
    IOSink? sink;
    try {
      if (await part.exists()) await part.delete();
      final request = http.Request('GET', apkUri)
        ..headers['User-Agent'] = 'SweetWhisk-Android-Updater';
      final streamed = await _client.send(request).timeout(_timeout);
      if (streamed.statusCode != 200) {
        await streamed.stream.drain<void>();
        throw const AppException('update_download');
      }
      final total = streamed.contentLength ?? update.apkSizeBytes;
      sink = part.openWrite();
      var received = 0;
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      final actual = (await sha256.bind(part.openRead()).first).toString();
      if (actual.toLowerCase() != expectedChecksum.toLowerCase()) {
        await _deleteQuietly(part);
        throw const AppException('update_checksum');
      }
      if (await target.exists()) await target.delete();
      await part.rename(target.path);
      await _removeOldDownloads(dir, keep: target.path);
      return target.path;
    } on AppException {
      await _closeQuietly(sink);
      await _deleteQuietly(part);
      rethrow;
    } on FileSystemException {
      await _closeQuietly(sink);
      await _deleteQuietly(part);
      throw const AppException('update_storage');
    } catch (_) {
      await _closeQuietly(sink);
      await _deleteQuietly(part);
      throw const AppException('update_download');
    }
  }

  Future<String> _fetchChecksum(AppUpdate update) async {
    final checksumUri = Uri.tryParse(update.checksumUrl);
    if (checksumUri == null) {
      throw const AppException('update_invalid_release');
    }
    http.Response response;
    try {
      response = await _client
          .get(
            checksumUri,
            headers: {
              'Accept': 'text/plain',
              'User-Agent': 'SweetWhisk-Android-Updater',
            },
          )
          .timeout(_timeout);
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('update_download');
    }
    if (response.statusCode != 200) {
      throw const AppException('update_download');
    }
    final parsed = parseChecksum(response.body);
    if (parsed == null) {
      throw const AppException('update_invalid_release');
    }
    return parsed;
  }

  Future<void> _removeOldDownloads(
    Directory dir, {
    required String keep,
  }) async {
    try {
      await for (final entity in dir.list()) {
        if (entity is! File || entity.path == keep) continue;
        if (entity.path.endsWith('.apk') || entity.path.endsWith('.part')) {
          await entity.delete();
        }
      }
    } catch (_) {
      // Cleanup is best-effort.
    }
  }

  Future<void> _closeQuietly(IOSink? sink) async {
    if (sink == null) return;
    try {
      await sink.close();
    } catch (_) {}
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_ownsClient) _client.close();
  }
}

/// Parses a SHA-256 checksum file such as `<64 hex>  SweetWhisk-android.apk`.
String? parseChecksum(String body) {
  final trimmed = body.trim();
  if (trimmed.isEmpty) return null;
  final first = trimmed.split(RegExp(r'\s+')).first;
  if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(first)) return null;
  return first.toLowerCase();
}

/// Extracts the stable `MAJOR.MINOR.PATCH` release version from a `vX.Y.Z`
/// tag. Pre-release or malformed tags return null and are not offered.
String? parseReleaseTagVersion(String tagName) {
  final match = RegExp(
    r'^v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$',
  ).firstMatch(tagName.trim());
  if (match == null) return null;
  return '${match.group(1)}.${match.group(2)}.${match.group(3)}';
}

List<int>? _parseInstalledVersion(String value) {
  final trimmed = value.trim().split('+').first;
  final match = RegExp(
    r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$',
  ).firstMatch(trimmed);
  if (match == null) return null;
  return [
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  ];
}

bool _isNewerVersion(List<int> latest, List<int> current) {
  for (var i = 0; i < 3; i++) {
    if (latest[i] != current[i]) return latest[i] > current[i];
  }
  return false;
}

/// Interprets the JSON returned by GitHub's `releases/latest` endpoint.
///
/// Pure function for unit tests. Returns null when the latest release is not
/// newer than [currentVersion]; throws [AppException] with
/// `update_invalid_release` when a newer release is malformed or missing the
/// expected assets.
AppUpdate? parseLatestRelease(
  Map<String, dynamic> json, {
  required String currentVersion,
  String repository = kUpdateRepository,
}) {
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final tag = json['tag_name'];
  if (tag is! String) throw const AppException('update_invalid_release');
  final latestVersion = parseReleaseTagVersion(tag);
  final current = _parseInstalledVersion(currentVersion);
  if (latestVersion == null || current == null) {
    throw const AppException('update_invalid_release');
  }
  final latestParts = latestVersion.split('.').map(int.parse).toList();
  if (!_isNewerVersion(latestParts, current)) return null;

  final assetsRaw = json['assets'];
  if (assetsRaw is! List) throw const AppException('update_invalid_release');
  final assets = <String, Map<String, dynamic>>{};
  for (final asset in assetsRaw) {
    if (asset is! Map<String, dynamic>) continue;
    final name = asset['name'];
    if (name is String && !assets.containsKey(name)) {
      assets[name] = asset;
    }
  }
  final apk = assets[kUpdateApkAsset];
  final checksum = assets[kUpdateChecksumAsset];
  if (apk == null || checksum == null) {
    throw const AppException('update_invalid_release');
  }

  String requireDownloadUrl(Map<String, dynamic> asset, String expectedName) {
    final raw = asset['browser_download_url'];
    final uri = raw is String ? Uri.tryParse(raw) : null;
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.toLowerCase() != 'github.com' ||
        !uri.path.startsWith('/$repository/releases/download/') ||
        !uri.path.endsWith('/$expectedName')) {
      throw const AppException('update_invalid_release');
    }
    return raw as String;
  }

  final apkUrl = requireDownloadUrl(apk, kUpdateApkAsset);
  final checksumUrl = requireDownloadUrl(checksum, kUpdateChecksumAsset);

  final releaseUrlRaw = json['html_url'];
  final releaseUri = releaseUrlRaw is String
      ? Uri.tryParse(releaseUrlRaw)
      : null;
  final releaseUrl =
      releaseUri != null &&
          releaseUri.scheme == 'https' &&
          releaseUri.host.toLowerCase() == 'github.com'
      ? releaseUrlRaw as String
      : 'https://github.com/$repository/releases/tag/${Uri.encodeComponent(tag.trim())}';

  final notesRaw = json['body'];
  final publishedRaw = json['published_at'];
  return AppUpdate(
    versionName: latestVersion,
    tagName: tag.trim(),
    notes: notesRaw is String ? notesRaw.trim() : '',
    releaseUrl: releaseUrl,
    apkUrl: apkUrl,
    checksumUrl: checksumUrl,
    apkAssetName: kUpdateApkAsset,
    checksumAssetName: kUpdateChecksumAsset,
    apkSizeBytes: apk['size'] is int ? apk['size'] as int : null,
    publishedAt: publishedRaw is String
        ? DateTime.tryParse(publishedRaw)
        : null,
  );
}
