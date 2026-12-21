import 'package:sweet_whisk/data/models.dart';

import 'test_harness.dart';

/// Seeds a realistic small bakery dataset used by widget tests and visual
/// reviews. Dates revolve around the harness clock (21 Dec 2026).
Future<void> seedDemo(TestHarness h) async {
  final repo = h.repo;
  void at(int month, int day, [int hour = 10, int minute = 0]) {
    h.clock.now = DateTime(2026, month, day, hour, minute);
  }

  at(12, 9, 9);
  final cookieId = await repo.createItem(
    const StockItemDraft(
      name: 'Chocolate chip cookies',
      category: ItemCategory.cookie,
      unitLabel: 'dozen',
      allowsFraction: false,
      defaultPriceCents: 1200,
    ),
  );
  final brownieId = await repo.createItem(
    const StockItemDraft(
      name: 'Fudge brownies',
      category: ItemCategory.cookie,
      unitLabel: 'box',
      allowsFraction: false,
      defaultPriceCents: 1500,
    ),
  );
  final vanillaCakeId = await repo.createItem(
    const StockItemDraft(
      name: 'Vanilla cake',
      category: ItemCategory.cake,
      unitLabel: 'cake',
      allowsFraction: false,
      defaultPriceCents: 2800,
    ),
  );
  final lemonCakeId = await repo.createItem(
    const StockItemDraft(
      name: 'Lemon cake',
      category: ItemCategory.cake,
      unitLabel: 'cake',
      allowsFraction: false,
      defaultPriceCents: 2500,
    ),
  );
  final vanillaBatterId = await repo.createItem(
    const StockItemDraft(
      name: 'Vanilla batter',
      category: ItemCategory.batter,
      unitLabel: 'litre',
      allowsFraction: true,
    ),
  );
  final redVelvetId = await repo.createItem(
    const StockItemDraft(
      name: 'Red velvet batter',
      category: ItemCategory.batter,
      unitLabel: 'litre',
      allowsFraction: true,
    ),
  );

  // Opening stock (weighted-average pools).
  await repo.addStock(
    cookieId,
    quantityMilli: 8000,
    totalCostCents: 6400,
    addedOn: DateTime(2026, 12, 9),
    note: 'First bake of the week',
  );
  await repo.addStock(
    brownieId,
    quantityMilli: 6000,
    totalCostCents: 3600,
    addedOn: DateTime(2026, 12, 9),
  );
  await repo.addStock(
    vanillaCakeId,
    quantityMilli: 4000,
    totalCostCents: 6000,
    addedOn: DateTime(2026, 12, 9),
  );
  await repo.addStock(
    lemonCakeId,
    quantityMilli: 3000,
    totalCostCents: 4200,
    addedOn: DateTime(2026, 12, 9),
  );
  await repo.addStock(
    vanillaBatterId,
    quantityMilli: 10000,
    totalCostCents: 3500,
    addedOn: DateTime(2026, 12, 9),
  );
  await repo.addStock(
    redVelvetId,
    quantityMilli: 6000,
    totalCostCents: 2400,
    addedOn: DateTime(2026, 12, 9),
  );
  await repo.addStock(
    cookieId,
    quantityMilli: 5000,
    totalCostCents: 5000,
    addedOn: DateTime(2026, 12, 18),
    note: 'Extra butter and chocolate',
  );

  // #0001 — closed, fully delivered on 12 Dec.
  at(12, 10, 9, 30);
  final order1 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 12),
      customerName: 'Maria Silva',
      instagramHandle: '@maria.bakes',
      notes: 'Pickup at 4 pm. Leave at the shop door if closed.',
      lines: const [
        OrderLineDraft(itemId: 1, quantityMilli: 2000, unitPriceCents: 1200),
        OrderLineDraft(itemId: 2, quantityMilli: 2000, unitPriceCents: 1500),
      ],
    ),
  );
  var d = await repo.getOrderDetail(order1);
  await repo.setLineAllocation(d.lines[0].id, 2000);
  await repo.setLineAllocation(d.lines[1].id, 2000);
  at(12, 12, 15, 45);
  await repo.deliverLine(
    d.lines[0].id,
    quantityMilli: 2000,
    fulfilledOn: DateTime(2026, 12, 12),
  );
  await repo.deliverLine(
    d.lines[1].id,
    quantityMilli: 2000,
    fulfilledOn: DateTime(2026, 12, 12),
  );
  await repo.closeOrder(order1);

  // #0002 — closed, fully delivered on 18 Dec.
  at(12, 11, 11);
  final order2 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 18),
      customerName: 'Rui Costa',
      contactId: 'contact-rui',
      contactName: 'Rui Costa',
      contactPhone: '+351 912 345 678',
      lines: const [
        OrderLineDraft(itemId: 4, quantityMilli: 1000, unitPriceCents: 2500),
        OrderLineDraft(itemId: 3, quantityMilli: 1000, unitPriceCents: 2800),
      ],
    ),
  );
  d = await repo.getOrderDetail(order2);
  await repo.setLineAllocation(d.lines[0].id, 1000);
  await repo.setLineAllocation(d.lines[1].id, 1000);
  at(12, 18, 17, 10);
  await repo.deliverLine(
    d.lines[0].id,
    quantityMilli: 1000,
    fulfilledOn: DateTime(2026, 12, 18),
  );
  await repo.deliverLine(
    d.lines[1].id,
    quantityMilli: 1000,
    fulfilledOn: DateTime(2026, 12, 18),
  );
  await repo.closeOrder(order2);

  // #0003 — open, partially delivered.
  at(12, 16, 14);
  final order3 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 22),
      customerName: 'Inês Martins',
      instagramHandle: 'ines.martins',
      notes: 'Birthday order — candles packed separately.',
      lines: const [
        OrderLineDraft(itemId: 1, quantityMilli: 4000, unitPriceCents: 1200),
        OrderLineDraft(itemId: 3, quantityMilli: 1000, unitPriceCents: 2800),
        OrderLineDraft(itemId: 5, quantityMilli: 1500, unitPriceCents: 800),
      ],
    ),
  );
  d = await repo.getOrderDetail(order3);
  await repo.setLineAllocation(d.lines[0].id, 4000);
  await repo.setLineAllocation(d.lines[1].id, 1000);
  await repo.setLineAllocation(d.lines[2].id, 500);
  at(12, 20, 16, 20);
  await repo.deliverLine(
    d.lines[0].id,
    quantityMilli: 2000,
    fulfilledOn: DateTime(2026, 12, 20),
  );
  await repo.deliverLine(
    d.lines[1].id,
    quantityMilli: 1000,
    fulfilledOn: DateTime(2026, 12, 20),
  );

  // #0004 — open, all items delivered on 21 Dec, awaiting close.
  at(12, 18, 9);
  final order4 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 21),
      customerName: 'João Pereira',
      lines: const [
        OrderLineDraft(itemId: 3, quantityMilli: 1000, unitPriceCents: 2800),
        OrderLineDraft(itemId: 2, quantityMilli: 1000, unitPriceCents: 1500),
      ],
    ),
  );
  d = await repo.getOrderDetail(order4);
  await repo.setLineAllocation(d.lines[0].id, 1000);
  await repo.setLineAllocation(d.lines[1].id, 1000);
  at(12, 21, 9, 40);
  await repo.deliverLine(
    d.lines[0].id,
    quantityMilli: 1000,
    fulfilledOn: DateTime(2026, 12, 21),
  );
  await repo.deliverLine(
    d.lines[1].id,
    quantityMilli: 1000,
    fulfilledOn: DateTime(2026, 12, 21),
  );

  // #0005 — overdue open order, stock reserved, nothing delivered yet.
  at(12, 17, 15);
  final order5 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 19),
      customerName: 'Tiago Ferreira',
      instagramHandle: 'tiago.makes',
      notes: 'Waiting for the customer to confirm pickup time.',
      lines: const [
        OrderLineDraft(itemId: 4, quantityMilli: 2000, unitPriceCents: 2500),
        OrderLineDraft(itemId: 6, quantityMilli: 1500, unitPriceCents: 700),
      ],
    ),
  );
  d = await repo.getOrderDetail(order5);
  await repo.setLineAllocation(d.lines[0].id, 2000);
  await repo.setLineAllocation(d.lines[1].id, 1500);

  // #0006 — cancelled before delivery.
  at(12, 18, 12);
  final order6 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 29),
      customerName: 'Beatriz Lima',
      lines: const [
        OrderLineDraft(itemId: 5, quantityMilli: 1000, unitPriceCents: 800),
      ],
    ),
  );
  d = await repo.getOrderDetail(order6);
  await repo.setLineAllocation(d.lines[0].id, 1000);
  at(12, 19, 10);
  await repo.cancelOrder(order6);

  // Back to the "current" moment: Monday 21 December 2026, 10:30.
  at(12, 21, 10, 30);
  h.state.bump();
}
