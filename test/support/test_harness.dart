import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sweet_whisk/app.dart';
import 'package:sweet_whisk/data/app_database.dart';
import 'package:sweet_whisk/data/shop_repository.dart';
import 'package:sweet_whisk/services/device_services.dart';
import 'package:sweet_whisk/state/app_state.dart';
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

class FakeDeviceServices implements DeviceServices {
  @override
  bool supportsContactPicker = true;

  PickedContact? nextContact;
  PickedDocument? nextDocument;
  bool openUrlResult = true;
  bool openPhoneResult = true;
  bool throwOnShare = false;
  String version = '1.0.0';

  int pickContactCalls = 0;
  int pickFileCalls = 0;
  final List<SharedFile> sharedFiles = [];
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
  Future<String> appVersion() async => version;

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

class TestHarness {
  TestHarness({
    required this.clock,
    required this.db,
    required this.repo,
    required this.device,
    required this.state,
  });

  final TestClock clock;
  final Database db;
  final ShopRepository repo;
  final FakeDeviceServices device;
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
}) async {
  final db = await AppDatabase.open(
    path: inMemoryDatabasePath,
    factory: databaseFactoryFfiNoIsolate,
    singleInstance: false,
  );
  final clock = TestClock(now ?? DateTime(2026, 12, 21, 10, 30));
  final repo = ShopRepository(db, clock: () => clock.now);
  final fake = device ?? FakeDeviceServices();
  if (language != 'system') {
    await repo.setSetting('language', language);
  }
  final state = AppState(repository: repo, device: fake);
  await state.init();
  final harness = TestHarness(
    clock: clock,
    db: db,
    repo: repo,
    device: fake,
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
