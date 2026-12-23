import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sweet_whisk/app.dart';
import 'package:sweet_whisk/data/app_database.dart';
import 'package:sweet_whisk/data/models.dart';
import 'package:sweet_whisk/data/shop_repository.dart';
import 'package:sweet_whisk/services/device_services.dart';
import 'package:sweet_whisk/state/app_state.dart';
import 'package:sweet_whisk/updates/update_service.dart';

/// Deterministic update source for the on-device smoke test. It never
/// downloads or installs an APK; the real installer hand-off is a system UI
/// flow covered separately by the release checklist.
class _StaticUpdateService implements UpdateService {
  int checkCalls = 0;
  String? lastCheckedVersion;

  static final update = AppUpdate(
    versionName: '1.1.2',
    tagName: 'v1.1.2',
    notes: '• Integration smoke update notes',
    releaseUrl: 'https://github.com/JellyO1/sweet-whisk/releases/tag/v1.1.2',
    apkUrl:
        'https://github.com/JellyO1/sweet-whisk/releases/download/v1.1.2/SweetWhisk-android.apk',
    checksumUrl:
        'https://github.com/JellyO1/sweet-whisk/releases/download/v1.1.2/SweetWhisk-android.apk.sha256',
    apkAssetName: kUpdateApkAsset,
    checksumAssetName: kUpdateChecksumAsset,
    apkSizeBytes: 59000000,
    publishedAt: DateTime.utc(2026, 12, 23, 12),
  );

  @override
  Future<AppUpdate?> checkForUpdate({required String currentVersion}) async {
    checkCalls++;
    lastCheckedVersion = currentVersion;
    return update;
  }

  @override
  Future<String> downloadUpdate(
    AppUpdate update, {
    required UpdateProgressCallback onProgress,
  }) {
    throw UnimplementedError('Smoke test does not download APKs');
  }

  @override
  void dispose() {}
}

Finder _textFieldWithLabel(String label) =>
    find.widgetWithText(TextFormField, label);

Future<void> _tapTab(WidgetTester tester, String label) async {
  final nav = find.byType(NavigationBar);
  await tester.tap(find.descendant(of: nav, matching: find.text(label)));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Real SQLite writes finish after the first frame; keep pumping until the
/// navigation transition/result they trigger is actually on screen.
Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int attempts = 100,
}) async {
  for (var i = 0; i < attempts; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
  }
  fail('Timed out waiting for $finder');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'device launch creates an item, checks updates and keeps data on reopen',
    (tester) async {
      await initializeDateFormatting();

      final dbDir = await getDatabasesPath();
      final dbPath = p.join(dbDir, 'sweet_whisk_integration_smoke.db');
      await deleteDatabase(dbPath);

      var db = await AppDatabase.open(path: dbPath, singleInstance: false);
      final repo = ShopRepository(db);
      await repo.setSetting('language', 'en');
      final fakeUpdates = _StaticUpdateService();
      final device = PluginDeviceServices();
      final state = AppState(
        repository: repo,
        device: device,
        updates: fakeUpdates,
      );
      await state.init();

      try {
        // Real platform plugins and MethodChannel are wired up.
        final packageInfo = await PackageInfo.fromPlatform();
        expect(state.appVersion, packageInfo.version);
        expect(state.appBuildNumber, packageInfo.buildNumber);
        expect(state.appVersion, isNot('1.0.0'));
        expect(state.appBuildNumber, isNot('1'));
        expect(device.supportsInAppUpdates, isTrue);
        expect(await device.canInstallPackages(), isA<bool>());

        await tester.pumpWidget(SweetWhiskApp(state: state));
        await tester.pumpAndSettle();

        // Fresh shop: onboarding leads to the inventory item form.
        expect(find.text('Start with your stock'), findsOneWidget);
        await tester.tap(find.text('Add stock items'));
        await tester.pumpAndSettle();
        expect(find.text('No stock items yet'), findsOneWidget);

        await tester.tap(find.text('Add your first item'));
        await tester.pumpAndSettle();
        await tester.enterText(
          _textFieldWithLabel('Item name'),
          'Integration smoke cookies',
        );
        await tester.enterText(_textFieldWithLabel('Unit'), 'dozen');
        await tester.enterText(
          _textFieldWithLabel('Default price (optional)'),
          '12,50',
        );
        await tester.tap(find.text('Cake'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'New item'));
        await tester.pump();
        await _pumpUntilFound(tester, find.byType(NavigationBar));
        // FutureBuilder keeps the previous empty list while the new SQLite
        // query runs, so wait for the inventory to show the item/FAB.
        await _pumpUntilFound(
          tester,
          find.widgetWithText(FloatingActionButton, 'New item'),
        );

        expect(find.text('Integration smoke cookies'), findsOneWidget);
        final items = await repo.listItems();
        expect(items, hasLength(1));
        expect(items.single.name, 'Integration smoke cookies');
        expect(items.single.category, ItemCategory.cake);
        expect(items.single.unitLabel, 'dozen');
        expect(items.single.defaultPriceCents, 1250);
        expect(items.single.allowsFraction, isFalse);

        // Settings → App updates reads the installed version from Android.
        await _tapTab(tester, 'Settings');
        expect(find.text('App updates'), findsOneWidget);
        expect(
          find.text(
            'Installed version: ${state.appVersion} '
            '(${state.appBuildNumber})',
          ),
          findsOneWidget,
        );
        await _tapVisible(
          tester,
          find.byKey(const ValueKey('updates-check-button')),
        );
        expect(fakeUpdates.checkCalls, 1);
        expect(fakeUpdates.lastCheckedVersion, state.appVersion);
        expect(find.text('Update available'), findsOneWidget);
        expect(find.text('Version 1.1.2'), findsOneWidget);
        expect(find.text('• Integration smoke update notes'), findsOneWidget);
        expect(await repo.getSetting('update_last_checked_at'), isNotNull);

        // The automatic-check toggle is persisted in SQLite.
        final autoSwitch = find.byKey(const ValueKey('updates-auto-switch'));
        await _tapVisible(tester, autoSwitch);
        expect(state.autoCheckUpdates, isTrue);
        expect(await repo.getSetting('update_auto_check'), '1');
        await _tapVisible(tester, autoSwitch);
        expect(state.autoCheckUpdates, isFalse);
        expect(await repo.getSetting('update_auto_check'), '0');

        // Simulate closing and reopening the app on the same database file.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await db.close();

        db = await AppDatabase.open(path: dbPath, singleInstance: false);
        final reopenedRepo = ShopRepository(db);
        final reopenedState = AppState(
          repository: reopenedRepo,
          device: PluginDeviceServices(),
          updates: _StaticUpdateService(),
        );
        await reopenedState.init();
        await tester.pumpWidget(SweetWhiskApp(state: reopenedState));
        await tester.pumpAndSettle();
        expect(find.text('No orders yet'), findsOneWidget);

        await _tapTab(tester, 'Inventory');
        await _pumpUntilFound(tester, find.text('Integration smoke cookies'));
        await tester.ensureVisible(find.text('Integration smoke cookies'));
        await tester.pumpAndSettle();
        expect(find.text('Integration smoke cookies'), findsOneWidget);
        final reopenedItems = await reopenedRepo.listItems();
        expect(reopenedItems, hasLength(1));
        expect(reopenedItems.single.name, 'Integration smoke cookies');
        expect(reopenedItems.single.category, ItemCategory.cake);
        expect(reopenedItems.single.unitLabel, 'dozen');
        expect(reopenedItems.single.defaultPriceCents, 1250);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        if (db.isOpen) await db.close();
        await deleteDatabase(dbPath);
      }
    },
  );
}
