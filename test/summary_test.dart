import 'package:flutter_test/flutter_test.dart';
import 'package:sweet_whisk/data/models.dart';
import 'package:sweet_whisk/l10n/app_localizations.dart';
import 'package:sweet_whisk/summary/order_summary_content.dart';
import 'package:sweet_whisk/summary/order_summary_pdf.dart';

import 'support/test_harness.dart';

void main() {
  setUpAll(setUpTestEnvironment);

  test(
    'open partial summary is customer-facing and hides notes by default',
    () async {
      final h = await createHarness(seed: true);
      final detail = await h.repo.getOrderDetail(3);
      const en = AppLocalizations('en');
      final hidden = OrderSummaryContent.build(
        detail: detail,
        l10n: en,
        includeNotes: false,
      );
      expect(hidden.title, 'Order summary');
      expect(hidden.orderNumber, '#0003');
      expect(hidden.customer, 'Inês Martins');
      expect(hidden.instagram, '@ines.martins');
      expect(hidden.customerLabel, 'Customer');
      expect(hidden.dueDate, 'Tuesday, 22 December 2026');
      expect(hidden.lines, hasLength(3));
      expect(hidden.lines[0].detail, '4 dozen · €12.00 per dozen');
      expect(hidden.lines[0].status, '2 dozen delivered · 2 dozen remaining');
      expect(hidden.lines[0].lineTotal, '€48.00');
      expect(hidden.lines[1].status, 'Delivered');
      expect(hidden.lines[1].lineTotal, '€28.00');
      expect(hidden.lines[2].detail, '1.5 litre · €8.00 per litre');
      expect(hidden.lines[2].status, 'To deliver: 1.5 litre');
      expect(hidden.lines[2].lineTotal, '€12.00');
      expect(hidden.totalValue, '€88.00');
      expect(hidden.deliveredLabel, 'Delivered so far');
      expect(hidden.deliveredValue, '€52.00');
      expect(hidden.remainingLabel, 'Remaining');
      expect(hidden.remainingValue, '€36.00');
      expect(hidden.notes, isNull);
      expect(hidden.hasNotes, isFalse);
      expect(hidden.thankYou, 'Thank you for your order!');

      final visible = OrderSummaryContent.build(
        detail: detail,
        l10n: const AppLocalizations('pt'),
        includeNotes: true,
      );
      expect(visible.title, 'Resumo da encomenda');
      expect(visible.totalLabel, 'Total da encomenda');
      expect(visible.deliveredLabel, 'Entregue até agora');
      expect(visible.deliveredValue, contains('52,00'));
      expect(visible.totalValue, contains('88,00'));
      expect(visible.notes, 'Birthday order — candles packed separately.');
      // Unit labels are user data and remain untouched by the language toggle.
      expect(visible.lines[0].detail, contains('dozen'));
      expect(visible.lines[0].status, contains('entregues'));
      expect(visible.thankYou, 'Obrigado pela sua encomenda!');

      // No internal cost/profit/reservation figures leak into summary content.
      final allText = [
        visible.title,
        visible.totalLabel,
        visible.totalValue,
        for (final line in visible.lines) ...[
          line.name,
          line.detail,
          line.status,
          line.lineTotal,
        ],
      ].join(' | ').toLowerCase();
      for (final forbidden in [
        'profit',
        'cost',
        'reserved',
        'reservation',
        'margin',
      ]) {
        expect(allText.contains(forbidden), isFalse, reason: forbidden);
      }
    },
  );

  test(
    'closed summary totals only delivered sales and notes the remainder',
    () async {
      final h = await createHarness();
      final itemId = await h.repo.createItem(
        const StockItemDraft(
          name: 'Cookie box',
          category: ItemCategory.cookie,
          unitLabel: 'box',
          unitPluralLabel: 'boxes',
          allowsFraction: false,
          defaultPriceCents: 1000,
        ),
      );
      await h.repo.addStock(
        itemId,
        quantityMilli: 5000,
        totalCostCents: 2500,
        addedOn: DateTime(2026, 12, 1),
      );
      final orderId = await h.repo.createOrder(
        OrderDraft(
          dueDate: DateTime(2026, 12, 20),
          customerName: 'Maria Silva',
          notes: 'Private note',
          lines: [
            OrderLineDraft(
              itemId: itemId,
              quantityMilli: 2000,
              unitPriceCents: 1000,
            ),
          ],
        ),
      );
      final detail = await h.repo.getOrderDetail(orderId);
      await h.repo.setLineAllocation(detail.lines.single.id, 2000);
      await h.repo.deliverLine(
        detail.lines.single.id,
        quantityMilli: 1000,
        fulfilledOn: DateTime(2026, 12, 20),
      );
      await h.repo.closeOrder(orderId);
      final closed = await h.repo.getOrderDetail(orderId);
      final content = OrderSummaryContent.build(
        detail: closed,
        l10n: const AppLocalizations('en'),
        includeNotes: false,
      );
      expect(content.totalValue, '€10.00');
      expect(content.deliveredValue, isNull);
      expect(content.remainingValue, isNull);
      expect(content.totalNote, 'Total for delivered items.');
      expect(content.lines.single.status, '1 box delivered · 1 box remaining');
      expect(content.notes, isNull);
    },
  );

  test('summary PDF builds in both languages with optional notes', () async {
    final h = await createHarness(seed: true);
    final detail = await h.repo.getOrderDetail(3);
    for (final language in ['en', 'pt']) {
      for (final includeNotes in [false, true]) {
        final bytes = await buildOrderSummaryPdf(
          detail: detail,
          l10n: AppLocalizations(language),
          includeNotes: includeNotes,
        );
        expect(bytes.length, greaterThan(2000));
        // PDF signature and EOF marker.
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
        expect(
          String.fromCharCodes(bytes.skip(bytes.length - 6)),
          contains('%%EOF'),
        );
      }
    }
  });
}
