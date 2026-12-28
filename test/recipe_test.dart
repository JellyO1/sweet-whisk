import 'package:flutter_test/flutter_test.dart';
import 'package:sweet_whisk/core/app_exception.dart';
import 'package:sweet_whisk/core/recipes.dart';
import 'package:sweet_whisk/data/app_database.dart';
import 'package:sweet_whisk/data/models.dart';
import 'package:sweet_whisk/data/shop_repository.dart';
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

Future<_Env> _newEnv() async {
  sqfliteFfiInit();
  final db = await AppDatabase.open(
    path: inMemoryDatabasePath,
    factory: databaseFactoryFfi,
    singleInstance: false,
  );
  final clock = _Clock(DateTime(2026, 12, 28, 10));
  final repo = ShopRepository(db, clock: () => clock.now);
  addTearDown(db.close);
  return _Env(repo, db, clock);
}

Recipe _unitsRecipe({
  int baseYieldMilli = 36000,
  List<RecipeIngredient> ingredients = const [],
}) {
  return Recipe(
    id: 1,
    name: 'Sugar cookies',
    notes: null,
    basis: RecipeBasis.units,
    baseYieldMilli: baseYieldMilli,
    yieldUnitLabel: 'cookie',
    yieldUnitPluralLabel: 'cookies',
    baseDiameterMm: null,
    ingredients: ingredients,
    createdAt: DateTime.utc(2026, 12, 28),
    updatedAt: DateTime.utc(2026, 12, 28),
  );
}

Recipe _cakeRecipe({
  int baseYieldMilli = 1000,
  int baseDiameterMm = 200,
  List<RecipeIngredient> ingredients = const [],
}) {
  return Recipe(
    id: 2,
    name: 'Vanilla sponge',
    notes: null,
    basis: RecipeBasis.roundCake,
    baseYieldMilli: baseYieldMilli,
    yieldUnitLabel: '',
    yieldUnitPluralLabel: '',
    baseDiameterMm: baseDiameterMm,
    ingredients: ingredients,
    createdAt: DateTime.utc(2026, 12, 28),
    updatedAt: DateTime.utc(2026, 12, 28),
  );
}

RecipeIngredient _ingredient(
  int id, {
  required int quantityMilli,
  String name = 'Flour',
  String unit = 'g',
}) {
  return RecipeIngredient(
    id: id,
    recipeId: 1,
    position: id - 1,
    name: name,
    quantityMilli: quantityMilli,
    unitLabel: unit,
  );
}

Matcher _recipeError(String code) =>
    throwsA(isA<AppException>().having((error) => error.code, 'code', code));

Future<void> _expectError(
  Future<Object?> Function() action,
  String code,
) async {
  await expectLater(Future<Object?>.sync(action), _recipeError(code));
}

void main() {
  group('recipe scaling', () {
    test('units scale linearly and round half-up once', () {
      final recipe = _unitsRecipe(
        ingredients: [
          _ingredient(1, quantityMilli: 300000),
          _ingredient(2, quantityMilli: 150000, name: 'Sugar'),
        ],
      );
      final scale = recipe.scale(targetYieldMilli: 54000);
      expect(scale.factor, closeTo(1.5, 1e-9));
      expect(scale.lines[0].quantityMilli, 450000);
      expect(scale.lines[1].quantityMilli, 225000);

      final third = _unitsRecipe(
        baseYieldMilli: 3000,
        ingredients: [_ingredient(1, quantityMilli: 1000)],
      ).scale(targetYieldMilli: 1000);
      expect(third.factor, closeTo(1 / 3, 1e-9));
      expect(third.lines.single.quantityMilli, 333);

      // Half a milli-unit rounds up; just below half rounds down.
      final halfUp = _unitsRecipe(
        baseYieldMilli: 2000,
        ingredients: [_ingredient(1, quantityMilli: 1)],
      ).scale(targetYieldMilli: 1000);
      expect(halfUp.lines.single.quantityMilli, 1);
      final belowHalf = _unitsRecipe(
        baseYieldMilli: 2001,
        ingredients: [_ingredient(1, quantityMilli: 1)],
      ).scale(targetYieldMilli: 1000);
      expect(belowHalf.lines.single.quantityMilli, 0);
    });

    test('round cakes scale by pan area at equal height', () {
      final recipe = _cakeRecipe(
        ingredients: [
          _ingredient(1, quantityMilli: 300000),
          _ingredient(2, quantityMilli: 5000, name: 'Eggs', unit: 'eggs'),
        ],
      );
      final one = recipe.scale(targetYieldMilli: 1000, targetDiameterMm: 260);
      expect(one.factor, closeTo(1.69, 1e-9));
      expect(one.lines[0].quantityMilli, 507000);
      expect(one.lines[1].quantityMilli, 8450);

      final two = recipe.scale(targetYieldMilli: 2000, targetDiameterMm: 260);
      expect(two.factor, closeTo(3.38, 1e-9));
      expect(two.lines[0].quantityMilli, 1014000);
      expect(two.lines[1].quantityMilli, 16900);

      final smaller = recipe.scale(
        targetYieldMilli: 1000,
        targetDiameterMm: 180,
      );
      expect(smaller.lines[0].quantityMilli, 243000);
    });

    test('recipe scaling rejects invalid targets', () {
      final units = _unitsRecipe();
      expect(() => units.scale(targetYieldMilli: 0), throwsArgumentError);
      final cake = _cakeRecipe();
      expect(() => cake.scale(targetYieldMilli: 1000), throwsArgumentError);
      expect(
        () => cake.scale(targetYieldMilli: 1000, targetDiameterMm: 0),
        throwsArgumentError,
      );
    });

    test('diameter parsing accepts one decimal and formats locally', () {
      expect(parseDiameterMm('20'), 200);
      expect(parseDiameterMm('20.5'), 205);
      expect(parseDiameterMm(' 20,5 '), 205);
      expect(parseDiameterMm('20.55'), isNull);
      expect(parseDiameterMm('0'), isNull);
      expect(parseDiameterMm('-5'), isNull);
      expect(parseDiameterMm('abc'), isNull);
      expect(parseDiameterMm('1001'), isNull);
      expect(diameterMmToCmInput(205), '20.5');
      expect(diameterMmToCmInput(205, decimalSeparator: ','), '20,5');
      expect(diameterMmToCmInput(200), '20');
      expect(formatDiameterCm(205, 'en_GB'), '20.5 cm');
      expect(formatDiameterCm(200, 'en_GB'), '20 cm');
    });

    test('factor formatting trims trailing zeroes', () {
      expect(formatRecipeFactor(1.69, 'en_GB'), '1.69');
      expect(formatRecipeFactor(1.5, 'en_GB'), '1.5');
      expect(formatRecipeFactor(0.5, 'en_GB'), '0.5');
    });
  });

  group('recipes repository', () {
    test(
      'creates, lists, updates and deletes recipes with ordered lines',
      () async {
        final env = await _newEnv();
        final repo = env.repo;
        final cookieId = await repo.createRecipe(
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
        final cakeId = await repo.createRecipe(
          const RecipeDraft(
            name: 'Vanilla sponge',
            notes: '  Line the tin.  ',
            basis: RecipeBasis.roundCake,
            baseYieldMilli: 2000,
            baseDiameterMm: 205,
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
        expect(cookieId, 1);
        expect(cakeId, 2);

        final recipes = await repo.listRecipes();
        expect(recipes.map((recipe) => recipe.name), [
          'Sugar cookies',
          'Vanilla sponge',
        ]);
        expect(recipes.first.yieldUnitLabel, 'cookie');
        expect(recipes.first.yieldUnitPluralLabel, 'cookies');
        expect(recipes.first.baseDiameterMm, isNull);
        expect(recipes.first.ingredients.map((line) => line.position), [0, 1]);

        final cake = await repo.getRecipe(cakeId);
        expect(cake.basis, RecipeBasis.roundCake);
        expect(cake.baseYieldMilli, 2000);
        expect(cake.baseDiameterMm, 205);
        expect(cake.notes, 'Line the tin.');
        expect(cake.yieldUnitLabel, '');
        expect(cake.ingredients.map((line) => line.name), ['Flour', 'Eggs']);
        expect(cake.ingredients.map((line) => line.quantityMilli), [
          300000,
          5000,
        ]);

        env.clock.now = DateTime(2026, 12, 28, 10, 5);
        await repo.updateRecipe(
          cookieId,
          const RecipeDraft(
            name: 'Lemon cookies',
            notes: 'Chill the dough.',
            basis: RecipeBasis.units,
            baseYieldMilli: 24000,
            yieldUnitLabel: 'cookie',
            yieldUnitPluralLabel: '',
            ingredients: [
              RecipeIngredientDraft(
                name: 'Flour',
                quantityMilli: 200000,
                unitLabel: 'g',
              ),
            ],
          ),
        );
        final updated = await repo.getRecipe(cookieId);
        expect(updated.name, 'Lemon cookies');
        expect(updated.notes, 'Chill the dough.');
        expect(updated.baseYieldMilli, 24000);
        expect(updated.yieldUnitPluralLabel, 'cookie');
        expect(updated.ingredients, hasLength(1));
        expect(updated.ingredients.single.name, 'Flour');
        expect(updated.createdAt, cake.createdAt);
        expect(updated.updatedAt, DateTime.utc(2026, 12, 28, 10, 5));
        expect(updated.updatedAt, isNot(updated.createdAt));

        await repo.deleteRecipe(cookieId);
        await expectLater(
          repo.getRecipe(cookieId),
          _recipeError('recipe_not_found'),
        );
        expect(await repo.listRecipes(), hasLength(1));
        final remainingLines = await env.db.query(
          'recipe_ingredients',
          where: 'recipe_id = ?',
          whereArgs: [cookieId],
        );
        expect(remainingLines, isEmpty);
        await expectLater(
          repo.deleteRecipe(cookieId),
          _recipeError('recipe_not_found'),
        );
      },
    );

    test('validates recipe drafts and cascade invariants', () async {
      final env = await _newEnv();
      final repo = env.repo;
      const baseIngredient = [
        RecipeIngredientDraft(
          name: 'Flour',
          quantityMilli: 100000,
          unitLabel: 'g',
        ),
      ];
      RecipeDraft units({
        String name = 'Cookies',
        int yieldMilli = 1000,
        String unit = 'cookie',
        String plural = '',
        int? diameter,
        List<RecipeIngredientDraft> ingredients = baseIngredient,
      }) => RecipeDraft(
        name: name,
        basis: RecipeBasis.units,
        baseYieldMilli: yieldMilli,
        yieldUnitLabel: unit,
        yieldUnitPluralLabel: plural,
        baseDiameterMm: diameter,
        ingredients: ingredients,
      );
      RecipeDraft cake({
        int yieldMilli = 1000,
        int? diameter = 200,
        List<RecipeIngredientDraft> ingredients = baseIngredient,
      }) => RecipeDraft(
        name: 'Cake',
        basis: RecipeBasis.roundCake,
        baseYieldMilli: yieldMilli,
        baseDiameterMm: diameter,
        ingredients: ingredients,
      );

      await _expectError(
        () => repo.createRecipe(units(name: '   ')),
        'recipe_name_required',
      );
      await _expectError(
        () => repo.createRecipe(units(name: 'x' * 81)),
        'text_too_long',
      );
      await _expectError(
        () => repo.createRecipe(units(ingredients: const [])),
        'recipe_ingredients_required',
      );
      await _expectError(
        () => repo.createRecipe(
          units(
            ingredients: const [
              RecipeIngredientDraft(
                name: '',
                quantityMilli: 1000,
                unitLabel: 'g',
              ),
            ],
          ),
        ),
        'recipe_ingredient_invalid',
      );
      await _expectError(
        () => repo.createRecipe(
          units(
            ingredients: const [
              RecipeIngredientDraft(
                name: 'Flour',
                quantityMilli: 0,
                unitLabel: 'g',
              ),
            ],
          ),
        ),
        'recipe_ingredient_invalid',
      );
      await _expectError(
        () => repo.createRecipe(units(yieldMilli: 0)),
        'recipe_yield_invalid',
      );
      await _expectError(
        () => repo.createRecipe(units(unit: '')),
        'recipe_unit_required',
      );
      await _expectError(
        () => repo.createRecipe(units(diameter: 200)),
        'recipe_diameter_invalid',
      );
      await _expectError(
        () => repo.createRecipe(cake(yieldMilli: 1500)),
        'recipe_cake_count_invalid',
      );
      await _expectError(
        () => repo.createRecipe(cake(yieldMilli: 0)),
        'recipe_cake_count_invalid',
      );
      await _expectError(
        () => repo.createRecipe(cake(diameter: null)),
        'recipe_diameter_invalid',
      );
      await _expectError(
        () => repo.createRecipe(cake(diameter: 0)),
        'recipe_diameter_invalid',
      );
      await _expectError(
        () => repo.createRecipe(cake(diameter: kMaxDiameterMm + 1)),
        'recipe_diameter_invalid',
      );
      expect(await repo.listRecipes(), isEmpty);

      await expectLater(
        repo.updateRecipe(99, units()),
        _recipeError('recipe_not_found'),
      );
    });
  });
}
