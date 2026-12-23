import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../core/dates.dart';
import '../data/csv_exporter.dart';
import '../data/models.dart';
import '../data/shop_repository.dart';
import '../l10n/app_localizations.dart';
import '../services/device_services.dart';
import '../updates/update_service.dart';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  readyToInstall,
  error,
}

/// App-wide state: data revision (screens re-query on change), language
/// preference, last backup time, export/backup coordination and the in-app
/// Android updater.
class AppState extends ChangeNotifier {
  AppState({
    required this.repository,
    required this.device,
    UpdateService? updates,
  }) : updates = updates ?? const DisabledUpdateService();

  final ShopRepository repository;
  final DeviceServices device;
  final UpdateService updates;

  static const _autoCheckSetting = 'update_auto_check';
  static const _lastCheckedSetting = 'update_last_checked_at';

  int _revision = 0;
  String _languageSetting = 'system';
  String? _lastBackupAtIso;
  String _appVersion = '1.0.0';
  String _appBuildNumber = '1';

  // Updater state (in-memory except the two settings above).
  bool _autoCheckUpdates = false;
  String? _lastUpdateCheckIso;
  UpdatePhase _updatePhase = UpdatePhase.idle;
  AppUpdate? _availableUpdate;
  Object? _updateError;
  bool _updateErrorDuringDownload = false;
  bool _updateCheckInFlight = false;
  bool _autoCheckAttempted = false;
  int _downloadedByteCount = 0;
  int? _downloadTotalBytes;
  String? _downloadedApkPath;
  bool _needsInstallPermission = false;
  bool _installerOpened = false;
  DateTime _lastProgressNotification = DateTime.fromMillisecondsSinceEpoch(0);

  int get revision => _revision;
  String get languageSetting => _languageSetting;
  String get appVersion => _appVersion;
  String get appBuildNumber => _appBuildNumber;

  DateTime? get lastBackupAt {
    final raw = _lastBackupAtIso;
    if (raw == null) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  DateTime get today => todayOnly(repository.now());

  /// Null means "follow the device language".
  Locale? get localeOverride => switch (_languageSetting) {
    'en' => const Locale('en'),
    'pt_PT' => const Locale('pt', 'PT'),
    _ => null,
  };

  // -------------------------------------------------------------------------
  // Updater getters
  // -------------------------------------------------------------------------

  bool get autoCheckUpdates => _autoCheckUpdates;

  DateTime? get lastUpdateCheckAt {
    final raw = _lastUpdateCheckIso;
    if (raw == null) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  UpdatePhase get updatePhase => _updatePhase;
  AppUpdate? get availableUpdate => _availableUpdate;
  Object? get updateError => _updateError;
  bool get updateErrorDuringDownload => _updateErrorDuringDownload;
  bool get updateCheckInFlight => _updateCheckInFlight;
  int get downloadedBytes => _downloadedByteCount;
  int? get downloadTotalBytes => _downloadTotalBytes;
  String? get downloadedApkPath => _downloadedApkPath;
  bool get needsInstallPermission => _needsInstallPermission;
  bool get installerOpened => _installerOpened;

  bool get updateAvailable => _availableUpdate != null;

  /// 0..1 when the download size is known, otherwise null (indeterminate).
  double? get updateDownloadProgress {
    final total = _downloadTotalBytes;
    if (total == null || total <= 0) return null;
    return (_downloadedByteCount / total).clamp(0.0, 1.0).toDouble();
  }

  Future<void> init() async {
    await _reloadSettings();
    _appVersion = await device.appVersion();
    _appBuildNumber = await device.appBuildNumber();
  }

  Future<void> _reloadSettings() async {
    final language = await repository.getSetting('language');
    _languageSetting = const ['system', 'en', 'pt_PT'].contains(language)
        ? language!
        : 'system';
    _lastBackupAtIso = await repository.getSetting('last_backup_at');
    _autoCheckUpdates = (await repository.getSetting(_autoCheckSetting)) == '1';
    _lastUpdateCheckIso = await repository.getSetting(_lastCheckedSetting);
  }

  /// Runs a repository mutation and rebuilds listeners when it succeeds.
  Future<T> run<T>(Future<T> Function() action) async {
    final result = await action();
    _revision++;
    notifyListeners();
    return result;
  }

  Future<void> setLanguage(String setting) async {
    assert(const ['system', 'en', 'pt_PT'].contains(setting));
    await repository.setSetting('language', setting);
    _languageSetting = setting;
    _revision++;
    notifyListeners();
  }

  void bump() {
    _revision++;
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Android in-app updates
  // -------------------------------------------------------------------------

  /// Called once after the UI starts. When the user enabled automatic checks
  /// and the last attempt is at least 24 hours old, checks quietly for a newer
  /// GitHub release. Failures stay silent and are retried next launch.
  Future<void> maybeAutoCheckForUpdates() async {
    if (_autoCheckAttempted) return;
    _autoCheckAttempted = true;
    if (!device.supportsInAppUpdates || !_autoCheckUpdates) return;
    if (_updateCheckInFlight || _updatePhase == UpdatePhase.downloading) return;
    final now = repository.now();
    final last = lastUpdateCheckAt;
    if (last != null && now.difference(last) < const Duration(hours: 24)) {
      return;
    }
    await checkForUpdate(manual: false);
  }

  Future<void> setAutoCheckUpdates(bool enabled) async {
    if (_autoCheckUpdates == enabled) return;
    final previous = _autoCheckUpdates;
    _autoCheckUpdates = enabled;
    notifyListeners();
    try {
      await repository.setSetting(_autoCheckSetting, enabled ? '1' : '0');
    } catch (_) {
      _autoCheckUpdates = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _recordUpdateCheckTime() async {
    final iso = utcNowIso(repository.now());
    _lastUpdateCheckIso = iso;
    try {
      await repository.setSetting(_lastCheckedSetting, iso);
    } catch (_) {
      // The check result is still useful for this session if persisting the
      // timestamp fails.
    }
  }

  Future<void> checkForUpdate({bool manual = true}) async {
    if (_updateCheckInFlight || _updatePhase == UpdatePhase.downloading) return;
    _updateCheckInFlight = true;
    _updatePhase = UpdatePhase.checking;
    _updateError = null;
    _updateErrorDuringDownload = false;
    notifyListeners();
    try {
      final latest = await updates.checkForUpdate(currentVersion: _appVersion);
      _availableUpdate = latest;
      _downloadedApkPath = null;
      _downloadedByteCount = 0;
      _downloadTotalBytes = latest?.apkSizeBytes;
      _needsInstallPermission = false;
      _installerOpened = false;
      _updatePhase = latest == null
          ? UpdatePhase.upToDate
          : UpdatePhase.available;
    } catch (error) {
      if (manual) {
        _updatePhase = UpdatePhase.error;
        _updateError = error;
        _updateErrorDuringDownload = false;
      } else {
        _updatePhase = _availableUpdate == null
            ? UpdatePhase.idle
            : UpdatePhase.available;
        _updateError = null;
      }
    } finally {
      _updateCheckInFlight = false;
      await _recordUpdateCheckTime();
      notifyListeners();
    }
  }

  void _onDownloadProgress(int received, int? total) {
    _downloadedByteCount = received;
    _downloadTotalBytes = total ?? _downloadTotalBytes;
    final now = DateTime.now();
    final complete = total != null && total > 0 && received >= total;
    if (complete ||
        now.difference(_lastProgressNotification) >=
            const Duration(milliseconds: 120)) {
      _lastProgressNotification = now;
      notifyListeners();
    }
  }

  /// Downloads the available update (if needed), verifies its checksum and
  /// opens Android's installer. If Android still needs permission to install
  /// unknown apps, opens that setting instead and leaves the download ready.
  Future<void> downloadAndInstallUpdate() async {
    final update = _availableUpdate;
    if (update == null ||
        _updatePhase == UpdatePhase.downloading ||
        _updateCheckInFlight) {
      return;
    }
    if (_downloadedApkPath == null) {
      _updatePhase = UpdatePhase.downloading;
      _updateError = null;
      _updateErrorDuringDownload = true;
      _downloadedByteCount = 0;
      _downloadTotalBytes = update.apkSizeBytes;
      _needsInstallPermission = false;
      _installerOpened = false;
      _lastProgressNotification = DateTime.fromMillisecondsSinceEpoch(0);
      notifyListeners();
      try {
        final path = await updates.downloadUpdate(
          update,
          onProgress: _onDownloadProgress,
        );
        _downloadedApkPath = path;
        final total = _downloadTotalBytes;
        if (total != null && total > 0) {
          _downloadedByteCount = total;
        } else {
          _downloadTotalBytes = _downloadedByteCount;
        }
        _updatePhase = UpdatePhase.readyToInstall;
        notifyListeners();
      } catch (error) {
        _downloadedApkPath = null;
        _updatePhase = UpdatePhase.error;
        _updateError = error;
        _updateErrorDuringDownload = true;
        notifyListeners();
        return;
      }
    }
    await installUpdate();
  }

  /// Retries whichever step failed: the release check or the download/install.
  Future<void> retryUpdate() async {
    if (_availableUpdate != null &&
        (_downloadedApkPath != null || _updateErrorDuringDownload)) {
      await downloadAndInstallUpdate();
    } else {
      await checkForUpdate();
    }
  }

  /// Opens the system installer for a verified download, or Android's
  /// "Install unknown apps" page if Sweet Whisk is not yet allowed to install.
  Future<void> installUpdate() async {
    final path = _downloadedApkPath;
    if (path == null || _updatePhase == UpdatePhase.downloading) return;
    try {
      final canInstall = await device.canInstallPackages();
      if (!canInstall) {
        _needsInstallPermission = true;
        _installerOpened = false;
        _updatePhase = UpdatePhase.readyToInstall;
        _updateError = null;
        _updateErrorDuringDownload = true;
        notifyListeners();
        await device.openInstallPermissionSettings();
        return;
      }
      _needsInstallPermission = false;
      await device.installApk(path);
      _installerOpened = true;
      _updatePhase = UpdatePhase.readyToInstall;
      _updateError = null;
      notifyListeners();
    } catch (error) {
      _installerOpened = false;
      _updatePhase = UpdatePhase.error;
      _updateError = error;
      _updateErrorDuringDownload = true;
      notifyListeners();
    }
  }

  /// Re-checks Android's install permission after the user returns from the
  /// system settings page.
  Future<void> refreshInstallPermission() async {
    if (_downloadedApkPath == null ||
        _updatePhase != UpdatePhase.readyToInstall ||
        !device.supportsInAppUpdates) {
      return;
    }
    try {
      final canInstall = await device.canInstallPackages();
      final needed = !canInstall;
      if (needed != _needsInstallPermission) {
        _needsInstallPermission = needed;
        notifyListeners();
      }
    } catch (_) {
      // Best-effort refresh; the Install button re-checks before launching.
    }
  }

  // -------------------------------------------------------------------------
  // Backup and CSV exports
  // -------------------------------------------------------------------------

  Future<void> createBackup() async {
    final now = repository.now();
    final content = await repository.exportBackupJson();
    await device.shareTextFile(
      fileName: 'sweet-whisk-backup-${toIsoDate(now)}.json',
      content: content,
      subject: 'Sweet Whisk backup',
      mimeType: 'application/json',
    );
    final iso = utcNowIso(now);
    await repository.setSetting('last_backup_at', iso);
    _lastBackupAtIso = iso;
    bump();
  }

  BackupPreview inspectBackup(String raw) => repository.previewBackup(raw);

  Future<void> restoreBackup(String raw) async {
    await repository.restoreBackup(raw);
    await _reloadSettings();
    bump();
  }

  Future<void> exportOrdersCsv(AppLocalizations l10n) async {
    final summaries = await repository.listOrderSummaries();
    final csv = CsvExporter.ordersCsv(summaries, l10n.tr);
    await device.shareTextFile(
      fileName: 'sweet-whisk-orders-${toIsoDate(repository.now())}.csv',
      content: csv,
      subject: l10n.tr('settings.export_orders'),
      mimeType: 'text/csv',
    );
  }

  Future<void> exportInventoryCsv(AppLocalizations l10n) async {
    final items = await repository.listItems(includeArchived: true);
    final csv = CsvExporter.inventoryCsv(items, l10n.tr);
    await device.shareTextFile(
      fileName: 'sweet-whisk-inventory-${toIsoDate(repository.now())}.csv',
      content: csv,
      subject: l10n.tr('settings.export_inventory'),
      mimeType: 'text/csv',
    );
  }

  Future<void> exportMonthlyCsv(AppLocalizations l10n) async {
    final reports = await repository.allMonthlyReports();
    final csv = CsvExporter.monthlyCsv(reports, l10n.tr);
    await device.shareTextFile(
      fileName: 'sweet-whisk-monthly-${toIsoDate(repository.now())}.csv',
      content: csv,
      subject: l10n.tr('settings.export_monthly'),
      mimeType: 'text/csv',
    );
  }

  @override
  void dispose() {
    updates.dispose();
    super.dispose();
  }
}
