import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'core/app_colors.dart';
import 'data/app_database.dart';
import 'data/shop_repository.dart';
import 'reminders/local_order_reminder_service.dart';
import 'services/device_services.dart';
import 'state/app_state.dart';
import 'updates/github_update_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.ivory,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  final database = await AppDatabase.openDefault();
  final repository = ShopRepository(database);
  final state = AppState(
    repository: repository,
    device: PluginDeviceServices(),
    updates: GithubUpdateService(),
    reminders: LocalOrderReminderService(),
  );
  await state.init();
  runApp(SweetWhiskApp(state: state));
}
