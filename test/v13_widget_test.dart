import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweet_whisk/data/models.dart';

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

Finder _field(String label) => find.widgetWithText(TextFormField, label);

String _fieldText(WidgetTester tester, String label, {int index = 0}) {
  final field = tester.widget<TextFormField>(_field(label).at(index));
  return field.controller?.text ?? '';
}

Future<void> _enter(
  WidgetTester tester,
  String label,
  String text, {
  int index = 0,
}) async {
  final field = _field(label).at(index);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pump();
}

Finder _stepButton(String tooltip, {int index = 0}) => find
    .byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == tooltip,
    )
    .at(index);

Future<void> _openRecipes(WidgetTester tester) async {
  await _tapTab(tester, 'Inventory');
  await tester.tap(find.text('Recipes'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(setUpTestEnvironment);

  testWidgets('units recipe can be created, scaled, edited and deleted', (
    tester,
  ) async {
    final h = await createHarness();
    await pumpApp(tester, h);
    await _openRecipes(tester);
    expect(find.text('No recipes yet'), findsOneWidget);
    expect(find.text('New recipe'), findsNothing);

    await tester.tap(find.text('Add your first recipe'));
    await tester.pumpAndSettle();
    expect(find.text('New recipe'), findsOneWidget);

    await _enter(tester, 'Recipe name', 'Sugar cookies');
    await _enter(tester, 'Base yield', '36');
    await _enter(tester, 'Unit for one', 'cookie');
    await _enter(tester, 'Plural unit (optional)', 'cookies');
    await _enter(tester, 'Ingredient', 'Flour', index: 0);
    await _enter(tester, 'Qty', '300', index: 0);
    await _enter(tester, 'Unit', 'g', index: 0);

    await _tapVisible(
      tester,
      find.widgetWithText(OutlinedButton, 'Add ingredient'),
    );
    await _enter(tester, 'Ingredient', 'Sugar', index: 1);
    await _enter(tester, 'Qty', '150', index: 1);
    await _enter(tester, 'Unit', 'g', index: 1);

    await tester.tap(find.widgetWithText(FilledButton, 'Save recipe'));
    await tester.pumpAndSettle();

    expect(find.text('Sugar cookies'), findsOneWidget);
    expect(find.text('36 cookies'), findsOneWidget);
    expect(find.text('Units'), findsOneWidget);
    expect(find.text('2 ingredients'), findsOneWidget);
    final saved = (await h.repo.listRecipes()).single;
    expect(saved.yieldUnitLabel, 'cookie');
    expect(saved.yieldUnitPluralLabel, 'cookies');
    expect(saved.baseYieldMilli, 36000);
    expect(saved.ingredients.map((line) => line.name), ['Flour', 'Sugar']);

    await tester.tap(find.text('Sugar cookies'));
    await tester.pumpAndSettle();
    expect(find.text('UNITS · BASE RECIPE'), findsOneWidget);
    expect(find.text('Makes 36 cookies'), findsOneWidget);
    expect(_fieldText(tester, 'Desired yield'), '36');
    expect(find.text('Base 300 g'), findsOneWidget);
    expect(find.textContaining('300 g'), findsWidgets);

    await _tapVisible(tester, _stepButton('Increase quantity'));
    expect(_fieldText(tester, 'Desired yield'), '37');
    expect(find.textContaining('308.333'), findsOneWidget);
    expect(find.textContaining('154.167'), findsOneWidget);

    await _enter(tester, 'Desired yield', '54');
    expect(find.text('×1.5'), findsOneWidget);
    expect(find.text('54 cookies'), findsWidgets);
    expect(find.textContaining('450'), findsOneWidget);
    expect(find.textContaining('225'), findsOneWidget);
    expect(find.text('Base 300 g'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit recipe'));
    await tester.pumpAndSettle();
    expect(find.text('Edit recipe'), findsOneWidget);
    expect(find.textContaining('changed after saving'), findsOneWidget);
    expect(_fieldText(tester, 'Recipe name'), 'Sugar cookies');
    expect(_fieldText(tester, 'Base yield'), '36');
    expect(_fieldText(tester, 'Unit for one'), 'cookie');
    expect(_fieldText(tester, 'Plural unit (optional)'), 'cookies');
    expect(_fieldText(tester, 'Ingredient', index: 0), 'Flour');
    expect(_fieldText(tester, 'Qty', index: 0), '300');

    await _enter(tester, 'Recipe name', 'Lemon cookies');
    await _enter(tester, 'Base yield', '24');
    await tester.tap(find.widgetWithText(FilledButton, 'Save recipe'));
    await tester.pumpAndSettle();
    expect(find.text('Lemon cookies'), findsOneWidget);
    expect(find.text('Makes 24 cookies'), findsOneWidget);
    expect(_fieldText(tester, 'Desired yield'), '24');
    final edited = (await h.repo.listRecipes()).single;
    expect(edited.name, 'Lemon cookies');
    expect(edited.baseYieldMilli, 24000);
    expect(edited.basis, RecipeBasis.units);

    await tester.tap(find.byTooltip('Delete recipe'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this recipe?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('No recipes yet'), findsOneWidget);
    expect(await h.repo.listRecipes(), isEmpty);
  });

  testWidgets('cake recipe scales by pan area and keeps steppers in bounds', (
    tester,
  ) async {
    final h = await createHarness();
    await h.repo.createRecipe(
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
    h.state.bump();
    await pumpApp(tester, h);
    await _openRecipes(tester);

    expect(find.text('Vanilla sponge'), findsOneWidget);
    expect(find.text('1 cake × 20 cm'), findsOneWidget);
    expect(find.text('Round cake'), findsOneWidget);
    expect(find.text('2 ingredients'), findsOneWidget);

    await tester.tap(find.text('Vanilla sponge'));
    await tester.pumpAndSettle();
    expect(find.text('ROUND CAKE · BASE RECIPE'), findsOneWidget);
    expect(find.text('1 cake · 20 cm'), findsWidgets);
    expect(_fieldText(tester, 'Cakes'), '1');
    expect(_fieldText(tester, 'Diameter'), '20');

    await _tapVisible(tester, _stepButton('Increase quantity', index: 1));
    expect(_fieldText(tester, 'Cakes'), '1');
    expect(_fieldText(tester, 'Diameter'), '21');
    expect(find.text('×1.103'), findsOneWidget);
    expect(find.textContaining('330.75'), findsOneWidget);
    expect(find.textContaining('5.513'), findsOneWidget);

    await _tapVisible(tester, _stepButton('Increase quantity', index: 0));
    expect(_fieldText(tester, 'Cakes'), '2');
    expect(find.text('×2.205'), findsOneWidget);
    expect(find.textContaining('661.5'), findsOneWidget);
    expect(find.text('2 cakes · 21 cm'), findsWidgets);

    await _enter(tester, 'Cakes', '1');
    await _enter(tester, 'Diameter', '26');
    expect(find.text('×1.69'), findsOneWidget);
    expect(find.textContaining('507'), findsOneWidget);
    expect(find.textContaining('8.45'), findsOneWidget);
    expect(find.text('1 cake · 26 cm'), findsWidgets);
    expect(find.text('Base 300 g'), findsOneWidget);

    final decreases = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Decrease quantity',
    );
    final decreaseButtons = tester
        .widgetList<IconButton>(decreases)
        .toList(growable: false);
    expect(decreaseButtons.first.onPressed, isNull);

    final stored = (await h.repo.listRecipes()).single;
    expect(stored.basis, RecipeBasis.roundCake);
    expect(stored.baseYieldMilli, 1000);
    expect(stored.baseDiameterMm, 200);
  });

  testWidgets('new cake recipes use the round cake fields and stay usable', (
    tester,
  ) async {
    final h = await createHarness();
    await pumpApp(tester, h);
    await _openRecipes(tester);
    await _tapVisible(tester, find.text('Add your first recipe'));

    await _enter(tester, 'Recipe name', 'Lemon drizzle cake');
    await _tapVisible(tester, find.text('Round cake'));
    expect(_field('Base yield'), findsNothing);
    expect(_fieldText(tester, 'Cakes'), '1');
    expect(_fieldText(tester, 'Diameter'), '20');
    expect(find.textContaining('1 cake at 20 cm'), findsOneWidget);

    await _tapVisible(tester, _stepButton('Increase quantity', index: 1));
    expect(_fieldText(tester, 'Diameter'), '21');
    expect(find.textContaining('1 cake at 21 cm'), findsOneWidget);

    await _enter(tester, 'Ingredient', 'Flour', index: 0);
    await _enter(tester, 'Qty', '225', index: 0);
    await _enter(tester, 'Unit', 'g', index: 0);
    await tester.tap(find.widgetWithText(FilledButton, 'Save recipe'));
    await tester.pumpAndSettle();

    expect(find.text('Lemon drizzle cake'), findsOneWidget);
    expect(find.text('1 cake × 21 cm'), findsOneWidget);
    final stored = (await h.repo.listRecipes()).single;
    expect(stored.basis, RecipeBasis.roundCake);
    expect(stored.baseYieldMilli, 1000);
    expect(stored.baseDiameterMm, 210);
  });

  testWidgets('calculator validates an empty yield and stepper clears it', (
    tester,
  ) async {
    final h = await createHarness();
    await h.repo.createRecipe(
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
        ],
      ),
    );
    h.state.bump();
    await pumpApp(tester, h);
    await _openRecipes(tester);
    await tester.tap(find.text('Sugar cookies'));
    await tester.pumpAndSettle();

    await _enter(tester, 'Desired yield', '');
    expect(find.text('Enter a valid quantity'), findsOneWidget);
    expect(find.text('—'), findsWidgets);

    await _tapVisible(tester, _stepButton('Increase quantity'));
    expect(_fieldText(tester, 'Desired yield'), '1');
    expect(find.text('Enter a valid quantity'), findsNothing);
    expect(find.textContaining('8.333'), findsOneWidget);
  });

  testWidgets('recipe screens fit a small phone with larger text', (
    tester,
  ) async {
    final h = await createHarness();
    await h.repo.createRecipe(
      const RecipeDraft(
        name: 'Chocolate fudge celebration cake',
        notes:
            'Melt the chocolate slowly, cool it completely and fold gently before baking.',
        basis: RecipeBasis.roundCake,
        baseYieldMilli: 1000,
        baseDiameterMm: 220,
        ingredients: [
          RecipeIngredientDraft(
            name: 'Dark chocolate',
            quantityMilli: 250000,
            unitLabel: 'g',
          ),
          RecipeIngredientDraft(
            name: 'Unsalted butter',
            quantityMilli: 225000,
            unitLabel: 'g',
          ),
          RecipeIngredientDraft(
            name: 'Caster sugar',
            quantityMilli: 300000,
            unitLabel: 'g',
          ),
          RecipeIngredientDraft(
            name: 'Eggs',
            quantityMilli: 6000,
            unitLabel: 'eggs',
          ),
          RecipeIngredientDraft(
            name: 'Self-raising flour',
            quantityMilli: 250000,
            unitLabel: 'g',
          ),
        ],
      ),
    );
    await h.repo.createRecipe(
      const RecipeDraft(
        name: 'Lemon and poppy seed cookies',
        basis: RecipeBasis.units,
        baseYieldMilli: 36000,
        yieldUnitLabel: 'cookie',
        yieldUnitPluralLabel: 'cookies',
        ingredients: [
          RecipeIngredientDraft(
            name: 'Plain flour',
            quantityMilli: 300000,
            unitLabel: 'g',
          ),
          RecipeIngredientDraft(
            name: 'Poppy seeds',
            quantityMilli: 25000,
            unitLabel: 'g',
          ),
        ],
      ),
    );
    h.state.bump();
    await pumpApp(tester, h, size: const Size(360, 780), textScale: 1.2);
    await _openRecipes(tester);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Chocolate fudge celebration cake'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lemon and poppy seed cookies'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.text('New recipe'));
    expect(tester.takeException(), isNull);
    await _tapVisible(tester, find.text('Round cake'));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Add ingredient'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Portuguese recipe prefill uses commas and localized labels', (
    tester,
  ) async {
    final h = await createHarness(language: 'pt_PT');
    await h.repo.createRecipe(
      const RecipeDraft(
        name: 'Massa de bolos',
        basis: RecipeBasis.units,
        baseYieldMilli: 1500,
        yieldUnitLabel: 'kg',
        yieldUnitPluralLabel: 'kg',
        ingredients: [
          RecipeIngredientDraft(
            name: 'Farinha',
            quantityMilli: 500000,
            unitLabel: 'g',
          ),
        ],
      ),
    );
    h.state.bump();
    await pumpApp(tester, h);
    await _tapTab(tester, 'Inventário');
    await tester.tap(find.text('Receitas'));
    await tester.pumpAndSettle();
    expect(find.text('Receitas'), findsWidgets);
    expect(find.text('1 receita'), findsOneWidget);

    await tester.tap(find.text('Massa de bolos'));
    await tester.pumpAndSettle();
    expect(find.text('UNIDADES · RECEITA BASE'), findsOneWidget);
    expect(find.text('Rende 1,5 kg'), findsOneWidget);
    expect(_fieldText(tester, 'Rendimento pretendido'), '1,5');

    await tester.tap(find.byTooltip('Editar receita'));
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'Rendimento base'), '1,5');
    expect(_fieldText(tester, 'Unidade para um'), 'kg');
  });
}
