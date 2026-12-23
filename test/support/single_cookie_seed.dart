import 'package:sweet_whisk/data/models.dart';

import 'test_harness.dart';

/// Seeds a demo where every cookie is stocked and sold individually.
///
/// - Chocolate chip cookies: 48 cookies across two batches, weighted-average
///   cost; one partial order still has 12 reserved.
/// - Oat & raisin cookies and double chocolate cookies round out the inventory.
/// - Five orders cover closed, partially delivered and upcoming states so the
///   Reports, Orders and Order screens tell a complete story.
Future<void> seedSingleCookieDemo(
  TestHarness h, {
  required bool portuguese,
}) async {
  final repo = h.repo;
  void at(int month, int day, [int hour = 10, int minute = 0]) {
    h.clock.now = DateTime(2026, month, day, hour, minute);
  }

  String t(String en, String pt) => portuguese ? pt : en;

  at(12, 9, 9);
  final chocChipId = await repo.createItem(
    StockItemDraft(
      name: t('Chocolate chip cookies', 'Cookies de chocolate'),
      category: ItemCategory.cookie,
      unitLabel: t('cookie', 'unidade'),
      unitPluralLabel: t('cookies', 'unidades'),
      allowsFraction: false,
      defaultPriceCents: 150,
    ),
  );
  final oatId = await repo.createItem(
    StockItemDraft(
      name: t('Oat & raisin cookies', 'Cookies de aveia e passas'),
      category: ItemCategory.cookie,
      unitLabel: t('cookie', 'unidade'),
      unitPluralLabel: t('cookies', 'unidades'),
      allowsFraction: false,
      defaultPriceCents: 160,
    ),
  );
  final doubleChocId = await repo.createItem(
    StockItemDraft(
      name: t('Double chocolate cookies', 'Cookies de chocolate duplo'),
      category: ItemCategory.cookie,
      unitLabel: t('cookie', 'unidade'),
      unitPluralLabel: t('cookies', 'unidades'),
      allowsFraction: false,
      defaultPriceCents: 180,
    ),
  );

  // Cookies are added as individual units (quantity = number of cookies).
  await repo.addStock(
    chocChipId,
    quantityMilli: 24000,
    totalCostCents: 1800,
    addedOn: DateTime(2026, 12, 9),
    note: t(
      'First bake: 24 cookies for €18.00',
      'Primeira fornada: 24 cookies por 18,00 €',
    ),
  );
  await repo.addStock(
    oatId,
    quantityMilli: 20000,
    totalCostCents: 1600,
    addedOn: DateTime(2026, 12, 9),
    note: t('20 cookies for €16.00', '20 cookies por 16,00 €'),
  );
  await repo.addStock(
    doubleChocId,
    quantityMilli: 18000,
    totalCostCents: 1890,
    addedOn: DateTime(2026, 12, 9),
    note: t('18 cookies for €18.90', '18 cookies por 18,90 €'),
  );
  at(12, 17, 15);
  await repo.addStock(
    chocChipId,
    quantityMilli: 24000,
    totalCostCents: 2160,
    addedOn: DateTime(2026, 12, 17),
    note: t(
      'Second bake: 24 cookies for €21.60',
      'Segunda fornada: 24 cookies por 21,60 €',
    ),
  );
  at(12, 18, 9);
  await repo.addStock(
    doubleChocId,
    quantityMilli: 12000,
    totalCostCents: 1440,
    addedOn: DateTime(2026, 12, 18),
    note: t(
      'Second bake: 12 cookies for €14.40',
      'Segunda fornada: 12 cookies por 14,40 €',
    ),
  );

  // #0001 — closed, delivered 12 Dec. All quantities are individual cookies.
  at(12, 10, 9, 30);
  final order1 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 12),
      customerName: 'Maria Silva',
      instagramHandle: '@maria.bakes',
      notes: t(
        'Birthday order. Pickup on Saturday morning.',
        'Encomenda de aniversário. Recolha no sábado de manhã.',
      ),
      lines: [
        OrderLineDraft(
          itemId: chocChipId,
          quantityMilli: 12000,
          unitPriceCents: 150,
        ),
        OrderLineDraft(itemId: oatId, quantityMilli: 6000, unitPriceCents: 160),
      ],
    ),
  );
  var detail = await repo.getOrderDetail(order1);
  await repo.setLineAllocation(detail.lines[0].id, 12000);
  await repo.setLineAllocation(detail.lines[1].id, 6000);
  at(12, 12, 10, 15);
  await repo.deliverLine(
    detail.lines[0].id,
    quantityMilli: 12000,
    fulfilledOn: DateTime(2026, 12, 12),
  );
  await repo.deliverLine(
    detail.lines[1].id,
    quantityMilli: 6000,
    fulfilledOn: DateTime(2026, 12, 12),
  );
  await repo.closeOrder(order1);

  // #0002 — closed, delivered 18 Dec.
  at(12, 11, 11);
  final order2 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 18),
      customerName: 'Rui Costa',
      contactId: 'contact-rui',
      contactName: 'Rui Costa',
      contactPhone: '+351 912 345 678',
      lines: [
        OrderLineDraft(
          itemId: doubleChocId,
          quantityMilli: 6000,
          unitPriceCents: 180,
        ),
        OrderLineDraft(
          itemId: chocChipId,
          quantityMilli: 6000,
          unitPriceCents: 150,
        ),
      ],
    ),
  );
  detail = await repo.getOrderDetail(order2);
  await repo.setLineAllocation(detail.lines[0].id, 6000);
  await repo.setLineAllocation(detail.lines[1].id, 6000);
  at(12, 18, 17, 20);
  await repo.deliverLine(
    detail.lines[0].id,
    quantityMilli: 6000,
    fulfilledOn: DateTime(2026, 12, 18),
  );
  await repo.deliverLine(
    detail.lines[1].id,
    quantityMilli: 6000,
    fulfilledOn: DateTime(2026, 12, 18),
  );
  await repo.closeOrder(order2);

  // #0003 — open, partially delivered on 20 Dec, due today (21 Dec).
  at(12, 16, 14);
  final order3 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 21),
      customerName: 'Inês Martins',
      instagramHandle: '@ines.martins',
      notes: t(
        'Party order: 24 chocolate chip cookies and 12 double chocolate cookies.',
        'Encomenda para festa: 24 cookies de chocolate e 12 de chocolate duplo.',
      ),
      lines: [
        OrderLineDraft(
          itemId: chocChipId,
          quantityMilli: 24000,
          unitPriceCents: 150,
        ),
        OrderLineDraft(
          itemId: doubleChocId,
          quantityMilli: 12000,
          unitPriceCents: 180,
        ),
      ],
    ),
  );
  detail = await repo.getOrderDetail(order3);
  await repo.setLineAllocation(detail.lines[0].id, 24000);
  await repo.setLineAllocation(detail.lines[1].id, 12000);
  at(12, 20, 16, 20);
  await repo.deliverLine(
    detail.lines[0].id,
    quantityMilli: 12000,
    fulfilledOn: DateTime(2026, 12, 20),
  );
  await repo.deliverLine(
    detail.lines[1].id,
    quantityMilli: 12000,
    fulfilledOn: DateTime(2026, 12, 20),
  );

  // #0004 — upcoming open order with all cookies reserved, none delivered yet.
  at(12, 18, 9);
  final order4 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 24),
      customerName: 'Tiago Ferreira',
      instagramHandle: '@tiago.makes',
      lines: [
        OrderLineDraft(itemId: oatId, quantityMilli: 6000, unitPriceCents: 160),
        OrderLineDraft(
          itemId: doubleChocId,
          quantityMilli: 6000,
          unitPriceCents: 180,
        ),
      ],
    ),
  );
  detail = await repo.getOrderDetail(order4);
  await repo.setLineAllocation(detail.lines[0].id, 6000);
  await repo.setLineAllocation(detail.lines[1].id, 6000);

  at(12, 21, 10, 30);
  h.state.bump();
}
