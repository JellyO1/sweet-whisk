import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../core/app_exception.dart';
import 'order_reminder_service.dart';

/// Local-only reminders using flutter_local_notifications. All notifications
/// are scheduled with Android's inexact, battery-friendly alarm mode, so no
/// exact-alarm permission is required.
class LocalOrderReminderService implements OrderReminderService {
  LocalOrderReminderService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _channelId = 'order_reminders';
  static const String _icon = 'ic_notification';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  void Function(int orderId)? _onOrderTapped;

  bool get _supported => Platform.isAndroid || Platform.isIOS;

  @override
  Future<void> initialize({
    required void Function(int orderId) onOrderTapped,
  }) async {
    _onOrderTapped = onOrderTapped;
    if (_initialized || !_supported) return;
    try {
      tz_data.initializeTimeZones();
      await _refreshTimeZone();
      const settings = InitializationSettings(
        android: AndroidInitializationSettings(_icon),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final orderId = parseReminderPayload(response.payload);
          if (orderId != null) _onOrderTapped?.call(orderId);
        },
      );
      // Cold start from a notification tap.
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        final orderId = parseReminderPayload(
          launch?.notificationResponse?.payload,
        );
        if (orderId != null) _onOrderTapped?.call(orderId);
      }
      _initialized = true;
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('reminders_failed');
    }
  }

  Future<void> _refreshTimeZone() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Keep the default/previous timezone rather than preventing reminders.
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    if (!_initialized) throw const AppException('reminders_failed');
    try {
      if (Platform.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        return await android?.requestNotificationsPermission() ?? false;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    } catch (_) {
      throw const AppException('reminders_failed');
    }
  }

  @override
  Future<void> reschedule({
    required List<int> orderIds,
    required List<OrderReminderNotification> notifications,
  }) async {
    if (!_supported) return;
    if (!_initialized) throw const AppException('reminders_failed');
    try {
      await _refreshTimeZone();
      for (final orderId in orderIds) {
        for (final kind in ReminderKind.values) {
          await _plugin.cancel(id: reminderNotificationId(orderId, kind));
        }
      }
      final now = tz.TZDateTime.now(tz.local);
      for (final reminder in notifications) {
        final scheduledAt = reminder.scheduledAt;
        final scheduled = tz.TZDateTime(
          tz.local,
          scheduledAt.year,
          scheduledAt.month,
          scheduledAt.day,
          scheduledAt.hour,
          scheduledAt.minute,
        );
        if (!scheduled.isAfter(now)) continue;
        await _plugin.zonedSchedule(
          id: reminder.notificationId,
          title: reminder.title,
          body: reminder.body,
          scheduledDate: scheduled,
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              reminder.channelName,
              channelDescription: reminder.channelDescription,
              importance: Importance.high,
              priority: Priority.high,
              category: AndroidNotificationCategory.reminder,
              styleInformation: BigTextStyleInformation(reminder.body),
              icon: _icon,
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: reminderPayload(reminder.orderId),
        );
      }
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('reminders_failed');
    }
  }

  @override
  Future<void> cancelAll() async {
    if (!_supported || !_initialized) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {
      throw const AppException('reminders_failed');
    }
  }

  @override
  void dispose() {
    _onOrderTapped = null;
  }
}
