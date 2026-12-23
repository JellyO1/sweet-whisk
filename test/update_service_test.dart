import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sweet_whisk/core/app_exception.dart';
import 'package:sweet_whisk/updates/github_update_service.dart';
import 'package:sweet_whisk/updates/update_service.dart';

const _repo = 'JellyO1/sweet-whisk';
const _apkBase = 'https://github.com/$_repo/releases/download/v1.1.0';

Map<String, dynamic> _asset(String name, {String? url, int? size}) => {
  'name': name,
  'browser_download_url': url ?? '$_apkBase/$name',
  'size': ?size,
};

Map<String, dynamic> _release({
  String tag = 'v1.1.0',
  String body = 'Faster stock checks and in-app updates.',
  bool prerelease = false,
  bool draft = false,
  List<Map<String, dynamic>>? assets,
}) => {
  'tag_name': tag,
  'name': 'Sweet Whisk $tag',
  'body': body,
  'draft': draft,
  'prerelease': prerelease,
  'html_url': 'https://github.com/$_repo/releases/tag/$tag',
  'published_at': '2026-12-23T10:00:00Z',
  'assets':
      assets ??
      [
        _asset(kUpdateApkAsset, size: 59000000),
        _asset(kUpdateChecksumAsset, size: 90),
      ],
};

Matcher throwsCode(String code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

void main() {
  group('release parsing', () {
    test('accepts only stable vMAJOR.MINOR.PATCH tags', () {
      expect(parseReleaseTagVersion('v1.1.0'), '1.1.0');
      expect(parseReleaseTagVersion(' v0.0.1 '), '0.0.1');
      expect(parseReleaseTagVersion('v10.20.30'), '10.20.30');
      expect(parseReleaseTagVersion('1.1.0'), isNull);
      expect(parseReleaseTagVersion('v1.1'), isNull);
      expect(parseReleaseTagVersion('v1.1.0-beta.1'), isNull);
      expect(parseReleaseTagVersion('v1.01.0'), isNull);
      expect(parseReleaseTagVersion('v1.1.0+2'), isNull);
    });

    test('parses checksum files in common formats', () {
      final hash = 'a' * 64;
      expect(parseChecksum('$hash  SweetWhisk-android.apk\n'), hash);
      expect(parseChecksum('${'A' * 64}\n'), 'a' * 64);
      expect(parseChecksum(''), isNull);
      expect(parseChecksum('not-a-hash  SweetWhisk-android.apk'), isNull);
      expect(parseChecksum('${'g' * 64}  file'), isNull);
      expect(parseChecksum('${'a' * 63}  file'), isNull);
    });

    test('returns the update only when the latest stable release is newer', () {
      final newer = parseLatestRelease(
        _release(),
        currentVersion: '1.0.0',
        repository: _repo,
      );
      expect(newer, isNotNull);
      expect(newer!.versionName, '1.1.0');
      expect(newer.tagName, 'v1.1.0');
      expect(newer.notes, 'Faster stock checks and in-app updates.');
      expect(newer.apkUrl, '$_apkBase/$kUpdateApkAsset');
      expect(newer.checksumUrl, '$_apkBase/$kUpdateChecksumAsset');
      expect(newer.apkSizeBytes, 59000000);
      expect(newer.publishedAt, DateTime.utc(2026, 12, 23, 10));

      expect(
        parseLatestRelease(
          _release(),
          currentVersion: '1.1.0',
          repository: _repo,
        ),
        isNull,
      );
      expect(
        parseLatestRelease(
          _release(tag: 'v1.0.9'),
          currentVersion: '1.1.0',
          repository: _repo,
        ),
        isNull,
      );
      expect(
        parseLatestRelease(
          _release(),
          currentVersion: '1.0.0+7',
          repository: _repo,
        ),
        isNotNull,
      );
    });

    test('ignores pre-releases and drafts', () {
      expect(
        parseLatestRelease(
          _release(prerelease: true),
          currentVersion: '1.0.0',
          repository: _repo,
        ),
        isNull,
      );
      expect(
        parseLatestRelease(
          _release(draft: true),
          currentVersion: '1.0.0',
          repository: _repo,
        ),
        isNull,
      );
      expect(
        () => parseLatestRelease(
          _release(tag: 'v1.1.0-beta.1'),
          currentVersion: '1.0.0',
          repository: _repo,
        ),
        throwsCode('update_invalid_release'),
      );
    });

    test('rejects newer releases without both expected assets', () {
      expect(
        () => parseLatestRelease(
          _release(assets: [_asset(kUpdateApkAsset)]),
          currentVersion: '1.0.0',
          repository: _repo,
        ),
        throwsCode('update_invalid_release'),
      );
      expect(
        () => parseLatestRelease(
          _release(assets: [_asset(kUpdateChecksumAsset)]),
          currentVersion: '1.0.0',
          repository: _repo,
        ),
        throwsCode('update_invalid_release'),
      );
      expect(
        () => parseLatestRelease(
          _release(assets: []),
          currentVersion: '1.0.0',
          repository: _repo,
        ),
        throwsCode('update_invalid_release'),
      );
    });

    test('rejects download URLs outside this repository on GitHub', () {
      for (final badUrl in [
        'http://github.com/$_repo/releases/download/v1.1.0/$kUpdateApkAsset',
        'https://evil.example/$_repo/releases/download/v1.1.0/$kUpdateApkAsset',
        'https://github.com/other/repo/releases/download/v1.1.0/$kUpdateApkAsset',
        'https://github.com/$_repo/releases/download/v1.1.0/other.apk',
      ]) {
        expect(
          () => parseLatestRelease(
            _release(
              assets: [
                _asset(kUpdateApkAsset, url: badUrl),
                _asset(kUpdateChecksumAsset),
              ],
            ),
            currentVersion: '1.0.0',
            repository: _repo,
          ),
          throwsCode('update_invalid_release'),
          reason: badUrl,
        );
      }
    });
  });

  group('GitHub service', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('sweet_whisk_update_');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('checks the latest release with GitHub API headers', () async {
      late http.Request seen;
      final client = MockClient((request) async {
        seen = request;
        return http.Response(jsonEncode(_release()), 200);
      });
      final service = GithubUpdateService(repository: _repo, client: client);
      final update = await service.checkForUpdate(currentVersion: '1.0.0');
      expect(update?.versionName, '1.1.0');
      expect(
        seen.url.toString(),
        'https://api.github.com/repos/$_repo/releases/latest',
      );
      expect(seen.headers['Accept'], 'application/vnd.github+json');
      expect(seen.headers['X-GitHub-Api-Version'], '2022-11-28');
      expect(seen.headers['User-Agent'], 'SweetWhisk/1.0.0 (Android)');
      service.dispose();
    });

    test('maps HTTP and network failures to friendly error codes', () async {
      Future<void> expectFailure(
        MockClientHandler handler,
        String code, {
        Duration timeout = const Duration(seconds: 2),
      }) async {
        final service = GithubUpdateService(
          repository: _repo,
          client: MockClient(handler),
          timeout: timeout,
        );
        await expectLater(
          service.checkForUpdate(currentVersion: '1.0.0'),
          throwsCode(code),
        );
        service.dispose();
      }

      await expectFailure(
        (_) async => http.Response('{}', 403),
        'update_rate_limited',
      );
      await expectFailure(
        (_) async => http.Response('{}', 429),
        'update_rate_limited',
      );
      await expectFailure(
        (_) async => http.Response('oops', 500),
        'update_server',
      );
      await expectFailure(
        (_) async => throw const SocketException('offline'),
        'update_network',
      );
      await expectFailure(
        (_) async => http.Response('not-json', 200),
        'update_invalid_release',
      );
      await expectFailure(
        (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          return http.Response(jsonEncode(_release()), 200);
        },
        'update_network',
        timeout: const Duration(milliseconds: 15),
      );
    });

    test(
      'returns no update when no release exists or it is not newer',
      () async {
        final noReleases = GithubUpdateService(
          repository: _repo,
          client: MockClient(
            (_) async => http.Response('{"message":"Not Found"}', 404),
          ),
        );
        expect(
          await noReleases.checkForUpdate(currentVersion: '1.0.0'),
          isNull,
        );
        noReleases.dispose();

        final sameVersion = GithubUpdateService(
          repository: _repo,
          client: MockClient(
            (_) async => http.Response(jsonEncode(_release()), 200),
          ),
        );
        expect(
          await sameVersion.checkForUpdate(currentVersion: '1.1.0'),
          isNull,
        );
        sameVersion.dispose();
      },
    );

    test(
      'downloads, reports progress and verifies the SHA-256 checksum',
      () async {
        final apkBytes = List<int>.generate(200, (i) => i % 251);
        final hash = sha256.convert(apkBytes).toString();
        final requests = <String>[];
        final client = MockClient((request) async {
          requests.add(request.url.toString());
          if (request.url.path.endsWith('.sha256')) {
            return http.Response('$hash  $kUpdateApkAsset\n', 200);
          }
          if (request.url.path.endsWith('.apk')) {
            return http.Response.bytes(
              apkBytes,
              200,
              headers: {'content-length': '${apkBytes.length}'},
            );
          }
          if (request.url.path.endsWith('/releases/latest')) {
            return http.Response(jsonEncode(_release()), 200);
          }
          return http.Response('not found', 404);
        });
        final service = GithubUpdateService(
          repository: _repo,
          client: client,
          cacheDirectoryProvider: () async => tempDir,
        );
        final update = await service.checkForUpdate(currentVersion: '1.0.0');
        final progress = <(int, int?)>[];
        final path = await service.downloadUpdate(
          update!,
          onProgress: (received, total) => progress.add((received, total)),
        );

        expect(path, '${tempDir.path}/SweetWhisk-1.1.0.apk');
        expect(await File(path).readAsBytes(), apkBytes);
        expect(progress, isNotEmpty);
        expect(progress.last, (apkBytes.length, apkBytes.length));
        expect(progress.every((p) => p.$1 <= apkBytes.length), isTrue);
        expect(requests.where((r) => r.endsWith('.apk')).single, update.apkUrl);
        expect(requests.any((r) => r.endsWith('.sha256')), isTrue);
        expect(await File('$path.part').exists(), isFalse);
        service.dispose();
      },
    );

    test('refuses to install a download with a bad checksum', () async {
      final apkBytes = utf8.encode('this is not the expected apk');
      final client = MockClient((request) async {
        if (request.url.path.endsWith('.sha256')) {
          return http.Response('${'0' * 64}  $kUpdateApkAsset\n', 200);
        }
        if (request.url.path.endsWith('.apk')) {
          return http.Response.bytes(apkBytes, 200);
        }
        return http.Response('not found', 404);
      });
      final service = GithubUpdateService(
        repository: _repo,
        client: client,
        cacheDirectoryProvider: () async => tempDir,
      );
      await expectLater(
        service.downloadUpdate(
          parseLatestRelease(
            _release(
              assets: [
                _asset(kUpdateApkAsset, size: apkBytes.length),
                _asset(kUpdateChecksumAsset),
              ],
            ),
            currentVersion: '1.0.0',
            repository: _repo,
          )!,
          onProgress: (_, _) {},
        ),
        throwsCode('update_checksum'),
      );
      expect(tempDir.listSync(), isEmpty);
      service.dispose();
    });

    test(
      'rejects malformed checksum files and failed asset downloads',
      () async {
        final update = parseLatestRelease(
          _release(),
          currentVersion: '1.0.0',
          repository: _repo,
        )!;

        final badChecksum = GithubUpdateService(
          repository: _repo,
          client: MockClient((request) async {
            if (request.url.path.endsWith('.sha256')) {
              return http.Response('nonsense', 200);
            }
            return http.Response.bytes([1, 2, 3], 200);
          }),
          cacheDirectoryProvider: () async => tempDir,
        );
        await expectLater(
          badChecksum.downloadUpdate(update, onProgress: (_, _) {}),
          throwsCode('update_invalid_release'),
        );
        badChecksum.dispose();

        final failedApk = GithubUpdateService(
          repository: _repo,
          client: MockClient((request) async {
            if (request.url.path.endsWith('.sha256')) {
              return http.Response('${'a' * 64}  $kUpdateApkAsset', 200);
            }
            return http.Response('upstream error', 502);
          }),
          cacheDirectoryProvider: () async => tempDir,
        );
        await expectLater(
          failedApk.downloadUpdate(update, onProgress: (_, _) {}),
          throwsCode('update_download'),
        );
        failedApk.dispose();
      },
    );

    test(
      'reports storage failures when the cache directory is unusable',
      () async {
        final notADirectory = File('${tempDir.path}/blocked');
        await notADirectory.writeAsString('x');
        final client = MockClient((request) async {
          if (request.url.path.endsWith('.sha256')) {
            return http.Response('${'a' * 64}  $kUpdateApkAsset', 200);
          }
          return http.Response.bytes([1, 2, 3], 200);
        });
        final service = GithubUpdateService(
          repository: _repo,
          client: client,
          cacheDirectoryProvider: () async => Directory(notADirectory.path),
        );
        await expectLater(
          service.downloadUpdate(
            parseLatestRelease(
              _release(),
              currentVersion: '1.0.0',
              repository: _repo,
            )!,
            onProgress: (_, _) {},
          ),
          throwsCode('update_storage'),
        );
        service.dispose();
      },
    );
  });
}
