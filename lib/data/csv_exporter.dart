import '../core/dates.dart';
import '../core/money.dart';
import 'models.dart';

/// Builds spreadsheet-friendly CSV documents (UTF-8 with BOM, CRLF, RFC 4180
/// quoting, ISO dates and dot decimals). Headers and labels are localized via
/// the supplied translation callback.
class CsvExporter {
  CsvExporter._();

  static const String _bom = '\uFEFF';

  static String ordersCsv(
    List<OrderSummary> orders,
    String Function(String key) tr,
  ) {
    final rows = <List<String>>[
      [
        tr('csv.orders.order'),
        tr('csv.orders.status'),
        tr('csv.orders.fulfilment'),
        tr('csv.orders.due_date'),
        tr('csv.orders.customer'),
        tr('csv.orders.contact'),
        tr('csv.orders.contact_phone'),
        tr('csv.orders.instagram'),
        tr('csv.orders.item'),
        tr('csv.orders.unit'),
        tr('csv.orders.ordered'),
        tr('csv.orders.reserved'),
        tr('csv.orders.delivered'),
        tr('csv.orders.unfulfilled'),
        tr('csv.orders.unit_price'),
        tr('csv.orders.delivered_value'),
        tr('csv.orders.delivered_cost'),
        tr('csv.orders.delivered_profit'),
      ],
    ];
    for (final summary in orders) {
      final order = summary.order;
      final stateKey = !summary.hasAnyFulfillment
          ? 'order.state.none'
          : summary.isFullyFulfilled
              ? 'order.state.fulfilled'
              : 'order.state.partial';
      for (final line in summary.lines) {
        rows.add([
          order.displayNumber,
          tr('status.${order.status.name}'),
          tr(stateKey),
          toIsoDate(order.dueDate),
          order.displayCustomer ?? '',
          order.contactName ?? '',
          order.contactPhone ?? '',
          order.instagramHandle == null ? '' : '@${order.instagramHandle}',
          line.itemName,
          line.unitLabel,
          formatQuantityPlain(line.qtyOrderedMilli),
          formatQuantityPlain(line.qtyAllocatedMilli),
          formatQuantityPlain(line.qtyFulfilledMilli),
          formatQuantityPlain(line.remainingMilli),
          formatMoneyPlain(line.unitPriceCents),
          formatMoneyPlain(line.deliveredSaleCents),
          formatMoneyPlain(line.deliveredCostCents),
          formatMoneyPlain(line.deliveredProfitCents),
        ]);
      }
    }
    return _encode(rows);
  }

  static String inventoryCsv(
    List<StockItem> items,
    String Function(String key) tr,
  ) {
    final rows = <List<String>>[
      [
        tr('csv.inventory.item'),
        tr('csv.inventory.category'),
        tr('csv.inventory.unit'),
        tr('csv.inventory.on_hand'),
        tr('csv.inventory.reserved'),
        tr('csv.inventory.available'),
        tr('csv.inventory.avg_unit_cost'),
        tr('csv.inventory.stock_value'),
        tr('csv.inventory.default_price'),
        tr('csv.inventory.archived'),
      ],
    ];
    for (final item in items) {
      rows.add([
        item.name,
        tr('category.${item.category.name}'),
        item.unitLabel,
        formatQuantityPlain(item.stockQtyMilli),
        formatQuantityPlain(item.allocatedMilli),
        formatQuantityPlain(item.availableMilli),
        formatAverageUnitCostPlain(item.stockValueCents, item.stockQtyMilli),
        formatMoneyPlain(item.stockValueCents),
        item.defaultPriceCents == null
            ? ''
            : formatMoneyPlain(item.defaultPriceCents!),
        item.isArchived ? tr('common.yes') : tr('common.no'),
      ]);
    }
    return _encode(rows);
  }

  static String monthlyCsv(
    List<MonthlyReport> reports,
    String Function(String key) tr,
  ) {
    final rows = <List<String>>[
      [
        tr('csv.monthly.month'),
        tr('csv.monthly.sales'),
        tr('csv.monthly.cost'),
        tr('csv.monthly.profit'),
        tr('csv.monthly.margin'),
      ],
    ];
    for (final report in reports) {
      final margin = report.marginPercent;
      rows.add([
        report.monthKey,
        formatMoneyPlain(report.salesCents),
        formatMoneyPlain(report.costCents),
        formatMoneyPlain(report.profitCents),
        margin == null ? '' : margin.toStringAsFixed(1),
      ]);
    }
    return _encode(rows);
  }

  static String _encode(List<List<String>> rows) {
    final buffer = StringBuffer(_bom);
    for (final row in rows) {
      buffer
        ..write(row.map(escapeField).join(','))
        ..write('\r\n');
    }
    return buffer.toString();
  }

  static String escapeField(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
