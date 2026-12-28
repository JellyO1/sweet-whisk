import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/money.dart';
import '../../core/recipes.dart';
import '../../core/units.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/quantity_stepper_field.dart';
import '../widgets/status_chip.dart';
import 'recipe_text.dart';

class RecipeFormScreen extends StatefulWidget {
  const RecipeFormScreen({super.key, this.recipe});

  final Recipe? recipe;

  @override
  State<RecipeFormScreen> createState() => _RecipeFormScreenState();
}

class _IngredientControllers {
  _IngredientControllers({
    String name = '',
    String quantity = '',
    String unit = '',
  }) : name = TextEditingController(text: name),
       quantity = TextEditingController(text: quantity),
       unit = TextEditingController(text: unit);

  final TextEditingController name;
  final TextEditingController quantity;
  final TextEditingController unit;

  void dispose() {
    name.dispose();
    quantity.dispose();
    unit.dispose();
  }
}

class _RecipeFormScreenState extends State<RecipeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _notes;
  late final TextEditingController _yield;
  late final TextEditingController _unitLabel;
  late final TextEditingController _unitPlural;
  late final TextEditingController _baseCakes;
  late final TextEditingController _baseDiameter;
  late final List<_IngredientControllers> _ingredients;
  final _retiredIngredients = <_IngredientControllers>[];
  late RecipeBasis _basis;
  bool _prefilled = false;
  bool _saving = false;
  String? _ingredientError;

  bool get _isEditing => widget.recipe != null;

  @override
  void initState() {
    super.initState();
    final recipe = widget.recipe;
    _name = TextEditingController(text: recipe?.name ?? '');
    _notes = TextEditingController(text: recipe?.notes ?? '');
    _yield = TextEditingController();
    _unitLabel = TextEditingController(
      text: recipe != null && !recipe.isRoundCake ? recipe.yieldUnitLabel : '',
    );
    _unitPlural = TextEditingController(
      text:
          recipe != null &&
              !recipe.isRoundCake &&
              recipe.yieldUnitPluralLabel != recipe.yieldUnitLabel
          ? recipe.yieldUnitPluralLabel
          : '',
    );
    _baseCakes = TextEditingController();
    _baseDiameter = TextEditingController();
    _basis = recipe?.basis ?? RecipeBasis.units;
    if (recipe != null && recipe.ingredients.isNotEmpty) {
      _ingredients = [
        for (final ingredient in recipe.ingredients)
          _IngredientControllers(
            name: ingredient.name,
            unit: ingredient.unitLabel,
          ),
      ];
    } else {
      _ingredients = [_IngredientControllers()];
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final separator = decimalSeparatorForLocale(context.intlLocale);
    final recipe = widget.recipe;
    _yield.text = recipe != null && !recipe.isRoundCake
        ? quantityToInput(
            recipe.baseYieldMilli,
            allowsFraction: true,
            decimalSeparator: separator,
          )
        : '1';
    _baseCakes.text = recipe != null && recipe.isRoundCake
        ? (recipe.baseYieldMilli ~/ kMilli).toString()
        : '1';
    _baseDiameter.text = recipe != null && recipe.isRoundCake
        ? diameterMmToCmInput(
            recipe.baseDiameterMm!,
            decimalSeparator: separator,
          )
        : '20';
    if (recipe != null) {
      for (var i = 0; i < _ingredients.length; i++) {
        _ingredients[i].quantity.text = quantityToInput(
          recipe.ingredients[i].quantityMilli,
          allowsFraction: true,
          decimalSeparator: separator,
        );
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _yield.dispose();
    _unitLabel.dispose();
    _unitPlural.dispose();
    _baseCakes.dispose();
    _baseDiameter.dispose();
    for (final ingredient in _ingredients) {
      ingredient.dispose();
    }
    for (final ingredient in _retiredIngredients) {
      ingredient.dispose();
    }
    super.dispose();
  }

  void _selectBasis(RecipeBasis basis) {
    if (_isEditing || _basis == basis) return;
    setState(() => _basis = basis);
  }

  void _addIngredient() {
    setState(() {
      _ingredients.add(_IngredientControllers());
      _ingredientError = null;
    });
  }

  void _removeIngredient(int index) {
    setState(() {
      _retiredIngredients.add(_ingredients.removeAt(index));
      _ingredientError = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = context.l10n;
    final formValid = _formKey.currentState?.validate() ?? false;
    if (_ingredients.isEmpty) {
      setState(
        () => _ingredientError = l10n.tr('validation.ingredients_required'),
      );
    }
    if (!formValid || _ingredients.isEmpty) return;

    final notes = _notes.text.trim();
    final int baseYieldMilli;
    final int? baseDiameterMm;
    final String unitLabel;
    final String unitPlural;
    switch (_basis) {
      case RecipeBasis.units:
        baseYieldMilli =
            parseQuantityToMilli(_yield.text, allowsFraction: true) ?? 0;
        baseDiameterMm = null;
        unitLabel = _unitLabel.text.trim();
        unitPlural = _unitPlural.text.trim();
      case RecipeBasis.roundCake:
        baseYieldMilli =
            parseQuantityToMilli(_baseCakes.text, allowsFraction: false) ?? 0;
        baseDiameterMm = parseDiameterMm(_baseDiameter.text);
        unitLabel = '';
        unitPlural = '';
    }
    final draft = RecipeDraft(
      name: _name.text.trim(),
      notes: notes.isEmpty ? null : notes,
      basis: _basis,
      baseYieldMilli: baseYieldMilli,
      yieldUnitLabel: unitLabel,
      yieldUnitPluralLabel: unitPlural,
      baseDiameterMm: baseDiameterMm,
      ingredients: [
        for (final ingredient in _ingredients)
          RecipeIngredientDraft(
            name: ingredient.name.text.trim(),
            quantityMilli:
                parseQuantityToMilli(
                  ingredient.quantity.text,
                  allowsFraction: true,
                ) ??
                0,
            unitLabel: ingredient.unit.text.trim(),
          ),
      ],
    );
    final state = context.read<AppState>();
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _ingredientError = null;
    });
    try {
      await state.run(() async {
        if (_isEditing) {
          await state.repository.updateRecipe(widget.recipe!.id, draft);
        } else {
          await state.repository.createRecipe(draft);
        }
      });
      if (!mounted) return;
      showAppSnack(context, l10n.tr('recipe.saved_snack'));
      navigator.pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showErrorSnack(context, error);
    }
  }

  String _cakeHelper(AppLocalizations l10n, String locale) {
    final cakes = parseQuantityToMilli(_baseCakes.text, allowsFraction: false);
    final diameter = parseDiameterMm(_baseDiameter.text);
    if (cakes == null || cakes <= 0 || diameter == null) {
      return l10n.tr('recipe.cake_helper', {
        'cakes': formatCakeCount(l10n, kMilli),
        'diameter': formatDiameterCm(200, locale),
      });
    }
    return l10n.tr('recipe.cake_helper', {
      'cakes': formatCakeCount(l10n, cakes),
      'diameter': formatDiameterCm(diameter, locale),
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = context.intlLocale;
    final parsedYield = parseQuantityToMilli(_yield.text, allowsFraction: true);
    final unitLabel = _unitLabel.text.trim();
    final unitPlural = _unitPlural.text.trim();
    final yieldSuffix = unitLabel.isEmpty
        ? null
        : unitLabelForQuantity(
            unitLabel: unitLabel,
            unitPluralLabel: unitPlural.isEmpty ? unitLabel : unitPlural,
            quantityMilli: parsedYield ?? kMilli,
          );
    final parsedCakes = parseQuantityToMilli(
      _baseCakes.text,
      allowsFraction: false,
    );
    final cakeSuffix = recipeCakeUnit(
      l10n,
      parsedCakes != null && parsedCakes > 0 ? parsedCakes : kMilli,
    );

    return Scaffold(
      appBar: detailAppBar(
        context,
        l10n.tr(_isEditing ? 'recipe.edit_title' : 'recipe.new_title'),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: PageWidth(
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(l10n.tr('recipe.save')),
              ),
            ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        child: PageWidth(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: l10n.tr('recipe.name'),
                    hintText: l10n.tr('recipe.name_hint'),
                    counterText: '',
                    prefixIcon: const Icon(Icons.menu_book_outlined),
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) {
                      return l10n.tr('validation.name_required');
                    }
                    if (text.length > 80) {
                      return l10n.tr('validation.too_long');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),
                Text(
                  l10n.tr('recipe.scales_by'),
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 9),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _BasisOption(
                          label: l10n.tr('recipes.basis_units'),
                          description: l10n.tr('recipe.basis_units_desc'),
                          icon: Icons.cookie_outlined,
                          tone: BrandTone.sage,
                          selected: _basis == RecipeBasis.units,
                          enabled: !_isEditing,
                          onTap: () => _selectBasis(RecipeBasis.units),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _BasisOption(
                          label: l10n.tr('recipes.basis_cake'),
                          description: l10n.tr('recipe.basis_cake_desc'),
                          icon: Icons.cake_outlined,
                          tone: BrandTone.honey,
                          selected: _basis == RecipeBasis.roundCake,
                          enabled: !_isEditing,
                          onTap: () => _selectBasis(RecipeBasis.roundCake),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isEditing) ...[
                  const SizedBox(height: 7),
                  Text(
                    l10n.tr('recipe.basis_locked'),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 18),
                if (_basis == RecipeBasis.units) ...[
                  QuantityStepperField(
                    controller: _yield,
                    allowsFraction: true,
                    stepMilli: kMilli,
                    minMilli: 100,
                    labelText: l10n.tr('recipe.base_yield'),
                    hintText: '1',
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
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _unitLabel,
                    textInputAction: TextInputAction.next,
                    maxLength: 24,
                    decoration: InputDecoration(
                      labelText: l10n.tr('recipe.yield_unit'),
                      hintText: l10n.tr('recipe.yield_unit_hint'),
                      helperText: l10n.tr('recipe.yield_unit_helper'),
                      helperMaxLines: 2,
                      counterText: '',
                      prefixIcon: const Icon(Icons.straighten_rounded),
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) {
                        return l10n.tr('validation.unit_required');
                      }
                      if (text.length > 24) {
                        return l10n.tr('validation.too_long');
                      }
                      return null;
                    },
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _unitPlural,
                    textInputAction: TextInputAction.next,
                    maxLength: 24,
                    decoration: InputDecoration(
                      labelText: l10n.tr('item.unit_plural_label'),
                      hintText: l10n.tr('item.unit_plural_hint'),
                      helperText: l10n.tr('item.unit_plural_helper'),
                      helperMaxLines: 3,
                      counterText: '',
                      prefixIcon: const Icon(Icons.straighten_rounded),
                    ),
                    validator: (value) {
                      if ((value?.trim().length ?? 0) > 24) {
                        return l10n.tr('validation.too_long');
                      }
                      return null;
                    },
                    onChanged: (_) => setState(() {}),
                  ),
                ] else ...[
                  QuantityStepperField(
                    controller: _baseCakes,
                    allowsFraction: false,
                    stepMilli: kMilli,
                    minMilli: kMilli,
                    labelText: l10n.tr('recipe.base_cakes'),
                    hintText: '1',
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
                  const SizedBox(height: 14),
                  QuantityStepperField(
                    controller: _baseDiameter,
                    allowsFraction: true,
                    stepMilli: kMilli,
                    minMilli: kMilli,
                    labelText: l10n.tr('recipe.base_diameter'),
                    hintText: '20',
                    suffixText: 'cm',
                    helperText: _cakeHelper(l10n, locale),
                    validator: (value) {
                      if (parseDiameterMm(value ?? '') == null) {
                        return l10n.tr('validation.invalid_diameter');
                      }
                      return null;
                    },
                    onChanged: () => setState(() {}),
                  ),
                ],
                const SizedBox(height: 22),
                Text(
                  l10n.tr('recipe.ingredients'),
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 9),
                for (var i = 0; i < _ingredients.length; i++) ...[
                  if (i > 0) const SizedBox(height: 9),
                  _IngredientRow(
                    controllers: _ingredients[i],
                    onRemove: () => _removeIngredient(i),
                  ),
                ],
                if (_ingredientError != null) ...[
                  const SizedBox(height: 10),
                  InlineError(_ingredientError!, margin: EdgeInsets.zero),
                ],
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _addIngredient,
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: Text(l10n.tr('recipe.add_ingredient')),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _notes,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 500,
                  maxLines: 4,
                  minLines: 2,
                  decoration: InputDecoration(
                    labelText: l10n.tr('common.notes'),
                    hintText: l10n.tr('recipe.notes_hint'),
                    counterText: '',
                    alignLabelWithHint: true,
                    prefixIcon: const Padding(
                      padding: EdgeInsets.only(bottom: 32),
                      child: Icon(Icons.notes_rounded),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BasisOption extends StatelessWidget {
  const _BasisOption({
    required this.label,
    required this.description,
    required this.icon,
    required this.tone,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final String description;
  final IconData icon;
  final BrandTone tone;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BrandToneColors.of(tone);
    final borderRadius = BorderRadius.circular(15);
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Material(
        color: selected ? const Color(0xFFFFF9EC) : AppColors.ivory,
        shape: RoundedRectangleBorder(
          borderRadius: borderRadius,
          side: BorderSide(
            color: selected ? AppColors.cocoa : AppColors.line,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colors.background,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 19, color: colors.foreground),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall!.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall!.copyWith(
                          fontSize: 11,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 4),
                  Container(
                    width: 19,
                    height: 19,
                    decoration: const BoxDecoration(
                      color: AppColors.sageDark,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: AppColors.ivory,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow({required this.controllers, required this.onRemove});

  final _IngredientControllers controllers;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final compactPadding = const EdgeInsets.symmetric(
      horizontal: 10,
      vertical: 14,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextFormField(
            controller: controllers.name,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            maxLength: 80,
            decoration: InputDecoration(
              labelText: l10n.tr('recipe.ingredient_name'),
              contentPadding: compactPadding,
              counterText: '',
            ),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) {
                return l10n.tr('validation.name_required');
              }
              if (text.length > 80) {
                return l10n.tr('validation.too_long');
              }
              return null;
            },
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 66,
          child: TextFormField(
            controller: controllers.quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              labelText: l10n.tr('recipe.ingredient_qty'),
              hintText: '0',
              contentPadding: compactPadding,
            ),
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
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 62,
          child: TextFormField(
            controller: controllers.unit,
            textInputAction: TextInputAction.next,
            maxLength: 24,
            decoration: InputDecoration(
              labelText: l10n.tr('recipe.ingredient_unit'),
              contentPadding: compactPadding,
              counterText: '',
            ),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) {
                return l10n.tr('validation.unit_required');
              }
              if (text.length > 24) {
                return l10n.tr('validation.too_long');
              }
              return null;
            },
          ),
        ),
        SizedBox(
          width: 38,
          height: 48,
          child: IconButton(
            onPressed: onRemove,
            tooltip: l10n.tr('recipe.remove_ingredient'),
            padding: EdgeInsets.zero,
            iconSize: 20,
            color: AppColors.terracotta,
            icon: const Icon(Icons.close_rounded),
          ),
        ),
      ],
    );
  }
}
