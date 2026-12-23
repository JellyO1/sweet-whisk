import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../core/app_exception.dart';
import '../core/app_settings.dart';
import '../core/dates.dart';
import '../core/units.dart';
import '../data/csv_exporter.dart';
import '../data/models.dart';
import '../data/shop_repository.dart';
import '../l10n/app_localizations.dart';
import '../reminders/order_reminder_service.dart';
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
    OrderReminderService? reminders,
  }) : updates = updates ?? const DisabledUpdateService(),
       reminders = reminders ?? const DisabledOrderReminderService();

  final ShopRepository repository;
  final DeviceServices device;
  final UpdateService updates;
  final OrderReminderService reminders;

  static const _autoCheckSetting = AppSettingsKeys.updateAutoCheck;
  static const _lastCheckedSetting = AppSettingsKeys.updateLastCheckedAt;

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

  // Order reminders (persisted in settings; scheduled state lives in the OS).
  bool _remindersEnabled = false;
  int _reminderDayBeforeMinutes = AppSettingsKeys.defaultDayBeforeMinutes;
  int _reminderDueDayMinutes = AppSettingsKeys.defaultDueDayMinutes;
  int? _pendingOrderId;
  Future<void> _reminderSync = Future<void>.value();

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

  // -------------------------------------------------------------------------
  // Order reminder getters
  // -------------------------------------------------------------------------

  bool get remindersEnabled => _remindersEnabled;
  int get reminderDayBeforeMinutes => _reminderDayBeforeMinutes;
  int get reminderDueDayMinutes => _reminderDueDayMinutes;

  /// Order that should be opened because its reminder was tapped. Consume it
  /// with [consumePendingOrderId].
  int? get pendingOrderId => _pendingOrderId;

  int? consumePendingOrderId() {
    final id = _pendingOrderId;
    _pendingOrderId = null;
    return id;
  }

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
    try {
      await reminders.initialize(onOrderTapped: _handleReminderTap);
    } catch (_) {
      // Reminders must never prevent the app from starting; Settings reports
      // failures when the user tries to turn them on.
    }
    await _syncReminders();
  }

  Future<void> _reloadSettings() async {
    final language = await repository.getSetting(AppSettingsKeys.language);
    _languageSetting = const ['system', 'en', 'pt_PT'].contains(language)
        ? language!
        : 'system';
    _lastBackupAtIso = await repository.getSetting(
      AppSettingsKeys.lastBackupAt,
    );
    _autoCheckUpdates = (await repository.getSetting(_autoCheckSetting)) == '1';
    _lastUpdateCheckIso = await repository.getSetting(_lastCheckedSetting);
    _remindersEnabled =
        (await repository.getSetting(AppSettingsKeys.remindersEnabled)) == '1';
    _reminderDayBeforeMinutes = _parseReminderMinutes(
      await repository.getSetting(AppSettingsKeys.reminderDayBeforeMinutes),
      AppSettingsKeys.defaultDayBeforeMinutes,
    );
    _reminderDueDayMinutes = _parseReminderMinutes(
      await repository.getSetting(AppSettingsKeys.reminderDueDayMinutes),
      AppSettingsKeys.defaultDueDayMinutes,
    );
  }

  int _parseReminderMinutes(String? raw, int fallback) {
    final value = int.tryParse(raw ?? '');
    if (value == null || value < 0 || value > 23 * 60 + 59) return fallback;
    return value;
  }

  /// Runs a repository mutation and rebuilds listeners when it succeeds.
  Future<T> run<T>(Future<T> Function() action) async {
    final result = await action();
    _revision++;
    notifyListeners();
    await _syncReminders();
    return result;
  }

  Future<void> setLanguage(String setting) async {
    assert(const ['system', 'en', 'pt_PT'].contains(setting));
    await repository.setSetting(AppSettingsKeys.language, setting);
    _languageSetting = setting;
    _revision++;
    notifyListeners();
    await _syncReminders();
  }

  void bump() {
    _revision++;
    notifyListeners();
    unawaited(_syncReminders());
  }

  // -------------------------------------------------------------------------
  // Order reminders
  // -------------------------------------------------------------------------

  void _handleReminderTap(int orderId) {
    _pendingOrderId = orderId;
    notifyListeners();
  }

  /// Called when the app returns to the foreground. Re-schedules reminders so
  /// timezone changes and restored data are reflected.
  void onAppResumed() {
    if (_remindersEnabled) unawaited(_syncReminders());
  }

  String get _reminderLanguageCode {
    final setting = _languageSetting;
    if (setting == 'en' || setting == 'pt_PT') {
      return setting == 'en' ? 'en' : 'pt';
    }
    return PlatformDispatcher.instance.locale.languageCode == 'pt'
        ? 'pt'
        : 'en';
  }

  static DateTime _reminderDateTime(DateTime day, int minutesFromMidnight) =>
      DateTime(
        day.year,
        day.month,
        day.day,
        minutesFromMidnight ~/ 60,
        minutesFromMidnight % 60,
      );

  /// Asks for notification permission (when enabling) and persists the
  /// setting. Returns false when the user declines system permission.
  Future<bool> setOrderRemindersEnabled(bool enabled) async {
    if (_remindersEnabled == enabled) return true;
    if (enabled) {
      bool granted;
      try {
        granted = await reminders.requestPermission();
      } catch (_) {
        throw const AppException('reminders_failed');
      }
      if (!granted) return false;
    }
    final previous = _remindersEnabled;
    _remindersEnabled = enabled;
    try {
      await repository.setSetting(
        AppSettingsKeys.remindersEnabled,
        enabled ? '1' : '0',
      );
      notifyListeners();
      await _syncReminders(rethrowErrors: true);
    } catch (_) {
      _remindersEnabled = previous;
      try {
        await repository.setSetting(
          AppSettingsKeys.remindersEnabled,
          previous ? '1' : '0',
        );
      } catch (_) {
        // Best effort rollback; the in-memory state is already restored.
      }
      notifyListeners();
      throw const AppException('reminders_failed');
    }
    return true;
  }

  Future<void> setReminderTime({
    required ReminderKind kind,
    required int minutesFromMidnight,
  }) async {
    assert(minutesFromMidnight >= 0 && minutesFromMidnight <= 23 * 60 + 59);
    final key = kind == ReminderKind.dayBefore
        ? AppSettingsKeys.reminderDayBeforeMinutes
        : AppSettingsKeys.reminderDueDayMinutes;
    await repository.setSetting(key, minutesFromMidnight.toString());
    if (kind == ReminderKind.dayBefore) {
      _reminderDayBeforeMinutes = minutesFromMidnight;
    } else {
      _reminderDueDayMinutes = minutesFromMidnight;
    }
    notifyListeners();
    await _syncReminders();
  }

  List<OrderReminderNotification> _buildReminderNotifications(
    List<OrderSummary> summaries,
  ) {
    final l10n = AppLocalizations(_reminderLanguageCode);
    final locale = l10n.intlLocale;
    final now = repository.now();
    final channelName = l10n.tr('reminders.channel_name');
    final channelDescription = l10n.tr('reminders.channel_description');
    final notifications = <OrderReminderNotification>[];
    for (final summary in summaries) {
      final order = summary.order;
      if (order.status != OrderStatus.open) continue;
      final remaining = summary.remainingLines;
      if (remaining.isEmpty) continue;

      final parts = remaining
          .map(
            (line) =>
                '${formatQuantityWithUnit(line.remainingMilli, locale, allowsFraction: line.allowsFraction, unitLabel: line.unitLabel, unitPluralLabel: line.unitPluralLabel)} ${line.itemName}',
          )
          .toList();
      var itemsText = parts.take(2).join(' · ');
      if (parts.length > 2) {
        itemsText =
            '$itemsText · ${l10n.tr('reminders.more', {'count': parts.length - 2})}';
      }
      final remainingText = l10n.tr('orders.still_to_deliver', {
        'items': itemsText,
      });
      final customer = order.displayCustomer;
      final body = customer == null
          ? remainingText
          : '$customer · $remainingText';

      final dayBefore = _reminderDateTime(
        DateTime(
          order.dueDate.year,
          order.dueDate.month,
          order.dueDate.day - 1,
        ),
        _reminderDayBeforeMinutes,
      );
      final dueDay = _reminderDateTime(order.dueDate, _reminderDueDayMinutes);
      void add(ReminderKind kind, DateTime when, String titleKey) {
        if (!when.isAfter(now)) return;
        notifications.add(
          OrderReminderNotification(
            notificationId: reminderNotificationId(order.id, kind),
            orderId: order.id,
            kind: kind,
            scheduledAt: when,
            title: l10n.tr(titleKey, {'number': order.displayNumber}),
            body: body,
            channelName: channelName,
            channelDescription: channelDescription,
          ),
        );
      }

      add(ReminderKind.dayBefore, dayBefore, 'reminders.day_before_title');
      add(ReminderKind.dueDay, dueDay, 'reminders.due_day_title');
    }
    return notifications;
  }

  Future<void> _performReminderSync() async {
    final summaries = await repository.listOrderSummaries();
    final orderIds = summaries.map((s) => s.order.id).toList(growable: false);
    final notifications = _remindersEnabled
        ? _buildReminderNotifications(summaries)
        : const <OrderReminderNotification>[];
    await reminders.reschedule(
      orderIds: orderIds,
      notifications: notifications,
    );
  }

  /// Serializes reminder scheduling so quick successive mutations cannot
  /// overwrite a newer schedule with an older one. Best-effort unless
  /// [rethrowErrors] is true.
  Future<void> _syncReminders({bool rethrowErrors = false}) async {
    final next = _reminderSync.then((_) => _performReminderSync());
    _reminderSync = next.then<void>((_) {}, onError: (_) {});
    try {
      await next;
    } catch (_) {
      if (rethrowErrors) rethrow;
    }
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
    await repository.setSetting(AppSettingsKeys.lastBackupAt, iso);
    _lastBackupAtIso = iso;
    bump();
  }

  BackupPreview inspectBackup(String raw) => repository.previewBackup(raw);

  Future<void> restoreBackup(String raw) async {
    await repository.restoreBackup(raw);
    await _reloadSettings();
    try {
      await reminders.cancelAll();
    } catch (_) {
      // Best effort: a stale notification is harmless; scheduling still runs.
    }
    _revision++;
    notifyListeners();
    await _syncReminders();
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
    reminders.dispose();
    updates.dispose();
    super.dispose();
  }
}
