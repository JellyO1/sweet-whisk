import 'package:flutter_test/flutter_test.dart';
import 'package:sweet_whisk/core/app_exception.dart';
import 'package:sweet_whisk/core/app_settings.dart';
import 'package:sweet_whisk/data/models.dart';
import 'package:sweet_whisk/reminders/order_reminder_service.dart';
import 'package:sweet_whisk/state/app_state.dart';

import 'support/test_harness.dart';

class _Seeded {
  _Seeded({
    required this.openOrder,
    required this.partialOrder,
    required this.cancelledOrder,
    required this.closedOrder,
    required this.deliveredOrder,
    required this.dueTodayOrder,
    required this.nextYearOrder,
  });

  final int openOrder;
  final int partialOrder;
  final int cancelledOrder;
  final int closedOrder;
  final int deliveredOrder;
  final int dueTodayOrder;
  final int nextYearOrder;
}

Future<_Seeded> _seedOrders(TestHarness h) async {
  final repo = h.repo;
  final cookieId = await repo.createItem(
    const StockItemDraft(
      name: 'Chocolate chip cookies',
      category: ItemCategory.cookie,
      unitLabel: 'cookie',
      unitPluralLabel: 'cookies',
      allowsFraction: false,
      defaultPriceCents: 150,
    ),
  );
  await repo.addStock(
    cookieId,
    quantityMilli: 50000,
    totalCostCents: 5000,
    addedOn: DateTime(2026, 12, 10),
  );
  OrderLineDraft line(int qty) =>
      OrderLineDraft(itemId: cookieId, quantityMilli: qty, unitPriceCents: 150);

  final openOrder = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 25),
      customerName: 'Maria Silva',
      notes: 'Ring the bell.',
      lines: [line(2000)],
    ),
  );
  final partialOrder = await repo.createOrder(
    OrderDraft(dueDate: DateTime(2026, 12, 22), lines: [line(3000)]),
  );
  var detail = await repo.getOrderDetail(partialOrder);
  await repo.setLineAllocation(detail.lines.single.id, 3000);
  await repo.deliverLine(
    detail.lines.single.id,
    quantityMilli: 1000,
    fulfilledOn: DateTime(2026, 12, 20),
  );
  final cancelledOrder = await repo.createOrder(
    OrderDraft(dueDate: DateTime(2026, 12, 26), lines: [line(1000)]),
  );
  detail = await repo.getOrderDetail(cancelledOrder);
  await repo.setLineAllocation(detail.lines.single.id, 1000);
  await repo.cancelOrder(cancelledOrder);
  final closedOrder = await repo.createOrder(
    OrderDraft(dueDate: DateTime(2026, 12, 27), lines: [line(1000)]),
  );
  detail = await repo.getOrderDetail(closedOrder);
  await repo.deliverLine(
    detail.lines.single.id,
    quantityMilli: 1000,
    fulfilledOn: DateTime(2026, 12, 20),
  );
  await repo.closeOrder(closedOrder);
  final deliveredOrder = await repo.createOrder(
    OrderDraft(dueDate: DateTime(2026, 12, 28), lines: [line(1000)]),
  );
  detail = await repo.getOrderDetail(deliveredOrder);
  await repo.deliverLine(
    detail.lines.single.id,
    quantityMilli: 1000,
    fulfilledOn: DateTime(2026, 12, 20),
  );
  final dueTodayOrder = await repo.createOrder(
    OrderDraft(dueDate: DateTime(2026, 12, 21), lines: [line(1000)]),
  );
  final nextYearOrder = await repo.createOrder(
    OrderDraft(dueDate: DateTime(2027, 1, 1), lines: [line(1000)]),
  );
  h.state.bump();
  return _Seeded(
    openOrder: openOrder,
    partialOrder: partialOrder,
    cancelledOrder: cancelledOrder,
    closedOrder: closedOrder,
    deliveredOrder: deliveredOrder,
    dueTodayOrder: dueTodayOrder,
    nextYearOrder: nextYearOrder,
  );
}

Map<String, OrderReminderNotification> _byKey(
  List<OrderReminderNotification> notifications,
) => {for (final n in notifications) '${n.orderId}:${n.kind.name}': n};

Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 200; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('Condition was not met in time');
}

void main() {
  setUpAll(setUpTestEnvironment);

  test('init leaves reminders off until enabled', () async {
    final h = await createHarness();
    expect(h.reminders.initializeCalls, 1);
    expect(h.reminders.permissionRequests, 0);
    expect(h.state.remindersEnabled, isFalse);
    expect(h.state.reminderDayBeforeMinutes, 18 * 60);
    expect(h.state.reminderDueDayMinutes, 8 * 60);
    expect(h.reminders.lastNotifications, isEmpty);
    expect(h.reminders.rescheduleCalls, 1);
  });

  test(
    'enabling schedules both reminders only for open orders with remaining items',
    () async {
      final h = await createHarness();
      final ids = await _seedOrders(h);
      expect(await h.state.setOrderRemindersEnabled(true), isTrue);
      expect(h.state.remindersEnabled, isTrue);
      expect(await h.repo.getSetting(AppSettingsKeys.remindersEnabled), '1');
      expect(h.reminders.permissionRequests, 1);
      expect(h.reminders.lastOrderIds.toSet(), {
        ids.openOrder,
        ids.partialOrder,
        ids.cancelledOrder,
        ids.closedOrder,
        ids.deliveredOrder,
        ids.dueTodayOrder,
        ids.nextYearOrder,
      });

      final byKey = _byKey(h.reminders.lastNotifications);
      expect(byKey.keys.toSet(), {
        '${ids.openOrder}:dayBefore',
        '${ids.openOrder}:dueDay',
        '${ids.partialOrder}:dayBefore',
        '${ids.partialOrder}:dueDay',
        '${ids.nextYearOrder}:dayBefore',
        '${ids.nextYearOrder}:dueDay',
      });

      final openBefore = byKey['${ids.openOrder}:dayBefore']!;
      expect(
        openBefore.notificationId,
        reminderNotificationId(ids.openOrder, ReminderKind.dayBefore),
      );
      expect(openBefore.scheduledAt, DateTime(2026, 12, 24, 18, 0));
      expect(openBefore.title, 'Order #0001 is due tomorrow');
      expect(
        openBefore.body,
        'Maria Silva · Still to deliver: 2 cookies Chocolate chip cookies',
      );
      expect(openBefore.channelName, 'Order reminders');
      expect(
        openBefore.channelDescription,
        'Reminders for orders that are due',
      );

      final openDue = byKey['${ids.openOrder}:dueDay']!;
      expect(
        openDue.notificationId,
        reminderNotificationId(ids.openOrder, ReminderKind.dueDay),
      );
      expect(openDue.scheduledAt, DateTime(2026, 12, 25, 8, 0));
      expect(openDue.title, 'Order #0001 is due today');

      final partialBefore = byKey['${ids.partialOrder}:dayBefore']!;
      expect(partialBefore.scheduledAt, DateTime(2026, 12, 21, 18, 0));
      expect(
        partialBefore.body,
        'Still to deliver: 2 cookies Chocolate chip cookies',
      );

      // Cross-year day-before date normalizes correctly.
      final nextYear = byKey['${ids.nextYearOrder}:dayBefore']!;
      expect(nextYear.scheduledAt, DateTime(2026, 12, 31, 18, 0));
      expect(
        byKey['${ids.nextYearOrder}:dueDay']!.scheduledAt,
        DateTime(2027, 1, 1, 8, 0),
      );
    },
  );

  test(
    'permission denial, failures and notification taps are handled',
    () async {
      final h = await createHarness();
      final ids = await _seedOrders(h);

      h.reminders.permissionGranted = false;
      expect(await h.state.setOrderRemindersEnabled(true), isFalse);
      expect(h.state.remindersEnabled, isFalse);
      expect(await h.repo.getSetting(AppSettingsKeys.remindersEnabled), isNull);
      expect(h.reminders.lastNotifications, isEmpty);

      h.reminders.permissionGranted = true;
      h.reminders.throwOnReschedule = true;
      await expectLater(
        h.state.setOrderRemindersEnabled(true),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', 'reminders_failed'),
        ),
      );
      expect(h.state.remindersEnabled, isFalse);
      expect(await h.repo.getSetting(AppSettingsKeys.remindersEnabled), '0');
      expect(h.reminders.lastNotifications, isEmpty);

      h.reminders.throwOnReschedule = false;
      expect(await h.state.setOrderRemindersEnabled(true), isTrue);
      expect(h.state.remindersEnabled, isTrue);
      expect(h.reminders.lastNotifications, isNotEmpty);

      // Tapping a reminder records the order for navigation until consumed.
      h.reminders.simulateTap(ids.openOrder);
      expect(h.state.pendingOrderId, ids.openOrder);
      expect(h.state.consumePendingOrderId(), ids.openOrder);
      expect(h.state.pendingOrderId, isNull);
      expect(h.state.consumePendingOrderId(), isNull);
    },
  );

  test(
    'language and time changes reschedule and persist localized content',
    () async {
      final h = await createHarness();
      final ids = await _seedOrders(h);
      await h.state.setOrderRemindersEnabled(true);

      await h.state.setReminderTime(
        kind: ReminderKind.dayBefore,
        minutesFromMidnight: 600,
      );
      await h.state.setReminderTime(
        kind: ReminderKind.dueDay,
        minutesFromMidnight: 615,
      );
      expect(h.state.reminderDayBeforeMinutes, 600);
      expect(h.state.reminderDueDayMinutes, 615);
      expect(
        await h.repo.getSetting(AppSettingsKeys.reminderDayBeforeMinutes),
        '600',
      );
      expect(
        await h.repo.getSetting(AppSettingsKeys.reminderDueDayMinutes),
        '615',
      );
      var byKey = _byKey(h.reminders.lastNotifications);
      expect(
        byKey['${ids.openOrder}:dayBefore']!.scheduledAt,
        DateTime(2026, 12, 24, 10, 0),
      );
      expect(
        byKey['${ids.openOrder}:dueDay']!.scheduledAt,
        DateTime(2026, 12, 25, 10, 15),
      );

      await h.state.setLanguage('pt_PT');
      byKey = _byKey(h.reminders.lastNotifications);
      final ptBefore = byKey['${ids.openOrder}:dayBefore']!;
      expect(ptBefore.title, 'A encomenda #0001 é para amanhã');
      expect(
        ptBefore.body,
        'Maria Silva · Por entregar: 2 cookies Chocolate chip cookies',
      );
      expect(ptBefore.channelName, 'Lembretes de encomendas');
      expect(
        byKey['${ids.openOrder}:dueDay']!.title,
        'A encomenda #0001 é para hoje',
      );
      expect(
        byKey['${ids.openOrder}:dueDay']!.scheduledAt,
        DateTime(2026, 12, 25, 10, 15),
      );
    },
  );

  test('mutations, restore, resume and restart reschedule reminders', () async {
    final h = await createHarness();
    final ids = await _seedOrders(h);
    await h.state.setOrderRemindersEnabled(true);
    final backup = await h.repo.exportBackupJson();

    // A repository mutation run through AppState reschedules.
    await h.state.run(() => h.repo.cancelOrder(ids.openOrder));
    var byKey = _byKey(h.reminders.lastNotifications);
    expect(byKey.containsKey('${ids.openOrder}:dayBefore'), isFalse);
    expect(byKey.containsKey('${ids.partialOrder}:dayBefore'), isTrue);

    // Restoring replaces the data and settings, cancels stale alarms and
    // schedules reminders for the restored data.
    await h.state.setOrderRemindersEnabled(false);
    expect(await h.repo.getSetting(AppSettingsKeys.remindersEnabled), '0');
    final cancelCalls = h.reminders.cancelAllCalls;
    final rescheduleCalls = h.reminders.rescheduleCalls;
    await h.state.restoreBackup(backup);
    expect(h.reminders.cancelAllCalls, cancelCalls + 1);
    expect(h.reminders.rescheduleCalls, greaterThan(rescheduleCalls));
    expect(h.state.remindersEnabled, isTrue);
    byKey = _byKey(h.reminders.lastNotifications);
    expect(byKey.containsKey('${ids.openOrder}:dayBefore'), isTrue);

    // Returning to the foreground reschedules (for timezone changes).
    final beforeResume = h.reminders.rescheduleCalls;
    h.state.onAppResumed();
    await _waitFor(() => h.reminders.rescheduleCalls > beforeResume);

    // A fresh state (app restart) reloads reminder settings and schedules
    // again; a cold-start tap is exposed as pending navigation.
    final secondFake = FakeOrderReminderService()
      ..initialOrderId = ids.partialOrder;
    final second = AppState(
      repository: h.repo,
      device: h.device,
      reminders: secondFake,
    );
    addTearDown(second.dispose);
    await second.init();
    expect(second.remindersEnabled, isTrue);
    expect(secondFake.lastNotifications, isNotEmpty);
    expect(second.pendingOrderId, ids.partialOrder);
  });
}
