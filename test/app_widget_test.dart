import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweet_whisk/data/models.dart';
import 'package:sweet_whisk/services/device_services.dart';
import 'package:sweet_whisk/ui/helpers.dart';

import 'support/test_harness.dart';

Future<void> _tapTab(WidgetTester tester, String label) async {
  final nav = find.byType(NavigationBar);
  await tester.tap(find.descendant(of: nav, matching: find.text(label)));
  await tester.pumpAndSettle();
}

Finder _inSheet(Finder matching) =>
    find.descendant(of: find.byType(AppSheet), matching: matching);

Finder _textFieldWithLabel(String label) =>
    find.widgetWithText(TextFormField, label);

String _fieldText(WidgetTester tester, String label) {
  final field = tester.widget<TextFormField>(_textFieldWithLabel(label).first);
  return field.controller?.text ?? '';
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.byType(BackButton).last);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(setUpTestEnvironment);

  testWidgets('onboarding creates the first item and switches language', (
    tester,
  ) async {
    final h = await createHarness();
    await pumpApp(tester, h);

    expect(find.text('Start with your stock'), findsOneWidget);
    expect(find.text('New order'), findsNothing);
    await tester.tap(find.text('Add stock items'));
    await tester.pumpAndSettle();
    expect(find.text('No stock items yet'), findsOneWidget);
    expect(find.text('New item'), findsNothing);

    await tester.tap(find.text('Add your first item'));
    await tester.pumpAndSettle();
    expect(find.text('New item'), findsWidgets);

    await tester.enterText(
      _textFieldWithLabel('Item name'),
      'Chocolate chip cookies',
    );
    await tester.enterText(_textFieldWithLabel('Unit'), 'dozen');
    await tester.enterText(
      _textFieldWithLabel('Default price (optional)'),
      '12,50',
    );
    await tester.tap(find.text('Cake'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New item'));
    await tester.pumpAndSettle();

    expect(find.text('Chocolate chip cookies'), findsOneWidget);
    expect(find.text('New item'), findsOneWidget); // FAB is back
    final items = await h.repo.listItems();
    expect(items, hasLength(1));
    expect(items.single.category, ItemCategory.cake);
    expect(items.single.unitLabel, 'dozen');
    expect(items.single.defaultPriceCents, 1250);
    expect(items.single.allowsFraction, isFalse);

    await _tapTab(tester, 'Settings');
    await _tapVisible(tester, find.text('Português (Portugal)'));
    expect(h.state.languageSetting, 'pt_PT');
    expect(await h.repo.getSetting('language'), 'pt_PT');
    expect(find.text('Definições'), findsWidgets);
    expect(find.text('Idioma'), findsOneWidget);
    final nav = find.byType(NavigationBar);
    expect(
      find.descendant(of: nav, matching: find.text('Encomendas')),
      findsOneWidget,
    );

    await _tapVisible(tester, find.text('English'));
    expect(h.state.languageSetting, 'en');
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Language'), findsOneWidget);
  });

  testWidgets('item stock can be added and corrected from the item screen', (
    tester,
  ) async {
    final h = await createHarness();
    final itemId = await h.repo.createItem(
      const StockItemDraft(
        name: 'Fudge brownies',
        category: ItemCategory.cookie,
        unitLabel: 'box',
        allowsFraction: false,
        defaultPriceCents: 1500,
      ),
    );
    await h.repo.addStock(
      itemId,
      quantityMilli: 4000,
      totalCostCents: 2000,
      addedOn: DateTime(2026, 12, 18),
    );
    h.state.bump();
    await pumpApp(tester, h);

    await _tapTab(tester, 'Inventory');
    expect(find.text('4'), findsWidgets);
    await tester.tap(find.text('Fudge brownies'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add stock'));
    await tester.pumpAndSettle();
    expect(_inSheet(find.text('Add stock')), findsWidgets);
    await tester.enterText(
      _inSheet(_textFieldWithLabel('Quantity added')),
      '2',
    );
    await tester.enterText(
      _inSheet(_textFieldWithLabel('Total cost')),
      '12,00',
    );
    await tester.enterText(
      _inSheet(_textFieldWithLabel('Note (optional)')),
      'Weekend batch',
    );
    await tester.tap(_inSheet(find.widgetWithText(FilledButton, 'Add stock')));
    await tester.pumpAndSettle();
    expect(find.text('Stock added.'), findsOneWidget);

    var item = await h.repo.getItem(itemId);
    expect(item.stockQtyMilli, 6000);
    expect(item.stockValueCents, 3200);
    expect(item.allocatedMilli, 0);

    await tester.tap(find.text('Correct stock'));
    await tester.pumpAndSettle();
    await tester.enterText(
      _inSheet(_textFieldWithLabel('Actual quantity')),
      '5',
    );
    await tester.enterText(
      _inSheet(_textFieldWithLabel('Reason (optional)')),
      'Count correction',
    );
    await tester.tap(
      _inSheet(find.widgetWithText(FilledButton, 'Correct stock')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Stock count corrected.'), findsOneWidget);

    item = await h.repo.getItem(itemId);
    expect(item.stockQtyMilli, 5000);
    expect(item.stockValueCents, 2667); // 32.00 * 5/6 rounded

    final movements = await h.repo.listItemMovements(itemId);
    expect(
      movements.map((m) => m.kind),
      unorderedEquals([
        ItemMovementKind.adjustment,
        ItemMovementKind.addition,
        ItemMovementKind.addition,
      ]),
    );
    expect(
      movements.firstWhere((m) => m.kind == ItemMovementKind.adjustment).note,
      'Count correction',
    );

    // The history is shown on the screen.
    await tester.ensureVisible(find.text('Stock history'));
    await tester.pumpAndSettle();
    expect(find.text('Stock corrected'), findsOneWidget);
    expect(find.text('Stock added'), findsWidgets);
  });

  testWidgets('stock cost can be entered per unit with a computed total', (
    tester,
  ) async {
    final h = await createHarness();
    final itemId = await h.repo.createItem(
      const StockItemDraft(
        name: 'Lemonade',
        category: ItemCategory.other,
        unitLabel: 'litre',
        unitPluralLabel: 'litres',
        allowsFraction: true,
      ),
    );
    await pumpApp(tester, h);
    await _tapTab(tester, 'Inventory');
    await tester.tap(find.text('Lemonade'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add stock'));
    await tester.pumpAndSettle();

    expect(_inSheet(find.text('Total cost')), findsOneWidget);
    await tester.tap(_inSheet(find.text('Per unit')));
    await tester.pumpAndSettle();
    expect(_inSheet(find.text('Cost per unit')), findsOneWidget);
    expect(_inSheet(find.text('Total cost')), findsNothing);

    await tester.tap(_inSheet(find.text('Total')));
    await tester.pumpAndSettle();
    expect(_inSheet(find.text('Total cost')), findsOneWidget);
    await tester.tap(_inSheet(find.text('Per unit')));
    await tester.pumpAndSettle();

    await tester.enterText(
      _inSheet(_textFieldWithLabel('Quantity added')),
      '1.5',
    );
    await tester.enterText(
      _inSheet(_textFieldWithLabel('Cost per unit')),
      '1.11',
    );
    await tester.pump();
    expect(_inSheet(find.text('Batch total: €1.67')), findsOneWidget);

    await tester.tap(_inSheet(find.widgetWithText(FilledButton, 'Add stock')));
    await tester.pumpAndSettle();
    expect(find.text('Stock added.'), findsOneWidget);

    final item = await h.repo.getItem(itemId);
    expect(item.stockQtyMilli, 1500);
    expect(item.stockValueCents, 167); // 1.5 × €1.11 rounded half up
  });

  testWidgets('per-unit cost rejects more than two decimals', (tester) async {
    final h = await createHarness();
    final itemId = await h.repo.createItem(
      const StockItemDraft(
        name: 'Fudge brownies',
        category: ItemCategory.cookie,
        unitLabel: 'box',
        allowsFraction: false,
        defaultPriceCents: 1500,
      ),
    );
    await pumpApp(tester, h);
    await _tapTab(tester, 'Inventory');
    await tester.tap(find.text('Fudge brownies'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add stock'));
    await tester.pumpAndSettle();

    await tester.tap(_inSheet(find.text('Per unit')));
    await tester.pumpAndSettle();
    await tester.enterText(
      _inSheet(_textFieldWithLabel('Quantity added')),
      '2',
    );
    await tester.enterText(
      _inSheet(_textFieldWithLabel('Cost per unit')),
      '1.234',
    );
    await tester.pump();
    expect(_inSheet(find.textContaining('Batch total:')), findsNothing);

    await tester.tap(_inSheet(find.widgetWithText(FilledButton, 'Add stock')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid price'), findsOneWidget);
    expect(find.text('Stock added.'), findsNothing);

    final item = await h.repo.getItem(itemId);
    expect(item.stockQtyMilli, 0);
    expect(item.stockValueCents, 0);
  });

  testWidgets('add stock stepper increments, floors and keeps typed entry', (
    tester,
  ) async {
    final h = await createHarness();
    final itemId = await h.repo.createItem(
      const StockItemDraft(
        name: 'Fudge brownies',
        category: ItemCategory.cookie,
        unitLabel: 'box',
        allowsFraction: false,
        defaultPriceCents: 1500,
      ),
    );
    await pumpApp(tester, h);
    await _tapTab(tester, 'Inventory');
    await tester.tap(find.text('Fudge brownies'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add stock'));
    await tester.pumpAndSettle();

    IconButton stepButton(IconData icon) => tester.widget<IconButton>(
      find.ancestor(
        of: _inSheet(find.byIcon(icon)),
        matching: find.byType(IconButton),
      ),
    );

    expect(_fieldText(tester, 'Quantity added'), '');
    expect(stepButton(Icons.remove_rounded).onPressed, isNull);

    await tester.tap(_inSheet(find.byIcon(Icons.add_rounded)));
    await tester.pump();
    expect(_fieldText(tester, 'Quantity added'), '1');
    expect(stepButton(Icons.remove_rounded).onPressed, isNull);

    await tester.tap(_inSheet(find.byIcon(Icons.add_rounded)));
    await tester.pump();
    expect(_fieldText(tester, 'Quantity added'), '2');
    expect(stepButton(Icons.remove_rounded).onPressed, isNotNull);

    await tester.tap(_inSheet(find.byIcon(Icons.remove_rounded)));
    await tester.pump();
    expect(_fieldText(tester, 'Quantity added'), '1');

    // Typing a larger batch still works and is saved as entered.
    await tester.enterText(
      _inSheet(_textFieldWithLabel('Quantity added')),
      '3',
    );
    await tester.enterText(
      _inSheet(_textFieldWithLabel('Total cost')),
      '12,00',
    );
    await tester.tap(_inSheet(find.widgetWithText(FilledButton, 'Add stock')));
    await tester.pumpAndSettle();

    final item = await h.repo.getItem(itemId);
    expect(item.stockQtyMilli, 3000);
    expect(item.stockValueCents, 1200);
  });

  testWidgets('fractional stepper uses tenths and the locale separator', (
    tester,
  ) async {
    final h = await createHarness(language: 'pt_PT');
    await h.repo.createItem(
      const StockItemDraft(
        name: 'Limonada',
        category: ItemCategory.other,
        unitLabel: 'litro',
        unitPluralLabel: 'litros',
        allowsFraction: true,
      ),
    );
    await pumpApp(tester, h);
    await _tapTab(tester, 'Inventário');
    await tester.tap(find.text('Limonada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adicionar stock'));
    await tester.pumpAndSettle();

    await tester.tap(_inSheet(find.byIcon(Icons.add_rounded)));
    await tester.pump();
    expect(_fieldText(tester, 'Quantidade adicionada'), '1');

    await tester.tap(_inSheet(find.byIcon(Icons.add_rounded)));
    await tester.pump();
    expect(_fieldText(tester, 'Quantidade adicionada'), '1,1');

    await tester.enterText(
      _inSheet(_textFieldWithLabel('Quantidade adicionada')),
      '0,1',
    );
    await tester.pump();
    final minus = tester.widget<IconButton>(
      find.ancestor(
        of: _inSheet(find.byIcon(Icons.remove_rounded)),
        matching: find.byType(IconButton),
      ),
    );
    expect(minus.onPressed, isNull);
  });

  testWidgets('correct stock stepper stops at reserved and previews change', (
    tester,
  ) async {
    final h = await createHarness();
    final itemId = await h.repo.createItem(
      const StockItemDraft(
        name: 'Fudge brownies',
        category: ItemCategory.cookie,
        unitLabel: 'box',
        unitPluralLabel: 'boxes',
        allowsFraction: false,
        defaultPriceCents: 1500,
      ),
    );
    await h.repo.addStock(
      itemId,
      quantityMilli: 4000,
      totalCostCents: 2000,
      addedOn: DateTime(2026, 12, 18),
    );
    final orderId = await h.repo.createOrder(
      OrderDraft(
        dueDate: DateTime(2026, 12, 24),
        customerName: 'Maria',
        lines: [
          OrderLineDraft(
            itemId: itemId,
            quantityMilli: 3000,
            unitPriceCents: 1500,
          ),
        ],
      ),
    );
    final order = await h.repo.getOrderDetail(orderId);
    await h.repo.setLineAllocation(order.lines.single.id, 2000);
    h.state.bump();
    await pumpApp(tester, h);
    await _tapTab(tester, 'Inventory');
    await tester.tap(find.text('Fudge brownies').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Correct stock'));
    await tester.pumpAndSettle();

    IconButton stepButton(IconData icon) => tester.widget<IconButton>(
      find.ancestor(
        of: _inSheet(find.byIcon(icon)),
        matching: find.byType(IconButton),
      ),
    );

    expect(_fieldText(tester, 'Actual quantity'), '4');
    expect(_inSheet(find.textContaining('Stock change:')), findsNothing);

    await tester.tap(_inSheet(find.byIcon(Icons.remove_rounded)));
    await tester.pump();
    expect(_fieldText(tester, 'Actual quantity'), '3');
    expect(
      _inSheet(find.text('Stock change: −1 box · −€5.00')),
      findsOneWidget,
    );

    await tester.tap(_inSheet(find.byIcon(Icons.remove_rounded)));
    await tester.pump();
    expect(_fieldText(tester, 'Actual quantity'), '2');
    expect(
      _inSheet(find.text('Stock change: −2 boxes · −€10.00')),
      findsOneWidget,
    );
    expect(stepButton(Icons.remove_rounded).onPressed, isNull);

    await tester.tap(_inSheet(find.byIcon(Icons.add_rounded)));
    await tester.pump();
    expect(_fieldText(tester, 'Actual quantity'), '3');
    expect(stepButton(Icons.remove_rounded).onPressed, isNotNull);
  });

  testWidgets('stock steppers fit a small phone with larger text', (
    tester,
  ) async {
    final h = await createHarness(seed: true);
    await pumpApp(tester, h, size: const Size(360, 780), textScale: 1.2);
    await _tapTab(tester, 'Inventory');
    await _tapVisible(tester, find.text('Chocolate chip cookies').last);

    await _tapVisible(tester, find.text('Add stock'));
    expect(tester.takeException(), isNull);
    await tester.tap(_inSheet(find.byIcon(Icons.close_rounded)));
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.text('Correct stock'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('bottom sheets hug their content and stay bottom-anchored', (
    tester,
  ) async {
    final h = await createHarness();
    final itemId = await h.repo.createItem(
      const StockItemDraft(
        name: 'Fudge brownies',
        category: ItemCategory.cookie,
        unitLabel: 'box',
        allowsFraction: false,
        defaultPriceCents: 1500,
      ),
    );
    await h.repo.addStock(
      itemId,
      quantityMilli: 4000,
      totalCostCents: 2000,
      addedOn: DateTime(2026, 12, 18),
    );
    h.state.bump();
    await pumpApp(tester, h);

    await _tapTab(tester, 'Inventory');
    await tester.tap(find.text('Fudge brownies'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add stock'));
    await tester.pumpAndSettle();

    final sheetRect = tester.getRect(find.byType(AppSheet));
    expect(sheetRect.bottom, closeTo(844, 0.5));
    expect(sheetRect.height, lessThan(700));
    final titleRect = tester.getRect(_inSheet(find.text('Add stock')).first);
    expect(titleRect.top - sheetRect.top, lessThan(60));
  });

  testWidgets('inventory overview splits items to cook, add or deliver', (
    tester,
  ) async {
    final h = await createHarness();
    final cookieId = await h.repo.createItem(
      const StockItemDraft(
        name: 'Chocolate chip cookies',
        category: ItemCategory.cookie,
        unitLabel: 'dozen',
        allowsFraction: false,
        defaultPriceCents: 1200,
      ),
    );
    final cakeId = await h.repo.createItem(
      const StockItemDraft(
        name: 'Vanilla cake',
        category: ItemCategory.cake,
        unitLabel: 'cake',
        allowsFraction: false,
        defaultPriceCents: 2800,
      ),
    );
    final brownieId = await h.repo.createItem(
      const StockItemDraft(
        name: 'Fudge brownies',
        category: ItemCategory.cookie,
        unitLabel: 'box',
        allowsFraction: false,
        defaultPriceCents: 1500,
      ),
    );
    final bakedOn = DateTime(2026, 12, 18);
    await h.repo.addStock(
      cookieId,
      quantityMilli: 3000,
      totalCostCents: 2400,
      addedOn: bakedOn,
    );
    await h.repo.addStock(
      cakeId,
      quantityMilli: 1000,
      totalCostCents: 1200,
      addedOn: bakedOn,
    );
    await h.repo.addStock(
      brownieId,
      quantityMilli: 2000,
      totalCostCents: 1000,
      addedOn: bakedOn,
    );
    await h.repo.createOrder(
      OrderDraft(
        dueDate: DateTime(2026, 12, 24),
        customerName: 'Maria Silva',
        lines: const [
          OrderLineDraft(itemId: 1, quantityMilli: 5000, unitPriceCents: 1200),
          OrderLineDraft(itemId: 2, quantityMilli: 3000, unitPriceCents: 2800),
          OrderLineDraft(itemId: 3, quantityMilli: 1000, unitPriceCents: 1500),
        ],
      ),
    );
    h.state.bump();
    await pumpApp(tester, h);

    await _tapTab(tester, 'Inventory');
    expect(find.text('Open order needs'), findsOneWidget);
    expect(find.text('3 items with open order needs'), findsOneWidget);
    expect(find.text('Needed 5 dozen · Reserved 0 dozen'), findsOneWidget);
    expect(find.text('Needed 3 cake · Reserved 0 cake'), findsOneWidget);
    expect(find.text('Needed 1 box · Reserved 0 box'), findsOneWidget);
    expect(find.text('Missing 2 dozen'), findsOneWidget);
    expect(find.text('To cook 3 dozen'), findsOneWidget);
    expect(find.text('Missing 2 cake'), findsOneWidget);
    expect(find.text('To cook 1 cake'), findsOneWidget);
    expect(find.text('To cook 1 box'), findsOneWidget);
    expect(find.text('Reserved 1 box'), findsNothing);
    // The brownies appear in both the overview and item list.
    expect(find.text('Fudge brownies'), findsNWidgets(2));

    // Closing animates only the card children; the header stays in place.
    await tester.tap(find.byTooltip('Close open order needs'));
    await tester.pumpAndSettle();
    expect(find.text('Open order needs'), findsOneWidget);
    expect(find.text('3 items with open order needs'), findsOneWidget);
    expect(find.text('Missing 2 dozen'), findsNothing);
    expect(find.text('Show open order needs'), findsNothing);
    await tester.tap(find.byTooltip('Show open order needs'));
    await tester.pumpAndSettle();
    expect(find.text('Open order needs'), findsOneWidget);
    expect(find.text('Missing 2 dozen'), findsOneWidget);

    // A row opens the item detail screen.
    await tester.tap(find.text('Needed 5 dozen · Reserved 0 dozen'));
    await tester.pumpAndSettle();
    expect(find.text('Stock value'), findsOneWidget);
    await _back(tester);
    expect(find.text('Open order needs'), findsOneWidget);

    // Adding stock clears the missing quantities.
    await h.repo.addStock(
      cookieId,
      quantityMilli: 2000,
      totalCostCents: 1600,
      addedOn: DateTime(2026, 12, 21),
    );
    await h.repo.addStock(
      cakeId,
      quantityMilli: 2000,
      totalCostCents: 2400,
      addedOn: DateTime(2026, 12, 21),
    );
    h.state.bump();
    await tester.pumpAndSettle();
    expect(find.text('To cook 5 dozen'), findsOneWidget);
    expect(find.text('To cook 3 cake'), findsOneWidget);
    expect(find.text('To cook 1 box'), findsOneWidget);
    expect(find.text('Reserved 5 dozen'), findsNothing);
    expect(find.textContaining('Missing '), findsNothing);

    // Reserving marks the cooked stock as reserved and awaiting delivery.
    final lines = (await h.repo.getOrderDetail(1)).lines;
    for (final line in lines) {
      await h.repo.setLineAllocation(line.id, line.qtyOrderedMilli);
    }
    h.state.bump();
    await tester.pumpAndSettle();
    expect(find.text('Reserved 5 dozen'), findsOneWidget);
    expect(find.text('Reserved 3 cake'), findsOneWidget);
    expect(find.text('Reserved 1 box'), findsOneWidget);
    expect(find.textContaining('To cook'), findsNothing);
    expect(find.textContaining('Missing '), findsNothing);

    // Delivering everything clears the overview.
    for (final line in lines) {
      await h.repo.deliverLine(
        line.id,
        quantityMilli: line.qtyOrderedMilli,
        fulfilledOn: DateTime(2026, 12, 21),
      );
    }
    h.state.bump();
    await tester.pumpAndSettle();
    expect(
      find.text('Nothing left to cook, add or deliver for open orders.'),
      findsOneWidget,
    );
    expect(find.textContaining('Reserved '), findsNothing);
    expect(find.textContaining('To cook'), findsNothing);
    expect(find.textContaining('Missing '), findsNothing);
    expect(find.text('Fudge brownies'), findsOneWidget);
  });

  testWidgets(
    'creating, reserving, delivering and closing an order updates reports',
    (tester) async {
      final h = await createHarness();
      final itemId = await h.repo.createItem(
        const StockItemDraft(
          name: 'Chocolate chip cookies',
          category: ItemCategory.cookie,
          unitLabel: 'dozen',
          allowsFraction: false,
          defaultPriceCents: 1200,
        ),
      );
      await h.repo.addStock(
        itemId,
        quantityMilli: 10000,
        totalCostCents: 8000, // €8 per dozen
        addedOn: DateTime(2026, 12, 18),
      );
      h.device.nextContact = const PickedContact(
        id: 'contact-1',
        name: 'Maria Silva',
        phone: '+351 912 345 678',
      );
      h.state.bump();
      await pumpApp(tester, h);

      expect(find.text('No orders yet'), findsOneWidget);
      await tester.tap(find.text('Create your first order'));
      await tester.pumpAndSettle();
      expect(find.text('New order'), findsOneWidget);

      await tester.tap(find.text('Add item'));
      await tester.pumpAndSettle();
      await tester.tap(_inSheet(find.text('Chocolate chip cookies')));
      await tester.pumpAndSettle();

      await tester.enterText(_textFieldWithLabel('Quantity'), '2');
      await tester.pumpAndSettle();
      expect(find.text('€24.00'), findsOneWidget);

      // Link a phone contact; the customer name is prefilled when empty.
      await tester.tap(find.text('Link phone contact'));
      await tester.pumpAndSettle();
      expect(h.device.pickContactCalls, 1);
      expect(find.text('Maria Silva'), findsWidgets);
      expect(find.text('+351 912 345 678'), findsOneWidget);

      await tester.enterText(_textFieldWithLabel('Instagram'), '@maria.bakes');
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Create order'));
      await tester.pumpAndSettle();

      // Order detail screen
      expect(find.text('#0001'), findsOneWidget);
      expect(find.text('Maria Silva'), findsWidgets);
      expect(find.text('+351 912 345 678'), findsOneWidget);
      expect(find.text('@maria.bakes'), findsOneWidget);
      expect(find.text('Reserve'), findsOneWidget);
      expect(find.text('Deliver'), findsOneWidget);

      // External links are passed to the device layer.
      await tester.tap(find.text('@maria.bakes'));
      await tester.pumpAndSettle();
      expect(h.device.openedUrls, ['https://www.instagram.com/maria.bakes/']);
      await tester.tap(find.text('+351 912 345 678'));
      await tester.pumpAndSettle();
      expect(h.device.calledPhones, ['+351 912 345 678']);

      var detail = await h.repo.getOrderDetail(1);
      expect(detail.order.contactName, 'Maria Silva');
      expect(detail.order.contactPhone, '+351 912 345 678');
      expect(detail.order.instagramHandle, 'maria.bakes');
      expect(detail.lines.single.qtyOrderedMilli, 2000);
      expect(detail.lines.single.unitPriceCents, 1200);

      // Reserve maximum and save.
      await tester.tap(find.text('Reserve'));
      await tester.pumpAndSettle();
      await tester.tap(_inSheet(find.text('Reserve maximum')));
      await tester.pumpAndSettle();
      await tester.tap(_inSheet(find.text('Save reservation')));
      await tester.pumpAndSettle();
      expect(find.text('Reservation updated.'), findsOneWidget);
      detail = await h.repo.getOrderDetail(1);
      expect(detail.lines.single.qtyAllocatedMilli, 2000);
      expect(detail.order.status, OrderStatus.open);

      // Deliver the full line.
      await tester.tap(find.text('Deliver'));
      await tester.pumpAndSettle();
      await tester.tap(
        _inSheet(find.widgetWithText(FilledButton, 'Record delivery')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('All items delivered. Close the order when you’re ready.'),
        findsOneWidget,
      );
      detail = await h.repo.getOrderDetail(1);
      expect(detail.isFullyFulfilled, isTrue);
      expect(detail.deliveredSalesCents, 2400);
      expect(detail.deliveredCostCents, 1600);
      expect(detail.deliveredProfitCents, 800);
      expect((await h.repo.getItem(itemId)).stockQtyMilli, 8000);

      // Close the order through the confirmation dialog.
      await _tapVisible(tester, find.text('Close order'));
      expect(find.text('Close this order?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Close order'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Order closed.'), findsOneWidget);
      expect(find.text('Close order'), findsNothing);
      expect(find.textContaining('Closed on'), findsOneWidget);
      detail = await h.repo.getOrderDetail(1);
      expect(detail.order.status, OrderStatus.closed);
      expect(detail.order.closedAt, isNotNull);

      // Closed order is read-only.
      await _back(tester);
      expect(find.text('#0001'), findsOneWidget);
      expect(find.text('Closed'), findsWidgets); // filter chip + card badge

      // Reports count the delivery in December 2026.
      await _tapTab(tester, 'Reports');
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('€24.00'), findsWidgets);
      expect(find.text('€16.00'), findsWidgets);
      expect(find.text('€8.00'), findsWidgets);
      expect(find.text('33.3%'), findsOneWidget);
      expect(find.text('Chocolate chip cookies'), findsOneWidget);

      // Calendar shows the order on 21 December.
      await _tapTab(tester, 'Calendar');
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('#0001'), findsOneWidget);
      expect(
        find.textContaining('Orders on Monday, 21 December 2026'),
        findsOneWidget,
      );
    },
  );

  testWidgets('seeded partial order supports undo last delivery', (
    tester,
  ) async {
    final h = await createHarness(seed: true);
    await pumpApp(tester, h);

    await tester.ensureVisible(find.text('#0003'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#0003'));
    await tester.pumpAndSettle();

    var detail = await h.repo.getOrderDetail(3);
    expect(detail.fulfillments, hasLength(2));
    expect(detail.lines[1].qtyFulfilledMilli, 1000);

    await _tapVisible(tester, find.text('Undo last delivery'));
    expect(find.text('Undo the last delivery?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Undo delivery'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Last delivery undone.'), findsOneWidget);

    detail = await h.repo.getOrderDetail(3);
    expect(detail.fulfillments, hasLength(1));
    expect(detail.lines[1].qtyFulfilledMilli, 0);
    // The reservation consumed by the delivery is not re-created on undo.
    expect(detail.lines[1].qtyAllocatedMilli, 0);
    expect(detail.order.status, OrderStatus.open);
    expect((await h.repo.getItem(3)).stockQtyMilli, 2000);
  });

  testWidgets('seeded screens fit a small phone with larger text', (
    tester,
  ) async {
    final h = await createHarness(seed: true);
    await pumpApp(tester, h, size: const Size(360, 780), textScale: 1.2);

    for (final label in [
      'Calendar',
      'Inventory',
      'Reports',
      'Settings',
      'Orders',
    ]) {
      await _tapTab(tester, label);
      expect(tester.takeException(), isNull, reason: 'tab $label');
    }

    await tester.ensureVisible(find.text('#0005'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#0005'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _back(tester);

    await tester.ensureVisible(find.text('#0003'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#0003'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings backs up, exports CSV and restores with confirmation', (
    tester,
  ) async {
    final h = await createHarness(seed: true);
    final backup = await h.repo.exportBackupJson();
    await pumpApp(tester, h);
    await _tapTab(tester, 'Settings');

    // Create backup.
    await _tapVisible(tester, find.text('Create backup'));
    expect(h.device.sharedFiles, hasLength(1));
    final sharedBackup = h.device.sharedFiles.single;
    expect(sharedBackup.fileName, 'sweet-whisk-backup-2026-12-21.json');
    expect(sharedBackup.mimeType, 'application/json');
    final exported = jsonDecode(sharedBackup.content) as Map<String, dynamic>;
    expect(exported['format'], 'sweet-whisk-backup');
    expect(exported['schemaVersion'], 2);
    expect((exported['data'] as Map<String, dynamic>)['items'], hasLength(6));
    expect(find.text('Backup ready. Choose where to save it.'), findsOneWidget);
    expect(await h.repo.getSetting('last_backup_at'), isNotNull);
    expect(find.textContaining('Last backup:'), findsOneWidget);

    // CSV exports.
    await _tapVisible(tester, find.textContaining('One row per order line'));
    expect(h.device.sharedFiles.last.mimeType, 'text/csv');
    expect(
      h.device.sharedFiles.last.fileName,
      'sweet-whisk-orders-2026-12-21.csv',
    );
    expect(
      h.device.sharedFiles.last.content.startsWith('\uFEFFOrder,'),
      isTrue,
    );
    expect(h.device.sharedFiles.last.content, contains('#0003'));
    expect(find.text('CSV ready. Choose where to save it.'), findsOneWidget);

    await _tapVisible(
      tester,
      find.textContaining('Stock on hand, reserved and available'),
    );
    expect(
      h.device.sharedFiles.last.fileName,
      'sweet-whisk-inventory-2026-12-21.csv',
    );
    expect(
      h.device.sharedFiles.last.content,
      contains(
        'Chocolate chip cookies,Cookies,dozen,9,2,7,8.7689,78.92,12.00,No',
      ),
    );

    await _tapVisible(
      tester,
      find.textContaining('Sales, cost of goods and gross profit'),
    );
    expect(
      h.device.sharedFiles.last.fileName,
      'sweet-whisk-monthly-2026-12-21.csv',
    );
    expect(
      h.device.sharedFiles.last.content,
      contains('2026-12,202.00,112.08,89.92,44.5'),
    );

    // An invalid file is rejected before any data changes.
    h.device.nextDocument = PickedDocument(
      name: 'broken.json',
      bytes: utf8.encode('definitely not a backup'),
    );
    await _tapVisible(tester, find.text('Restore backup'));
    expect(h.device.pickFileCalls, 1);
    expect(
      find.text('That file is not a valid Sweet Whisk backup.'),
      findsWidgets,
    );
    expect(find.text('Restore this backup?'), findsNothing);
    expect(await h.repo.listItems(), hasLength(6));

    // Modify data, then restore the earlier backup through the preview dialog.
    await h.repo.createItem(
      const StockItemDraft(
        name: 'Temporary item',
        category: ItemCategory.other,
        unitLabel: 'unit',
        allowsFraction: false,
      ),
    );
    h.state.bump();
    await tester.pumpAndSettle();
    expect(await h.repo.listItems(), hasLength(7));

    h.device.nextDocument = PickedDocument(
      name: 'backup.json',
      bytes: utf8.encode(backup),
    );
    await _tapVisible(tester, find.text('Restore backup'));
    expect(find.text('Restore this backup?'), findsOneWidget);
    expect(find.textContaining('6 items'), findsOneWidget);
    expect(find.textContaining('6 orders'), findsOneWidget);
    expect(find.textContaining('8 deliveries'), findsOneWidget);
    expect(find.textContaining('Temporary item'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Replace data'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Backup restored.'), findsOneWidget);
    final restoredItems = await h.repo.listItems(includeArchived: true);
    expect(restoredItems, hasLength(6));
    expect(restoredItems.any((i) => i.name == 'Temporary item'), isFalse);
    expect((await h.repo.getOrderDetail(3)).lines, hasLength(3));
    expect(h.state.languageSetting, 'en');
  });
}
