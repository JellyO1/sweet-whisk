/// Which reminder for an order is being scheduled.
enum ReminderKind { dayBefore, dueDay }

/// Stable Android/iOS notification id for an order reminder. Orders are
/// positive auto-increment ids, so both ids are positive and never collide.
int reminderNotificationId(int orderId, ReminderKind kind) =>
    orderId * 2 + (kind == ReminderKind.dueDay ? 1 : 0);

String reminderPayload(int orderId) => 'order:$orderId';

int? parseReminderPayload(String? payload) {
  if (payload == null || !payload.startsWith('order:')) return null;
  final id = int.tryParse(payload.substring('order:'.length));
  return id != null && id > 0 ? id : null;
}

/// One notification to schedule, already localized and with its local
/// date/time resolved.
class OrderReminderNotification {
  const OrderReminderNotification({
    required this.notificationId,
    required this.orderId,
    required this.kind,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.channelName,
    required this.channelDescription,
  });

  final int notificationId;
  final int orderId;
  final ReminderKind kind;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String channelName;
  final String channelDescription;
}

/// Platform boundary for local order reminders. Implementations deliver
/// notifications entirely on the device; tests use a fake.
abstract class OrderReminderService {
  Future<void> initialize({required void Function(int orderId) onOrderTapped});

  /// Requests notification permission and returns whether notifications are
  /// allowed. Called only when the user turns reminders on.
  Future<bool> requestPermission();

  /// Replaces all scheduled order reminders. Any pending or displayed
  /// reminder for an order in [orderIds] is cancelled first, then the supplied
  /// [notifications] are scheduled. Orders that are no longer present are not
  /// touched; call [cancelAll] when the whole data set is replaced.
  Future<void> reschedule({
    required List<int> orderIds,
    required List<OrderReminderNotification> notifications,
  });

  /// Cancels every notification posted by the app (pending and displayed).
  Future<void> cancelAll();

  void dispose();
}

/// Safe default used when no platform reminder service is supplied (for
/// example in tests or platforms without notification support).
class DisabledOrderReminderService implements OrderReminderService {
  const DisabledOrderReminderService();

  @override
  Future<void> initialize({
    required void Function(int orderId) onOrderTapped,
  }) async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> reschedule({
    required List<int> orderIds,
    required List<OrderReminderNotification> notifications,
  }) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  void dispose() {}
}
