import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../core/app_exception.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../core/recipes.dart';
import 'app_database.dart';
import 'backup_codec.dart';
import 'models.dart';

/// All reads and writes go through this repository. Mutations run inside a
/// transaction so stock, reservations, fulfilments and orders never diverge.
class ShopRepository {
  ShopRepository(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Database db;
  final DateTime Function() _clock;

  DateTime now() => _clock();

  // -------------------------------------------------------------------------
  // SQL fragments
  // -------------------------------------------------------------------------

  static const String _itemAllocatedExpr =
      "(SELECT COALESCE(SUM(ol.qty_allocated_milli), 0) FROM order_lines ol "
      "JOIN orders o ON o.id = ol.order_id "
      "WHERE ol.item_id = i.id AND o.status = 'open')";

  static const String _lineSelect =
      'SELECT ol.id, ol.order_id, ol.item_id, ol.position, '
      'ol.qty_ordered_milli, ol.qty_allocated_milli, ol.qty_fulfilled_milli, '
      'ol.unit_price_cents, i.name AS item_name, i.category AS item_category, '
      'i.unit_label, i.unit_label_plural, i.allows_fraction, '
      'i.archived_at AS item_archived_at, '
      'i.stock_qty_milli AS item_stock_qty_milli, '
      'i.stock_value_cents AS item_stock_value_cents, '
      '(SELECT COALESCE(SUM(f.sale_cents), 0) FROM fulfillments f '
      ' WHERE f.order_line_id = ol.id) AS delivered_sale_cents, '
      '(SELECT COALESCE(SUM(f.cost_cents), 0) FROM fulfillments f '
      ' WHERE f.order_line_id = ol.id) AS delivered_cost_cents, '
      "(SELECT COALESCE(SUM(a.qty_allocated_milli), 0) FROM order_lines a "
      " JOIN orders ao ON ao.id = a.order_id "
      " WHERE a.item_id = ol.item_id AND ao.status = 'open') "
      'AS item_allocated_total_milli '
      'FROM order_lines ol JOIN items i ON i.id = ol.item_id ';

  // -------------------------------------------------------------------------
  // Inventory reads
  // -------------------------------------------------------------------------

  Future<List<StockItem>> listItems({bool includeArchived = false}) async {
    final rows = await db.rawQuery(
      'SELECT i.*, $_itemAllocatedExpr AS allocated_milli FROM items i '
      '${includeArchived ? '' : 'WHERE i.archived_at IS NULL'}',
    );
    final items = rows.map(_itemFromRow).toList();
    items.sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
    return items;
  }

  Future<StockItem> getItem(int id) async {
    final item = await _loadItem(db, id);
    if (item == null) throw const AppException('item_not_found');
    return item;
  }

  /// Open-order items still awaiting stock, cooking or delivery, with how much
  /// of the remaining demand falls into each bucket. Closed and cancelled
  /// orders and fully delivered items are ignored.
  Future<List<StockNeed>> listStockNeeds() async {
    final rows = await db.rawQuery(
      'SELECT i.id, i.name, i.category, i.unit_label, '
      'i.unit_label_plural, i.allows_fraction, i.stock_qty_milli, '
      'SUM(ol.qty_ordered_milli - ol.qty_fulfilled_milli) AS needed_milli, '
      'SUM(ol.qty_allocated_milli) AS reserved_milli '
      'FROM items i JOIN order_lines ol ON ol.item_id = i.id '
      "JOIN orders o ON o.id = ol.order_id AND o.status = 'open' "
      'GROUP BY i.id '
      'HAVING SUM(ol.qty_ordered_milli - ol.qty_fulfilled_milli) > 0 '
      'ORDER BY i.name COLLATE NOCASE ASC, i.id ASC',
    );
    return rows
        .map(
          (row) => StockNeed(
            itemId: row['id'] as int,
            itemName: row['name'] as String,
            category: ItemCategory.fromCode(row['category'] as String),
            unitLabel: row['unit_label'] as String,
            unitPluralLabel: row['unit_label_plural'] as String,
            allowsFraction: (row['allows_fraction'] as int) == 1,
            neededMilli: row['needed_milli'] as int,
            reservedMilli: row['reserved_milli'] as int,
            onHandMilli: row['stock_qty_milli'] as int,
          ),
        )
        .toList();
  }

  Future<StockItem?> _loadItem(DatabaseExecutor ex, int id) async {
    final rows = await ex.rawQuery(
      'SELECT i.*, $_itemAllocatedExpr AS allocated_milli FROM items i '
      'WHERE i.id = ?',
      [id],
    );
    if (rows.isEmpty) return null;
    return _itemFromRow(rows.first);
  }

  StockItem _itemFromRow(Map<String, Object?> row) {
    return StockItem(
      id: row['id'] as int,
      name: row['name'] as String,
      category: ItemCategory.fromCode(row['category'] as String),
      unitLabel: row['unit_label'] as String,
      unitPluralLabel: row['unit_label_plural'] as String,
      allowsFraction: (row['allows_fraction'] as int) == 1,
      defaultPriceCents: row['default_price_cents'] as int?,
      stockQtyMilli: row['stock_qty_milli'] as int,
      stockValueCents: row['stock_value_cents'] as int,
      allocatedMilli: (row['allocated_milli'] as int?) ?? 0,
      archivedAt: tryParseUtcTimestamp(row['archived_at'] as String?),
      createdAt:
          tryParseUtcTimestamp(row['created_at'] as String?) ?? DateTime.now(),
      updatedAt:
          tryParseUtcTimestamp(row['updated_at'] as String?) ?? DateTime.now(),
    );
  }

  Future<List<ItemAllocation>> listItemAllocations(int itemId) async {
    final rows = await db.rawQuery(
      'SELECT ol.id AS line_id, o.id AS order_id, ol.qty_allocated_milli, '
      'o.due_date, o.customer_name, o.contact_name, o.instagram_handle '
      'FROM order_lines ol JOIN orders o ON o.id = ol.order_id '
      "WHERE ol.item_id = ? AND o.status = 'open' "
      'AND ol.qty_allocated_milli > 0 ORDER BY o.due_date ASC, o.id ASC',
      [itemId],
    );
    return rows.map((row) {
      String? customer = (row['customer_name'] as String?)?.trim();
      if (customer == null || customer.isEmpty) {
        customer = (row['contact_name'] as String?)?.trim();
      }
      if (customer == null || customer.isEmpty) {
        final handle = row['instagram_handle'] as String?;
        customer = handle == null || handle.isEmpty ? null : '@$handle';
      }
      return ItemAllocation(
        lineId: row['line_id'] as int,
        orderId: row['order_id'] as int,
        quantityMilli: row['qty_allocated_milli'] as int,
        dueDate: isoDateToDateTime(row['due_date'] as String),
        customerName: customer,
      );
    }).toList();
  }

  Future<List<ItemMovement>> listItemMovements(int itemId) async {
    final movements = <ItemMovement>[];

    final additions = await db.query(
      'stock_additions',
      where: 'item_id = ?',
      whereArgs: [itemId],
    );
    for (final row in additions) {
      movements.add(
        ItemMovement(
          kind: ItemMovementKind.addition,
          recordId: row['id'] as int,
          quantityDeltaMilli: row['quantity_milli'] as int,
          valueDeltaCents: row['total_cost_cents'] as int,
          occurredOn: isoDateToDateTime(row['added_on'] as String),
          createdAt:
              tryParseUtcTimestamp(row['created_at'] as String) ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          note: row['note'] as String?,
        ),
      );
    }

    final adjustments = await db.query(
      'stock_adjustments',
      where: 'item_id = ?',
      whereArgs: [itemId],
    );
    for (final row in adjustments) {
      final createdAt =
          tryParseUtcTimestamp(row['created_at'] as String) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      movements.add(
        ItemMovement(
          kind: ItemMovementKind.adjustment,
          recordId: row['id'] as int,
          quantityDeltaMilli: row['quantity_delta_milli'] as int,
          valueDeltaCents: row['value_delta_cents'] as int,
          occurredOn: dateOnly(createdAt.toLocal()),
          createdAt: createdAt,
          note: row['reason'] as String?,
        ),
      );
    }

    final fulfillments = await db.rawQuery(
      'SELECT f.id, f.order_id, f.quantity_milli, f.cost_cents, '
      'f.fulfilled_on, f.created_at '
      'FROM fulfillments f JOIN order_lines ol ON ol.id = f.order_line_id '
      'WHERE ol.item_id = ?',
      [itemId],
    );
    for (final row in fulfillments) {
      movements.add(
        ItemMovement(
          kind: ItemMovementKind.fulfillment,
          recordId: row['id'] as int,
          quantityDeltaMilli: -(row['quantity_milli'] as int),
          valueDeltaCents: -(row['cost_cents'] as int),
          occurredOn: isoDateToDateTime(row['fulfilled_on'] as String),
          createdAt:
              tryParseUtcTimestamp(row['created_at'] as String) ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          orderId: row['order_id'] as int,
        ),
      );
    }

    movements.sort((a, b) {
      final byDate = b.occurredOn.compareTo(a.occurredOn);
      if (byDate != 0) return byDate;
      final byCreated = b.createdAt.compareTo(a.createdAt);
      if (byCreated != 0) return byCreated;
      return b.recordId.compareTo(a.recordId);
    });
    return movements;
  }

  // -------------------------------------------------------------------------
  // Inventory writes
  // -------------------------------------------------------------------------

  Future<int> createItem(StockItemDraft draft) async {
    final clean = _cleanItemDraft(draft);
    return db.transaction((txn) async {
      final nowIso = utcNowIso(_clock());
      return txn.insert('items', {
        'name': clean.name,
        'category': clean.category.name,
        'unit_label': clean.unitLabel,
        'unit_label_plural': clean.unitPluralLabel,
        'allows_fraction': clean.allowsFraction ? 1 : 0,
        'default_price_cents': clean.defaultPriceCents,
        'stock_qty_milli': 0,
        'stock_value_cents': 0,
        'archived_at': null,
        'created_at': nowIso,
        'updated_at': nowIso,
      });
    });
  }

  Future<void> updateItem(int id, StockItemDraft draft) async {
    final clean = _cleanItemDraft(draft);
    await db.transaction((txn) async {
      final current = await _loadItem(txn, id);
      if (current == null) throw const AppException('item_not_found');
      if (!clean.allowsFraction) {
        final fractionalLine =
            Sqflite.firstIntValue(
              await txn.rawQuery(
                'SELECT COUNT(*) FROM order_lines WHERE item_id = ? AND ('
                'qty_ordered_milli % 1000 != 0 OR '
                'qty_allocated_milli % 1000 != 0 OR '
                'qty_fulfilled_milli % 1000 != 0)',
                [id],
              ),
            ) ??
            0;
        if (current.stockQtyMilli % kMilli != 0 || fractionalLine > 0) {
          throw const AppException('fraction_required');
        }
      }
      await txn.update(
        'items',
        {
          'name': clean.name,
          'category': clean.category.name,
          'unit_label': clean.unitLabel,
          'unit_label_plural': clean.unitPluralLabel,
          'allows_fraction': clean.allowsFraction ? 1 : 0,
          'default_price_cents': clean.defaultPriceCents,
          'updated_at': utcNowIso(_clock()),
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> setItemArchived(int id, bool archived) async {
    await db.transaction((txn) async {
      final item = await _loadItem(txn, id);
      if (item == null) throw const AppException('item_not_found');
      if (archived) {
        if (item.stockQtyMilli > 0) {
          throw const AppException('item_has_stock');
        }
        if (item.allocatedMilli > 0) {
          throw const AppException('item_has_allocations');
        }
        final openLines =
            Sqflite.firstIntValue(
              await txn.rawQuery(
                'SELECT COUNT(*) FROM order_lines ol '
                'JOIN orders o ON o.id = ol.order_id '
                "WHERE ol.item_id = ? AND o.status = 'open'",
                [id],
              ),
            ) ??
            0;
        if (openLines > 0) throw const AppException('item_has_open_orders');
      }
      await txn.update(
        'items',
        {
          'archived_at': archived ? utcNowIso(_clock()) : null,
          'updated_at': utcNowIso(_clock()),
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<int> addStock(
    int itemId, {
    required int quantityMilli,
    required int totalCostCents,
    required DateTime addedOn,
    String? note,
  }) async {
    if (quantityMilli <= 0) throw const AppException('invalid_quantity');
    if (totalCostCents < 0) throw const AppException('invalid_price');
    final cleanNote = _cleanOptional(note, maxLength: 300);
    return db.transaction((txn) async {
      final item = await _loadItem(txn, itemId);
      if (item == null) throw const AppException('item_not_found');
      if (item.isArchived) throw const AppException('item_archived');
      if (!item.allowsFraction && quantityMilli % kMilli != 0) {
        throw const AppException('invalid_quantity');
      }
      final now = _clock();
      await txn.update(
        'items',
        {
          'stock_qty_milli': item.stockQtyMilli + quantityMilli,
          'stock_value_cents': item.stockValueCents + totalCostCents,
          'updated_at': utcNowIso(now),
        },
        where: 'id = ?',
        whereArgs: [itemId],
      );
      return txn.insert('stock_additions', {
        'item_id': itemId,
        'quantity_milli': quantityMilli,
        'total_cost_cents': totalCostCents,
        'added_on': toIsoDate(addedOn),
        'note': cleanNote,
        'created_at': utcNowIso(now),
      });
    });
  }

  Future<void> correctStock(
    int itemId, {
    required int newQuantityMilli,
    String? reason,
  }) async {
    if (newQuantityMilli < 0) throw const AppException('invalid_quantity');
    final cleanReason = _cleanOptional(reason, maxLength: 300);
    await db.transaction((txn) async {
      final item = await _loadItem(txn, itemId);
      if (item == null) throw const AppException('item_not_found');
      if (item.isArchived) throw const AppException('item_archived');
      if (!item.allowsFraction && newQuantityMilli % kMilli != 0) {
        throw const AppException('invalid_quantity');
      }
      if (newQuantityMilli == item.stockQtyMilli) {
        throw const AppException('no_change');
      }
      if (newQuantityMilli < item.allocatedMilli) {
        throw const AppException('stock_below_reserved');
      }
      final newValue = newQuantityMilli == 0 || item.stockQtyMilli == 0
          ? 0
          : roundDiv(
              item.stockValueCents * newQuantityMilli,
              item.stockQtyMilli,
            );
      final now = _clock();
      await txn.update(
        'items',
        {
          'stock_qty_milli': newQuantityMilli,
          'stock_value_cents': newValue,
          'updated_at': utcNowIso(now),
        },
        where: 'id = ?',
        whereArgs: [itemId],
      );
      await txn.insert('stock_adjustments', {
        'item_id': itemId,
        'quantity_delta_milli': newQuantityMilli - item.stockQtyMilli,
        'value_delta_cents': newValue - item.stockValueCents,
        'reason': cleanReason,
        'created_at': utcNowIso(now),
      });
    });
  }

  StockItemDraft _cleanItemDraft(StockItemDraft draft) {
    final name = draft.name.trim();
    final unit = draft.unitLabel.trim();
    final rawPlural = draft.unitPluralLabel?.trim() ?? '';
    if (name.isEmpty) throw const AppException('name_required');
    if (unit.isEmpty) throw const AppException('unit_required');
    if (name.length > 80) throw const AppException('text_too_long');
    if (unit.length > 24) throw const AppException('text_too_long');
    if (rawPlural.length > 24) throw const AppException('text_too_long');
    final unitPlural = rawPlural.isEmpty ? unit : rawPlural;
    final price = draft.defaultPriceCents;
    if (price != null && price < 0) {
      throw const AppException('invalid_price');
    }
    return StockItemDraft(
      name: name,
      category: draft.category,
      unitLabel: unit,
      unitPluralLabel: unitPlural,
      allowsFraction: draft.allowsFraction,
      defaultPriceCents: price,
    );
  }

  // -------------------------------------------------------------------------
  // Recipes
  // -------------------------------------------------------------------------

  Future<List<Recipe>> listRecipes() async {
    final recipeRows = await db.query('recipes');
    final ingredientRows = await db.query(
      'recipe_ingredients',
      orderBy: 'recipe_id ASC, position ASC, id ASC',
    );
    final ingredientsByRecipe = <int, List<RecipeIngredient>>{};
    for (final row in ingredientRows) {
      final ingredient = _recipeIngredientFromRow(row);
      ingredientsByRecipe
          .putIfAbsent(ingredient.recipeId, () => [])
          .add(ingredient);
    }
    final recipes = recipeRows
        .map(
          (row) => _recipeFromRow(
            row,
            ingredientsByRecipe[row['id'] as int] ?? const [],
          ),
        )
        .toList();
    recipes.sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
    return recipes;
  }

  Future<Recipe> getRecipe(int id) async {
    final recipe = await _loadRecipe(db, id);
    if (recipe == null) throw const AppException('recipe_not_found');
    return recipe;
  }

  Future<Recipe?> _loadRecipe(DatabaseExecutor ex, int id) async {
    final rows = await ex.query('recipes', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final ingredientRows = await ex.query(
      'recipe_ingredients',
      where: 'recipe_id = ?',
      whereArgs: [id],
      orderBy: 'position ASC, id ASC',
    );
    return _recipeFromRow(
      rows.first,
      ingredientRows.map(_recipeIngredientFromRow).toList(),
    );
  }

  Recipe _recipeFromRow(
    Map<String, Object?> row,
    List<RecipeIngredient> ingredients,
  ) {
    return Recipe(
      id: row['id'] as int,
      name: row['name'] as String,
      notes: row['notes'] as String?,
      basis: RecipeBasis.fromCode(row['basis'] as String),
      baseYieldMilli: row['base_yield_milli'] as int,
      yieldUnitLabel: row['yield_unit_label'] as String,
      yieldUnitPluralLabel: row['yield_unit_plural'] as String,
      baseDiameterMm: row['base_diameter_mm'] as int?,
      ingredients: ingredients,
      createdAt:
          tryParseUtcTimestamp(row['created_at'] as String?) ?? DateTime.now(),
      updatedAt:
          tryParseUtcTimestamp(row['updated_at'] as String?) ?? DateTime.now(),
    );
  }

  RecipeIngredient _recipeIngredientFromRow(Map<String, Object?> row) {
    return RecipeIngredient(
      id: row['id'] as int,
      recipeId: row['recipe_id'] as int,
      position: row['position'] as int,
      name: row['name'] as String,
      quantityMilli: row['quantity_milli'] as int,
      unitLabel: row['unit_label'] as String,
    );
  }

  Future<int> createRecipe(RecipeDraft draft) {
    final clean = _cleanRecipeDraft(draft);
    return db.transaction((txn) async {
      final nowIso = utcNowIso(_clock());
      final id = await txn.insert('recipes', {
        'name': clean.name,
        'notes': clean.notes,
        'basis': clean.basis.name,
        'base_yield_milli': clean.baseYieldMilli,
        'yield_unit_label': clean.yieldUnitLabel,
        'yield_unit_plural': clean.yieldUnitPluralLabel,
        'base_diameter_mm': clean.baseDiameterMm,
        'created_at': nowIso,
        'updated_at': nowIso,
      });
      await _insertRecipeIngredients(txn, id, clean.ingredients);
      return id;
    });
  }

  Future<void> updateRecipe(int id, RecipeDraft draft) async {
    final clean = _cleanRecipeDraft(draft);
    await db.transaction((txn) async {
      final existing = await txn.query(
        'recipes',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [id],
      );
      if (existing.isEmpty) throw const AppException('recipe_not_found');
      await txn.update(
        'recipes',
        {
          'name': clean.name,
          'notes': clean.notes,
          'basis': clean.basis.name,
          'base_yield_milli': clean.baseYieldMilli,
          'yield_unit_label': clean.yieldUnitLabel,
          'yield_unit_plural': clean.yieldUnitPluralLabel,
          'base_diameter_mm': clean.baseDiameterMm,
          'updated_at': utcNowIso(_clock()),
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.delete(
        'recipe_ingredients',
        where: 'recipe_id = ?',
        whereArgs: [id],
      );
      await _insertRecipeIngredients(txn, id, clean.ingredients);
    });
  }

  Future<void> deleteRecipe(int id) async {
    await db.transaction((txn) async {
      final deleted = await txn.delete(
        'recipes',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (deleted == 0) throw const AppException('recipe_not_found');
    });
  }

  Future<void> _insertRecipeIngredients(
    DatabaseExecutor ex,
    int recipeId,
    List<RecipeIngredientDraft> ingredients,
  ) async {
    for (var i = 0; i < ingredients.length; i++) {
      final ingredient = ingredients[i];
      await ex.insert('recipe_ingredients', {
        'recipe_id': recipeId,
        'position': i,
        'name': ingredient.name,
        'quantity_milli': ingredient.quantityMilli,
        'unit_label': ingredient.unitLabel,
      });
    }
  }

  RecipeDraft _cleanRecipeDraft(RecipeDraft draft) {
    final name = draft.name.trim();
    if (name.isEmpty) throw const AppException('recipe_name_required');
    if (name.length > 80) throw const AppException('text_too_long');
    final notes = _cleanOptional(draft.notes, maxLength: 500);
    if (draft.ingredients.isEmpty) {
      throw const AppException('recipe_ingredients_required');
    }
    final ingredients = <RecipeIngredientDraft>[];
    for (final ingredient in draft.ingredients) {
      final ingredientName = ingredient.name.trim();
      final ingredientUnit = ingredient.unitLabel.trim();
      if (ingredientName.isEmpty ||
          ingredientUnit.isEmpty ||
          ingredient.quantityMilli <= 0) {
        throw const AppException('recipe_ingredient_invalid');
      }
      if (ingredientName.length > 80 || ingredientUnit.length > 24) {
        throw const AppException('text_too_long');
      }
      ingredients.add(
        RecipeIngredientDraft(
          name: ingredientName,
          quantityMilli: ingredient.quantityMilli,
          unitLabel: ingredientUnit,
        ),
      );
    }

    switch (draft.basis) {
      case RecipeBasis.units:
        if (draft.baseYieldMilli <= 0) {
          throw const AppException('recipe_yield_invalid');
        }
        final unitLabel = draft.yieldUnitLabel.trim();
        final plural = draft.yieldUnitPluralLabel.trim();
        if (unitLabel.isEmpty) {
          throw const AppException('recipe_unit_required');
        }
        if (unitLabel.length > 24 || plural.length > 24) {
          throw const AppException('text_too_long');
        }
        if (draft.baseDiameterMm != null) {
          throw const AppException('recipe_diameter_invalid');
        }
        return RecipeDraft(
          name: name,
          notes: notes,
          basis: RecipeBasis.units,
          baseYieldMilli: draft.baseYieldMilli,
          yieldUnitLabel: unitLabel,
          yieldUnitPluralLabel: plural.isEmpty ? unitLabel : plural,
          baseDiameterMm: null,
          ingredients: ingredients,
        );
      case RecipeBasis.roundCake:
        if (draft.baseYieldMilli <= 0 || draft.baseYieldMilli % kMilli != 0) {
          throw const AppException('recipe_cake_count_invalid');
        }
        final diameter = draft.baseDiameterMm;
        if (diameter == null || diameter <= 0 || diameter > kMaxDiameterMm) {
          throw const AppException('recipe_diameter_invalid');
        }
        return RecipeDraft(
          name: name,
          notes: notes,
          basis: RecipeBasis.roundCake,
          baseYieldMilli: draft.baseYieldMilli,
          baseDiameterMm: diameter,
          ingredients: ingredients,
        );
    }
  }

  // -------------------------------------------------------------------------
  // Orders
  // -------------------------------------------------------------------------

  Future<int> createOrder(OrderDraft draft) {
    return db.transaction((txn) async {
      final details = _cleanOrderDetails(draft);
      final lines = await _cleanAndValidateLines(txn, draft.lines);
      final nowIso = utcNowIso(_clock());
      final orderId = await txn.insert('orders', {
        ...details,
        'status': OrderStatus.open.name,
        'created_at': nowIso,
        'updated_at': nowIso,
        'closed_at': null,
        'cancelled_at': null,
      });
      for (var i = 0; i < lines.length; i++) {
        await txn.insert('order_lines', {
          'order_id': orderId,
          'item_id': lines[i].itemId,
          'position': i,
          'qty_ordered_milli': lines[i].quantityMilli,
          'qty_allocated_milli': 0,
          'qty_fulfilled_milli': 0,
          'unit_price_cents': lines[i].unitPriceCents,
        });
      }
      return orderId;
    });
  }

  Future<void> updateOrder(int orderId, OrderDraft draft) {
    return db.transaction((txn) async {
      final order = await _loadOrder(txn, orderId);
      if (order == null) throw const AppException('order_not_found');
      if (order.status != OrderStatus.open) {
        throw const AppException('order_not_open');
      }
      final details = _cleanOrderDetails(draft);
      await txn.update(
        'orders',
        {...details, 'updated_at': utcNowIso(_clock())},
        where: 'id = ?',
        whereArgs: [orderId],
      );
      final fulfilledCount =
          Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COUNT(*) FROM fulfillments WHERE order_id = ?',
              [orderId],
            ),
          ) ??
          0;
      if (fulfilledCount == 0) {
        // No delivery has been recorded, so lines can be edited. Existing
        // reservations are kept for items that stay on the order, capped at
        // the new ordered quantity. Removed items release their reservations.
        final lines = await _cleanAndValidateLines(txn, draft.lines);
        final existingRows = await txn.query(
          'order_lines',
          where: 'order_id = ?',
          whereArgs: [orderId],
        );
        final existingByItem = <int, Map<String, Object?>>{
          for (final row in existingRows) row['item_id'] as int: row,
        };
        final keptIds = <int>{};
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          final existing = existingByItem[line.itemId];
          if (existing != null) {
            final existingId = existing['id'] as int;
            final oldAllocated = existing['qty_allocated_milli'] as int;
            final carriedAllocation = oldAllocated < line.quantityMilli
                ? oldAllocated
                : line.quantityMilli;
            await txn.update(
              'order_lines',
              {
                'position': i,
                'qty_ordered_milli': line.quantityMilli,
                'qty_allocated_milli': carriedAllocation,
                'unit_price_cents': line.unitPriceCents,
              },
              where: 'id = ?',
              whereArgs: [existingId],
            );
            keptIds.add(existingId);
          } else {
            await txn.insert('order_lines', {
              'order_id': orderId,
              'item_id': line.itemId,
              'position': i,
              'qty_ordered_milli': line.quantityMilli,
              'qty_allocated_milli': 0,
              'qty_fulfilled_milli': 0,
              'unit_price_cents': line.unitPriceCents,
            });
          }
        }
        for (final row in existingRows) {
          final id = row['id'] as int;
          if (!keptIds.contains(id)) {
            await txn.delete('order_lines', where: 'id = ?', whereArgs: [id]);
          }
        }
      }
    });
  }

  Future<void> setLineAllocation(int lineId, int targetMilli) {
    return db.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT ol.*, o.status AS order_status FROM order_lines ol '
        'JOIN orders o ON o.id = ol.order_id WHERE ol.id = ?',
        [lineId],
      );
      if (rows.isEmpty) throw const AppException('line_not_found');
      final row = rows.first;
      if (OrderStatus.fromCode(row['order_status'] as String) !=
          OrderStatus.open) {
        throw const AppException('order_not_open');
      }
      if (targetMilli < 0) throw const AppException('invalid_quantity');
      final orderId = row['order_id'] as int;
      final itemId = row['item_id'] as int;
      final ordered = row['qty_ordered_milli'] as int;
      final fulfilled = row['qty_fulfilled_milli'] as int;
      final allocated = row['qty_allocated_milli'] as int;
      final remaining = ordered - fulfilled;
      if (targetMilli > remaining) {
        throw const AppException('exceeds_remaining');
      }
      if (targetMilli == allocated) return;
      final delta = targetMilli - allocated;
      if (delta > 0) {
        final item = await _loadItem(txn, itemId);
        if (item == null) throw const AppException('item_not_found');
        if (item.isArchived) throw const AppException('item_archived');
        if (delta > item.availableMilli) {
          throw const AppException('insufficient_stock');
        }
      }
      final nowIso = utcNowIso(_clock());
      await txn.update(
        'order_lines',
        {'qty_allocated_milli': targetMilli},
        where: 'id = ?',
        whereArgs: [lineId],
      );
      await txn.update(
        'orders',
        {'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  Future<void> deliverLine(
    int lineId, {
    required int quantityMilli,
    required DateTime fulfilledOn,
  }) {
    return db.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT ol.*, o.status AS order_status FROM order_lines ol '
        'JOIN orders o ON o.id = ol.order_id WHERE ol.id = ?',
        [lineId],
      );
      if (rows.isEmpty) throw const AppException('line_not_found');
      final row = rows.first;
      if (OrderStatus.fromCode(row['order_status'] as String) !=
          OrderStatus.open) {
        throw const AppException('order_not_open');
      }
      if (quantityMilli <= 0) throw const AppException('invalid_quantity');
      final orderId = row['order_id'] as int;
      final itemId = row['item_id'] as int;
      final ordered = row['qty_ordered_milli'] as int;
      final fulfilled = row['qty_fulfilled_milli'] as int;
      final allocated = row['qty_allocated_milli'] as int;
      final unitPrice = row['unit_price_cents'] as int;
      final remaining = ordered - fulfilled;
      if (quantityMilli > remaining) {
        throw const AppException('exceeds_remaining');
      }
      final item = await _loadItem(txn, itemId);
      if (item == null) throw const AppException('item_not_found');
      if (!item.allowsFraction && quantityMilli % kMilli != 0) {
        throw const AppException('invalid_quantity');
      }
      // This line may use its own reservation plus stock unreserved by any
      // other open line; other orders' reservations are protected.
      final usable = allocated + item.availableMilli;
      if (quantityMilli > usable) {
        throw const AppException('insufficient_stock');
      }

      final saleCents = lineAmountCents(unitPrice, quantityMilli);
      final costCents = poolCostCents(
        valueCents: item.stockValueCents,
        takeMilli: quantityMilli,
        totalMilli: item.stockQtyMilli,
      );
      final consumedAllocation = quantityMilli < allocated
          ? quantityMilli
          : allocated;
      final now = _clock();
      final nowIso = utcNowIso(now);

      await txn.update(
        'items',
        {
          'stock_qty_milli': item.stockQtyMilli - quantityMilli,
          'stock_value_cents': item.stockValueCents - costCents,
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: [itemId],
      );
      await txn.update(
        'order_lines',
        {
          'qty_allocated_milli': allocated - consumedAllocation,
          'qty_fulfilled_milli': fulfilled + quantityMilli,
        },
        where: 'id = ?',
        whereArgs: [lineId],
      );
      await txn.insert('fulfillments', {
        'order_id': orderId,
        'order_line_id': lineId,
        'quantity_milli': quantityMilli,
        'sale_cents': saleCents,
        'cost_cents': costCents,
        'fulfilled_on': toIsoDate(fulfilledOn),
        'created_at': nowIso,
      });
      await txn.update(
        'orders',
        {'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  Future<void> undoLastFulfillment(int orderId) {
    return db.transaction((txn) async {
      final order = await _loadOrder(txn, orderId);
      if (order == null) throw const AppException('order_not_found');
      if (order.status != OrderStatus.open) {
        throw const AppException('order_not_open');
      }
      final rows = await txn.rawQuery(
        'SELECT f.*, ol.item_id FROM fulfillments f '
        'JOIN order_lines ol ON ol.id = f.order_line_id '
        'WHERE f.order_id = ? ORDER BY f.id DESC LIMIT 1',
        [orderId],
      );
      if (rows.isEmpty) throw const AppException('no_fulfillment_to_undo');
      final row = rows.first;
      final fulfillmentId = row['id'] as int;
      final lineId = row['order_line_id'] as int;
      final itemId = row['item_id'] as int;
      final qty = row['quantity_milli'] as int;
      final cost = row['cost_cents'] as int;
      final item = await _loadItem(txn, itemId);
      if (item == null) throw const AppException('item_not_found');
      final nowIso = utcNowIso(_clock());
      await txn.update(
        'items',
        {
          'stock_qty_milli': item.stockQtyMilli + qty,
          'stock_value_cents': item.stockValueCents + cost,
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: [itemId],
      );
      await txn.rawUpdate(
        'UPDATE order_lines SET qty_fulfilled_milli = qty_fulfilled_milli - ? '
        'WHERE id = ?',
        [qty, lineId],
      );
      await txn.delete(
        'fulfillments',
        where: 'id = ?',
        whereArgs: [fulfillmentId],
      );
      await txn.update(
        'orders',
        {'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  Future<void> closeOrder(int orderId) {
    return db.transaction((txn) async {
      final order = await _loadOrder(txn, orderId);
      if (order == null) throw const AppException('order_not_found');
      if (order.status != OrderStatus.open) {
        throw const AppException('order_not_open');
      }
      final nowIso = utcNowIso(_clock());
      await txn.update(
        'order_lines',
        {'qty_allocated_milli': 0},
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
      await txn.update(
        'orders',
        {
          'status': OrderStatus.closed.name,
          'closed_at': nowIso,
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  Future<void> cancelOrder(int orderId) {
    return db.transaction((txn) async {
      final order = await _loadOrder(txn, orderId);
      if (order == null) throw const AppException('order_not_found');
      if (order.status != OrderStatus.open) {
        throw const AppException('order_not_open');
      }
      final fulfillments =
          Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COUNT(*) FROM fulfillments WHERE order_id = ?',
              [orderId],
            ),
          ) ??
          0;
      if (fulfillments > 0) {
        throw const AppException('cannot_cancel_fulfilled');
      }
      final nowIso = utcNowIso(_clock());
      await txn.update(
        'order_lines',
        {'qty_allocated_milli': 0},
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
      await txn.update(
        'orders',
        {
          'status': OrderStatus.cancelled.name,
          'cancelled_at': nowIso,
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  Future<OrderDetail> getOrderDetail(int orderId) async {
    final order = await _loadOrder(db, orderId);
    if (order == null) throw const AppException('order_not_found');
    final lines = await _linesForOrder(db, orderId);
    final fulfillments = await _fulfillmentsForOrder(db, orderId);
    return OrderDetail(order: order, lines: lines, fulfillments: fulfillments);
  }

  Future<List<OrderSummary>> listOrderSummaries({
    String search = '',
    OrderFilter filter = OrderFilter.all,
  }) async {
    final orderRows = await db.query('orders');
    final lineRows = await db.rawQuery(_lineSelect);
    final sumRows = await db.rawQuery(
      'SELECT order_id, COALESCE(SUM(sale_cents), 0) AS sales, '
      'COALESCE(SUM(cost_cents), 0) AS cost '
      'FROM fulfillments GROUP BY order_id',
    );
    final linesByOrder = <int, List<OrderLineView>>{};
    for (final row in lineRows) {
      final line = _lineFromRow(row);
      linesByOrder.putIfAbsent(line.orderId, () => []).add(line);
    }
    for (final list in linesByOrder.values) {
      list.sort((a, b) {
        final byPos = a.position.compareTo(b.position);
        return byPos != 0 ? byPos : a.id.compareTo(b.id);
      });
    }
    final sumsByOrder = <int, (int, int)>{};
    for (final row in sumRows) {
      sumsByOrder[row['order_id'] as int] = (
        row['sales'] as int,
        row['cost'] as int,
      );
    }

    final tokens = search
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    final summaries = <OrderSummary>[];
    for (final row in orderRows) {
      final order = _orderFromRow(row);
      final lines = linesByOrder[order.id] ?? const <OrderLineView>[];
      final sums = sumsByOrder[order.id] ?? (0, 0);
      final summary = OrderSummary(
        order: order,
        lines: lines,
        deliveredSalesCents: sums.$1,
        deliveredCostCents: sums.$2,
      );
      if (!_matchesFilter(summary, filter)) continue;
      if (tokens.isNotEmpty) {
        final haystack = order.searchText;
        if (!tokens.every(haystack.contains)) continue;
      }
      summaries.add(summary);
    }

    summaries.sort((a, b) {
      final aOpen = a.order.status == OrderStatus.open;
      final bOpen = b.order.status == OrderStatus.open;
      if (aOpen != bOpen) return aOpen ? -1 : 1;
      if (aOpen) {
        final byDue = a.order.dueDate.compareTo(b.order.dueDate);
        if (byDue != 0) return byDue;
        return a.order.id.compareTo(b.order.id);
      }
      final aDate =
          a.order.closedAt ?? a.order.cancelledAt ?? a.order.updatedAt;
      final bDate =
          b.order.closedAt ?? b.order.cancelledAt ?? b.order.updatedAt;
      final byDate = bDate.compareTo(aDate);
      if (byDate != 0) return byDate;
      return b.order.id.compareTo(a.order.id);
    });
    return summaries;
  }

  bool _matchesFilter(OrderSummary summary, OrderFilter filter) {
    return switch (filter) {
      OrderFilter.all => true,
      OrderFilter.active => summary.order.status == OrderStatus.open,
      OrderFilter.partial =>
        summary.order.status == OrderStatus.open &&
            summary.isPartiallyFulfilled,
      OrderFilter.closed => summary.order.status == OrderStatus.closed,
      OrderFilter.cancelled => summary.order.status == OrderStatus.cancelled,
    };
  }

  Future<Order?> _loadOrder(DatabaseExecutor ex, int id) async {
    final rows = await ex.query('orders', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return _orderFromRow(rows.first);
  }

  Order _orderFromRow(Map<String, Object?> row) {
    return Order(
      id: row['id'] as int,
      status: OrderStatus.fromCode(row['status'] as String),
      customerName: row['customer_name'] as String?,
      contactId: row['contact_id'] as String?,
      contactName: row['contact_name'] as String?,
      contactPhone: row['contact_phone'] as String?,
      instagramHandle: row['instagram_handle'] as String?,
      dueDate: isoDateToDateTime(row['due_date'] as String),
      notes: row['notes'] as String?,
      createdAt:
          tryParseUtcTimestamp(row['created_at'] as String?) ?? DateTime.now(),
      updatedAt:
          tryParseUtcTimestamp(row['updated_at'] as String?) ?? DateTime.now(),
      closedAt: tryParseUtcTimestamp(row['closed_at'] as String?),
      cancelledAt: tryParseUtcTimestamp(row['cancelled_at'] as String?),
    );
  }

  Future<List<OrderLineView>> _linesForOrder(
    DatabaseExecutor ex,
    int orderId,
  ) async {
    final rows = await ex.rawQuery(
      '$_lineSelect WHERE ol.order_id = ? ORDER BY ol.position ASC, ol.id ASC',
      [orderId],
    );
    return rows.map(_lineFromRow).toList();
  }

  OrderLineView _lineFromRow(Map<String, Object?> row) {
    return OrderLineView(
      id: row['id'] as int,
      orderId: row['order_id'] as int,
      itemId: row['item_id'] as int,
      position: row['position'] as int,
      itemName: row['item_name'] as String,
      itemCategory: ItemCategory.fromCode(row['item_category'] as String),
      unitLabel: row['unit_label'] as String,
      unitPluralLabel: row['unit_label_plural'] as String,
      allowsFraction: (row['allows_fraction'] as int) == 1,
      itemArchived: row['item_archived_at'] != null,
      qtyOrderedMilli: row['qty_ordered_milli'] as int,
      qtyAllocatedMilli: row['qty_allocated_milli'] as int,
      qtyFulfilledMilli: row['qty_fulfilled_milli'] as int,
      unitPriceCents: row['unit_price_cents'] as int,
      deliveredSaleCents: row['delivered_sale_cents'] as int,
      deliveredCostCents: row['delivered_cost_cents'] as int,
      itemStockQtyMilli: row['item_stock_qty_milli'] as int,
      itemStockValueCents: row['item_stock_value_cents'] as int,
      itemAllocatedTotalMilli: row['item_allocated_total_milli'] as int,
    );
  }

  Future<List<FulfillmentEvent>> _fulfillmentsForOrder(
    DatabaseExecutor ex,
    int orderId,
  ) async {
    final rows = await ex.rawQuery(
      'SELECT f.id, f.order_id, f.order_line_id, f.quantity_milli, '
      'f.sale_cents, f.cost_cents, f.fulfilled_on, f.created_at, '
      'ol.item_id, i.name AS item_name, i.unit_label, '
      'i.unit_label_plural, i.allows_fraction '
      'FROM fulfillments f JOIN order_lines ol ON ol.id = f.order_line_id '
      'JOIN items i ON i.id = ol.item_id '
      'WHERE f.order_id = ? ORDER BY f.id ASC',
      [orderId],
    );
    return rows
        .map(
          (row) => FulfillmentEvent(
            id: row['id'] as int,
            orderId: row['order_id'] as int,
            orderLineId: row['order_line_id'] as int,
            itemId: row['item_id'] as int,
            itemName: row['item_name'] as String,
            unitLabel: row['unit_label'] as String,
            unitPluralLabel: row['unit_label_plural'] as String,
            allowsFraction: (row['allows_fraction'] as int) == 1,
            quantityMilli: row['quantity_milli'] as int,
            saleCents: row['sale_cents'] as int,
            costCents: row['cost_cents'] as int,
            fulfilledOn: isoDateToDateTime(row['fulfilled_on'] as String),
            createdAt:
                tryParseUtcTimestamp(row['created_at'] as String) ??
                DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          ),
        )
        .toList();
  }

  Map<String, Object?> _cleanOrderDetails(OrderDraft draft) {
    return {
      'customer_name': _cleanOptional(draft.customerName, maxLength: 120),
      'contact_id': _cleanOptional(draft.contactId, maxLength: 300),
      'contact_name': _cleanOptional(draft.contactName, maxLength: 120),
      'contact_phone': _cleanOptional(draft.contactPhone, maxLength: 40),
      'instagram_handle': normalizeInstagram(draft.instagramHandle),
      'due_date': toIsoDate(draft.dueDate),
      'notes': _cleanOptional(draft.notes, maxLength: 1000),
    };
  }

  Future<List<OrderLineDraft>> _cleanAndValidateLines(
    DatabaseExecutor ex,
    List<OrderLineDraft> lines,
  ) async {
    if (lines.isEmpty) throw const AppException('empty_order');
    final seen = <int>{};
    final cleaned = <OrderLineDraft>[];
    for (final line in lines) {
      if (!seen.add(line.itemId)) {
        throw const AppException('duplicate_item');
      }
      if (line.quantityMilli <= 0) {
        throw const AppException('invalid_quantity');
      }
      if (line.unitPriceCents < 0) {
        throw const AppException('invalid_price');
      }
      final item = await _loadItem(ex, line.itemId);
      if (item == null) throw const AppException('item_not_found');
      if (item.isArchived) throw const AppException('item_archived');
      if (!item.allowsFraction && line.quantityMilli % kMilli != 0) {
        throw const AppException('invalid_quantity');
      }
      cleaned.add(
        OrderLineDraft(
          itemId: line.itemId,
          quantityMilli: line.quantityMilli,
          unitPriceCents: line.unitPriceCents,
        ),
      );
    }
    return cleaned;
  }

  /// Accepts `@handle`, `handle`, or an instagram.com profile URL.
  static String? normalizeInstagram(String? raw) {
    if (raw == null) return null;
    var value = raw.trim();
    if (value.isEmpty) return null;
    final lower = value.toLowerCase();
    if (lower.contains('instagram.com')) {
      var candidate = value;
      if (!candidate.contains('://')) candidate = 'https://$candidate';
      final uri = Uri.tryParse(candidate);
      if (uri == null) throw const AppException('invalid_instagram');
      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segments.isEmpty) throw const AppException('invalid_instagram');
      value = segments.first;
    }
    value = value.replaceFirst(RegExp(r'^@+'), '');
    if (!RegExp(r'^[A-Za-z0-9._]{1,30}$').hasMatch(value)) {
      throw const AppException('invalid_instagram');
    }
    return value;
  }

  String? _cleanOptional(String? value, {required int maxLength}) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxLength) {
      throw const AppException('text_too_long');
    }
    return trimmed;
  }

  /// Distinct customer snapshots from recent orders, newest first, for
  /// reusing a regular customer's details on a new order.
  Future<List<CustomerSnapshot>> listRecentCustomers({int limit = 30}) async {
    final rows = await db.query('orders', orderBy: 'updated_at DESC, id DESC');
    final seen = <String>{};
    final customers = <CustomerSnapshot>[];
    for (final row in rows) {
      final order = _orderFromRow(row);
      final name = order.customerName?.trim();
      final contactName = order.contactName?.trim();
      final phone = order.contactPhone?.trim();
      final handle = order.instagramHandle?.trim();
      final contactId = order.contactId?.trim();
      final hasName = (name ?? '').isNotEmpty;
      final hasContactName = (contactName ?? '').isNotEmpty;
      final hasPhone = (phone ?? '').isNotEmpty;
      final hasHandle = (handle ?? '').isNotEmpty;
      if (!hasName && !hasContactName && !hasPhone && !hasHandle) continue;
      final key = (contactId ?? '').isNotEmpty
          ? 'c:${contactId!.toLowerCase()}'
          : hasHandle
          ? 'i:${handle!.toLowerCase()}'
          : hasPhone
          ? 'p:$phone'
          : 'n:${(name ?? contactName)!.toLowerCase()}';
      if (!seen.add(key)) continue;
      customers.add(
        CustomerSnapshot(
          customerName: hasName ? name : null,
          contactId: (contactId ?? '').isEmpty ? null : contactId,
          contactName: hasContactName ? contactName : null,
          contactPhone: hasPhone ? phone : null,
          instagramHandle: hasHandle ? handle : null,
          lastOrderId: order.id,
        ),
      );
      if (customers.length >= limit) break;
    }
    return customers;
  }

  // -------------------------------------------------------------------------
  // Reports
  // -------------------------------------------------------------------------

  Future<MonthlyReport> monthlyReport(DateTime month) async {
    final start = monthStart(month);
    final next = addMonths(start, 1);
    final from = toIsoDate(start);
    final to = toIsoDate(next);
    final totals = await db.rawQuery(
      'SELECT COALESCE(SUM(sale_cents), 0) AS sales, '
      'COALESCE(SUM(cost_cents), 0) AS cost FROM fulfillments '
      'WHERE fulfilled_on >= ? AND fulfilled_on < ?',
      [from, to],
    );
    final totalsRow = totals.first;
    final itemRows = await db.rawQuery(
      'SELECT ol.item_id AS item_id, i.name AS item_name, '
      'i.category AS item_category, i.unit_label AS unit_label, '
      'i.unit_label_plural AS unit_label_plural, '
      'SUM(f.sale_cents) AS sales, SUM(f.cost_cents) AS cost '
      'FROM fulfillments f JOIN order_lines ol ON ol.id = f.order_line_id '
      'JOIN items i ON i.id = ol.item_id '
      'WHERE f.fulfilled_on >= ? AND f.fulfilled_on < ? '
      'GROUP BY ol.item_id, i.name, i.category, i.unit_label, '
      'i.unit_label_plural '
      'ORDER BY sales DESC, i.name COLLATE NOCASE ASC',
      [from, to],
    );
    return MonthlyReport(
      monthStart: start,
      salesCents: totalsRow['sales'] as int,
      costCents: totalsRow['cost'] as int,
      items: itemRows
          .map(
            (row) => MonthlyItemReport(
              itemId: row['item_id'] as int,
              itemName: row['item_name'] as String,
              category: ItemCategory.fromCode(row['item_category'] as String),
              unitLabel: row['unit_label'] as String,
              unitPluralLabel: row['unit_label_plural'] as String,
              salesCents: row['sales'] as int,
              costCents: row['cost'] as int,
            ),
          )
          .toList(),
    );
  }

  Future<List<MonthlyReport>> allMonthlyReports() async {
    final rows = await db.rawQuery(
      'SELECT substr(fulfilled_on, 1, 7) AS month, '
      'SUM(sale_cents) AS sales, SUM(cost_cents) AS cost '
      'FROM fulfillments GROUP BY month ORDER BY month ASC',
    );
    return rows
        .map(
          (row) => MonthlyReport(
            monthStart: isoDateToDateTime('${row['month']}-01'),
            salesCents: row['sales'] as int,
            costCents: row['cost'] as int,
            items: const [],
          ),
        )
        .toList();
  }

  // -------------------------------------------------------------------------
  // Settings
  // -------------------------------------------------------------------------

  Future<String?> getSetting(String key) async {
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    await db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // -------------------------------------------------------------------------
  // Backup
  // -------------------------------------------------------------------------

  Future<String> exportBackupJson() async {
    final data = <String, List<Map<String, Object?>>>{};
    for (final table in AppDatabase.tableColumns.keys) {
      final rows = await db.query(
        table,
        columns: AppDatabase.tableColumns[table],
        orderBy: table == 'settings' ? 'key ASC' : 'id ASC',
      );
      data[table] = rows
          .map((row) => Map<String, Object?>.from(row))
          .toList(growable: false);
    }
    final root = <String, Object?>{
      'format': BackupCodec.formatName,
      'schemaVersion': BackupCodec.formatVersion,
      'exportedAt': utcNowIso(_clock()),
      'data': data,
    };
    return const JsonEncoder.withIndent('  ').convert(root);
  }

  BackupPreview previewBackup(String raw) =>
      BackupCodec.decodeAndValidate(raw).preview;

  Future<void> restoreBackup(String raw) async {
    final bundle = BackupCodec.decodeAndValidate(raw);
    try {
      await db.transaction((txn) async {
        for (final table in AppDatabase.tablesInDeleteOrder) {
          await txn.delete(table);
        }
        // Keep AUTOINCREMENT ids from the backup exact.
        await txn.delete('sqlite_sequence');
        for (final table in AppDatabase.tablesInRestoreOrder) {
          final columns = AppDatabase.tableColumns[table]!;
          for (final row in bundle.tables[table]!) {
            await txn.insert(table, {
              for (final column in columns) column: row[column],
            });
          }
        }
      });
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException('invalid_backup');
    }
  }
}
