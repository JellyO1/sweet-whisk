import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sweet_whisk/app.dart';
import 'package:sweet_whisk/core/app_exception.dart';
import 'package:sweet_whisk/data/app_database.dart';
import 'package:sweet_whisk/data/shop_repository.dart';
import 'package:sweet_whisk/reminders/order_reminder_service.dart';
import 'package:sweet_whisk/services/device_services.dart';
import 'package:sweet_whisk/state/app_state.dart';
import 'package:sweet_whisk/updates/update_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'demo_seed.dart';

class TestClock {
  TestClock(this.now);
  DateTime now;
}

class SharedFile {
  SharedFile({
    required this.fileName,
    required this.content,
    required this.subject,
    required this.mimeType,
  });

  final String fileName;
  final String content;
  final String subject;
  final String mimeType;
}

class SharedBinaryFile {
  SharedBinaryFile({
    required this.fileName,
    required this.bytes,
    required this.subject,
    required this.mimeType,
  });

  final String fileName;
  final Uint8List bytes;
  final String subject;
  final String mimeType;
}

class FakeDeviceServices implements DeviceServices {
  @override
  bool supportsContactPicker = true;

  PickedContact? nextContact;
  PickedDocument? nextDocument;
  bool openUrlResult = true;
  bool openPhoneResult = true;
  bool throwOnShare = false;
  String version = '1.0.0';
  String buildNumber = '1';

  // In-app updater fakes.
  @override
  bool supportsInAppUpdates = true;
  bool canInstall = true;
  bool throwOnCanInstall = false;
  bool throwOnOpenPermissionSettings = false;
  bool throwOnInstall = false;
  int installPermissionSettingsCalls = 0;
  final List<String> installedApks = [];

  int pickContactCalls = 0;
  int pickFileCalls = 0;
  final List<SharedFile> sharedFiles = [];
  final List<SharedBinaryFile> sharedBinaryFiles = [];
  final List<String> openedUrls = [];
  final List<String> calledPhones = [];

  @override
  Future<PickedContact?> pickContact() async {
    pickContactCalls++;
    return nextContact;
  }

  @override
  Future<PickedDocument?> pickBackupFile() async {
    pickFileCalls++;
    return nextDocument;
  }

  @override
  Future<void> shareTextFile({
    required String fileName,
    required String content,
    required String subject,
    required String mimeType,
  }) async {
    if (throwOnShare) {
      throw Exception('share failed');
    }
    sharedFiles.add(
      SharedFile(
        fileName: fileName,
        content: content,
        subject: subject,
        mimeType: mimeType,
      ),
    );
  }

  @override
  Future<void> shareBinaryFile({
    required String fileName,
    required Uint8List bytes,
    required String subject,
    required String mimeType,
  }) async {
    if (throwOnShare) {
      throw Exception('share failed');
    }
    sharedBinaryFiles.add(
      SharedBinaryFile(
        fileName: fileName,
        bytes: bytes,
        subject: subject,
        mimeType: mimeType,
      ),
    );
  }

  @override
  Future<String> appVersion() async => version;

  @override
  Future<String> appBuildNumber() async => buildNumber;

  @override
  Future<bool> canInstallPackages() async {
    if (throwOnCanInstall) {
      throw const AppException('update_install_failed');
    }
    return canInstall;
  }

  @override
  Future<void> openInstallPermissionSettings() async {
    installPermissionSettingsCalls++;
    if (throwOnOpenPermissionSettings) {
      throw const AppException('update_install_failed');
    }
  }

  @override
  Future<void> installApk(String path) async {
    installedApks.add(path);
    if (throwOnInstall) {
      throw const AppException('update_install_failed');
    }
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    openedUrls.add(url);
    return openUrlResult;
  }

  @override
  Future<bool> openPhone(String phone) async {
    calledPhones.add(phone);
    return openPhoneResult;
  }
}

class FakeUpdateService implements UpdateService {
  AppUpdate? latest;
  Object? checkError;
  Object? downloadError;
  String? downloadPath;
  List<(int, int?)> downloadSteps = const [
    (500000, 1000000),
    (1000000, 1000000),
  ];
  Completer<void>? checkGate;
  Completer<void>? downloadGate;
  int checkCalls = 0;
  int downloadCalls = 0;
  String? lastCheckedVersion;
  final List<AppUpdate> downloadedUpdates = [];
  bool disposed = false;

  @override
  Future<AppUpdate?> checkForUpdate({required String currentVersion}) async {
    checkCalls++;
    lastCheckedVersion = currentVersion;
    if (checkGate != null) await checkGate!.future;
    if (checkError != null) throw checkError!;
    return latest;
  }

  @override
  Future<String> downloadUpdate(
    AppUpdate update, {
    required UpdateProgressCallback onProgress,
  }) async {
    downloadCalls++;
    downloadedUpdates.add(update);
    if (downloadGate != null) await downloadGate!.future;
    if (downloadError != null) throw downloadError!;
    for (final step in downloadSteps) {
      onProgress(step.$1, step.$2);
    }
    return downloadPath ?? '/tmp/sweet-whisk-${update.versionName}.apk';
  }

  @override
  void dispose() {
    disposed = true;
  }
}

class FakeOrderReminderService implements OrderReminderService {
  bool permissionGranted = true;
  bool throwOnRequestPermission = false;
  bool throwOnReschedule = false;
  int? initialOrderId;

  int initializeCalls = 0;
  int permissionRequests = 0;
  int rescheduleCalls = 0;
  int cancelAllCalls = 0;
  List<int> lastOrderIds = const [];
  List<OrderReminderNotification> lastNotifications = const [];
  void Function(int orderId)? _onOrderTapped;

  @override
  Future<void> initialize({
    required void Function(int orderId) onOrderTapped,
  }) async {
    initializeCalls++;
    _onOrderTapped = onOrderTapped;
    final launchOrder = initialOrderId;
    if (launchOrder != null) onOrderTapped(launchOrder);
  }

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    if (throwOnRequestPermission) throw Exception('permission failed');
    return permissionGranted;
  }

  @override
  Future<void> reschedule({
    required List<int> orderIds,
    required List<OrderReminderNotification> notifications,
  }) async {
    rescheduleCalls++;
    if (throwOnReschedule) throw Exception('reschedule failed');
    lastOrderIds = List<int>.of(orderIds);
    lastNotifications = List<OrderReminderNotification>.of(notifications);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    lastOrderIds = const [];
    lastNotifications = const [];
  }

  /// Simulates tapping a delivered reminder notification.
  void simulateTap(int orderId) {
    _onOrderTapped?.call(orderId);
  }

  @override
  void dispose() {}
}

class TestHarness {
  TestHarness({
    required this.clock,
    required this.db,
    required this.repo,
    required this.device,
    required this.reminders,
    required this.state,
  });

  final TestClock clock;
  final Database db;
  final ShopRepository repo;
  final FakeDeviceServices device;
  final FakeOrderReminderService reminders;
  final AppState state;
}

Future<void> loadAppFonts() async {
  final body = FontLoader('DMSans');
  for (final weight in [400, 500, 600, 700]) {
    body.addFont(rootBundle.load('assets/fonts/DMSans-$weight.ttf'));
  }
  await body.load();
  final display = FontLoader('Fraunces');
  for (final weight in [500, 600, 700]) {
    display.addFont(rootBundle.load('assets/fonts/Fraunces-$weight.ttf'));
  }
  await display.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<void> setUpTestEnvironment() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  await initializeDateFormatting();
  await loadAppFonts();
}

Future<TestHarness> createHarness({
  DateTime? now,
  String language = 'en',
  bool seed = false,
  FakeDeviceServices? device,
  UpdateService? updates,
  FakeOrderReminderService? reminders,
  Map<String, String> settings = const {},
}) async {
  final db = await AppDatabase.open(
    path: inMemoryDatabasePath,
    factory: databaseFactoryFfiNoIsolate,
    singleInstance: false,
  );
  final clock = TestClock(now ?? DateTime(2026, 12, 21, 10, 30));
  final repo = ShopRepository(db, clock: () => clock.now);
  final fake = device ?? FakeDeviceServices();
  final fakeReminders = reminders ?? FakeOrderReminderService();
  if (language != 'system') {
    await repo.setSetting('language', language);
  }
  for (final entry in settings.entries) {
    await repo.setSetting(entry.key, entry.value);
  }
  final state = AppState(
    repository: repo,
    device: fake,
    updates: updates,
    reminders: fakeReminders,
  );
  await state.init();
  final harness = TestHarness(
    clock: clock,
    db: db,
    repo: repo,
    device: fake,
    reminders: fakeReminders,
    state: state,
  );
  addTearDown(db.close);
  if (seed) {
    await seedDemo(harness);
  }
  return harness;
}

Future<void> pumpApp(
  WidgetTester tester,
  TestHarness harness, {
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(SweetWhiskApp(state: harness.state));
  await tester.pumpAndSettle();
}
