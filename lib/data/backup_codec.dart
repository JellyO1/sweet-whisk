import 'dart:convert';

import '../core/app_exception.dart';
import '../core/app_settings.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../core/recipes.dart';
import 'app_database.dart';
import 'models.dart';

/// Decoded, fully validated contents of a backup file.
class BackupBundle {
  const BackupBundle({required this.preview, required this.tables});

  final BackupPreview preview;
  final Map<String, List<Map<String, Object?>>> tables;
}

/// Parses and validates Sweet Whisk backup files. CSV exports are not accepted
/// here; only the versioned JSON backup format can be restored.
class BackupCodec {
  BackupCodec._();

  static const String formatName = 'sweet-whisk-backup';

  /// Version 2 adds plural unit labels on items; version 3 adds recipes and
  /// their ingredient lines. Older backups remain accepted: v1 fills missing
  /// plural labels from the singular label, and v1/v2 backups have no recipes.
  static const int formatVersion = 3;

  static const Set<String> _recipeTables = {'recipes', 'recipe_ingredients'};

  static BackupBundle decodeAndValidate(String raw) {
    try {
      return _decode(raw);
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('invalid_backup');
    }
  }

  static BackupBundle _decode(String raw) {
    if (raw.startsWith('\uFEFF')) raw = raw.substring(1);
    final root = jsonDecode(raw);
    if (root is! Map<String, dynamic>) _bad();
    final version = root['schemaVersion'];
    if (root['format'] != formatName ||
        version is! int ||
        version < 1 ||
        version > formatVersion) {
      _bad();
    }
    final exportedAt = _parseTimestamp(root['exportedAt'])!;
    final data = root['data'];
    if (data is! Map<String, dynamic>) _bad();

    final expectedTables = AppDatabase.tableColumns.keys.toSet();
    if (data.keys.any((key) => !expectedTables.contains(key))) _bad();

    final tables = <String, List<Map<String, Object?>>>{};
    for (final entry in AppDatabase.tableColumns.entries) {
      final rawList = data[entry.key];
      if (rawList == null && version < 3 && _recipeTables.contains(entry.key)) {
        tables[entry.key] = [];
        continue;
      }
      final list = rawList;
      if (list is! List) _bad();
      // Version 1 items had no plural label; fill it from the singular label.
      final legacyItems = version == 1 && entry.key == 'items';
      final allowedColumns = legacyItems
          ? entry.value
                .where((column) => column != 'unit_label_plural')
                .toList()
          : entry.value;
      final rows = <Map<String, Object?>>[];
      for (final rawRow in list) {
        if (rawRow is! Map<String, dynamic>) _bad();
        if (rawRow.keys.any((key) => !allowedColumns.contains(key))) _bad();
        final row = <String, Object?>{};
        for (final column in allowedColumns) {
          if (!rawRow.containsKey(column)) _bad();
          row[column] = rawRow[column];
        }
        if (legacyItems) {
          row['unit_label_plural'] = row['unit_label'];
        }
        rows.add(row);
      }
      tables[entry.key] = rows;
    }

    _validate(tables);
    return BackupBundle(
      preview: BackupPreview(
        exportedAt: exportedAt,
        itemCount: tables['items']!.length,
        recipeCount: tables['recipes']!.length,
        orderCount: tables['orders']!.length,
        fulfillmentCount: tables['fulfillments']!.length,
      ),
      tables: tables,
    );
  }

  static void _validate(Map<String, List<Map<String, Object?>>> tables) {
    final items = <int, _ItemCheck>{};
    for (final row in tables['items']!) {
      final id = _id(row);
      if (items.containsKey(id)) _bad();
      final name = _text(row, 'name', nonEmpty: true);
      final category = ItemCategory.values.any((c) => c.name == row['category'])
          ? row['category'] as String
          : _bad();
      final unit = _text(row, 'unit_label', nonEmpty: true);
      _text(row, 'unit_label_plural', nonEmpty: true);
      final frac = _flag(row, 'allows_fraction');
      final defaultPrice = _optInt(row, 'default_price_cents', min: 0);
      final stockQty = _int(row, 'stock_qty_milli', min: 0);
      final stockValue = _int(row, 'stock_value_cents', min: 0);
      _parseTimestamp(row['archived_at'], allowNull: true);
      _parseTimestamp(row['created_at']);
      _parseTimestamp(row['updated_at']);
      if (stockQty == 0 && stockValue != 0) _bad();
      if (stockQty % kMilli != 0 && !frac) _bad();
      items[id] = _ItemCheck(
        allowsFraction: frac,
        stockQtyMilli: stockQty,
        stockValueCents: stockValue,
        archived: row['archived_at'] != null,
        activeAllocatedMilli: 0,
        additionsQtyMilli: 0,
        additionsValueCents: 0,
        adjustmentsQtyMilli: 0,
        adjustmentsValueCents: 0,
        fulfilledQtyMilli: 0,
        fulfilledCostCents: 0,
      );
      // Touch helpers so linting does not flag intentionally validated fields.
      assert(name.isNotEmpty && unit.isNotEmpty);
      assert(category.isNotEmpty);
      assert(defaultPrice == null || defaultPrice >= 0);
    }

    final recipeIds = <int>{};
    for (final row in tables['recipes']!) {
      final id = _id(row);
      if (!recipeIds.add(id)) _bad();
      _text(row, 'name', nonEmpty: true);
      _optText(row, 'notes');
      final basisName = row['basis'];
      final basis = RecipeBasis.values
          .where((candidate) => candidate.name == basisName)
          .firstOrNull;
      if (basis == null) _bad();
      final baseYieldMilli = _int(row, 'base_yield_milli', min: 1);
      final unitLabel = _text(row, 'yield_unit_label');
      final unitPlural = _text(row, 'yield_unit_plural');
      final diameter = _optInt(
        row,
        'base_diameter_mm',
        min: 1,
        max: kMaxDiameterMm,
      );
      switch (basis) {
        case RecipeBasis.units:
          if (unitLabel.trim().isEmpty ||
              unitPlural.trim().isEmpty ||
              diameter != null) {
            _bad();
          }
        case RecipeBasis.roundCake:
          if (diameter == null || baseYieldMilli % kMilli != 0) _bad();
      }
      _parseTimestamp(row['created_at']);
      _parseTimestamp(row['updated_at']);
    }

    final ingredientIds = <int>{};
    final positionsByRecipe = <int, Set<int>>{};
    for (final row in tables['recipe_ingredients']!) {
      final id = _id(row);
      if (!ingredientIds.add(id)) _bad();
      final recipeId = _int(row, 'recipe_id', min: 1);
      if (!recipeIds.contains(recipeId)) _bad();
      final position = _int(row, 'position', min: 0);
      final positions = positionsByRecipe.putIfAbsent(recipeId, () => {});
      if (!positions.add(position)) _bad();
      _text(row, 'name', nonEmpty: true);
      _int(row, 'quantity_milli', min: 1);
      _text(row, 'unit_label', nonEmpty: true);
    }
    for (final recipeId in recipeIds) {
      if ((positionsByRecipe[recipeId]?.length ?? 0) == 0) _bad();
    }

    final orders = <int, _OrderCheck>{};
    for (final row in tables['orders']!) {
      final id = _id(row);
      if (orders.containsKey(id)) _bad();
      final statusName = row['status'];
      final status = OrderStatus.values
          .where((s) => s.name == statusName)
          .firstOrNull;
      if (status == null) _bad();
      _optText(row, 'customer_name');
      _optText(row, 'contact_id');
      _optText(row, 'contact_name');
      _optText(row, 'contact_phone');
      final instagram = _optText(row, 'instagram_handle');
      if (instagram != null &&
          !RegExp(r'^[A-Za-z0-9._]{1,30}$').hasMatch(instagram)) {
        _bad();
      }
      _isoDate(row['due_date']);
      _optText(row, 'notes');
      _parseTimestamp(row['created_at']);
      _parseTimestamp(row['updated_at']);
      final closedAt = _parseTimestamp(row['closed_at'], allowNull: true);
      final cancelledAt = _parseTimestamp(row['cancelled_at'], allowNull: true);
      switch (status) {
        case OrderStatus.open:
          if (closedAt != null || cancelledAt != null) _bad();
        case OrderStatus.closed:
          if (closedAt == null || cancelledAt != null) _bad();
        case OrderStatus.cancelled:
          if (cancelledAt == null || closedAt != null) _bad();
      }
      orders[id] = _OrderCheck(status: status);
    }

    final lines = <int, _LineCheck>{};
    for (final row in tables['order_lines']!) {
      final id = _id(row);
      if (lines.containsKey(id)) _bad();
      final orderId = _int(row, 'order_id', min: 1);
      final itemId = _int(row, 'item_id', min: 1);
      final order = orders[orderId] ?? _bad();
      final item = items[itemId] ?? _bad();
      _int(row, 'position');
      final ordered = _int(row, 'qty_ordered_milli', min: 1);
      final allocated = _int(row, 'qty_allocated_milli', min: 0);
      final fulfilled = _int(row, 'qty_fulfilled_milli', min: 0);
      final price = _int(row, 'unit_price_cents', min: 0);
      if (allocated + fulfilled > ordered) _bad();
      if (!item.allowsFraction) {
        if (ordered % kMilli != 0 ||
            allocated % kMilli != 0 ||
            fulfilled % kMilli != 0) {
          _bad();
        }
      }
      if (order.status != OrderStatus.open && allocated != 0) _bad();
      if (order.status == OrderStatus.open && item.archived) _bad();
      item.activeAllocatedMilli += allocated;
      lines[id] = _LineCheck(
        orderId: orderId,
        itemId: itemId,
        orderedMilli: ordered,
        fulfilledMilli: fulfilled,
        allocatedMilli: allocated,
      );
      order.lineCount += 1;
      order.fulfilledQtyTotal += fulfilled;
      assert(price >= 0);
    }
    for (final order in orders.values) {
      if (order.lineCount == 0) _bad();
    }

    for (final row in tables['fulfillments']!) {
      final id = _id(row);
      final orderId = _int(row, 'order_id', min: 1);
      final lineId = _int(row, 'order_line_id', min: 1);
      final qty = _int(row, 'quantity_milli', min: 1);
      final sale = _int(row, 'sale_cents', min: 0);
      final cost = _int(row, 'cost_cents', min: 0);
      _isoDate(row['fulfilled_on']);
      _parseTimestamp(row['created_at']);
      final line = lines[lineId] ?? _bad();
      final order = orders[orderId] ?? _bad();
      if (line.orderId != orderId) _bad();
      if (order.status == OrderStatus.cancelled) _bad();
      final item = items[line.itemId]!;
      // qty is validated against the line's current whole/fractional state
      // through the line itself; historical deliveries stay valid even if the
      // item was later switched to whole units.
      line.fulfilledFromEvents += qty;
      order.fulfilledQtyTotalFromEvents += qty;
      order.fulfillmentCount += 1;
      item.fulfillments.add(_FulfillmentCheck(qty: qty, cost: cost));
      assert(id > 0 && sale >= 0);
    }
    for (final entry in lines.entries) {
      final line = entry.value;
      if (line.fulfilledFromEvents != line.fulfilledMilli) _bad();
      final item = items[line.itemId]!;
      item.fulfilledQtyMilli += line.fulfilledMilli;
    }
    for (final order in orders.values) {
      if (order.fulfilledQtyTotal != order.fulfilledQtyTotalFromEvents) _bad();
      if (order.status == OrderStatus.cancelled &&
          (order.fulfillmentCount > 0 || order.fulfilledQtyTotal > 0)) {
        _bad();
      }
    }

    final additionIds = <int>{};
    for (final row in tables['stock_additions']!) {
      final id = _id(row);
      if (!additionIds.add(id)) _bad();
      final itemId = _int(row, 'item_id', min: 1);
      final item = items[itemId] ?? _bad();
      final qty = _int(row, 'quantity_milli', min: 1);
      final cost = _int(row, 'total_cost_cents', min: 0);
      _isoDate(row['added_on']);
      _optText(row, 'note');
      _parseTimestamp(row['created_at']);
      // Historical additions may be fractional even if the item now only
      // allows whole units, as long as current stock and order lines are whole.
      item.additionsQtyMilli += qty;
      item.additionsValueCents += cost;
    }

    final adjustmentIds = <int>{};
    for (final row in tables['stock_adjustments']!) {
      final id = _id(row);
      if (!adjustmentIds.add(id)) _bad();
      final itemId = _int(row, 'item_id', min: 1);
      final item = items[itemId] ?? _bad();
      final qtyDelta = _int(row, 'quantity_delta_milli');
      final valueDelta = _int(row, 'value_delta_cents');
      _optText(row, 'reason');
      _parseTimestamp(row['created_at']);
      if (qtyDelta == 0) _bad();
      item.adjustmentsQtyMilli += qtyDelta;
      item.adjustmentsValueCents += valueDelta;
    }

    for (final entry in items.entries) {
      final item = entry.value;
      var valueOut = 0;
      for (final f in item.fulfillments) {
        valueOut += f.cost;
      }
      item.fulfilledCostCents = valueOut;
      final expectedQty =
          item.additionsQtyMilli +
          item.adjustmentsQtyMilli -
          item.fulfilledQtyMilli;
      final expectedValue =
          item.additionsValueCents +
          item.adjustmentsValueCents -
          item.fulfilledCostCents;
      if (expectedQty != item.stockQtyMilli) _bad();
      if (expectedValue != item.stockValueCents) _bad();
      if (item.activeAllocatedMilli > item.stockQtyMilli) _bad();
      if (item.archived &&
          (item.stockQtyMilli != 0 || item.activeAllocatedMilli != 0)) {
        _bad();
      }
    }

    final settingKeys = <String>{};
    for (final row in tables['settings']!) {
      final key = _text(row, 'key', nonEmpty: true);
      final value = _text(row, 'value');
      if (!settingKeys.add(key)) _bad();
      if (key == AppSettingsKeys.language &&
          !const ['system', 'en', 'pt_PT'].contains(value)) {
        _bad();
      }
      if (key == AppSettingsKeys.lastBackupAt &&
          DateTime.tryParse(value) == null) {
        _bad();
      }
      if (key == AppSettingsKeys.remindersEnabled &&
          !const ['0', '1'].contains(value)) {
        _bad();
      }
      if (key == AppSettingsKeys.reminderDayBeforeMinutes ||
          key == AppSettingsKeys.reminderDueDayMinutes) {
        final minutes = int.tryParse(value);
        if (minutes == null || minutes < 0 || minutes > 23 * 60 + 59) _bad();
      }
    }
  }

  // -------------------------------------------------------------------------
  // Primitive validators
  // -------------------------------------------------------------------------

  static Never _bad() => throw const AppException('invalid_backup');

  static int _id(Map<String, Object?> row) {
    final value = _int(row, 'id', min: 1);
    return value;
  }

  static int _int(Map<String, Object?> row, String key, {int? min, int? max}) {
    final value = row[key];
    if (value is! int) _bad();
    if (min != null && value < min) _bad();
    if (max != null && value > max) _bad();
    return value;
  }

  static int? _optInt(
    Map<String, Object?> row,
    String key, {
    int? min,
    int? max,
  }) {
    final value = row[key];
    if (value == null) return null;
    if (value is! int) _bad();
    if (min != null && value < min) _bad();
    if (max != null && value > max) _bad();
    return value;
  }

  static bool _flag(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is! int || (value != 0 && value != 1)) _bad();
    return value == 1;
  }

  static String _text(
    Map<String, Object?> row,
    String key, {
    bool nonEmpty = false,
  }) {
    final value = row[key];
    if (value is! String) _bad();
    if (nonEmpty && value.trim().isEmpty) _bad();
    return value;
  }

  static String? _optText(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value == null) return null;
    if (value is! String) _bad();
    return value;
  }

  static String _isoDate(Object? value) {
    if (value is! String || tryParseIsoDate(value) == null) _bad();
    return value;
  }

  static DateTime? _parseTimestamp(Object? value, {bool allowNull = false}) {
    if (value == null) {
      if (allowNull) return null;
      _bad();
    }
    if (value is! String) _bad();
    final parsed = DateTime.tryParse(value);
    if (parsed == null) _bad();
    return parsed.toUtc();
  }
}

class _ItemCheck {
  _ItemCheck({
    required this.allowsFraction,
    required this.stockQtyMilli,
    required this.stockValueCents,
    required this.archived,
    required this.activeAllocatedMilli,
    required this.additionsQtyMilli,
    required this.additionsValueCents,
    required this.adjustmentsQtyMilli,
    required this.adjustmentsValueCents,
    required this.fulfilledQtyMilli,
    required this.fulfilledCostCents,
  });

  final bool allowsFraction;
  final int stockQtyMilli;
  final int stockValueCents;
  final bool archived;
  int activeAllocatedMilli;
  int additionsQtyMilli;
  int additionsValueCents;
  int adjustmentsQtyMilli;
  int adjustmentsValueCents;
  int fulfilledQtyMilli;
  int fulfilledCostCents;
  final List<_FulfillmentCheck> fulfillments = [];
}

class _FulfillmentCheck {
  _FulfillmentCheck({required this.qty, required this.cost});
  final int qty;
  final int cost;
}

class _OrderCheck {
  _OrderCheck({required this.status});
  final OrderStatus status;
  int lineCount = 0;
  int fulfillmentCount = 0;
  int fulfilledQtyTotal = 0;
  int fulfilledQtyTotalFromEvents = 0;
}

class _LineCheck {
  _LineCheck({
    required this.orderId,
    required this.itemId,
    required this.orderedMilli,
    required this.fulfilledMilli,
    required this.allocatedMilli,
  });

  final int orderId;
  final int itemId;
  final int orderedMilli;
  final int fulfilledMilli;
  final int allocatedMilli;
  int fulfilledFromEvents = 0;
}
