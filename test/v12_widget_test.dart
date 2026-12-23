import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweet_whisk/core/app_settings.dart';
import 'package:sweet_whisk/core/ui_format.dart';
import 'package:sweet_whisk/data/models.dart';
import 'package:sweet_whisk/reminders/order_reminder_service.dart';

import 'support/test_harness.dart';

Future<void> _tapTab(WidgetTester tester, String label) async {
  final nav = find.byType(NavigationBar);
  await tester.tap(find.descendant(of: nav, matching: find.text(label)));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _textFieldWithLabel(String label) =>
    find.widgetWithText(TextFormField, label);

String _fieldText(WidgetTester tester, String label) {
  final field = tester.widget<TextFormField>(_textFieldWithLabel(label).first);
  return field.controller?.text ?? '';
}

List<String> _fieldTexts(WidgetTester tester, String label) => tester
    .widgetList<TextFormField>(_textFieldWithLabel(label))
    .map((field) => field.controller?.text ?? '')
    .toList();

String _notesFieldText(WidgetTester tester) {
  final fields = tester.widgetList<TextField>(find.byType(TextField));
  for (final field in fields) {
    if (field.decoration?.hintText == 'Allergies, pickup details, message…') {
      return field.controller?.text ?? '';
    }
  }
  fail('notes field not found');
}

Future<int> _addItem(
  TestHarness h, {
  required String name,
  required String unit,
  String? plural,
  bool allowsFraction = false,
  int? defaultPriceCents,
}) => h.repo.createItem(
  StockItemDraft(
    name: name,
    category: ItemCategory.cookie,
    unitLabel: unit,
    unitPluralLabel: plural,
    allowsFraction: allowsFraction,
    defaultPriceCents: defaultPriceCents,
  ),
);

void main() {
  setUpAll(setUpTestEnvironment);

  testWidgets(
    'repeat order copies customer and active lines without notes or reservations',
    (tester) async {
      final h = await createHarness();
      final cookieId = await _addItem(
        h,
        name: 'Chocolate chip cookies',
        unit: 'cookie',
        plural: 'cookies',
        defaultPriceCents: 200,
      );
      final cakeId = await _addItem(
        h,
        name: 'Vanilla cake',
        unit: 'cake',
        plural: 'cakes',
        defaultPriceCents: 500,
      );
      final archivedId = await _addItem(
        h,
        name: 'Box of treats',
        unit: 'box',
        plural: 'boxes',
        defaultPriceCents: 900,
      );
      await h.repo.addStock(
        cookieId,
        quantityMilli: 10000,
        totalCostCents: 5000,
        addedOn: DateTime(2026, 12, 1),
      );
      await h.repo.addStock(
        cakeId,
        quantityMilli: 5000,
        totalCostCents: 2000,
        addedOn: DateTime(2026, 12, 1),
      );
      await h.repo.addStock(
        archivedId,
        quantityMilli: 1000,
        totalCostCents: 500,
        addedOn: DateTime(2026, 12, 1),
      );

      final oldId = await h.repo.createOrder(
        OrderDraft(
          dueDate: DateTime(2026, 12, 10),
          customerName: 'Ana Silva',
          instagramHandle: 'ana.bakes',
          contactId: 'contact-ana',
          contactName: 'Ana Silva',
          contactPhone: '+351 900 000 000',
          notes: 'Old note',
          lines: [
            OrderLineDraft(
              itemId: cookieId,
              quantityMilli: 3000,
              unitPriceCents: 150,
            ),
            OrderLineDraft(
              itemId: cakeId,
              quantityMilli: 2000,
              unitPriceCents: 500,
            ),
            OrderLineDraft(
              itemId: archivedId,
              quantityMilli: 1000,
              unitPriceCents: 900,
            ),
          ],
        ),
      );
      final oldDetail = await h.repo.getOrderDetail(oldId);
      for (final line in oldDetail.lines) {
        await h.repo.deliverLine(
          line.id,
          quantityMilli: line.qtyOrderedMilli,
          fulfilledOn: DateTime(2026, 12, 10),
        );
      }
      await h.repo.closeOrder(oldId);
      await h.repo.setItemArchived(archivedId, true);
      h.state.bump();

      await pumpApp(tester, h);
      await tester.tap(find.text('#0001'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_horiz_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Repeat order'));
      await tester.pumpAndSettle();

      expect(find.text('Repeat order'), findsOneWidget);
      expect(_fieldText(tester, 'Customer name'), 'Ana Silva');
      expect(_fieldText(tester, 'Instagram'), '@ana.bakes');
      expect(find.text('+351 900 000 000'), findsOneWidget);
      expect(_notesFieldText(tester), isEmpty);
      expect(
        find.text(formatLongDate(DateTime(2026, 12, 28), 'en_GB')),
        findsOneWidget,
      );
      expect(
        find.text('1 archived item from the original order was left out.'),
        findsOneWidget,
      );
      expect(find.text('Box of treats'), findsNothing);
      expect(_fieldTexts(tester, 'Quantity'), ['3', '2']);
      expect(_fieldTexts(tester, 'Unit price'), ['1.50', '5.00']);
      expect(find.text('Current default price: €2.00'), findsOneWidget);
      expect(find.text('Current default price: €5.00'), findsNothing);

      await tester.tap(find.widgetWithText(FilledButton, 'Create order'));
      await tester.pumpAndSettle();

      final summaries = await h.repo.listOrderSummaries();
      expect(summaries, hasLength(2));
      final created = summaries.firstWhere(
        (summary) => summary.order.id != oldId,
      );
      expect(created.order.id, 2);
      expect(created.order.status, OrderStatus.open);
      expect(created.order.customerName, 'Ana Silva');
      expect(created.order.instagramHandle, 'ana.bakes');
      expect(created.order.contactId, 'contact-ana');
      expect(created.order.contactName, 'Ana Silva');
      expect(created.order.contactPhone, '+351 900 000 000');
      expect(created.order.dueDate, DateTime(2026, 12, 28));
      expect((created.order.notes ?? '').trim(), isEmpty);
      expect(created.lines, hasLength(2));
      expect(created.lines[0].itemId, cookieId);
      expect(created.lines[0].qtyOrderedMilli, 3000);
      expect(created.lines[0].unitPriceCents, 150);
      expect(created.lines[0].unitLabel, 'cookie');
      expect(created.lines[0].unitPluralLabel, 'cookies');
      expect(created.lines[0].qtyAllocatedMilli, 0);
      expect(created.lines[0].qtyFulfilledMilli, 0);
      expect(created.lines[1].itemId, cakeId);
      expect(created.lines[1].qtyOrderedMilli, 2000);
      expect(created.lines[1].unitPriceCents, 500);
      expect(created.lines[1].qtyAllocatedMilli, 0);

      final oldAfter = await h.repo.getOrderDetail(oldId);
      expect(oldAfter.order.status, OrderStatus.closed);
      expect(oldAfter.order.notes, 'Old note');
      expect(oldAfter.lines, hasLength(3));
      expect(oldAfter.lines[0].unitPriceCents, 150);
    },
  );

  testWidgets('previous customer picker fills only customer fields', (
    tester,
  ) async {
    final h = await createHarness();
    final itemId = await _addItem(
      h,
      name: 'Cookies',
      unit: 'cookie',
      plural: 'cookies',
    );
    await h.repo.addStock(
      itemId,
      quantityMilli: 5000,
      totalCostCents: 1000,
      addedOn: DateTime(2026, 12, 1),
    );
    h.clock.now = DateTime(2026, 12, 18, 9);
    await h.repo.createOrder(
      OrderDraft(
        dueDate: DateTime(2026, 12, 22),
        customerName: 'Rui Costa',
        contactId: 'contact-rui',
        contactName: 'Rui Costa',
        contactPhone: '+351 911 111 111',
        lines: [
          OrderLineDraft(
            itemId: itemId,
            quantityMilli: 1000,
            unitPriceCents: 100,
          ),
        ],
      ),
    );
    h.clock.now = DateTime(2026, 12, 20, 9);
    await h.repo.createOrder(
      OrderDraft(
        dueDate: DateTime(2026, 12, 23),
        customerName: 'Maria Silva',
        instagramHandle: 'maria.bakes',
        lines: [
          OrderLineDraft(
            itemId: itemId,
            quantityMilli: 1000,
            unitPriceCents: 100,
          ),
        ],
      ),
    );
    h.clock.now = DateTime(2026, 12, 21, 10, 30);
    h.state.bump();
    await pumpApp(tester, h);

    await tester.tap(find.text('New order'));
    await tester.pumpAndSettle();
    expect(find.text('New order'), findsOneWidget);
    final initialDue = formatLongDate(DateTime(2026, 12, 21), 'en_GB');
    expect(find.text(initialDue), findsOneWidget);

    await _tapVisible(tester, find.text('Previous customer'));
    expect(find.text('Choose a previous customer'), findsOneWidget);
    // Newest customer first.
    expect(find.text('Maria Silva'), findsOneWidget);
    expect(find.text('Rui Costa'), findsOneWidget);
    await tester.tap(find.text('Maria Silva'));
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'Customer name'), 'Maria Silva');
    expect(_fieldText(tester, 'Instagram'), '@maria.bakes');
    expect(_notesFieldText(tester), isEmpty);
    expect(find.text(initialDue), findsOneWidget);
    expect(
      find.text('No items added yet. Add at least one item to the order.'),
      findsOneWidget,
    );

    await _tapVisible(tester, find.text('Previous customer'));
    await tester.tap(find.text('Rui Costa'));
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'Customer name'), 'Rui Costa');
    expect(_fieldText(tester, 'Instagram'), isEmpty);
    expect(find.text('+351 911 111 111'), findsOneWidget);
    expect(
      find.text('No items added yet. Add at least one item to the order.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'order summary previews, hides notes, switches language and shares PDF and PNG',
    (tester) async {
      final h = await createHarness(seed: true);
      await pumpApp(tester, h);

      await tester.tap(find.text('#0003'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_horiz_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share summary'));
      await tester.pumpAndSettle();

      expect(find.text('Order summary'), findsWidgets);
      expect(find.text('#0003'), findsOneWidget);
      expect(find.text('Inês Martins'), findsOneWidget);
      expect(find.text('@ines.martins'), findsOneWidget);
      expect(find.textContaining('Birthday order'), findsNothing);
      expect(find.text('€88.00'), findsOneWidget);
      expect(find.text('€52.00'), findsOneWidget);
      expect(find.text('€36.00'), findsOneWidget);
      expect(find.textContaining('Profit'), findsNothing);
      expect(find.textContaining('Cost'), findsNothing);
      expect(find.textContaining('Reserved'), findsNothing);
      expect(find.text('Share PDF'), findsOneWidget);
      expect(find.text('Share image'), findsOneWidget);

      await _tapVisible(tester, find.text('Include order notes'));
      expect(find.textContaining('Birthday order'), findsOneWidget);
      expect(find.text('€88.00'), findsOneWidget);

      await _tapVisible(tester, find.text('Português'));
      expect(find.text('Resumo da encomenda'), findsOneWidget);
      expect(find.text('Total da encomenda'), findsOneWidget);
      expect(find.text('Entregue até agora'), findsOneWidget);
      expect(find.text('Por entregar'), findsOneWidget);
      expect(find.text('88,00\u00A0€'), findsOneWidget);
      expect(find.textContaining('Birthday order'), findsOneWidget);

      await _tapVisible(tester, find.text('Share PDF'));
      expect(h.device.sharedBinaryFiles, hasLength(1));
      final pdf = h.device.sharedBinaryFiles.single;
      expect(pdf.fileName, 'sweet-whisk-order-0003-pt.pdf');
      expect(pdf.mimeType, 'application/pdf');
      expect(pdf.subject, 'Resumo da encomenda #0003');
      expect(String.fromCharCodes(pdf.bytes.take(5)), '%PDF-');
      expect(pdf.bytes.length, greaterThan(2000));

      await tester.tap(find.text('Share image'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(h.device.sharedBinaryFiles, hasLength(2));
      final png = h.device.sharedBinaryFiles.last;
      expect(png.fileName, 'sweet-whisk-order-0003-pt.png');
      expect(png.mimeType, 'image/png');
      expect(png.subject, 'Resumo da encomenda #0003');
      expect(png.bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
      int uint32(Uint8List bytes, int offset) =>
          (bytes[offset] << 24) |
          (bytes[offset + 1] << 16) |
          (bytes[offset + 2] << 8) |
          bytes[offset + 3];
      final width = uint32(png.bytes, 16);
      final height = uint32(png.bytes, 20);
      expect(width, greaterThan(300));
      expect(height, greaterThan(width));
    },
  );

  testWidgets('new v1.2 screens fit a small phone with larger text', (
    tester,
  ) async {
    final h = await createHarness(seed: true);
    await pumpApp(tester, h, size: const Size(360, 780), textScale: 1.2);
    await tester.tap(find.text('#0003'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share summary'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Repeat order'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await _tapTab(tester, 'Settings');
    await tester.ensureVisible(find.text('Remind me about due orders'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelled orders do not offer a shareable summary', (
    tester,
  ) async {
    final h = await createHarness(seed: true);
    await pumpApp(tester, h);
    await tester.ensureVisible(find.text('#0006'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#0006'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Share summary'), findsNothing);
    expect(find.text('Repeat order'), findsOneWidget);
  });

  testWidgets('settings toggles reminders, shows times and handles denial', (
    tester,
  ) async {
    final h = await createHarness();
    await pumpApp(tester, h);
    await _tapTab(tester, 'Settings');
    await tester.ensureVisible(find.text('Remind me about due orders'));
    await tester.pumpAndSettle();

    expect(find.text('Order reminders'), findsOneWidget);
    expect(find.text('18:00'), findsOneWidget);
    expect(find.text('08:00'), findsOneWidget);

    await _tapVisible(tester, find.text('Remind me about due orders'));
    expect(h.state.remindersEnabled, isTrue);
    expect(h.reminders.permissionRequests, 1);
    expect(await h.repo.getSetting(AppSettingsKeys.remindersEnabled), '1');
    expect(find.text('Order reminders on.'), findsOneWidget);

    await _tapVisible(tester, find.text('Day before'));
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await h.state.setReminderTime(
      kind: ReminderKind.dayBefore,
      minutesFromMidnight: 9 * 60 + 30,
    );
    await tester.pumpAndSettle();
    expect(find.text('09:30'), findsOneWidget);

    await _tapVisible(tester, find.text('Remind me about due orders'));
    expect(h.state.remindersEnabled, isFalse);
    expect(await h.repo.getSetting(AppSettingsKeys.remindersEnabled), '0');
    expect(h.reminders.permissionRequests, 1);
    expect(find.text('Order reminders off.'), findsOneWidget);
  });

  testWidgets('settings explains denied notifications and reschedule errors', (
    tester,
  ) async {
    final deniedFake = FakeOrderReminderService()..permissionGranted = false;
    final h = await createHarness(reminders: deniedFake);
    await pumpApp(tester, h);
    await _tapTab(tester, 'Settings');
    await tester.ensureVisible(find.text('Remind me about due orders'));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('Remind me about due orders'));
    expect(h.state.remindersEnabled, isFalse);
    expect(
      find.textContaining('Notifications are blocked for Sweet Whisk.'),
      findsOneWidget,
    );

    final failFake = FakeOrderReminderService()..throwOnReschedule = true;
    final h2 = await createHarness(reminders: failFake);
    await pumpApp(tester, h2);
    await _tapTab(tester, 'Settings');
    await tester.ensureVisible(find.text('Remind me about due orders'));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('Remind me about due orders'));
    expect(h2.state.remindersEnabled, isFalse);
    expect(await h2.repo.getSetting(AppSettingsKeys.remindersEnabled), '0');
    expect(find.text('Could not schedule order reminders.'), findsOneWidget);
  });

  testWidgets('reminder taps open the matching order, including cold start', (
    tester,
  ) async {
    final fake = FakeOrderReminderService()..initialOrderId = 3;
    final h = await createHarness(seed: true, reminders: fake);
    await pumpApp(tester, h);
    expect(find.text('#0003'), findsOneWidget);
    expect(find.text('Inês Martins'), findsWidgets);

    fake.simulateTap(2);
    await tester.pumpAndSettle();
    expect(find.text('#0002'), findsOneWidget);
    expect(find.text('Rui Costa'), findsWidgets);
  });

  testWidgets('Portuguese prefills use commas and parse both separators', (
    tester,
  ) async {
    final h = await createHarness(language: 'pt_PT');
    final itemId = await _addItem(
      h,
      name: 'Bolachas',
      unit: 'unidade',
      plural: 'unidades',
      allowsFraction: true,
      defaultPriceCents: 1250,
    );
    await h.repo.addStock(
      itemId,
      quantityMilli: 1500,
      totalCostCents: 1000,
      addedOn: DateTime(2026, 12, 20),
    );
    await h.repo.createOrder(
      OrderDraft(
        dueDate: DateTime(2026, 12, 24),
        customerName: 'Maria',
        lines: [
          OrderLineDraft(
            itemId: itemId,
            quantityMilli: 1500,
            unitPriceCents: 1250,
          ),
        ],
      ),
    );
    h.state.bump();
    await pumpApp(tester, h);

    expect(find.textContaining('1,5 unidades'), findsOneWidget);
    await tester.tap(find.text('#0001'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'Quantidade'), '1,5');
    expect(_fieldText(tester, 'Preço unitário'), '12,50');

    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await _tapTab(tester, 'Inventário');
    await tester.tap(find.text('Bolachas').last);
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('Corrigir stock'));
    expect(_fieldText(tester, 'Quantidade real'), '1,5');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar artigo'));
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'Preço habitual (opcional)'), '12,50');
  });
}
