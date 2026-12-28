import '../../core/money.dart';
import '../../core/recipes.dart';
import '../../core/units.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';

String recipeCakeUnit(AppLocalizations l10n, int countMilli) {
  return l10n.trn('recipe.cake_unit', countMilli ~/ kMilli);
}

String formatCakeCount(AppLocalizations l10n, int countMilli) {
  return '${countMilli ~/ kMilli} ${recipeCakeUnit(l10n, countMilli)}';
}

String recipeYieldWithUnit({
  required AppLocalizations l10n,
  required String locale,
  required Recipe recipe,
  required int quantityMilli,
}) {
  return formatQuantityWithUnit(
    quantityMilli,
    locale,
    allowsFraction: true,
    unitLabel: recipe.yieldUnitLabel,
    unitPluralLabel: recipe.yieldUnitPluralLabel,
  );
}

String recipeYieldUnitSuffix({
  required Recipe recipe,
  required int quantityMilli,
}) {
  return unitLabelForQuantity(
    unitLabel: recipe.yieldUnitLabel,
    unitPluralLabel: recipe.yieldUnitPluralLabel,
    quantityMilli: quantityMilli,
  );
}

String recipeCakeSizeLabel(
  AppLocalizations l10n,
  String locale,
  int countMilli,
  int diameterMm,
) {
  return '${formatCakeCount(l10n, countMilli)} · '
      '${formatDiameterCm(diameterMm, locale)}';
}

String recipeBaseYieldLabel(
  AppLocalizations l10n,
  String locale,
  Recipe recipe,
) {
  if (recipe.isRoundCake) {
    return '${formatCakeCount(l10n, recipe.baseYieldMilli)} × '
        '${formatDiameterCm(recipe.baseDiameterMm!, locale)}';
  }
  return recipeYieldWithUnit(
    l10n: l10n,
    locale: locale,
    recipe: recipe,
    quantityMilli: recipe.baseYieldMilli,
  );
}

String recipeBaseHeroLabel(
  AppLocalizations l10n,
  String locale,
  Recipe recipe,
) {
  if (recipe.isRoundCake) {
    return recipeCakeSizeLabel(
      l10n,
      locale,
      recipe.baseYieldMilli,
      recipe.baseDiameterMm!,
    );
  }
  return l10n.tr('recipe.makes', {
    'yield': recipeBaseYieldLabel(l10n, locale, recipe),
  });
}

String recipeBasisLabel(AppLocalizations l10n, Recipe recipe) {
  return l10n.tr(
    recipe.isRoundCake ? 'recipes.basis_cake' : 'recipes.basis_units',
  );
}

String recipeOverviewLabel(AppLocalizations l10n, List<Recipe> recipes) {
  final base = l10n.trn('count.recipes', recipes.length);
  final cakeCount = recipes.where((recipe) => recipe.isRoundCake).length;
  if (cakeCount == 0) return base;
  return '$base · ${l10n.trn('count.cake_recipes', cakeCount)}';
}

String formatIngredientQuantity({
  required String locale,
  required int quantityMilli,
  required String unitLabel,
}) {
  return '${formatQuantity(quantityMilli, locale, allowsFraction: true)} '
      '$unitLabel';
}
