import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweet_whisk/core/app_exception.dart';
import 'package:sweet_whisk/state/app_state.dart';
import 'package:sweet_whisk/updates/update_service.dart';

import 'support/test_harness.dart';

AppUpdate _update({
  String version = '1.1.0',
  String notes = 'Faster stock checks and in-app updates.',
  int? size = 59000000,
}) {
  return AppUpdate(
    versionName: version,
    tagName: 'v$version',
    notes: notes,
    releaseUrl: 'https://github.com/JellyO1/sweet-whisk/releases/tag/v$version',
    apkUrl:
        'https://github.com/JellyO1/sweet-whisk/releases/download/v$version/SweetWhisk-android.apk',
    checksumUrl:
        'https://github.com/JellyO1/sweet-whisk/releases/download/v$version/SweetWhisk-android.apk.sha256',
    apkAssetName: kUpdateApkAsset,
    checksumAssetName: kUpdateChecksumAsset,
    apkSizeBytes: size,
    publishedAt: DateTime.utc(2026, 12, 23, 10),
  );
}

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

void main() {
  setUpAll(setUpTestEnvironment);

  testWidgets('settings checks manually and remembers the auto-check switch', (
    tester,
  ) async {
    final fake = FakeUpdateService();
    final h = await createHarness(updates: fake);
    await pumpApp(tester, h);

    await _tapTab(tester, 'Settings');
    expect(find.text('App updates'), findsOneWidget);
    expect(find.text('Installed version: 1.0.0 (1)'), findsOneWidget);
    expect(find.text('Not checked yet'), findsOneWidget);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('updates-check-button')),
    );
    expect(fake.checkCalls, 1);
    expect(fake.lastCheckedVersion, '1.0.0');
    expect(h.state.updatePhase, UpdatePhase.upToDate);
    expect(find.text('You’re up to date.'), findsOneWidget);
    expect(find.textContaining('Last checked:'), findsOneWidget);
    expect(await h.repo.getSetting('update_last_checked_at'), isNotNull);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('updates-auto-switch')),
    );
    expect(h.state.autoCheckUpdates, isTrue);
    expect(await h.repo.getSetting('update_auto_check'), '1');

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('updates-auto-switch')),
    );
    expect(h.state.autoCheckUpdates, isFalse);
    expect(await h.repo.getSetting('update_auto_check'), '0');
  });

  testWidgets(
    'downloads an update, asks for install permission and opens installer',
    (tester) async {
      final fake = FakeUpdateService()
        ..latest = _update()
        ..downloadPath = '/tmp/updates/SweetWhisk-1.1.0.apk'
        ..downloadSteps = const [(29500000, 59000000), (59000000, 59000000)]
        ..downloadGate = Completer<void>();
      final h = await createHarness(updates: fake);
      h.device.canInstall = false;
      await pumpApp(tester, h);

      await _tapTab(tester, 'Settings');
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('updates-check-button')),
      );
      expect(find.text('Update available'), findsOneWidget);
      expect(find.text('Version 1.1.0'), findsOneWidget);
      expect(
        find.text('Faster stock checks and in-app updates.'),
        findsOneWidget,
      );
      expect(find.text('Download size: 59.0 MB'), findsOneWidget);
      expect(find.text('Download and install'), findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey('updates-download-button')),
      );
      expect(h.state.updatePhase, UpdatePhase.downloading);
      expect(find.text('Downloading… 0.0 MB of 59.0 MB'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsWidgets);

      fake.downloadGate!.complete();
      await tester.pumpAndSettle();

      expect(fake.downloadCalls, 1);
      expect(h.state.updatePhase, UpdatePhase.readyToInstall);
      expect(h.state.downloadedApkPath, '/tmp/updates/SweetWhisk-1.1.0.apk');
      expect(h.state.needsInstallPermission, isTrue);
      expect(h.device.installPermissionSettingsCalls, 1);
      expect(h.device.installedApks, isEmpty);
      expect(find.text('Downloaded and verified.'), findsOneWidget);
      expect(
        find.textContaining('Android needs your permission'),
        findsOneWidget,
      );
      expect(find.text('Allow installs'), findsOneWidget);

      // Returning from Android settings with permission granted refreshes the UI.
      h.device.canInstall = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(h.state.needsInstallPermission, isFalse);
      expect(find.text('Install update'), findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey('updates-install-button')),
      );
      expect(h.device.installedApks, ['/tmp/updates/SweetWhisk-1.1.0.apk']);
      expect(h.state.installerOpened, isTrue);
      expect(
        find.text('Confirm the installation in the Android prompt.'),
        findsOneWidget,
      );
      expect(
        fake.downloadCalls,
        1,
      ); // Already downloaded; tapping again only installs.
    },
  );

  testWidgets('failed download shows an error and Try again retries', (
    tester,
  ) async {
    final fake = FakeUpdateService()
      ..latest = _update()
      ..downloadError = const AppException('update_checksum')
      ..downloadPath = '/tmp/updates/SweetWhisk-1.1.0.apk';
    final h = await createHarness(updates: fake);
    await pumpApp(tester, h);

    await _tapTab(tester, 'Settings');
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('updates-check-button')),
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('updates-download-button')),
    );

    expect(h.state.updatePhase, UpdatePhase.error);
    expect(find.textContaining('failed its integrity check'), findsOneWidget);
    expect(find.byKey(const ValueKey('updates-retry-button')), findsOneWidget);
    expect(fake.downloadCalls, 1);

    fake.downloadError = null;
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('updates-retry-button')),
    );
    expect(fake.downloadCalls, 2);
    expect(h.state.updatePhase, UpdatePhase.readyToInstall);
    expect(h.device.installedApks, ['/tmp/updates/SweetWhisk-1.1.0.apk']);
    expect(h.state.installerOpened, isTrue);
  });

  testWidgets('failed check shows an error and Try again re-checks', (
    tester,
  ) async {
    final fake = FakeUpdateService()
      ..latest = _update()
      ..checkError = const AppException('update_network');
    final h = await createHarness(updates: fake);
    await pumpApp(tester, h);

    await _tapTab(tester, 'Settings');
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('updates-check-button')),
    );
    expect(h.state.updatePhase, UpdatePhase.error);
    expect(find.textContaining('Could not reach GitHub'), findsOneWidget);
    expect(find.text('Update available'), findsNothing);

    fake.checkError = null;
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('updates-retry-button')),
    );
    expect(fake.checkCalls, 2);
    expect(h.state.updatePhase, UpdatePhase.available);
    expect(find.text('Update available'), findsOneWidget);
  });

  testWidgets(
    'automatic check runs at most once a day and adds a Settings badge',
    (tester) async {
      // Enabled, never checked: runs once after launch.
      final fake = FakeUpdateService()..latest = _update();
      final h = await createHarness(
        updates: fake,
        settings: const {'update_auto_check': '1'},
      );
      await pumpApp(tester, h);
      expect(fake.checkCalls, 1);
      expect(h.state.availableUpdate?.versionName, '1.1.0');
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byWidgetPredicate(
            (widget) => widget is Badge && widget.isLabelVisible,
          ),
        ),
        findsWidgets,
      );

      // Same session: a second attempt does nothing.
      await h.state.maybeAutoCheckForUpdates();
      expect(fake.checkCalls, 1);

      // Recent check persisted: a fresh app launch skips the automatic check.
      final recentFake = FakeUpdateService()..latest = _update();
      final recentChecked = DateTime(
        2026,
        12,
        21,
        10,
        30,
      ).subtract(const Duration(hours: 1)).toUtc().toIso8601String();
      // Use a separate widget tree so the new state actually starts HomeShell.
      await tester.pumpWidget(const SizedBox.shrink());
      final recent = await createHarness(
        updates: recentFake,
        settings: {
          'update_auto_check': '1',
          'update_last_checked_at': recentChecked,
        },
      );
      await pumpApp(tester, recent);
      expect(recentFake.checkCalls, 0);

      // Old check persisted: a fresh launch checks automatically.
      final oldFake = FakeUpdateService()..latest = _update();
      final oldChecked = DateTime(
        2026,
        12,
        21,
        10,
        30,
      ).subtract(const Duration(hours: 25)).toUtc().toIso8601String();
      await tester.pumpWidget(const SizedBox.shrink());
      final old = await createHarness(
        updates: oldFake,
        settings: {
          'update_auto_check': '1',
          'update_last_checked_at': oldChecked,
        },
      );
      await pumpApp(tester, old);
      expect(oldFake.checkCalls, 1);

      // Disabled: no automatic check, even with an old timestamp.
      final disabledFake = FakeUpdateService()..latest = _update();
      await tester.pumpWidget(const SizedBox.shrink());
      final disabled = await createHarness(
        updates: disabledFake,
        settings: {'update_last_checked_at': oldChecked},
      );
      await pumpApp(tester, disabled);
      expect(disabledFake.checkCalls, 0);
    },
  );

  testWidgets('automatic check failures stay silent', (tester) async {
    final fake = FakeUpdateService()
      ..checkError = const AppException('update_network');
    final h = await createHarness(
      updates: fake,
      settings: const {'update_auto_check': '1'},
    );
    await pumpApp(tester, h);
    expect(fake.checkCalls, 1);
    expect(h.state.updatePhase, UpdatePhase.idle);
    expect(h.state.updateError, isNull);
    await _tapTab(tester, 'Settings');
    expect(find.textContaining('Could not reach GitHub'), findsNothing);
  });

  testWidgets('updates section is hidden when in-app updates are unsupported', (
    tester,
  ) async {
    final fake = FakeUpdateService()..latest = _update();
    final h = await createHarness(updates: fake);
    h.device.supportsInAppUpdates = false;
    await pumpApp(tester, h);
    await _tapTab(tester, 'Settings');
    expect(find.text('App updates'), findsNothing);
    expect(find.byKey(const ValueKey('updates-check-button')), findsNothing);
  });

  testWidgets(
    'updates section is localized and fits a small phone with larger text',
    (tester) async {
      final fake = FakeUpdateService()
        ..latest = _update(
          notes:
              '• Faster stock checks\n• In-app updates\n• Several lines of release notes to make sure long text wraps properly on small screens.',
        )
        ..downloadPath = '/tmp/updates/SweetWhisk-1.1.0.apk';
      final h = await createHarness(updates: fake, language: 'pt_PT');
      h.device.canInstall = false;
      await pumpApp(tester, h, size: const Size(360, 780), textScale: 1.2);

      await _tapTab(tester, 'Definições');
      expect(tester.takeException(), isNull);
      expect(find.text('Atualizações da app'), findsOneWidget);
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('updates-check-button')),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Atualização disponível'), findsOneWidget);
      expect(find.text('Transferir e instalar'), findsOneWidget);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey('updates-download-button')),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Transferida e verificada.'), findsOneWidget);
      expect(find.text('Permitir instalações'), findsOneWidget);
      expect(
        find.textContaining('O Android precisa da sua permissão'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
