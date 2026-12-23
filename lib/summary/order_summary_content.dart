import '../core/money.dart';
import '../core/ui_format.dart';
import '../core/units.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';

/// One customer-facing order line: name, quantity/price summary, delivery
/// status and total. Contains no stock cost, profit or reservation internals.
class OrderSummaryLineContent {
  const OrderSummaryLineContent({
    required this.name,
    required this.detail,
    required this.status,
    required this.lineTotal,
    required this.done,
    required this.partial,
  });

  final String name;
  final String detail;
  final String status;
  final String lineTotal;
  final bool done;
  final bool partial;
}

/// Customer-facing content for the shareable order summary, built once so the
/// on-screen preview, PNG image and PDF all show exactly the same figures.
class OrderSummaryContent {
  const OrderSummaryContent({
    required this.title,
    required this.orderNumber,
    required this.dueLabel,
    required this.dueDate,
    required this.customerLabel,
    required this.customer,
    required this.instagram,
    required this.itemsLabel,
    required this.lines,
    required this.totalLabel,
    required this.totalValue,
    required this.deliveredLabel,
    required this.deliveredValue,
    required this.remainingLabel,
    required this.remainingValue,
    required this.totalNote,
    required this.notesLabel,
    required this.notes,
    required this.thankYou,
    required this.brandName,
    required this.brandTagline,
  });

  final String title;
  final String orderNumber;
  final String dueLabel;
  final String dueDate;
  final String customerLabel;
  final String? customer;
  final String? instagram;
  final String itemsLabel;
  final List<OrderSummaryLineContent> lines;
  final String totalLabel;
  final String totalValue;
  final String? deliveredLabel;
  final String? deliveredValue;
  final String? remainingLabel;
  final String? remainingValue;
  final String? totalNote;
  final String notesLabel;
  final String? notes;
  final String thankYou;
  final String brandName;
  final String brandTagline;

  bool get hasCustomer => customer != null || instagram != null;
  bool get hasNotes => notes != null;

  factory OrderSummaryContent.build({
    required OrderDetail detail,
    required AppLocalizations l10n,
    required bool includeNotes,
  }) {
    final locale = l10n.intlLocale;
    final order = detail.order;

    String? clean(String? value) {
      final trimmed = value?.trim() ?? '';
      return trimmed.isEmpty ? null : trimmed;
    }

    final name = clean(order.customerName) ?? clean(order.contactName);
    final rawHandle = clean(order.instagramHandle);
    final handle = rawHandle == null ? null : '@$rawHandle';
    final customer = name ?? handle;
    final instagram = name != null ? handle : null;

    final lines = detail.lines
        .map((line) {
          final qty = formatQuantityWithUnit(
            line.qtyOrderedMilli,
            locale,
            allowsFraction: line.allowsFraction,
            unitLabel: line.unitLabel,
            unitPluralLabel: line.unitPluralLabel,
          );
          final unitPrice = formatMoney(line.unitPriceCents, locale);
          final perUnit = l10n.tr('inventory.per_unit', {
            'unit': line.unitLabel,
          });
          final detailText = '$qty · $unitPrice $perUnit';
          final done = line.remainingMilli == 0;
          final partial = line.qtyFulfilledMilli > 0 && line.remainingMilli > 0;
          final status = done
              ? l10n.tr('summary.line_done')
              : partial
              ? l10n.tr('summary.line_partial', {
                  'delivered': formatQuantityWithUnit(
                    line.qtyFulfilledMilli,
                    locale,
                    allowsFraction: line.allowsFraction,
                    unitLabel: line.unitLabel,
                    unitPluralLabel: line.unitPluralLabel,
                  ),
                  'remaining': formatQuantityWithUnit(
                    line.remainingMilli,
                    locale,
                    allowsFraction: line.allowsFraction,
                    unitLabel: line.unitLabel,
                    unitPluralLabel: line.unitPluralLabel,
                  ),
                })
              : l10n.tr('summary.line_todo', {
                  'qty': formatQuantityWithUnit(
                    line.remainingMilli,
                    locale,
                    allowsFraction: line.allowsFraction,
                    unitLabel: line.unitLabel,
                    unitPluralLabel: line.unitPluralLabel,
                  ),
                });
          return OrderSummaryLineContent(
            name: line.itemName,
            detail: detailText,
            status: status,
            lineTotal: formatMoney(
              lineAmountCents(line.unitPriceCents, line.qtyOrderedMilli),
              locale,
            ),
            done: done,
            partial: partial,
          );
        })
        .toList(growable: false);

    final isOpen = order.status == OrderStatus.open;
    final totalCents = isOpen
        ? detail.expectedOrderValueCents
        : detail.deliveredSalesCents;
    final showOpenBreakdown =
        isOpen && detail.hasAnyFulfillment && detail.hasRemaining;
    final notes = includeNotes ? clean(order.notes) : null;

    return OrderSummaryContent(
      title: l10n.tr('summary.title'),
      orderNumber: order.displayNumber,
      dueLabel: l10n.tr('order.due_date'),
      dueDate: formatLongDate(order.dueDate, locale),
      customerLabel: l10n.tr('summary.customer'),
      customer: customer,
      instagram: instagram,
      itemsLabel: l10n.tr('order.items_section'),
      lines: lines,
      totalLabel: l10n.tr('summary.total'),
      totalValue: formatMoney(totalCents, locale),
      deliveredLabel: showOpenBreakdown
          ? l10n.tr('summary.delivered_so_far')
          : null,
      deliveredValue: showOpenBreakdown
          ? formatMoney(detail.deliveredSalesCents, locale)
          : null,
      remainingLabel: showOpenBreakdown ? l10n.tr('summary.remaining') : null,
      remainingValue: showOpenBreakdown
          ? formatMoney(detail.remainingValueCents, locale)
          : null,
      totalNote: !isOpen && detail.hasRemaining
          ? l10n.tr('summary.final_delivered_note')
          : null,
      notesLabel: l10n.tr('common.notes'),
      notes: notes,
      thankYou: l10n.tr('summary.thanks'),
      brandName: l10n.tr('app_name'),
      brandTagline: l10n.tr('app_tagline'),
    );
  }
}
