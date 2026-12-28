import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sweet_whisk/core/app_exception.dart';
import 'package:sweet_whisk/data/app_database.dart';
import 'package:sweet_whisk/data/models.dart';
import 'package:sweet_whisk/data/csv_exporter.dart';
import 'package:sweet_whisk/data/shop_repository.dart';
import 'package:sweet_whisk/l10n/app_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Matcher throwsCode(String code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

class TestClock {
  TestClock(this.now);
  DateTime now;
}

class TestEnv {
  TestEnv(this.repo, this.clock, this.db);
  final ShopRepository repo;
  final TestClock clock;
  final Database db;
}

Future<TestEnv> createEnv() async {
  sqfliteFfiInit();
  final db = await AppDatabase.open(
    path: inMemoryDatabasePath,
    factory: databaseFactoryFfi,
    singleInstance: false,
  );
  final clock = TestClock(DateTime(2026, 12, 21, 10, 30));
  final repo = ShopRepository(db, clock: () => clock.now);
  addTearDown(db.close);
  return TestEnv(repo, clock, db);
}

Future<int> addItem(
  TestEnv env, {
  String name = 'Chocolate chip cookies',
  ItemCategory category = ItemCategory.cookie,
  String unit = 'dozen',
  String? unitPluralLabel,
  bool allowsFraction = false,
  int? defaultPriceCents = 1200,
}) {
  return env.repo.createItem(
    StockItemDraft(
      name: name,
      category: category,
      unitLabel: unit,
      unitPluralLabel: unitPluralLabel,
      allowsFraction: allowsFraction,
      defaultPriceCents: defaultPriceCents,
    ),
  );
}

Future<int> addStock(
  TestEnv env,
  int itemId,
  int qtyMilli,
  int costCents, {
  DateTime? on,
  String? note,
}) {
  return env.repo.addStock(
    itemId,
    quantityMilli: qtyMilli,
    totalCostCents: costCents,
    addedOn: on ?? env.clock.now,
    note: note,
  );
}

Future<int> createOrder(
  TestEnv env, {
  required List<OrderLineDraft> lines,
  DateTime? dueDate,
  String? customer,
  String? instagram,
}) {
  return env.repo.createOrder(
    OrderDraft(
      dueDate: dueDate ?? DateTime(2026, 12, 24),
      lines: lines,
      customerName: customer,
      instagramHandle: instagram,
    ),
  );
}

void main() {
  group('weighted-average inventory', () {
    test('blends stock additions and consumes cost proportionally', () async {
      final env = await createEnv();
      final repo = env.repo;
      final itemId = await addItem(env);
      await addStock(env, itemId, 12000, 1200); // 12 for €12
      await addStock(env, itemId, 12000, 2400); // 12 for €24

      var item = await repo.getItem(itemId);
      expect(item.stockQtyMilli, 24000);
      expect(item.stockValueCents, 3600);
      expect(item.allocatedMilli, 0);
      expect(item.availableMilli, 24000);

      final orderId = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 12000, unitPriceCents: 250),
        ],
      );
      var detail = await repo.getOrderDetail(orderId);
      expect(detail.projectedProfitCents, 1200);
      expect(detail.deliveredSalesCents, 0);
      expect(detail.remainingValueCents, 3000);

      await repo.deliverLine(
        detail.lines.single.id,
        quantityMilli: 12000,
        fulfilledOn: DateTime(2026, 12, 21),
      );
      item = await repo.getItem(itemId);
      expect(item.stockQtyMilli, 12000);
      expect(item.stockValueCents, 1800);

      detail = await repo.getOrderDetail(orderId);
      expect(detail.deliveredSalesCents, 3000);
      expect(detail.deliveredCostCents, 1800);
      expect(detail.deliveredProfitCents, 1200);
      expect(detail.isFullyFulfilled, isTrue);
      expect(detail.expectedOrderValueCents, 3000);
      expect(detail.projectedProfitCents, 1200);
    });

    test('supports fractional units and rounded line amounts', () async {
      final env = await createEnv();
      final repo = env.repo;
      final itemId = await addItem(
        env,
        name: 'Vanilla batter',
        category: ItemCategory.batter,
        unit: 'litre',
        allowsFraction: true,
        defaultPriceCents: null,
      );
      await addStock(env, itemId, 1500, 600); // 1.5 L for €6
      await addStock(env, itemId, 500, 400); // 0.5 L for €4 -> 2 L for €10

      final orderId = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 1000, unitPriceCents: 800),
        ],
      );
      final detail = await repo.getOrderDetail(orderId);
      expect(detail.projectedProfitCents, 300);

      await repo.deliverLine(
        detail.lines.single.id,
        quantityMilli: 750,
        fulfilledOn: DateTime(2026, 12, 21),
      );
      final after = await repo.getOrderDetail(orderId);
      expect(after.fulfillments.single.saleCents, 600);
      expect(after.fulfillments.single.costCents, 375);
      expect(after.remainingValueCents, 200);
      expect(after.estimatedRemainingCostCents, 125);
      expect(after.projectedProfitCents, 300);

      final item = await repo.getItem(itemId);
      expect(item.stockQtyMilli, 1250);
      expect(item.stockValueCents, 625);
    });

    test(
      'weighted average updates for later deliveries without rewriting history',
      () async {
        final env = await createEnv();
        final repo = env.repo;
        final itemId = await addItem(env);
        await addStock(env, itemId, 1000, 1000); // €1 each
        final orderId = await createOrder(
          env,
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 2000,
              unitPriceCents: 2000,
            ),
          ],
        );
        var detail = await repo.getOrderDetail(orderId);
        await repo.deliverLine(
          detail.lines.single.id,
          quantityMilli: 1000,
          fulfilledOn: DateTime(2026, 12, 20),
        );
        // Add expensive stock after the first delivery.
        await addStock(env, itemId, 1000, 3000);
        final item = await repo.getItem(itemId);
        expect(item.stockQtyMilli, 1000);
        expect(item.stockValueCents, 3000);

        detail = await repo.getOrderDetail(orderId);
        await repo.deliverLine(
          detail.lines.single.id,
          quantityMilli: 1000,
          fulfilledOn: DateTime(2026, 12, 21),
        );
        detail = await repo.getOrderDetail(orderId);
        expect(detail.fulfillments.map((f) => f.costCents), [1000, 3000]);
        expect(detail.deliveredProfitCents, 4000 - 4000);
      },
    );

    test('rejects fractional quantities on whole-unit items', () async {
      final env = await createEnv();
      final itemId = await addItem(env);
      await expectLater(
        addStock(env, itemId, 500, 100),
        throwsCode('invalid_quantity'),
      );
      await expectLater(
        createOrder(
          env,
          lines: const [
            OrderLineDraft(itemId: 1, quantityMilli: 1500, unitPriceCents: 100),
          ],
        ),
        throwsCode('invalid_quantity'),
      );
    });
  });

  group('allocations and partial fulfilment', () {
    test(
      'reserving stock never exceeds availability and protects other orders',
      () async {
        final env = await createEnv();
        final repo = env.repo;
        final itemId = await addItem(env);
        await addStock(env, itemId, 5000, 5000);
        final orderA = await createOrder(
          env,
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 4000,
              unitPriceCents: 1500,
            ),
          ],
        );
        final orderB = await createOrder(
          env,
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 4000,
              unitPriceCents: 1500,
            ),
          ],
        );
        final lineA = (await repo.getOrderDetail(orderA)).lines.single;
        final lineB = (await repo.getOrderDetail(orderB)).lines.single;

        await repo.setLineAllocation(lineA.id, 4000);
        await expectLater(
          repo.setLineAllocation(lineB.id, 2000),
          throwsCode('insufficient_stock'),
        );
        await repo.setLineAllocation(lineB.id, 1000);

        var item = await repo.getItem(itemId);
        expect(item.allocatedMilli, 5000);
        expect(item.availableMilli, 0);
        expect(item.stockQtyMilli, 5000);

        // Order A reserved 4; delivering 2 may only use A's own reservation.
        await repo.deliverLine(
          lineA.id,
          quantityMilli: 2000,
          fulfilledOn: DateTime(2026, 12, 21),
        );
        final afterA = (await repo.getOrderDetail(orderA)).lines.single;
        expect(afterA.qtyAllocatedMilli, 2000);
        expect(afterA.qtyFulfilledMilli, 2000);
        expect(afterA.remainingMilli, 2000);
        expect(afterA.maxDeliverableMilli, 2000);

        // B reserved only 1 and nothing is unreserved, so B cannot deliver 2
        // even though those physical units exist.
        await expectLater(
          repo.deliverLine(
            lineB.id,
            quantityMilli: 2000,
            fulfilledOn: DateTime(2026, 12, 21),
          ),
          throwsCode('insufficient_stock'),
        );

        item = await repo.getItem(itemId);
        expect(item.stockQtyMilli, 3000);
        expect(item.allocatedMilli, 3000);
      },
    );

    test('deliveries consume reservations first then free stock', () async {
      final env = await createEnv();
      final repo = env.repo;
      final itemId = await addItem(env);
      await addStock(env, itemId, 10000, 10000);
      final orderId = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 6000, unitPriceCents: 2000),
        ],
      );
      final line = (await repo.getOrderDetail(orderId)).lines.single;
      await repo.setLineAllocation(line.id, 2000);

      // 1 reserved + 8 unreserved can be delivered; 6 is the whole line.
      await repo.deliverLine(
        line.id,
        quantityMilli: 4000,
        fulfilledOn: DateTime(2026, 12, 21),
      );
      var detail = await repo.getOrderDetail(orderId);
      var l = detail.lines.single;
      expect(l.qtyAllocatedMilli, 0);
      expect(l.qtyFulfilledMilli, 4000);
      expect(l.remainingMilli, 2000);
      expect(l.maxDeliverableMilli, 2000);

      await repo.deliverLine(
        line.id,
        quantityMilli: 2000,
        fulfilledOn: DateTime(2026, 12, 21),
      );
      detail = await repo.getOrderDetail(orderId);
      expect(detail.isFullyFulfilled, isTrue);
      expect(detail.isPartiallyFulfilled, isFalse);
      expect(detail.remainingValueCents, 0);
      expect(detail.fulfillments.length, 2);
      expect((await repo.getItem(itemId)).stockQtyMilli, 4000);

      await expectLater(
        repo.deliverLine(
          line.id,
          quantityMilli: 1000,
          fulfilledOn: DateTime(2026, 12, 21),
        ),
        throwsCode('exceeds_remaining'),
      );
    });

    test(
      'undoing a delivery restores stock value and keeps reservations untouched',
      () async {
        final env = await createEnv();
        final repo = env.repo;
        final itemId = await addItem(env);
        await addStock(env, itemId, 10000, 10000);
        final orderId = await createOrder(
          env,
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 5000,
              unitPriceCents: 3000,
            ),
          ],
        );
        final line = (await repo.getOrderDetail(orderId)).lines.single;
        await repo.setLineAllocation(line.id, 3000);
        await repo.deliverLine(
          line.id,
          quantityMilli: 2000,
          fulfilledOn: DateTime(2026, 12, 21),
        );

        await repo.undoLastFulfillment(orderId);
        final detail = await repo.getOrderDetail(orderId);
        expect(detail.fulfillments, isEmpty);
        expect(detail.lines.single.qtyFulfilledMilli, 0);
        expect(detail.lines.single.qtyAllocatedMilli, 1000);
        final item = await repo.getItem(itemId);
        expect(item.stockQtyMilli, 10000);
        expect(item.stockValueCents, 10000);

        await expectLater(
          repo.undoLastFulfillment(orderId),
          throwsCode('no_fulfillment_to_undo'),
        );
      },
    );

    test(
      'close with remainder releases reservations; cancel requires no deliveries',
      () async {
        final env = await createEnv();
        final repo = env.repo;
        final itemId = await addItem(env);
        await addStock(env, itemId, 10000, 10000);
        final order1 = await createOrder(
          env,
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 5000,
              unitPriceCents: 3000,
            ),
          ],
        );
        final order2 = await createOrder(
          env,
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 4000,
              unitPriceCents: 3000,
            ),
          ],
        );
        final line1 = (await repo.getOrderDetail(order1)).lines.single;
        final line2 = (await repo.getOrderDetail(order2)).lines.single;
        await repo.setLineAllocation(line1.id, 3000);
        await repo.setLineAllocation(line2.id, 4000);
        await repo.deliverLine(
          line1.id,
          quantityMilli: 2000,
          fulfilledOn: DateTime(2026, 12, 21),
        );

        await expectLater(
          repo.cancelOrder(order1),
          throwsCode('cannot_cancel_fulfilled'),
        );
        // Even partially fulfilled orders cannot be cancelled.
        await repo.closeOrder(order1);
        var d1 = await repo.getOrderDetail(order1);
        expect(d1.order.status, OrderStatus.closed);
        expect(d1.lines.single.qtyAllocatedMilli, 0);
        expect(d1.lines.single.remainingMilli, 3000);
        expect(d1.deliveredSalesCents, 6000);
        expect(d1.deliveredCostCents, 2000); // 2 of 10 units from €100 pool
        expect(d1.deliveredProfitCents, 4000);
        expect(d1.order.closedAt, isNotNull);
        expect(d1.fulfillments.length, 1);

        // line2 still holds 4 units reserved (€40), item stock is 8 units
        // (€80), so 4 units (€40) are available.
        var item = await repo.getItem(itemId);
        expect(item.stockQtyMilli, 8000);
        expect(item.stockValueCents, 8000);
        expect(item.allocatedMilli, 4000);
        expect(item.availableMilli, 4000);

        await expectLater(
          repo.deliverLine(
            line1.id,
            quantityMilli: 1000,
            fulfilledOn: DateTime(2026, 12, 21),
          ),
          throwsCode('order_not_open'),
        );
        await expectLater(
          repo.undoLastFulfillment(order1),
          throwsCode('order_not_open'),
        );
        await expectLater(
          repo.closeOrder(order1),
          throwsCode('order_not_open'),
        );

        await repo.cancelOrder(order2);
        final d2 = await repo.getOrderDetail(order2);
        expect(d2.order.status, OrderStatus.cancelled);
        expect(d2.lines.single.qtyAllocatedMilli, 0);
        item = await repo.getItem(itemId);
        expect(item.allocatedMilli, 0);
        expect(item.availableMilli, 8000);
        await expectLater(
          repo.setLineAllocation(line2.id, 1000),
          throwsCode('order_not_open'),
        );
      },
    );

    test('editing order lines keeps reservations for retained items', () async {
      final env = await createEnv();
      final repo = env.repo;
      final itemA = await addItem(env, name: 'Cookies');
      final itemB = await addItem(
        env,
        name: 'Brownies',
        category: ItemCategory.other,
      );
      await addStock(env, itemA, 5000, 5000);
      await addStock(env, itemB, 5000, 5000);
      final orderId = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 4000, unitPriceCents: 1200),
        ],
      );
      final originalLine = (await repo.getOrderDetail(orderId)).lines.single;
      await repo.setLineAllocation(originalLine.id, 3000);

      // Detail-only edit: same line, reservation untouched.
      await repo.updateOrder(
        orderId,
        OrderDraft(
          dueDate: DateTime(2026, 12, 30),
          customerName: 'Updated customer',
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 4000,
              unitPriceCents: 1500,
            ),
          ],
        ),
      );
      var detail = await repo.getOrderDetail(orderId);
      expect(detail.lines, hasLength(1));
      expect(detail.lines.single.id, originalLine.id);
      expect(detail.lines.single.qtyAllocatedMilli, 3000);
      expect(detail.lines.single.unitPriceCents, 1500);
      expect((await repo.getItem(itemA)).allocatedMilli, 3000);

      // Reducing quantity caps the kept reservation; adding a line starts at 0.
      await repo.updateOrder(
        orderId,
        OrderDraft(
          dueDate: DateTime(2026, 12, 30),
          customerName: 'Updated customer',
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 2000,
              unitPriceCents: 1500,
            ),
            OrderLineDraft(itemId: 2, quantityMilli: 1000, unitPriceCents: 800),
          ],
        ),
      );
      detail = await repo.getOrderDetail(orderId);
      expect(detail.lines, hasLength(2));
      expect(detail.lines[0].id, originalLine.id);
      expect(detail.lines[0].qtyAllocatedMilli, 2000);
      expect(detail.lines[1].qtyAllocatedMilli, 0);
      expect((await repo.getItem(itemA)).allocatedMilli, 2000);
      expect((await repo.getItem(itemB)).allocatedMilli, 0);

      // Removing a line releases its reservation.
      await repo.updateOrder(
        orderId,
        OrderDraft(
          dueDate: DateTime(2026, 12, 30),
          lines: const [
            OrderLineDraft(itemId: 2, quantityMilli: 1000, unitPriceCents: 800),
          ],
        ),
      );
      detail = await repo.getOrderDetail(orderId);
      expect(detail.lines, hasLength(1));
      expect(detail.lines.single.itemId, itemB);
      expect((await repo.getItem(itemA)).allocatedMilli, 0);
      expect((await repo.getItem(itemA)).availableMilli, 5000);
    });

    test('editing lines is blocked by database rule once delivered', () async {
      final env = await createEnv();
      final repo = env.repo;
      await addItem(env, name: 'Brownie');
      await addItem(env, name: 'Lemon cake', category: ItemCategory.cake);
      await addStock(env, 1, 10000, 10000);
      final orderId = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 2000, unitPriceCents: 1500),
        ],
      );
      await repo.updateOrder(
        orderId,
        OrderDraft(
          dueDate: DateTime(2026, 12, 28),
          customerName: 'Ana',
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 3000,
              unitPriceCents: 1600,
            ),
            OrderLineDraft(
              itemId: 2,
              quantityMilli: 1000,
              unitPriceCents: 2000,
            ),
          ],
        ),
      );
      var detail = await repo.getOrderDetail(orderId);
      expect(detail.lines.length, 2);
      expect(detail.lines.first.qtyOrderedMilli, 3000);
      expect(detail.order.customerName, 'Ana');

      await repo.deliverLine(
        detail.lines.first.id,
        quantityMilli: 1000,
        fulfilledOn: DateTime(2026, 12, 21),
      );
      // Details remain editable, but lines are kept as they are.
      await repo.updateOrder(
        orderId,
        OrderDraft(
          dueDate: DateTime(2026, 12, 29),
          customerName: 'Ana Maria',
          lines: const [
            OrderLineDraft(itemId: 1, quantityMilli: 999000, unitPriceCents: 1),
          ],
        ),
      );
      detail = await repo.getOrderDetail(orderId);
      expect(detail.order.customerName, 'Ana Maria');
      expect(detail.order.dueDate, DateTime(2026, 12, 29));
      expect(detail.lines.length, 2);
      expect(detail.lines.first.qtyOrderedMilli, 3000);
      expect(detail.lines.first.qtyFulfilledMilli, 1000);
    });
  });

  group('open order stock needs', () {
    test('splits open demand into missing, to-cook and reserved', () async {
      final env = await createEnv();
      final repo = env.repo;
      final cookies = await addItem(env, name: 'Chocolate chip cookies');
      final cake = await addItem(
        env,
        name: 'Fudge cake',
        category: ItemCategory.cake,
        unit: 'cake',
      );
      await addItem(env, name: 'Fudge brownies', unit: 'box');
      final batter = await addItem(
        env,
        name: 'Vanilla batter',
        category: ItemCategory.batter,
        unit: 'litre',
        allowsFraction: true,
        defaultPriceCents: null,
      );
      await addStock(env, cookies, 5000, 5000);
      await addStock(env, cake, 5000, 10000);
      await addStock(env, 3, 2000, 2000);
      await addStock(env, batter, 1500, 900);

      // Open demand: cookies 8000, cake 4000, batter 2000.
      final order1 = await createOrder(
        env,
        lines: [
          OrderLineDraft(
            itemId: cookies,
            quantityMilli: 4000,
            unitPriceCents: 1200,
          ),
          OrderLineDraft(
            itemId: cake,
            quantityMilli: 1000,
            unitPriceCents: 2800,
          ),
        ],
      );
      final order2 = await createOrder(
        env,
        lines: [
          OrderLineDraft(
            itemId: cookies,
            quantityMilli: 4000,
            unitPriceCents: 1200,
          ),
        ],
      );
      final order3 = await createOrder(
        env,
        lines: [
          OrderLineDraft(
            itemId: cake,
            quantityMilli: 3000,
            unitPriceCents: 2800,
          ),
        ],
      );
      final order4 = await createOrder(
        env,
        lines: [
          OrderLineDraft(
            itemId: batter,
            quantityMilli: 2000,
            unitPriceCents: 800,
          ),
        ],
      );
      // Closed order for brownies leaves no open demand.
      final closed = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 3, quantityMilli: 1000, unitPriceCents: 1500),
        ],
      );
      final closedLine = (await repo.getOrderDetail(closed)).lines.single;
      await repo.deliverLine(
        closedLine.id,
        quantityMilli: 1000,
        fulfilledOn: DateTime(2026, 12, 21),
      );
      await repo.closeOrder(closed);

      // Cancelled demand is ignored.
      final cancelled = await createOrder(
        env,
        lines: [
          OrderLineDraft(
            itemId: cookies,
            quantityMilli: 10000,
            unitPriceCents: 1200,
          ),
        ],
      );
      await repo.cancelOrder(cancelled);

      // Reservations mark cooked stock awaiting delivery; free stock on hand
      // remains dough to cook, and anything above stock is missing.
      final line1 = (await repo.getOrderDetail(order1)).lines;
      await repo.setLineAllocation(line1[0].id, 4000);
      await repo.setLineAllocation(line1[1].id, 1000);
      final line2 = (await repo.getOrderDetail(order2)).lines.single;
      await repo.setLineAllocation(line2.id, 1000);
      final line3 = (await repo.getOrderDetail(order3)).lines.single;
      await repo.setLineAllocation(line3.id, 1000);

      var needs = await repo.listStockNeeds();
      expect(needs.map((n) => n.itemId), [cookies, cake, batter]);
      // Cookies: 5 dozen are reserved (cooked, awaiting delivery), no dough is
      // free to cook, and the remaining 3 dozen are missing from inventory.
      expect(needs[0].neededMilli, 8000);
      expect(needs[0].reservedMilli, 5000);
      expect(needs[0].onHandMilli, 5000);
      expect(needs[0].unreservedMilli, 3000);
      expect(needs[0].missingMilli, 3000);
      expect(needs[0].toCookMilli, 0);
      expect(needs[0].unitLabel, 'dozen');
      expect(needs[0].allowsFraction, isFalse);
      // Cake: 2 are reserved, 2 can be cooked from available dough, none
      // missing.
      expect(needs[1].neededMilli, 4000);
      expect(needs[1].reservedMilli, 2000);
      expect(needs[1].unreservedMilli, 2000);
      expect(needs[1].missingMilli, 0);
      expect(needs[1].toCookMilli, 2000);
      // Batter: nothing reserved, 1.5 litre can be cooked and 0.5 litre is
      // missing.
      expect(needs[2].neededMilli, 2000);
      expect(needs[2].reservedMilli, 0);
      expect(needs[2].unreservedMilli, 2000);
      expect(needs[2].missingMilli, 500);
      expect(needs[2].toCookMilli, 1500);
      expect(needs[2].allowsFraction, isTrue);

      // Adding stock clears the missing quantity and adds dough to cook.
      await addStock(env, cookies, 3000, 3000);
      needs = await repo.listStockNeeds();
      var cookieNeed = needs.firstWhere((n) => n.itemId == cookies);
      expect(cookieNeed.missingMilli, 0);
      expect(cookieNeed.toCookMilli, 3000);
      expect(cookieNeed.reservedMilli, 5000);

      // Reserving all 8 dozen cookies leaves them cooked and awaiting delivery.
      await repo.setLineAllocation(line2.id, 4000);
      needs = await repo.listStockNeeds();
      cookieNeed = needs.firstWhere((n) => n.itemId == cookies);
      expect(cookieNeed.toCookMilli, 0);
      expect(cookieNeed.missingMilli, 0);
      expect(cookieNeed.reservedMilli, 8000);

      // Cancelling the unreserved cake order leaves only its reserved, cooked
      // quantity.
      await repo.cancelOrder(order3);
      needs = await repo.listStockNeeds();
      final cakeNeed = needs.firstWhere((n) => n.itemId == cake);
      expect(cakeNeed.neededMilli, 1000);
      expect(cakeNeed.reservedMilli, 1000);
      expect(cakeNeed.toCookMilli, 0);
      expect(cakeNeed.missingMilli, 0);

      // Batter now tracks cooking, reserved cooked stock and missing stock.
      final batterLine = (await repo.getOrderDetail(order4)).lines.single;
      await repo.setLineAllocation(batterLine.id, 1000);
      needs = await repo.listStockNeeds();
      var batterNeed = needs.firstWhere((n) => n.itemId == batter);
      expect(batterNeed.neededMilli, 2000);
      expect(batterNeed.reservedMilli, 1000);
      expect(batterNeed.unreservedMilli, 1000);
      expect(batterNeed.missingMilli, 500);
      expect(batterNeed.toCookMilli, 500);

      await addStock(env, batter, 500, 300);
      needs = await repo.listStockNeeds();
      batterNeed = needs.firstWhere((n) => n.itemId == batter);
      expect(batterNeed.missingMilli, 0);
      expect(batterNeed.toCookMilli, 1000);
      expect(batterNeed.reservedMilli, 1000);

      await repo.setLineAllocation(batterLine.id, 2000);
      needs = await repo.listStockNeeds();
      batterNeed = needs.firstWhere((n) => n.itemId == batter);
      expect(batterNeed.toCookMilli, 0);
      expect(batterNeed.reservedMilli, 2000);

      // Delivering all of the batter removes it; reserved cooked items for
      // other orders still await delivery.
      await repo.deliverLine(
        batterLine.id,
        quantityMilli: 2000,
        fulfilledOn: DateTime(2026, 12, 21),
      );
      needs = await repo.listStockNeeds();
      expect(needs.map((n) => n.itemId), [cookies, cake]);
      expect(needs.every((n) => n.reservedMilli == n.neededMilli), isTrue);
    });

    test(
      'tracks cooked reserved stock until delivery and clears delivered orders',
      () async {
        final env = await createEnv();
        final repo = env.repo;
        final item = await addItem(env);
        expect(await repo.listStockNeeds(), isEmpty);

        await addStock(env, item, 4000, 4000);
        final order = await createOrder(
          env,
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 4000,
              unitPriceCents: 1200,
            ),
          ],
        );
        // Stock is available as dough ready to cook for the open order.
        var needs = await repo.listStockNeeds();
        expect(needs.single.missingMilli, 0);
        expect(needs.single.toCookMilli, 4000);
        expect(needs.single.reservedMilli, 0);

        // Reserving records it as cooked and awaiting delivery.
        final line = (await repo.getOrderDetail(order)).lines.single;
        await repo.setLineAllocation(line.id, 4000);
        needs = await repo.listStockNeeds();
        expect(needs.single.toCookMilli, 0);
        expect(needs.single.reservedMilli, 4000);

        // Delivering consumes reserved cooked stock and clears the item only
        // once nothing remains undelivered.
        await repo.deliverLine(
          line.id,
          quantityMilli: 1000,
          fulfilledOn: DateTime(2026, 12, 21),
        );
        needs = await repo.listStockNeeds();
        expect(needs.single.neededMilli, 3000);
        expect(needs.single.reservedMilli, 3000);
        expect(needs.single.toCookMilli, 0);

        await repo.deliverLine(
          line.id,
          quantityMilli: 3000,
          fulfilledOn: DateTime(2026, 12, 21),
        );
        expect(await repo.listStockNeeds(), isEmpty);

        // Undoing the last delivery restores demand and stock; the consumed
        // reservation is not re-created, so stock is dough to cook again.
        await repo.undoLastFulfillment(order);
        needs = await repo.listStockNeeds();
        expect(needs.single.neededMilli, 3000);
        expect(needs.single.reservedMilli, 0);
        expect(needs.single.onHandMilli, 3000);
        expect(needs.single.missingMilli, 0);
        expect(needs.single.toCookMilli, 3000);
      },
    );
  });

  group('stock corrections and archiving', () {
    test(
      'count corrections adjust quantity and value without changing profit',
      () async {
        final env = await createEnv();
        final repo = env.repo;
        final itemId = await addItem(env);
        await addStock(env, itemId, 10000, 10000);
        final orderId = await createOrder(
          env,
          lines: const [
            OrderLineDraft(
              itemId: 1,
              quantityMilli: 4000,
              unitPriceCents: 2000,
            ),
          ],
        );
        final line = (await repo.getOrderDetail(orderId)).lines.single;
        await repo.setLineAllocation(line.id, 4000);

        await expectLater(
          repo.correctStock(itemId, newQuantityMilli: 3000),
          throwsCode('stock_below_reserved'),
        );
        await repo.correctStock(
          itemId,
          newQuantityMilli: 6000,
          reason: 'Miscount',
        );
        var item = await repo.getItem(itemId);
        expect(item.stockQtyMilli, 6000);
        expect(item.stockValueCents, 6000);
        expect(item.allocatedMilli, 4000);
        expect(item.availableMilli, 2000);

        await repo.correctStock(itemId, newQuantityMilli: 8000);
        item = await repo.getItem(itemId);
        expect(item.stockValueCents, 8000);

        await repo.setLineAllocation(line.id, 0);
        await repo.closeOrder(orderId);
        await repo.correctStock(itemId, newQuantityMilli: 0);
        await repo.setItemArchived(itemId, true);
        item = await repo.getItem(itemId);
        expect(item.isArchived, isTrue);
        await expectLater(
          repo.addStock(
            itemId,
            quantityMilli: 1000,
            totalCostCents: 100,
            addedOn: DateTime(2026, 12, 21),
          ),
          throwsCode('item_archived'),
        );
        await repo.setItemArchived(itemId, false);
        expect((await repo.getItem(itemId)).isArchived, isFalse);

        final monthly = await repo.monthlyReport(DateTime(2026, 12));
        expect(monthly.salesCents, 0);
        expect(monthly.costCents, 0);
      },
    );

    test('archiving is blocked while stock or open orders exist', () async {
      final env = await createEnv();
      final repo = env.repo;
      final itemId = await addItem(env);
      await addStock(env, itemId, 1000, 500);
      await expectLater(
        repo.setItemArchived(itemId, true),
        throwsCode('item_has_stock'),
      );
      final orderId = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 1000, unitPriceCents: 1000),
        ],
      );
      // Use all the stock, leaving an open order line: archiving stays blocked.
      final line = (await repo.getOrderDetail(orderId)).lines.single;
      await repo.deliverLine(
        line.id,
        quantityMilli: 1000,
        fulfilledOn: DateTime(2026, 12, 21),
      );
      await expectLater(
        repo.setItemArchived(itemId, true),
        throwsCode('item_has_open_orders'),
      );
      await repo.closeOrder(orderId);
      await repo.setItemArchived(itemId, true);
      expect((await repo.getItem(itemId)).isArchived, isTrue);
      await repo.setItemArchived(itemId, false);
      expect((await repo.getItem(itemId)).isArchived, isFalse);
    });

    test('cannot disable decimals while fractional values exist', () async {
      final env = await createEnv();
      final repo = env.repo;
      final itemId = await addItem(env, allowsFraction: true, name: 'Custard');
      await addStock(env, itemId, 500, 200);
      await expectLater(
        repo.updateItem(
          itemId,
          const StockItemDraft(
            name: 'Custard',
            category: ItemCategory.other,
            unitLabel: 'litre',
            allowsFraction: false,
          ),
        ),
        throwsCode('fraction_required'),
      );
      await repo.correctStock(itemId, newQuantityMilli: 0);
      await repo.updateItem(
        itemId,
        const StockItemDraft(
          name: 'Custard',
          category: ItemCategory.other,
          unitLabel: 'tub',
          allowsFraction: false,
          defaultPriceCents: 300,
        ),
      );
      final item = await repo.getItem(itemId);
      expect(item.allowsFraction, isFalse);
      expect(item.unitLabel, 'tub');
      expect(item.defaultPriceCents, 300);
    });
  });

  group('reports, settings and presentation helpers', () {
    test('monthly reports count deliveries on their own dates', () async {
      final env = await createEnv();
      final repo = env.repo;
      final cookieId = await addItem(env, name: 'Cookies');
      final cakeId = await addItem(
        env,
        name: 'Lemon cake',
        category: ItemCategory.cake,
        unit: 'cake',
      );
      await addStock(
        env,
        cookieId,
        30000,
        3000,
      ); // €0.10 each: 30 units for €30
      await addStock(env, cakeId, 2000, 1000); // 2 cakes for €10

      final orderId = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 20000, unitPriceCents: 200),
          OrderLineDraft(itemId: 2, quantityMilli: 2000, unitPriceCents: 2000),
        ],
      );
      final lines = (await repo.getOrderDetail(orderId)).lines;
      await repo.deliverLine(
        lines[0].id,
        quantityMilli: 10000,
        fulfilledOn: DateTime(2026, 12, 31),
      );
      await repo.deliverLine(
        lines[0].id,
        quantityMilli: 10000,
        fulfilledOn: DateTime(2027, 1, 2),
      );
      await repo.deliverLine(
        lines[1].id,
        quantityMilli: 1000,
        fulfilledOn: DateTime(2027, 1, 2),
      );

      final dec = await repo.monthlyReport(DateTime(2026, 12));
      expect(dec.salesCents, 2000);
      expect(dec.costCents, 1000);
      expect(dec.profitCents, 1000);
      expect(dec.items.single.itemName, 'Cookies');
      expect(dec.marginPercent, 50);

      final jan = await repo.monthlyReport(DateTime(2027, 1));
      expect(jan.salesCents, 2000 + 2000); // 10 cookies @ €2 + 1 cake @ €20
      expect(jan.costCents, 1000 + 500);
      expect(jan.profitCents, 2500);
      expect(jan.items.length, 2);
      expect(jan.items.first.itemName, 'Cookies');

      final feb = await repo.monthlyReport(DateTime(2027, 2));
      expect(feb.salesCents, 0);
      expect(feb.costCents, 0);
      expect(feb.profitCents, 0);
      expect(feb.items, isEmpty);
      expect(feb.marginPercent, isNull);

      final all = await repo.allMonthlyReports();
      expect(all.map((r) => r.monthKey), ['2026-12', '2027-01']);

      // Order is still open; closing it does not change the report.
      await repo.closeOrder(orderId);
      final janAfterClose = await repo.monthlyReport(DateTime(2027, 1));
      expect(janAfterClose.salesCents, jan.salesCents);
      expect(janAfterClose.costCents, jan.costCents);
    });

    test('normalizes Instagram handles and URLs', () {
      expect(ShopRepository.normalizeInstagram(null), isNull);
      expect(ShopRepository.normalizeInstagram('  '), isNull);
      expect(ShopRepository.normalizeInstagram('@sweet.whisk'), 'sweet.whisk');
      expect(ShopRepository.normalizeInstagram('sweet_whisk'), 'sweet_whisk');
      expect(
        ShopRepository.normalizeInstagram(
          'https://www.instagram.com/sweet.whisk/?igsh=abc',
        ),
        'sweet.whisk',
      );
      expect(
        ShopRepository.normalizeInstagram('instagram.com/sweet.whisk'),
        'sweet.whisk',
      );
      expect(
        () => ShopRepository.normalizeInstagram('not a handle'),
        throwsCode('invalid_instagram'),
      );
    });

    test('settings persist and searches filter orders', () async {
      final env = await createEnv();
      final repo = env.repo;
      await repo.setSetting('language', 'pt_PT');
      expect(await repo.getSetting('language'), 'pt_PT');
      await repo.setSetting('language', 'en');
      expect(await repo.getSetting('language'), 'en');

      await addItem(env, name: 'Cookies');
      await addStock(env, 1, 20000, 20000);
      final id1 = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 2000, unitPriceCents: 1000),
        ],
        customer: 'Marta',
        dueDate: DateTime(2026, 12, 22),
      );
      final id2 = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 2000, unitPriceCents: 1000),
        ],
        customer: 'Rui',
        instagram: '@rui.cakes',
        dueDate: DateTime(2026, 12, 23),
      );
      final id3 = await createOrder(
        env,
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 2000, unitPriceCents: 1000),
        ],
        customer: 'Inês',
        dueDate: DateTime(2026, 12, 20),
      );

      var list = await repo.listOrderSummaries();
      expect(list.map((s) => s.order.id), [id3, id1, id2]); // by due date
      list = await repo.listOrderSummaries(search: 'rui');
      expect(list.map((s) => s.order.id), [id2]);
      list = await repo.listOrderSummaries(search: '#0001');
      expect(list.map((s) => s.order.id), [id1]);
      list = await repo.listOrderSummaries(search: 'marta instagram');
      expect(list, isEmpty);

      await repo.deliverLine(
        (await repo.getOrderDetail(id1)).lines.single.id,
        quantityMilli: 1000,
        fulfilledOn: DateTime(2026, 12, 21),
      );
      list = await repo.listOrderSummaries(filter: OrderFilter.partial);
      expect(list.map((s) => s.order.id), [id1]);
      expect(list.single.isPartiallyFulfilled, isTrue);
      list = await repo.listOrderSummaries(filter: OrderFilter.active);
      expect(list.length, 3);
      await repo.closeOrder(id1);
      list = await repo.listOrderSummaries(filter: OrderFilter.closed);
      expect(list.map((s) => s.order.id), [id1]);
      await repo.cancelOrder(id2);
      list = await repo.listOrderSummaries(filter: OrderFilter.cancelled);
      expect(list.map((s) => s.order.id), [id2]);
    });
  });

  group('plural unit labels and recent customers', () {
    test('items store explicit plural labels with singular fallback', () async {
      final env = await createEnv();
      final repo = env.repo;
      final cookieId = await addItem(
        env,
        name: 'Cookies',
        unit: 'cookie',
        unitPluralLabel: '  cookies  ',
      );
      final cakeId = await addItem(env, name: 'Cake', unit: 'cake');
      final item = await repo.getItem(cookieId);
      expect(item.unitLabel, 'cookie');
      expect(item.unitPluralLabel, 'cookies');
      expect((await repo.getItem(cakeId)).unitPluralLabel, 'cake');

      await repo.updateItem(
        cookieId,
        const StockItemDraft(
          name: 'Cookies',
          category: ItemCategory.cookie,
          unitLabel: 'cookie',
          allowsFraction: false,
        ),
      );
      expect((await repo.getItem(cookieId)).unitPluralLabel, 'cookie');
      await expectLater(
        repo.createItem(
          const StockItemDraft(
            name: 'Too long plural',
            category: ItemCategory.cookie,
            unitLabel: 'unit',
            unitPluralLabel: '1234567890123456789012345',
            allowsFraction: false,
          ),
        ),
        throwsCode('text_too_long'),
      );

      // Plural labels flow through stock needs, order lines, deliveries and
      // monthly reports.
      final id = await repo.createItem(
        const StockItemDraft(
          name: 'Plural cookie',
          category: ItemCategory.cookie,
          unitLabel: 'cookie',
          unitPluralLabel: 'cookies',
          allowsFraction: false,
          defaultPriceCents: 200,
        ),
      );
      await addStock(env, id, 10000, 1000);
      final orderId = await createOrder(
        env,
        lines: [
          OrderLineDraft(itemId: id, quantityMilli: 3000, unitPriceCents: 200),
        ],
      );
      final detail = await repo.getOrderDetail(orderId);
      expect(detail.lines.single.unitLabel, 'cookie');
      expect(detail.lines.single.unitPluralLabel, 'cookies');
      expect((await repo.listStockNeeds()).single.unitPluralLabel, 'cookies');
      await repo.setLineAllocation(detail.lines.single.id, 3000);
      await repo.deliverLine(
        detail.lines.single.id,
        quantityMilli: 2000,
        fulfilledOn: DateTime(2026, 12, 21),
      );
      final delivered = await repo.getOrderDetail(orderId);
      expect(delivered.lines.single.unitPluralLabel, 'cookies');
      expect(delivered.fulfillments.single.unitPluralLabel, 'cookies');
      final report = await repo.monthlyReport(DateTime(2026, 12));
      expect(report.items.single.unitPluralLabel, 'cookies');
      // The CSV keeps one singular Unit column.
      expect(
        CsvExporter.inventoryCsv(
          await repo.listItems(),
          const AppLocalizations('en').tr,
        ),
        contains('Plural cookie,Cookies,cookie,'),
      );
    });

    test('recent customers are deduplicated and newest first', () async {
      final env = await createEnv();
      final repo = env.repo;
      final itemId = await addItem(env);
      await addStock(env, itemId, 10000, 1000);
      OrderLineDraft line() => OrderLineDraft(
        itemId: itemId,
        quantityMilli: 1000,
        unitPriceCents: 1200,
      );

      var orderId = await repo.createOrder(
        OrderDraft(
          dueDate: DateTime(2026, 12, 22),
          customerName: 'Maria Silva',
          instagramHandle: 'maria.bakes',
          lines: [line()],
        ),
      );
      final firstOrder = orderId;
      env.clock.now = DateTime(2026, 12, 21, 11);
      orderId = await repo.createOrder(
        OrderDraft(
          dueDate: DateTime(2026, 12, 23),
          contactId: 'contact-1',
          contactName: 'Rui Costa',
          contactPhone: '+351 911 111 111',
          lines: [line()],
        ),
      );
      env.clock.now = DateTime(2026, 12, 21, 12);
      orderId = await repo.createOrder(
        OrderDraft(
          dueDate: DateTime(2026, 12, 24),
          customerName: 'Maria Updated',
          instagramHandle: 'maria.bakes',
          lines: [line()],
        ),
      );
      final latestMaria = orderId;
      env.clock.now = DateTime(2026, 12, 21, 13);
      // No customer details: skipped entirely.
      await repo.createOrder(
        OrderDraft(dueDate: DateTime(2026, 12, 25), lines: [line()]),
      );
      env.clock.now = DateTime(2026, 12, 21, 14);
      // Same linked contact deduplicates by contact id.
      await repo.createOrder(
        OrderDraft(
          dueDate: DateTime(2026, 12, 26),
          contactId: 'contact-1',
          contactName: 'Rui Costa',
          contactPhone: '+351 911 111 111',
          lines: [line()],
        ),
      );

      final customers = await repo.listRecentCustomers();
      expect(customers.length, 2);
      expect(customers[0].contactId, 'contact-1');
      expect(customers[0].contactName, 'Rui Costa');
      expect(customers[0].contactPhone, '+351 911 111 111');
      expect(customers[1].customerName, 'Maria Updated');
      expect(customers[1].instagramHandle, 'maria.bakes');
      expect(customers[1].lastOrderId, latestMaria);
      expect(customers[1].lastOrderId, isNot(firstOrder));
      expect(await repo.listRecentCustomers(limit: 1), hasLength(1));
    });

    test(
      'version 1 databases migrate plural labels from the singular',
      () async {
        sqfliteFfiInit();
        final dir = await Directory.systemTemp.createTemp('sweet_whisk_mig_');
        addTearDown(() => dir.delete(recursive: true));
        final path = p.join(dir.path, 'test.db');
        final oldDb = await databaseFactoryFfi.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 1,
            singleInstance: false,
            onCreate: (db, version) async {
              await db.execute('''
              CREATE TABLE items (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                category TEXT NOT NULL,
                unit_label TEXT NOT NULL,
                allows_fraction INTEGER NOT NULL DEFAULT 0,
                default_price_cents INTEGER,
                stock_qty_milli INTEGER NOT NULL DEFAULT 0,
                stock_value_cents INTEGER NOT NULL DEFAULT 0,
                archived_at TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
              )
            ''');
            },
          ),
        );
        await oldDb.insert('items', {
          'name': 'Old cookies',
          'category': 'cookie',
          'unit_label': 'dozen',
          'allows_fraction': 0,
          'created_at': '2026-12-01T10:00:00.000Z',
          'updated_at': '2026-12-01T10:00:00.000Z',
        });
        await oldDb.close();

        final migrated = await AppDatabase.open(
          path: path,
          factory: databaseFactoryFfi,
          singleInstance: false,
        );
        addTearDown(migrated.close);
        final rows = await migrated.query('items');
        expect(rows.single['unit_label'], 'dozen');
        expect(rows.single['unit_label_plural'], 'dozen');
        expect(await migrated.query('recipes'), isEmpty);
        expect(await migrated.query('recipe_ingredients'), isEmpty);
      },
    );
  });
}
