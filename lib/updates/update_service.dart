import '../core/app_exception.dart';

/// Public repository that hosts Sweet Whisk GitHub Releases. Override at build
/// time with `--dart-define=UPDATE_REPO=owner/repo` (for a fork or staging).
const String kUpdateRepository = String.fromEnvironment(
  'UPDATE_REPO',
  defaultValue: 'JellyO1/sweet-whisk',
);

/// Fixed asset names uploaded by the Android release workflow.
const String kUpdateApkAsset = 'SweetWhisk-android.apk';
const String kUpdateChecksumAsset = 'SweetWhisk-android.apk.sha256';

/// A newer GitHub release that can be downloaded and installed on Android.
class AppUpdate {
  const AppUpdate({
    required this.versionName,
    required this.tagName,
    required this.notes,
    required this.releaseUrl,
    required this.apkUrl,
    required this.checksumUrl,
    required this.apkAssetName,
    required this.checksumAssetName,
    this.apkSizeBytes,
    this.publishedAt,
  });

  /// Normalised `MAJOR.MINOR.PATCH` version from the release tag.
  final String versionName;
  final String tagName;
  final String notes;
  final String releaseUrl;
  final String apkUrl;
  final String checksumUrl;
  final String apkAssetName;
  final String checksumAssetName;
  final int? apkSizeBytes;
  final DateTime? publishedAt;
}

typedef UpdateProgressCallback = void Function(int received, int? total);

/// Boundary around GitHub Releases and APK downloading so [AppState] and the
/// Settings UI can be tested without network access.
abstract class UpdateService {
  /// Returns the newest installable release when it is newer than
  /// [currentVersion], otherwise null. Throws [AppException] on failure.
  Future<AppUpdate?> checkForUpdate({required String currentVersion});

  /// Downloads [update] to a local file, verifies its SHA-256 checksum and
  /// returns the file path. Throws [AppException] on failure.
  Future<String> downloadUpdate(
    AppUpdate update, {
    required UpdateProgressCallback onProgress,
  });

  void dispose() {}
}

/// Placeholder used when tests do not inject an update service.
class DisabledUpdateService implements UpdateService {
  const DisabledUpdateService();

  @override
  Future<AppUpdate?> checkForUpdate({required String currentVersion}) {
    throw const AppException('update_not_supported');
  }

  @override
  Future<String> downloadUpdate(
    AppUpdate update, {
    required UpdateProgressCallback onProgress,
  }) {
    throw const AppException('update_not_supported');
  }

  @override
  void dispose() {}
}
