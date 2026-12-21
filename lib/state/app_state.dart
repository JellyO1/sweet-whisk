import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../core/dates.dart';
import '../data/csv_exporter.dart';
import '../data/models.dart';
import '../data/shop_repository.dart';
import '../l10n/app_localizations.dart';
import '../services/device_services.dart';

/// App-wide state: data revision (screens re-query on change), language
/// preference, last backup time and export/backup coordination.
class AppState extends ChangeNotifier {
  AppState({required this.repository, required this.device});

  final ShopRepository repository;
  final DeviceServices device;

  int _revision = 0;
  String _languageSetting = 'system';
  String? _lastBackupAtIso;
  String _appVersion = '1.0.0';

  int get revision => _revision;
  String get languageSetting => _languageSetting;
  String get appVersion => _appVersion;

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

  Future<void> init() async {
    await _reloadSettings();
    _appVersion = await device.appVersion();
  }

  Future<void> _reloadSettings() async {
    final language = await repository.getSetting('language');
    _languageSetting = const ['system', 'en', 'pt_PT'].contains(language)
        ? language!
        : 'system';
    _lastBackupAtIso = await repository.getSetting('last_backup_at');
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
}
