import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/money.dart';
import '../../core/recipes.dart';
import '../../data/models.dart';
import '../../data/shop_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../widgets/app_card.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/quantity_stepper_field.dart';
import 'recipe_form_screen.dart';
import 'recipe_text.dart';

class RecipeDetailScreen extends StatefulWidget {
  const RecipeDetailScreen({super.key, required this.recipeId});

  final int recipeId;

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  int _revision = -1;
  Future<Recipe>? _future;

  Future<Recipe> _load(ShopRepository repo) => repo.getRecipe(widget.recipeId);

  void _ensure(AppState state) {
    if (_revision != state.revision) {
      _revision = state.revision;
      _future = _load(state.repository);
    }
  }

  Future<void> _edit(Recipe recipe) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => RecipeFormScreen(recipe: recipe)),
    );
  }

  Future<void> _delete(Recipe recipe) async {
    final l10n = context.l10n;
    final state = context.read<AppState>();
    final navigator = Navigator.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.tr('recipe.delete_confirm_title'),
      message: l10n.tr('recipe.delete_confirm_body'),
      confirmLabel: l10n.tr('recipe.delete_ok'),
      cancelLabel: l10n.tr('common.cancel'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await state.run(() => state.repository.deleteRecipe(recipe.id));
      if (!mounted) return;
      showAppSnack(context, l10n.tr('recipe.deleted_snack'));
      navigator.pop();
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    _ensure(state);
    final l10n = context.l10n;
    return FutureBuilder<Recipe>(
      future: _future,
      builder: (context, snapshot) {
        final recipe = snapshot.data;
        return Scaffold(
          appBar: detailAppBar(
            context,
            recipe?.name ?? l10n.tr('inventory.recipes_tab'),
            actions: [
              if (recipe != null)
                IconButton(
                  tooltip: l10n.tr('recipe.edit'),
                  onPressed: () => _edit(recipe),
                  icon: const Icon(Icons.edit_outlined),
                ),
              if (recipe != null)
                IconButton(
                  tooltip: l10n.tr('recipe.delete'),
                  onPressed: () => _delete(recipe),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
            ],
          ),
          body: _buildBody(context, snapshot, recipe),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    AsyncSnapshot<Recipe> snapshot,
    Recipe? recipe,
  ) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    if (snapshot.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                localizedError(l10n, snapshot.error!),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: () => setState(() => _revision = -1),
                child: Text(l10n.tr('common.retry')),
              ),
            ],
          ),
        ),
      );
    }
    if (recipe == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Eyebrow(
                l10n.tr(
                  recipe.isRoundCake
                      ? 'recipe.round_cake_base'
                      : 'recipe.units_base',
                ),
              ),
              const SizedBox(height: 8),
              OrnamentedCard(
                padding: const EdgeInsets.all(17),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow(
                      l10n.tr('recipe.base_batch'),
                      color: AppColors.muted,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      recipeBaseHeroLabel(l10n, locale, recipe),
                      style: theme.textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      l10n.tr(
                        recipe.isRoundCake
                            ? 'recipe.cake_base_helper'
                            : 'recipe.units_base_helper',
                      ),
                      style: theme.textTheme.bodySmall!.copyWith(
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              _RecipeCalculator(key: ObjectKey(recipe), recipe: recipe),
              if ((recipe.notes ?? '').trim().isNotEmpty) ...[
                SectionHeader(l10n.tr('common.notes')),
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    recipe.notes!.trim(),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RecipeCalculator extends StatefulWidget {
  const _RecipeCalculator({super.key, required this.recipe});

  final Recipe recipe;

  @override
  State<_RecipeCalculator> createState() => _RecipeCalculatorState();
}

class _RecipeCalculatorState extends State<_RecipeCalculator> {
  final _targetYield = TextEditingController();
  final _targetCakes = TextEditingController();
  final _targetDiameter = TextEditingController();
  bool _prefilled = false;

  Recipe get _recipe => widget.recipe;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final separator = decimalSeparatorForLocale(context.intlLocale);
    if (_recipe.isRoundCake) {
      _targetCakes.text = (_recipe.baseYieldMilli ~/ kMilli).toString();
      _targetDiameter.text = diameterMmToCmInput(
        _recipe.baseDiameterMm!,
        decimalSeparator: separator,
      );
    } else {
      _targetYield.text = quantityToInput(
        _recipe.baseYieldMilli,
        allowsFraction: true,
        decimalSeparator: separator,
      );
    }
  }

  @override
  void dispose() {
    _targetYield.dispose();
    _targetCakes.dispose();
    _targetDiameter.dispose();
    super.dispose();
  }

  RecipeScaleResult? _currentScale() {
    if (_recipe.isRoundCake) {
      final count = parseQuantityToMilli(
        _targetCakes.text,
        allowsFraction: false,
      );
      final diameter = parseDiameterMm(_targetDiameter.text);
      if (count == null || count <= 0 || diameter == null) return null;
      return _recipe.scale(targetYieldMilli: count, targetDiameterMm: diameter);
    }
    final target = parseQuantityToMilli(
      _targetYield.text,
      allowsFraction: true,
    );
    if (target == null || target <= 0) return null;
    return _recipe.scale(targetYieldMilli: target);
  }

  String? _targetSummary(
    AppLocalizations l10n,
    String locale,
    RecipeScaleResult? scale,
  ) {
    if (scale == null) return null;
    if (_recipe.isRoundCake) {
      return recipeCakeSizeLabel(
        l10n,
        locale,
        scale.targetYieldMilli,
        scale.targetDiameterMm!,
      );
    }
    return recipeYieldWithUnit(
      l10n: l10n,
      locale: locale,
      recipe: _recipe,
      quantityMilli: scale.targetYieldMilli,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = context.intlLocale;
    final scale = _currentScale();
    final targetSummary = _targetSummary(l10n, locale, scale);
    final factorText = scale == null
        ? '—'
        : '×${formatRecipeFactor(scale.factor, locale)}';
    final parsedYield = parseQuantityToMilli(
      _targetYield.text,
      allowsFraction: true,
    );
    final parsedCakes = parseQuantityToMilli(
      _targetCakes.text,
      allowsFraction: false,
    );
    final yieldSuffix = recipeYieldUnitSuffix(
      recipe: _recipe,
      quantityMilli: parsedYield ?? _recipe.baseYieldMilli,
    );
    final cakeSuffix = recipeCakeUnit(
      l10n,
      parsedCakes != null && parsedCakes > 0
          ? parsedCakes
          : _recipe.baseYieldMilli,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l10n.tr('recipe.scale_title')),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Form(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_recipe.isRoundCake) ...[
                  QuantityStepperField(
                    controller: _targetCakes,
                    allowsFraction: false,
                    stepMilli: kMilli,
                    minMilli: kMilli,
                    labelText: l10n.tr('recipe.target_cakes'),
                    suffixText: cakeSuffix,
                    validator: (value) {
                      final milli = parseQuantityToMilli(
                        value ?? '',
                        allowsFraction: false,
                      );
                      if (milli == null) {
                        return l10n.tr(
                          hasFractionalPart(value ?? '')
                              ? 'validation.whole_quantity'
                              : 'validation.invalid_quantity',
                        );
                      }
                      if (milli <= 0) {
                        return l10n.tr('validation.cake_count_positive');
                      }
                      return null;
                    },
                    onChanged: () => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  QuantityStepperField(
                    controller: _targetDiameter,
                    allowsFraction: true,
                    stepMilli: kMilli,
                    minMilli: kMilli,
                    labelText: l10n.tr('recipe.target_diameter'),
                    suffixText: 'cm',
                    validator: (value) {
                      if (parseDiameterMm(value ?? '') == null) {
                        return l10n.tr('validation.invalid_diameter');
                      }
                      return null;
                    },
                    onChanged: () => setState(() {}),
                  ),
                ] else
                  QuantityStepperField(
                    controller: _targetYield,
                    allowsFraction: true,
                    stepMilli: kMilli,
                    minMilli: 100,
                    labelText: l10n.tr('recipe.target_yield'),
                    suffixText: yieldSuffix,
                    validator: (value) {
                      final milli = parseQuantityToMilli(
                        value ?? '',
                        allowsFraction: true,
                      );
                      if (milli == null) {
                        return l10n.tr('validation.invalid_quantity');
                      }
                      if (milli <= 0) {
                        return l10n.tr('validation.quantity_positive');
                      }
                      return null;
                    },
                    onChanged: () => setState(() {}),
                  ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.tr('recipe.scales_to'),
                          style: theme.textTheme.bodySmall!.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.sageDark,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.sageLight,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            factorText,
                            style: const TextStyle(
                              fontFamily: 'DMSans',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.sageDark,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (targetSummary != null)
                      Text(
                        targetSummary,
                        style: theme.textTheme.bodySmall!.copyWith(
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SectionHeader(
          l10n.tr('recipe.ingredients'),
          trailing: _TargetChip(text: targetSummary ?? '—'),
        ),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              for (var i = 0; i < _recipe.ingredients.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _IngredientResultRow(
                  ingredient: _recipe.ingredients[i],
                  scaledQuantityMilli: scale?.lines[i].quantityMilli,
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Text(
            l10n.tr('recipe.calculated_note', {
              'base': recipeBaseYieldLabel(l10n, locale, _recipe),
            }),
            style: theme.textTheme.bodySmall!.copyWith(fontSize: 12),
          ),
        ),
      ],
    );
  }
}

class _TargetChip extends StatelessWidget {
  const _TargetChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 170),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.sageLight,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'DMSans',
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            height: 1.25,
            color: AppColors.sageDark,
          ),
        ),
      ),
    );
  }
}

class _IngredientResultRow extends StatelessWidget {
  const _IngredientResultRow({
    required this.ingredient,
    required this.scaledQuantityMilli,
  });

  final RecipeIngredient ingredient;
  final int? scaledQuantityMilli;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final baseQuantity = formatIngredientQuantity(
      locale: locale,
      quantityMilli: ingredient.quantityMilli,
      unitLabel: ingredient.unitLabel,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ingredient.name,
                  style: theme.textTheme.titleSmall!.copyWith(fontSize: 14.5),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.tr('recipe.base_quantity', {'qty': baseQuantity}),
                  style: theme.textTheme.bodySmall!.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (scaledQuantityMilli == null)
            Text(
              '—',
              style: theme.textTheme.titleMedium!.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            )
          else
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: formatQuantity(
                      scaledQuantityMilli!,
                      locale,
                      allowsFraction: true,
                    ),
                    style: const TextStyle(
                      fontFamily: 'DMSans',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: AppColors.cocoa,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  TextSpan(
                    text: ' ${ingredient.unitLabel}',
                    style: const TextStyle(
                      fontFamily: 'DMSans',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      height: 1.25,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
              textAlign: TextAlign.right,
            ),
        ],
      ),
    );
  }
}
