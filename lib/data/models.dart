import '../core/dates.dart';
import '../core/money.dart';
import '../core/recipes.dart';

enum ItemCategory {
  cookie,
  cake,
  batter,
  other;

  static ItemCategory fromCode(String code) => ItemCategory.values.firstWhere(
    (c) => c.name == code,
    orElse: () => ItemCategory.other,
  );
}

enum OrderStatus {
  open,
  closed,
  cancelled;

  static OrderStatus fromCode(String code) => OrderStatus.values.firstWhere(
    (s) => s.name == code,
    orElse: () => OrderStatus.open,
  );
}

enum OrderFilter { all, active, partial, closed, cancelled }

// ---------------------------------------------------------------------------
// Inventory
// ---------------------------------------------------------------------------

class StockItem {
  const StockItem({
    required this.id,
    required this.name,
    required this.category,
    required this.unitLabel,
    required this.unitPluralLabel,
    required this.allowsFraction,
    required this.defaultPriceCents,
    required this.stockQtyMilli,
    required this.stockValueCents,
    required this.allocatedMilli,
    required this.archivedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final ItemCategory category;
  final String unitLabel;
  final String unitPluralLabel;
  final bool allowsFraction;
  final int? defaultPriceCents;
  final int stockQtyMilli;
  final int stockValueCents;

  /// Quantity currently reserved by open order lines across all orders.
  final int allocatedMilli;
  final DateTime? archivedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isArchived => archivedAt != null;
  int get availableMilli => stockQtyMilli - allocatedMilli;
}

/// Open-order demand for one stock item, split into what is still missing from
/// inventory, what can be cooked from available dough on hand, and what is
/// already reserved as cooked but not yet delivered.
class StockNeed {
  const StockNeed({
    required this.itemId,
    required this.itemName,
    required this.category,
    required this.unitLabel,
    required this.unitPluralLabel,
    required this.allowsFraction,
    required this.neededMilli,
    required this.reservedMilli,
    required this.onHandMilli,
  });

  final int itemId;
  final String itemName;
  final ItemCategory category;
  final String unitLabel;
  final String unitPluralLabel;
  final bool allowsFraction;

  /// Undelivered quantity across all open orders.
  final int neededMilli;

  /// Cooked quantity reserved for open orders and not yet delivered.
  final int reservedMilli;

  /// Quantity currently on hand, including reserved stock.
  final int onHandMilli;

  /// Undelivered quantity not yet reserved for its order lines.
  int get unreservedMilli {
    final value = neededMilli - reservedMilli;
    return value > 0 ? value : 0;
  }

  /// Unreserved demand beyond stock on hand, so the dough is still missing
  /// from inventory and has to be made or added.
  int get missingMilli {
    final missing = neededMilli - onHandMilli;
    return missing > 0 ? missing : 0;
  }

  /// Unreserved demand covered by available dough on hand that still has to be
  /// cooked (and then reserved) for open orders.
  int get toCookMilli {
    final unreserved = unreservedMilli;
    final available = onHandMilli - reservedMilli;
    if (unreserved <= 0 || available <= 0) return 0;
    return unreserved < available ? unreserved : available;
  }
}

class StockItemDraft {
  const StockItemDraft({
    required this.name,
    required this.category,
    required this.unitLabel,
    this.unitPluralLabel,
    required this.allowsFraction,
    this.defaultPriceCents,
  });

  final String name;
  final ItemCategory category;
  final String unitLabel;

  /// Optional plural label used for quantities other than one. When null or
  /// blank the singular [unitLabel] is used for every quantity.
  final String? unitPluralLabel;
  final bool allowsFraction;
  final int? defaultPriceCents;
}

/// Customer details copied from a recent order for reuse on a new order.
class CustomerSnapshot {
  const CustomerSnapshot({
    required this.customerName,
    required this.contactId,
    required this.contactName,
    required this.contactPhone,
    required this.instagramHandle,
    required this.lastOrderId,
  });

  final String? customerName;
  final String? contactId;
  final String? contactName;
  final String? contactPhone;
  final String? instagramHandle;
  final int lastOrderId;

  String get displayName {
    for (final value in [customerName, contactName]) {
      final trimmed = value?.trim();
      if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    }
    final handle = instagramHandle?.trim();
    if (handle != null && handle.isNotEmpty) return '@$handle';
    final phone = contactPhone?.trim();
    if (phone != null && phone.isNotEmpty) return phone;
    return '';
  }

  bool get isEmpty => displayName.isEmpty;
}

class StockAddition {
  const StockAddition({
    required this.id,
    required this.itemId,
    required this.quantityMilli,
    required this.totalCostCents,
    required this.addedOn,
    required this.note,
    required this.createdAt,
  });

  final int id;
  final int itemId;
  final int quantityMilli;
  final int totalCostCents;
  final DateTime addedOn;
  final String? note;
  final DateTime createdAt;
}

class StockAdjustment {
  const StockAdjustment({
    required this.id,
    required this.itemId,
    required this.quantityDeltaMilli,
    required this.valueDeltaCents,
    required this.reason,
    required this.createdAt,
  });

  final int id;
  final int itemId;
  final int quantityDeltaMilli;
  final int valueDeltaCents;
  final String? reason;
  final DateTime createdAt;
}

enum ItemMovementKind { addition, adjustment, fulfillment }

class ItemMovement {
  const ItemMovement({
    required this.kind,
    required this.recordId,
    required this.quantityDeltaMilli,
    required this.valueDeltaCents,
    required this.occurredOn,
    required this.createdAt,
    this.note,
    this.orderId,
  });

  final ItemMovementKind kind;
  final int recordId;
  final int quantityDeltaMilli;
  final int valueDeltaCents;
  final DateTime occurredOn;
  final DateTime createdAt;
  final String? note;
  final int? orderId;
}

class ItemAllocation {
  const ItemAllocation({
    required this.lineId,
    required this.orderId,
    required this.quantityMilli,
    required this.dueDate,
    required this.customerName,
  });

  final int lineId;
  final int orderId;
  final int quantityMilli;
  final DateTime dueDate;
  final String? customerName;
}

// ---------------------------------------------------------------------------
// Recipes
// ---------------------------------------------------------------------------

enum RecipeBasis {
  units,
  roundCake;

  static RecipeBasis fromCode(String code) => RecipeBasis.values.firstWhere(
    (basis) => basis.name == code,
    orElse: () => RecipeBasis.units,
  );
}

class RecipeIngredient {
  const RecipeIngredient({
    required this.id,
    required this.recipeId,
    required this.position,
    required this.name,
    required this.quantityMilli,
    required this.unitLabel,
  });

  final int id;
  final int recipeId;
  final int position;
  final String name;
  final int quantityMilli;
  final String unitLabel;
}

class RecipeIngredientDraft {
  const RecipeIngredientDraft({
    required this.name,
    required this.quantityMilli,
    required this.unitLabel,
  });

  final String name;
  final int quantityMilli;
  final String unitLabel;
}

class Recipe {
  const Recipe({
    required this.id,
    required this.name,
    required this.notes,
    required this.basis,
    required this.baseYieldMilli,
    required this.yieldUnitLabel,
    required this.yieldUnitPluralLabel,
    required this.baseDiameterMm,
    required this.ingredients,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final String? notes;
  final RecipeBasis basis;

  /// Base number of yield units for [RecipeBasis.units], or the number of
  /// cakes (stored as whole cake counts in milli-units) for
  /// [RecipeBasis.roundCake].
  final int baseYieldMilli;
  final String yieldUnitLabel;
  final String yieldUnitPluralLabel;

  /// Base cake diameter in millimetres; null for unit-based recipes.
  final int? baseDiameterMm;
  final List<RecipeIngredient> ingredients;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isRoundCake => basis == RecipeBasis.roundCake;
  int get cakeCount => baseYieldMilli ~/ kMilli;

  /// Scales every ingredient for a different yield or cake size. For round
  /// cakes, [targetYieldMilli] is the desired number of cakes and
  /// [targetDiameterMm] is required; scaling follows pan area at equal height.
  RecipeScaleResult scale({
    required int targetYieldMilli,
    int? targetDiameterMm,
  }) {
    if (targetYieldMilli <= 0) {
      throw ArgumentError.value(targetYieldMilli, 'targetYieldMilli');
    }
    final RecipeScaleFactor factor;
    switch (basis) {
      case RecipeBasis.units:
        factor = unitsScaleFactor(
          baseYieldMilli: baseYieldMilli,
          targetYieldMilli: targetYieldMilli,
        );
      case RecipeBasis.roundCake:
        final baseDia = baseDiameterMm;
        final targetDia = targetDiameterMm;
        if (baseDia == null || baseDia <= 0) {
          throw StateError('Round cake recipe has no base diameter.');
        }
        if (targetDia == null || targetDia <= 0) {
          throw ArgumentError.value(targetDiameterMm, 'targetDiameterMm');
        }
        factor = roundCakeScaleFactor(
          baseCountMilli: baseYieldMilli,
          baseDiameterMm: baseDia,
          targetCountMilli: targetYieldMilli,
          targetDiameterMm: targetDia,
        );
    }
    return RecipeScaleResult(
      targetYieldMilli: targetYieldMilli,
      targetDiameterMm: isRoundCake ? targetDiameterMm : null,
      factor: factor.asDouble,
      lines: [
        for (final ingredient in ingredients)
          ScaledRecipeIngredient(
            ingredient: ingredient,
            quantityMilli: factor.scaleQuantityMilli(ingredient.quantityMilli),
          ),
      ],
    );
  }
}

class ScaledRecipeIngredient {
  const ScaledRecipeIngredient({
    required this.ingredient,
    required this.quantityMilli,
  });

  final RecipeIngredient ingredient;
  final int quantityMilli;
}

class RecipeScaleResult {
  const RecipeScaleResult({
    required this.targetYieldMilli,
    required this.targetDiameterMm,
    required this.factor,
    required this.lines,
  });

  final int targetYieldMilli;
  final int? targetDiameterMm;
  final double factor;
  final List<ScaledRecipeIngredient> lines;
}

class RecipeDraft {
  const RecipeDraft({
    required this.name,
    this.notes,
    required this.basis,
    required this.baseYieldMilli,
    this.yieldUnitLabel = '',
    this.yieldUnitPluralLabel = '',
    this.baseDiameterMm,
    required this.ingredients,
  });

  final String name;
  final String? notes;
  final RecipeBasis basis;
  final int baseYieldMilli;
  final String yieldUnitLabel;
  final String yieldUnitPluralLabel;
  final int? baseDiameterMm;
  final List<RecipeIngredientDraft> ingredients;
}

// ---------------------------------------------------------------------------
// Orders
// ---------------------------------------------------------------------------

class Order {
  const Order({
    required this.id,
    required this.status,
    required this.customerName,
    required this.contactId,
    required this.contactName,
    required this.contactPhone,
    required this.instagramHandle,
    required this.dueDate,
    required this.notes,
    required this.createdAt,
    required this.updatedAt,
    required this.closedAt,
    required this.cancelledAt,
  });

  final int id;
  final OrderStatus status;
  final String? customerName;
  final String? contactId;
  final String? contactName;
  final String? contactPhone;
  final String? instagramHandle;
  final DateTime dueDate;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? closedAt;
  final DateTime? cancelledAt;

  String get displayNumber => '#${id.toString().padLeft(4, '0')}';

  String? get displayCustomer {
    for (final value in [customerName, contactName]) {
      if (value != null && value.trim().isNotEmpty) return value.trim();
    }
    if (instagramHandle != null && instagramHandle!.isNotEmpty) {
      return '@$instagramHandle';
    }
    return null;
  }

  String get searchText => [
    id.toString(),
    displayNumber,
    customerName ?? '',
    contactName ?? '',
    contactPhone ?? '',
    instagramHandle ?? '',
  ].join(' ').toLowerCase();
}

class OrderLineView {
  const OrderLineView({
    required this.id,
    required this.orderId,
    required this.itemId,
    required this.position,
    required this.itemName,
    required this.itemCategory,
    required this.unitLabel,
    required this.unitPluralLabel,
    required this.allowsFraction,
    required this.itemArchived,
    required this.qtyOrderedMilli,
    required this.qtyAllocatedMilli,
    required this.qtyFulfilledMilli,
    required this.unitPriceCents,
    required this.deliveredSaleCents,
    required this.deliveredCostCents,
    required this.itemStockQtyMilli,
    required this.itemStockValueCents,
    required this.itemAllocatedTotalMilli,
  });

  final int id;
  final int orderId;
  final int itemId;
  final int position;
  final String itemName;
  final ItemCategory itemCategory;
  final String unitLabel;
  final String unitPluralLabel;
  final bool allowsFraction;
  final bool itemArchived;
  final int qtyOrderedMilli;
  final int qtyAllocatedMilli;
  final int qtyFulfilledMilli;
  final int unitPriceCents;
  final int deliveredSaleCents;
  final int deliveredCostCents;

  /// Live inventory figures for the referenced item.
  final int itemStockQtyMilli;
  final int itemStockValueCents;

  /// Total reserved for this item across all open orders (including this line).
  final int itemAllocatedTotalMilli;

  int get remainingMilli => qtyOrderedMilli - qtyFulfilledMilli;
  int get unreservedRemainingMilli => remainingMilli - qtyAllocatedMilli;
  int get itemAvailableMilli {
    final available = itemStockQtyMilli - itemAllocatedTotalMilli;
    return available < 0 ? 0 : available;
  }

  /// Largest reservation this line can hold right now.
  int get maxReservableAllocationMilli {
    final canAdd = unreservedRemainingMilli < itemAvailableMilli
        ? unreservedRemainingMilli
        : itemAvailableMilli;
    return qtyAllocatedMilli + canAdd;
  }

  /// Largest quantity of this line that can be delivered right now, using the
  /// line's own reservation plus stock not reserved by other orders.
  int get maxDeliverableMilli {
    final usable = qtyAllocatedMilli + itemAvailableMilli;
    return remainingMilli < usable ? remainingMilli : usable;
  }

  int get remainingValueCents =>
      lineAmountCents(unitPriceCents, remainingMilli);
  int get deliveredProfitCents => deliveredSaleCents - deliveredCostCents;
  double get progress =>
      qtyOrderedMilli == 0 ? 0 : qtyFulfilledMilli / qtyOrderedMilli;

  int? get estimatedRemainingCostCents => estimateCostCents(
    qtyMilli: remainingMilli,
    stockQtyMilli: itemStockQtyMilli,
    stockValueCents: itemStockValueCents,
  );
}

class FulfillmentEvent {
  const FulfillmentEvent({
    required this.id,
    required this.orderId,
    required this.orderLineId,
    required this.itemId,
    required this.itemName,
    required this.unitLabel,
    required this.unitPluralLabel,
    required this.allowsFraction,
    required this.quantityMilli,
    required this.saleCents,
    required this.costCents,
    required this.fulfilledOn,
    required this.createdAt,
  });

  final int id;
  final int orderId;
  final int orderLineId;
  final int itemId;
  final String itemName;
  final String unitLabel;
  final String unitPluralLabel;
  final bool allowsFraction;
  final int quantityMilli;
  final int saleCents;
  final int costCents;
  final DateTime fulfilledOn;
  final DateTime createdAt;

  int get profitCents => saleCents - costCents;
}

class OrderDetail {
  const OrderDetail({
    required this.order,
    required this.lines,
    required this.fulfillments,
  });

  final Order order;
  final List<OrderLineView> lines;
  final List<FulfillmentEvent> fulfillments;

  bool get hasAnyFulfillment => lines.any((l) => l.qtyFulfilledMilli > 0);
  bool get isFullyFulfilled =>
      lines.isNotEmpty && lines.every((l) => l.remainingMilli == 0);
  bool get isPartiallyFulfilled => hasAnyFulfillment && !isFullyFulfilled;
  bool get hasRemaining => lines.any((l) => l.remainingMilli > 0);
  int get reservedTotalMilli =>
      lines.fold(0, (sum, line) => sum + line.qtyAllocatedMilli);

  int get deliveredSalesCents =>
      fulfillments.fold(0, (sum, f) => sum + f.saleCents);
  int get deliveredCostCents =>
      fulfillments.fold(0, (sum, f) => sum + f.costCents);
  int get deliveredProfitCents => deliveredSalesCents - deliveredCostCents;

  int get remainingValueCents =>
      lines.fold(0, (sum, line) => sum + line.remainingValueCents);
  int get expectedOrderValueCents => deliveredSalesCents + remainingValueCents;

  /// Estimated stock cost to finish every remaining line. Null when at least
  /// one remaining line has no stock / cost basis yet.
  int? get estimatedRemainingCostCents {
    var total = 0;
    for (final line in lines) {
      if (line.remainingMilli == 0) continue;
      final estimate = line.estimatedRemainingCostCents;
      if (estimate == null) return null;
      total += estimate;
    }
    return total;
  }

  int? get totalEstimatedCostCents {
    final remaining = estimatedRemainingCostCents;
    if (remaining == null) return null;
    return deliveredCostCents + remaining;
  }

  int? get projectedProfitCents {
    final totalCost = totalEstimatedCostCents;
    if (totalCost == null) return null;
    return expectedOrderValueCents - totalCost;
  }
}

class OrderSummary {
  const OrderSummary({
    required this.order,
    required this.lines,
    required this.deliveredSalesCents,
    required this.deliveredCostCents,
  });

  final Order order;
  final List<OrderLineView> lines;
  final int deliveredSalesCents;
  final int deliveredCostCents;

  bool get hasAnyFulfillment => lines.any((l) => l.qtyFulfilledMilli > 0);
  bool get isFullyFulfilled =>
      lines.isNotEmpty && lines.every((l) => l.remainingMilli == 0);
  bool get isPartiallyFulfilled => hasAnyFulfillment && !isFullyFulfilled;
  bool get hasRemaining => lines.any((l) => l.remainingMilli > 0);
  bool get isOpen => order.status == OrderStatus.open;

  List<OrderLineView> get remainingLines =>
      lines.where((l) => l.remainingMilli > 0).toList(growable: false);

  int get remainingValueCents =>
      lines.fold(0, (sum, line) => sum + line.remainingValueCents);
  int get expectedOrderValueCents => deliveredSalesCents + remainingValueCents;
  int get deliveredProfitCents => deliveredSalesCents - deliveredCostCents;

  /// Completion from 0 to 1, averaging each line's fulfilled fraction so
  /// different units are not summed together.
  double get progress {
    if (lines.isEmpty) return 0;
    return lines.fold<double>(0, (sum, line) => sum + line.progress) /
        lines.length;
  }
}

class OrderLineDraft {
  const OrderLineDraft({
    required this.itemId,
    required this.quantityMilli,
    required this.unitPriceCents,
  });

  final int itemId;
  final int quantityMilli;
  final int unitPriceCents;
}

class OrderDraft {
  const OrderDraft({
    required this.dueDate,
    required this.lines,
    this.customerName,
    this.contactId,
    this.contactName,
    this.contactPhone,
    this.instagramHandle,
    this.notes,
  });

  final DateTime dueDate;
  final List<OrderLineDraft> lines;
  final String? customerName;
  final String? contactId;
  final String? contactName;
  final String? contactPhone;
  final String? instagramHandle;
  final String? notes;
}

// ---------------------------------------------------------------------------
// Reports
// ---------------------------------------------------------------------------

class MonthlyItemReport {
  const MonthlyItemReport({
    required this.itemId,
    required this.itemName,
    required this.category,
    required this.unitLabel,
    required this.unitPluralLabel,
    required this.salesCents,
    required this.costCents,
  });

  final int itemId;
  final String itemName;
  final ItemCategory category;
  final String unitLabel;
  final String unitPluralLabel;
  final int salesCents;
  final int costCents;

  int get profitCents => salesCents - costCents;
}

class MonthlyReport {
  const MonthlyReport({
    required this.monthStart,
    required this.salesCents,
    required this.costCents,
    required this.items,
  });

  /// Local first day of the reported month.
  final DateTime monthStart;
  final int salesCents;
  final int costCents;
  final List<MonthlyItemReport> items;

  int get profitCents => salesCents - costCents;
  double? get marginPercent =>
      salesCents == 0 ? null : (profitCents / salesCents) * 100;
  String get monthKey => toMonthKey(monthStart);
}

class BackupPreview {
  const BackupPreview({
    required this.exportedAt,
    required this.itemCount,
    required this.recipeCount,
    required this.orderCount,
    required this.fulfillmentCount,
  });

  final DateTime exportedAt;
  final int itemCount;
  final int recipeCount;
  final int orderCount;
  final int fulfillmentCount;
}
