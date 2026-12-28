import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Owns the SQLite file and schema. Version 1 was the initial schema;
/// version 2 adds plural unit labels on items; version 3 adds recipes and
/// their ingredient lines. Future versions add sequential migration steps in
/// [_migrate].
class AppDatabase {
  AppDatabase._();

  static const int schemaVersion = 3;
  static const String fileName = 'sweet_whisk.db';

  /// Column order is shared by backup export/import and must stay stable.
  static const Map<String, List<String>> tableColumns = {
    'items': [
      'id',
      'name',
      'category',
      'unit_label',
      'unit_label_plural',
      'allows_fraction',
      'default_price_cents',
      'stock_qty_milli',
      'stock_value_cents',
      'archived_at',
      'created_at',
      'updated_at',
    ],
    'recipes': [
      'id',
      'name',
      'notes',
      'basis',
      'base_yield_milli',
      'yield_unit_label',
      'yield_unit_plural',
      'base_diameter_mm',
      'created_at',
      'updated_at',
    ],
    'recipe_ingredients': [
      'id',
      'recipe_id',
      'position',
      'name',
      'quantity_milli',
      'unit_label',
    ],
    'stock_additions': [
      'id',
      'item_id',
      'quantity_milli',
      'total_cost_cents',
      'added_on',
      'note',
      'created_at',
    ],
    'stock_adjustments': [
      'id',
      'item_id',
      'quantity_delta_milli',
      'value_delta_cents',
      'reason',
      'created_at',
    ],
    'orders': [
      'id',
      'status',
      'customer_name',
      'contact_id',
      'contact_name',
      'contact_phone',
      'instagram_handle',
      'due_date',
      'notes',
      'created_at',
      'updated_at',
      'closed_at',
      'cancelled_at',
    ],
    'order_lines': [
      'id',
      'order_id',
      'item_id',
      'position',
      'qty_ordered_milli',
      'qty_allocated_milli',
      'qty_fulfilled_milli',
      'unit_price_cents',
    ],
    'fulfillments': [
      'id',
      'order_id',
      'order_line_id',
      'quantity_milli',
      'sale_cents',
      'cost_cents',
      'fulfilled_on',
      'created_at',
    ],
    'settings': ['key', 'value'],
  };

  static const List<String> tablesInRestoreOrder = [
    'items',
    'recipes',
    'recipe_ingredients',
    'orders',
    'order_lines',
    'stock_additions',
    'fulfillments',
    'stock_adjustments',
    'settings',
  ];

  static const List<String> tablesInDeleteOrder = [
    'fulfillments',
    'order_lines',
    'stock_adjustments',
    'stock_additions',
    'orders',
    'recipe_ingredients',
    'recipes',
    'items',
    'settings',
  ];

  static Future<Database> openDefault() async {
    final directory = await getDatabasesPath();
    return open(path: p.join(directory, fileName), factory: databaseFactory);
  }

  static Future<Database> open({
    required String path,
    DatabaseFactory? factory,
    bool singleInstance = true,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    return dbFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        singleInstance: singleInstance,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createSchema(db);
        },
        onUpgrade: _migrate,
      ),
    );
  }

  static Future<void> _migrate(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE items ADD COLUMN unit_label_plural TEXT NOT NULL DEFAULT ''",
      );
      await db.execute(
        "UPDATE items SET unit_label_plural = unit_label "
        "WHERE unit_label_plural = ''",
      );
    }
    if (oldVersion < 3) {
      await _createRecipeTables(db);
    }
  }

  static Future<void> _createRecipeTables(Database db) async {
    await db.execute('''
      CREATE TABLE recipes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        notes TEXT,
        basis TEXT NOT NULL CHECK (basis IN ('units', 'roundCake')),
        base_yield_milli INTEGER NOT NULL CHECK (base_yield_milli > 0),
        yield_unit_label TEXT NOT NULL DEFAULT '',
        yield_unit_plural TEXT NOT NULL DEFAULT '',
        base_diameter_mm INTEGER CHECK (base_diameter_mm IS NULL OR base_diameter_mm > 0),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        CHECK (
          (basis = 'units' AND base_diameter_mm IS NULL)
          OR
          (basis = 'roundCake' AND base_diameter_mm IS NOT NULL AND base_yield_milli % 1000 = 0)
        )
      )
    ''');
    await db.execute('''
      CREATE TABLE recipe_ingredients (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
        position INTEGER NOT NULL DEFAULT 0,
        name TEXT NOT NULL,
        quantity_milli INTEGER NOT NULL CHECK (quantity_milli > 0),
        unit_label TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_recipe_ingredients_recipe '
      'ON recipe_ingredients(recipe_id)',
    );
  }

  static Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        unit_label TEXT NOT NULL,
        unit_label_plural TEXT NOT NULL,
        allows_fraction INTEGER NOT NULL DEFAULT 0 CHECK (allows_fraction IN (0, 1)),
        default_price_cents INTEGER CHECK (default_price_cents IS NULL OR default_price_cents >= 0),
        stock_qty_milli INTEGER NOT NULL DEFAULT 0 CHECK (stock_qty_milli >= 0),
        stock_value_cents INTEGER NOT NULL DEFAULT 0 CHECK (stock_value_cents >= 0),
        archived_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE stock_additions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        item_id INTEGER NOT NULL REFERENCES items(id),
        quantity_milli INTEGER NOT NULL CHECK (quantity_milli > 0),
        total_cost_cents INTEGER NOT NULL CHECK (total_cost_cents >= 0),
        added_on TEXT NOT NULL,
        note TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE stock_adjustments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        item_id INTEGER NOT NULL REFERENCES items(id),
        quantity_delta_milli INTEGER NOT NULL,
        value_delta_cents INTEGER NOT NULL,
        reason TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'closed', 'cancelled')),
        customer_name TEXT,
        contact_id TEXT,
        contact_name TEXT,
        contact_phone TEXT,
        instagram_handle TEXT,
        due_date TEXT NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        closed_at TEXT,
        cancelled_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE order_lines (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
        item_id INTEGER NOT NULL REFERENCES items(id),
        position INTEGER NOT NULL DEFAULT 0,
        qty_ordered_milli INTEGER NOT NULL CHECK (qty_ordered_milli > 0),
        qty_allocated_milli INTEGER NOT NULL DEFAULT 0 CHECK (qty_allocated_milli >= 0),
        qty_fulfilled_milli INTEGER NOT NULL DEFAULT 0 CHECK (qty_fulfilled_milli >= 0),
        unit_price_cents INTEGER NOT NULL CHECK (unit_price_cents >= 0),
        CHECK (qty_allocated_milli + qty_fulfilled_milli <= qty_ordered_milli)
      )
    ''');
    await db.execute('''
      CREATE TABLE fulfillments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
        order_line_id INTEGER NOT NULL REFERENCES order_lines(id) ON DELETE CASCADE,
        quantity_milli INTEGER NOT NULL CHECK (quantity_milli > 0),
        sale_cents INTEGER NOT NULL CHECK (sale_cents >= 0),
        cost_cents INTEGER NOT NULL CHECK (cost_cents >= 0),
        fulfilled_on TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_order_lines_order ON order_lines(order_id)',
    );
    await db.execute(
      'CREATE INDEX idx_order_lines_item ON order_lines(item_id)',
    );
    await db.execute(
      'CREATE INDEX idx_fulfillments_line ON fulfillments(order_line_id)',
    );
    await db.execute(
      'CREATE INDEX idx_fulfillments_order ON fulfillments(order_id)',
    );
    await db.execute(
      'CREATE INDEX idx_fulfillments_date ON fulfillments(fulfilled_on)',
    );
    await db.execute('CREATE INDEX idx_orders_due ON orders(due_date)');
    await db.execute(
      'CREATE INDEX idx_stock_additions_item ON stock_additions(item_id)',
    );
    await db.execute(
      'CREATE INDEX idx_stock_adjustments_item ON stock_adjustments(item_id)',
    );
    await _createRecipeTables(db);
  }
}
