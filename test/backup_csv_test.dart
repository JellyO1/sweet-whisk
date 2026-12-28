import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sweet_whisk/core/app_exception.dart';
import 'package:sweet_whisk/core/app_settings.dart';
import 'package:sweet_whisk/data/app_database.dart';
import 'package:sweet_whisk/data/backup_codec.dart';
import 'package:sweet_whisk/data/csv_exporter.dart';
import 'package:sweet_whisk/data/models.dart';
import 'package:sweet_whisk/data/shop_repository.dart';
import 'package:sweet_whisk/l10n/app_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Env {
  _Env(this.repo, this.db, this.clock);
  final ShopRepository repo;
  final Database db;
  final _Clock clock;
}

class _Clock {
  _Clock(this.now);
  DateTime now;
}

Matcher _throwsBackup() => throwsA(
  isA<AppException>().having((e) => e.code, 'code', 'invalid_backup'),
);

Future<_Env> _newEnv() async {
  sqfliteFfiInit();
  final db = await AppDatabase.open(
    path: inMemoryDatabasePath,
    factory: databaseFactoryFfi,
    singleInstance: false,
  );
  final clock = _Clock(DateTime(2026, 12, 21, 10, 30));
  final repo = ShopRepository(db, clock: () => clock.now);
  addTearDown(db.close);
  return _Env(repo, db, clock);
}

Future<void> _seed(_Env env) async {
  final repo = env.repo;
  final cookieId = await repo.createItem(
    const StockItemDraft(
      name: 'Cookies',
      category: ItemCategory.cookie,
      unitLabel: 'unit',
      allowsFraction: false,
      defaultPriceCents: 200,
    ),
  );
  await repo.addStock(
    cookieId,
    quantityMilli: 10000,
    totalCostCents: 1000,
    addedOn: DateTime(2026, 12, 1),
  );
  final batterId = await repo.createItem(
    const StockItemDraft(
      name: 'Vanilla batter',
      category: ItemCategory.batter,
      unitLabel: 'litre',
      allowsFraction: true,
    ),
  );
  await repo.addStock(
    batterId,
    quantityMilli: 2000,
    totalCostCents: 800,
    addedOn: DateTime(2026, 12, 2),
  );
  final cakeId = await repo.createItem(
    const StockItemDraft(
      name: 'Archived cake',
      category: ItemCategory.other,
      unitLabel: 'cake',
      allowsFraction: false,
    ),
  );
  await repo.addStock(
    cakeId,
    quantityMilli: 1000,
    totalCostCents: 500,
    addedOn: DateTime(2026, 12, 3),
  );
  await repo.correctStock(cakeId, newQuantityMilli: 0, reason: 'Test cleanup');
  await repo.setItemArchived(cakeId, true);

  final order1 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 24),
      customerName: 'Maria, "the baker"',
      instagramHandle: 'https://instagram.com/maria.bakes',
      notes: 'No nuts, please.\nRing the bell twice.',
      lines: [
        OrderLineDraft(
          itemId: cookieId,
          quantityMilli: 6000,
          unitPriceCents: 200,
        ),
        OrderLineDraft(
          itemId: batterId,
          quantityMilli: 500,
          unitPriceCents: 800,
        ),
      ],
    ),
  );
  var detail = await repo.getOrderDetail(order1);
  await repo.setLineAllocation(detail.lines[0].id, 4000);
  await repo.deliverLine(
    detail.lines[0].id,
    quantityMilli: 2000,
    fulfilledOn: DateTime(2026, 12, 20),
  );
  await repo.deliverLine(
    detail.lines[1].id,
    quantityMilli: 250,
    fulfilledOn: DateTime(2026, 12, 21),
  );
  await repo.closeOrder(order1);

  final order2 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 26),
      customerName: 'Rui',
      contactId: 'contact-1',
      contactName: 'Rui Costa',
      contactPhone: '+351 912 345 678',
      lines: const [
        OrderLineDraft(itemId: 1, quantityMilli: 3000, unitPriceCents: 250),
      ],
    ),
  );
  detail = await repo.getOrderDetail(order2);
  await repo.setLineAllocation(detail.lines.single.id, 2000);
  await repo.deliverLine(
    detail.lines.single.id,
    quantityMilli: 1000,
    fulfilledOn: DateTime(2026, 12, 21),
  );

  final order3 = await repo.createOrder(
    OrderDraft(
      dueDate: DateTime(2026, 12, 27),
      lines: const [
        OrderLineDraft(itemId: 2, quantityMilli: 1000, unitPriceCents: 800),
      ],
    ),
  );
  detail = await repo.getOrderDetail(order3);
  await repo.setLineAllocation(detail.lines.single.id, 500);
  await repo.cancelOrder(order3);

  final cakeRecipeId = await repo.createRecipe(
    const RecipeDraft(
      name: 'Vanilla sponge',
      notes: 'Line the tin.',
      basis: RecipeBasis.roundCake,
      baseYieldMilli: 1000,
      baseDiameterMm: 200,
      ingredients: [
        RecipeIngredientDraft(
          name: 'Flour',
          quantityMilli: 300000,
          unitLabel: 'g',
        ),
        RecipeIngredientDraft(
          name: 'Eggs',
          quantityMilli: 5000,
          unitLabel: 'eggs',
        ),
      ],
    ),
  );
  expect(cakeRecipeId, 1);
  await repo.createRecipe(
    const RecipeDraft(
      name: 'Sugar cookies',
      basis: RecipeBasis.units,
      baseYieldMilli: 36000,
      yieldUnitLabel: 'cookie',
      yieldUnitPluralLabel: 'cookies',
      ingredients: [
        RecipeIngredientDraft(
          name: 'Flour',
          quantityMilli: 300000,
          unitLabel: 'g',
        ),
        RecipeIngredientDraft(
          name: 'Sugar',
          quantityMilli: 150000,
          unitLabel: 'g',
        ),
      ],
    ),
  );

  await repo.setSetting('language', 'pt_PT');
  await repo.setSetting('last_backup_at', '2026-12-20T09:00:00.000Z');
  // Keep item ids explicit in case the seed changes order.
  expect(cookieId, 1);
}

Map<String, dynamic> _decode(String raw) =>
    jsonDecode(raw) as Map<String, dynamic>;

void main() {
  group('backup and restore', () {
    test('export has versioned envelope and full table data', () async {
      final env = await _newEnv();
      await _seed(env);
      final raw = await env.repo.exportBackupJson();
      final root = _decode(raw);
      expect(root['format'], 'sweet-whisk-backup');
      expect(root['schemaVersion'], 3);
      expect(DateTime.tryParse(root['exportedAt'] as String), isNotNull);
      final data = root['data'] as Map<String, dynamic>;
      expect(data.keys.toSet(), AppDatabase.tableColumns.keys.toSet());
      expect((data['items'] as List).length, 3);
      expect((data['recipes'] as List).length, 2);
      expect((data['recipe_ingredients'] as List).length, 4);
      expect((data['orders'] as List).length, 3);
      expect((data['order_lines'] as List).length, 4);
      expect((data['fulfillments'] as List).length, 3);
      expect((data['stock_additions'] as List).length, 3);
      expect((data['stock_adjustments'] as List).length, 1);
      expect((data['settings'] as List).length, 2);
      for (final row in (data['items'] as List).cast<Map<String, dynamic>>()) {
        expect(row['unit_label_plural'], isA<String>());
      }

      final preview = env.repo.previewBackup(raw);
      expect(preview.itemCount, 3);
      expect(preview.recipeCount, 2);
      expect(preview.orderCount, 3);
      expect(preview.fulfillmentCount, 3);
      expect(preview.exportedAt.toUtc(), DateTime.utc(2026, 12, 21, 10, 30));
    });

    test(
      'accepts version 1 backups and fills plural labels from singular',
      () async {
        final source = await _newEnv();
        final itemId = await source.repo.createItem(
          const StockItemDraft(
            name: 'Cookies',
            category: ItemCategory.cookie,
            unitLabel: 'cookie',
            unitPluralLabel: 'cookies',
            allowsFraction: false,
            defaultPriceCents: 200,
          ),
        );
        await source.repo.addStock(
          itemId,
          quantityMilli: 1000,
          totalCostCents: 100,
          addedOn: DateTime(2026, 12, 1),
        );
        final root = _decode(await source.repo.exportBackupJson());
        expect(
          ((root['data'] as Map<String, dynamic>)['items'] as List)
              .cast<Map<String, dynamic>>()
              .single['unit_label_plural'],
          'cookies',
        );
        root['schemaVersion'] = 1;
        for (final row
            in ((root['data'] as Map<String, dynamic>)['items'] as List)
                .cast<Map<String, dynamic>>()) {
          row.remove('unit_label_plural');
        }
        final rawV1 = jsonEncode(root);
        final bundle = BackupCodec.decodeAndValidate(rawV1);
        expect(bundle.preview.itemCount, 1);
        expect(bundle.preview.recipeCount, 0);
        expect(bundle.tables['items']!.single['unit_label_plural'], 'cookie');
        expect(bundle.tables['recipes'], isEmpty);
        expect(bundle.tables['recipe_ingredients'], isEmpty);

        final target = await _newEnv();
        await target.repo.restoreBackup(rawV1);
        final restored = await target.repo.listItems();
        expect(restored.single.unitLabel, 'cookie');
        expect(restored.single.unitPluralLabel, 'cookie');
        expect(await target.repo.listRecipes(), isEmpty);
      },
    );

    test('accepts version 2 backups without recipe tables', () async {
      final source = await _newEnv();
      await _seed(source);
      final root = _decode(await source.repo.exportBackupJson());
      root['schemaVersion'] = 2;
      final data = root['data'] as Map<String, dynamic>;
      data.remove('recipes');
      data.remove('recipe_ingredients');
      final rawV2 = jsonEncode(root);
      final bundle = BackupCodec.decodeAndValidate(rawV2);
      expect(bundle.preview.recipeCount, 0);
      expect(bundle.tables['recipes'], isEmpty);
      expect(bundle.tables['recipe_ingredients'], isEmpty);

      final target = await _newEnv();
      await target.repo.restoreBackup(rawV2);
      expect(await target.repo.listRecipes(), isEmpty);
      expect((await target.repo.listItems(includeArchived: true)).length, 3);
    });

    test('reminder settings round-trip and are validated', () async {
      final env = await _newEnv();
      await _seed(env);
      await env.repo.setSetting(AppSettingsKeys.remindersEnabled, '1');
      await env.repo.setSetting(
        AppSettingsKeys.reminderDayBeforeMinutes,
        '1020',
      );
      await env.repo.setSetting(AppSettingsKeys.reminderDueDayMinutes, '510');
      final raw = await env.repo.exportBackupJson();
      final original = _decode(raw);
      final settings = {
        for (final row
            in ((original['data'] as Map<String, dynamic>)['settings'] as List)
                .cast<Map<String, dynamic>>())
          row['key'] as String: row['value'] as String,
      };
      expect(settings[AppSettingsKeys.remindersEnabled], '1');
      expect(settings[AppSettingsKeys.reminderDayBeforeMinutes], '1020');
      expect(settings[AppSettingsKeys.reminderDueDayMinutes], '510');

      final target = await _newEnv();
      await target.repo.restoreBackup(raw);
      expect(
        await target.repo.getSetting(AppSettingsKeys.remindersEnabled),
        '1',
      );
      expect(
        await target.repo.getSetting(AppSettingsKeys.reminderDayBeforeMinutes),
        '1020',
      );
      expect(
        await target.repo.getSetting(AppSettingsKeys.reminderDueDayMinutes),
        '510',
      );

      Matcher invalid() => throwsA(
        isA<AppException>().having((e) => e.code, 'code', 'invalid_backup'),
      );
      for (final entry in {
        AppSettingsKeys.remindersEnabled: ['yes', '2', ''],
        AppSettingsKeys.reminderDayBeforeMinutes: ['-1', '1440', 'abc', ''],
        AppSettingsKeys.reminderDueDayMinutes: ['1440', '-5', '8.5'],
      }.entries) {
        for (final value in entry.value) {
          final root = _decode(raw);
          final rows =
              ((root['data'] as Map<String, dynamic>)['settings'] as List)
                  .cast<Map<String, dynamic>>();
          rows.firstWhere((row) => row['key'] == entry.key)['value'] = value;
          expect(
            () => BackupCodec.decodeAndValidate(jsonEncode(root)),
            invalid(),
            reason: '${entry.key}=$value should be rejected',
          );
        }
      }

      // Boundary values are valid.
      final root = _decode(raw);
      final rows = ((root['data'] as Map<String, dynamic>)['settings'] as List)
          .cast<Map<String, dynamic>>();
      rows.firstWhere(
        (row) => row['key'] == AppSettingsKeys.reminderDayBeforeMinutes,
      )['value'] = '0';
      rows.firstWhere(
        (row) => row['key'] == AppSettingsKeys.reminderDueDayMinutes,
      )['value'] = '1439';
      expect(
        () => BackupCodec.decodeAndValidate(jsonEncode(root)),
        returnsNormally,
      );
    });

    test('round-trips through a fresh database without losing data', () async {
      final source = await _newEnv();
      await _seed(source);
      final original = await source.repo.exportBackupJson();

      final target = await _newEnv();
      await target.repo.restoreBackup(original);
      final restored = await target.repo.exportBackupJson();

      expect(_decode(restored)['data'], _decode(original)['data']);
      expect(await target.repo.getSetting('language'), 'pt_PT');
      final summaries = await target.repo.listOrderSummaries();
      expect(summaries.length, 3);
      final closed = summaries.firstWhere((s) => s.order.id == 1);
      expect(closed.order.customerName, 'Maria, "the baker"');
      expect(closed.order.instagramHandle, 'maria.bakes');
      expect(closed.order.notes, contains('\n'));
      expect(closed.deliveredSalesCents, 600);
      expect(closed.deliveredCostCents, 300);
      final item = await target.repo.getItem(1);
      expect(item.stockQtyMilli, 7000);
      expect(item.stockValueCents, 700);
      expect(item.allocatedMilli, 1000);
      final cake = await target.repo.getRecipe(1);
      expect(cake.name, 'Vanilla sponge');
      expect(cake.basis, RecipeBasis.roundCake);
      expect(cake.baseDiameterMm, 200);
      expect(cake.ingredients.map((i) => i.name), ['Flour', 'Eggs']);
      expect(cake.notes, 'Line the tin.');
      final cookies = await target.repo.getRecipe(2);
      expect(cookies.basis, RecipeBasis.units);
      expect(cookies.yieldUnitPluralLabel, 'cookies');
      expect(cookies.ingredients, hasLength(2));

      // New rows after restore continue from the backup's ids.
      final newRecipeId = await target.repo.createRecipe(
        const RecipeDraft(
          name: 'Lemon drizzle',
          basis: RecipeBasis.units,
          baseYieldMilli: 1000,
          yieldUnitLabel: 'cake',
          ingredients: [
            RecipeIngredientDraft(
              name: 'Flour',
              quantityMilli: 100000,
              unitLabel: 'g',
            ),
          ],
        ),
      );
      expect(newRecipeId, 3);
      final newItemId = await target.repo.createItem(
        const StockItemDraft(
          name: 'Shortbread',
          category: ItemCategory.cookie,
          unitLabel: 'box',
          allowsFraction: false,
        ),
      );
      expect(newItemId, 4);
    });

    test(
      'restore replaces current data only after validation succeeds',
      () async {
        final env = await _newEnv();
        await _seed(env);
        final backup = await env.repo.exportBackupJson();
        final extraId = await env.repo.createItem(
          const StockItemDraft(
            name: 'Extra item',
            category: ItemCategory.other,
            unitLabel: 'unit',
            allowsFraction: false,
          ),
        );
        expect((await env.repo.listItems(includeArchived: true)).length, 4);

        await expectLater(env.repo.restoreBackup('{broken'), _throwsBackup());
        expect((await env.repo.listItems(includeArchived: true)).length, 4);
        expect(await env.repo.getItem(extraId), isNotNull);

        await env.repo.createRecipe(
          const RecipeDraft(
            name: 'Extra recipe',
            basis: RecipeBasis.units,
            baseYieldMilli: 1000,
            yieldUnitLabel: 'portion',
            ingredients: [
              RecipeIngredientDraft(
                name: 'Flour',
                quantityMilli: 100000,
                unitLabel: 'g',
              ),
            ],
          ),
        );
        expect(await env.repo.listRecipes(), hasLength(3));

        await env.repo.restoreBackup(backup);
        final items = await env.repo.listItems(includeArchived: true);
        expect(items.length, 3);
        expect(items.any((i) => i.name == 'Extra item'), isFalse);
        final recipes = await env.repo.listRecipes();
        expect(recipes.map((r) => r.name), ['Sugar cookies', 'Vanilla sponge']);
        expect(recipes.any((r) => r.name == 'Extra recipe'), isFalse);
        expect(await env.repo.getSetting('language'), 'pt_PT');
      },
    );

    test(
      'archived items with closed order history survive a round trip',
      () async {
        final env = await _newEnv();
        final repo = env.repo;
        final itemId = await repo.createItem(
          const StockItemDraft(
            name: 'Seasonal cookie box',
            category: ItemCategory.cookie,
            unitLabel: 'box',
            allowsFraction: false,
            defaultPriceCents: 900,
          ),
        );
        await repo.addStock(
          itemId,
          quantityMilli: 1000,
          totalCostCents: 500,
          addedOn: DateTime(2026, 12, 10),
        );
        final orderId = await repo.createOrder(
          OrderDraft(
            dueDate: DateTime(2026, 12, 12),
            lines: [
              OrderLineDraft(
                itemId: itemId,
                quantityMilli: 1000,
                unitPriceCents: 900,
              ),
            ],
          ),
        );
        final detail = await repo.getOrderDetail(orderId);
        await repo.deliverLine(
          detail.lines.single.id,
          quantityMilli: 1000,
          fulfilledOn: DateTime(2026, 12, 12),
        );
        await repo.closeOrder(orderId);
        await repo.setItemArchived(itemId, true);

        final raw = await repo.exportBackupJson();
        final target = await _newEnv();
        await target.repo.restoreBackup(raw);
        final restored = await target.repo.getItem(itemId);
        expect(restored.isArchived, isTrue);
        expect(restored.stockQtyMilli, 0);
        final summaries = await target.repo.listOrderSummaries();
        expect(summaries.single.order.status, OrderStatus.closed);
        expect(summaries.single.lines.single.deliveredSaleCents, 900);
        final csv = CsvExporter.inventoryCsv(
          await target.repo.listItems(includeArchived: true),
          const AppLocalizations('en').tr,
        );
        expect(
          csv,
          contains('Seasonal cookie box,Cookies,box,0,0,0,0.00,0.00,9.00,Yes'),
        );
      },
    );

    test(
      'fractional history stays restorable after switching to whole units',
      () async {
        final env = await _newEnv();
        final repo = env.repo;
        final itemId = await repo.createItem(
          const StockItemDraft(
            name: 'Custard',
            category: ItemCategory.other,
            unitLabel: 'tub',
            allowsFraction: true,
          ),
        );
        await repo.addStock(
          itemId,
          quantityMilli: 500,
          totalCostCents: 300,
          addedOn: DateTime(2026, 12, 10),
        );
        await repo.addStock(
          itemId,
          quantityMilli: 500,
          totalCostCents: 300,
          addedOn: DateTime(2026, 12, 11),
        );
        // Net stock is one whole unit, so decimals can be disabled; history still
        // contains two half-unit additions.
        await repo.updateItem(
          itemId,
          const StockItemDraft(
            name: 'Custard',
            category: ItemCategory.other,
            unitLabel: 'tub',
            allowsFraction: false,
          ),
        );
        final raw = await repo.exportBackupJson();
        final target = await _newEnv();
        await target.repo.restoreBackup(raw);
        final restored = await target.repo.getItem(itemId);
        expect(restored.allowsFraction, isFalse);
        expect(restored.stockQtyMilli, 1000);
        expect(restored.stockValueCents, 600);
        expect((await target.repo.listItemMovements(itemId)).length, 2);
      },
    );

    test('invalid tampered backups are rejected', () async {
      final env = await _newEnv();
      await _seed(env);
      final original = await env.repo.exportBackupJson();

      List<Map<String, dynamic>> rows(
        Map<String, dynamic> root,
        String table,
      ) => ((root['data'] as Map<String, dynamic>)[table] as List)
          .cast<Map<String, dynamic>>();

      Map<String, dynamic> clone() => _decode(original);

      Matcher invalid() => throwsA(
        isA<AppException>().having((e) => e.code, 'code', 'invalid_backup'),
      );

      // Stock quantity no longer matches additions, corrections and deliveries.
      var root = clone();
      rows(root, 'items').first['stock_qty_milli'] = 999999;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      // Stock value mismatch.
      root = clone();
      rows(root, 'items').first['stock_value_cents'] = 1;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      // A cancelled order cannot keep a delivery.
      root = clone();
      rows(root, 'orders').firstWhere((o) => o['id'] == 1)['status'] =
          'cancelled';
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      // Lines cannot reserve more than their ordered quantity.
      root = clone();
      rows(
        root,
        'order_lines',
      ).firstWhere((l) => l['order_id'] == 2)['qty_allocated_milli'] = 999000;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      // Fulfilment totals must match the line's fulfilled quantity.
      root = clone();
      rows(root, 'fulfillments').last['quantity_milli'] = 500;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      // Missing column / unknown table / wrong schema version.
      root = clone();
      rows(root, 'items').first.remove('name');
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      (root['data'] as Map<String, dynamic>)['mystery'] = <Object?>[];
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      root['schemaVersion'] = 4;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      // Recipe invariants.
      root = clone();
      rows(
        root,
        'recipes',
      ).firstWhere((r) => r['basis'] == 'roundCake')['base_diameter_mm'] = null;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      rows(
        root,
        'recipes',
      ).firstWhere((r) => r['basis'] == 'units')['base_diameter_mm'] = 200;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      rows(root, 'recipes').first['basis'] = 'mystery';
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      rows(
        root,
        'recipes',
      ).firstWhere((r) => r['basis'] == 'roundCake')['base_yield_milli'] = 1500;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      rows(root, 'recipe_ingredients').first['recipe_id'] = 99;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      rows(root, 'recipe_ingredients').removeWhere((r) => r['recipe_id'] == 1);
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      rows(root, 'recipe_ingredients').first['quantity_milli'] = 0;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      rows(root, 'recipe_ingredients')[1]['position'] = rows(
        root,
        'recipe_ingredients',
      )[0]['position'];
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      // Plural labels are required on version 2+ items and valid on version 1
      // only by being absent (filled from the singular).
      root = clone();
      rows(root, 'items').first.remove('unit_label_plural');
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      rows(root, 'items').first['unit_label_plural'] = '';
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      rows(root, 'items').first['unit_label_plural'] = 7;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      root = clone();
      root['schemaVersion'] = 1;
      expect(() => BackupCodec.decodeAndValidate(jsonEncode(root)), invalid());

      // Invalid rows never replace good data on disk.
      root = clone();
      rows(root, 'items').first['stock_qty_milli'] = -5;
      await expectLater(
        env.repo.restoreBackup(jsonEncode(root)),
        _throwsBackup(),
      );
      expect((await env.repo.listItems(includeArchived: true)).length, 3);
    });
  });

  group('CSV exports', () {
    test('orders CSV is localized, escaped and has one row per line', () async {
      final env = await _newEnv();
      await _seed(env);
      final summaries = await env.repo.listOrderSummaries();
      const en = AppLocalizations('en');
      final csv = CsvExporter.ordersCsv(summaries, en.tr);
      expect(
        csv.startsWith('\uFEFFOrder,Order status,Delivery state,Due date,'),
        isTrue,
      );
      expect(csv.contains('\r\n'), isTrue);
      // The orders are listed open first (order 2), then closed/cancelled
      // orders newest first. Within the export rows stay grouped by order.
      final lines = csv
          .substring(1)
          .split('\r\n')
          .where((l) => l.isNotEmpty)
          .toList();
      expect(lines.length, 1 + 4);
      expect(lines[1].startsWith('#0002,Open,Partial,'), isTrue);

      expect(
        lines,
        contains(
          '#0002,Open,Partial,2026-12-26,Rui,Rui Costa,+351 912 345 678,,Cookies,unit,3,1,1,2,2.50,2.50,1.00,1.50',
        ),
      );
      expect(
        lines,
        contains(
          '#0001,Closed,Partial,2026-12-24,"Maria, ""the baker""",,,@maria.bakes,Cookies,unit,6,0,2,4,2.00,4.00,2.00,2.00',
        ),
      );
      expect(
        lines,
        contains(
          '#0001,Closed,Partial,2026-12-24,"Maria, ""the baker""",,,@maria.bakes,Vanilla batter,litre,0.5,0,0.25,0.25,8.00,2.00,1.00,1.00',
        ),
      );
      expect(
        lines,
        contains(
          '#0003,Cancelled,Not started,2026-12-27,,,,,Vanilla batter,litre,1,0,0,1,8.00,0.00,0.00,0.00',
        ),
      );

      const pt = AppLocalizations('pt');
      final csvPt = CsvExporter.ordersCsv(summaries, pt.tr);
      expect(
        csvPt.startsWith(
          '\uFEFFEncomenda,Estado da encomenda,Estado de entrega,',
        ),
        isTrue,
      );
      expect(
        csvPt.contains('Concluída,Parcial,2026-12-24,"Maria, ""the baker"""'),
        isTrue,
      );
      expect(csvPt.contains('Cancelada,Por iniciar'), isTrue);
      expect(csvPt.contains('"@maria.bakes"'), isFalse);
    });

    test('inventory and monthly CSVs use plain numbers and ISO dates', () async {
      final env = await _newEnv();
      await _seed(env);
      const en = AppLocalizations('en');
      final items = await env.repo.listItems(includeArchived: true);
      final inv = CsvExporter.inventoryCsv(items, en.tr);
      final invLines = inv
          .substring(1)
          .split('\r\n')
          .where((l) => l.isNotEmpty)
          .toList();
      expect(
        invLines.first,
        'Item,Category,Unit,On hand,Reserved,Available,Average unit cost (EUR),Stock value (EUR),Default price (EUR),Archived',
      );
      // Sorted alphabetically: Archived cake, Cookies, Vanilla batter.
      expect(invLines[1], 'Archived cake,Other,cake,0,0,0,0.00,0.00,,Yes');
      expect(invLines[2], 'Cookies,Cookies,unit,7,1,6,1.00,7.00,2.00,No');
      expect(
        invLines[3],
        'Vanilla batter,Batters,litre,1.75,0,1.75,4.00,7.00,,No',
      );

      final monthly = CsvExporter.monthlyCsv(
        await env.repo.allMonthlyReports(),
        en.tr,
      );
      final mLines = monthly
          .substring(1)
          .split('\r\n')
          .where((l) => l.isNotEmpty)
          .toList();
      expect(
        mLines.first,
        'Month,Sales delivered (EUR),Cost of goods (EUR),Gross profit (EUR),Margin (%)',
      );
      expect(mLines.length, 2);
      expect(mLines[1], '2026-12,8.50,4.00,4.50,52.9');

      const pt = AppLocalizations('pt');
      final monthlyPt = CsvExporter.monthlyCsv(
        await env.repo.allMonthlyReports(),
        pt.tr,
      );
      expect(
        monthlyPt.startsWith(
          '\uFEFFMês,Vendas entregues (EUR),Custo das vendas (EUR),Lucro bruto (EUR),Margem (%)',
        ),
        isTrue,
      );
      final invPt = CsvExporter.inventoryCsv(items, pt.tr);
      expect(
        invPt.contains('Cookies,Cookies,unit,7,1,6,1.00,7.00,2.00,Não'),
        isTrue,
      );
    });
  });
}
