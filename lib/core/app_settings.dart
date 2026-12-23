/// Keys and defaults for values stored in the `settings` table (and included
/// in backups).
abstract final class AppSettingsKeys {
  static const String language = 'language';
  static const String lastBackupAt = 'last_backup_at';
  static const String updateAutoCheck = 'update_auto_check';
  static const String updateLastCheckedAt = 'update_last_checked_at';

  static const String remindersEnabled = 'order_reminders_enabled';
  static const String reminderDayBeforeMinutes =
      'order_reminders_day_before_minutes';
  static const String reminderDueDayMinutes = 'order_reminders_due_day_minutes';

  /// 18:00 local time, the day before an order is due.
  static const int defaultDayBeforeMinutes = 18 * 60;

  /// 08:00 local time on the due date.
  static const int defaultDueDayMinutes = 8 * 60;
}
