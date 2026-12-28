import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/app_card.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_chip.dart';
import 'recipe_text.dart';

class RecipesList extends StatelessWidget {
  const RecipesList({
    super.key,
    required this.recipes,
    required this.onOpenRecipe,
  });

  final List<Recipe> recipes;
  final ValueChanged<int> onOpenRecipe;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                recipeOverviewLabel(l10n, recipes),
                style: theme.textTheme.bodySmall!.copyWith(fontSize: 13),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < recipes.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _RecipeCard(
                  recipe: recipes[i],
                  baseYield: recipeBaseYieldLabel(l10n, locale, recipes[i]),
                  onTap: () => onOpenRecipe(recipes[i].id),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RecipeCard extends StatelessWidget {
  const _RecipeCard({
    required this.recipe,
    required this.baseYield,
    required this.onTap,
  });

  final Recipe recipe;
  final String baseYield;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cake = recipe.isRoundCake;
    final tileColor = cake ? AppColors.honeyLight : AppColors.sageLight;
    final iconColor = cake ? AppColors.honey : AppColors.sageDark;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tileColor,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              cake ? Icons.cake_outlined : Icons.cookie_outlined,
              color: iconColor,
              size: 23,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recipe.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium!.copyWith(fontSize: 16),
                ),
                const SizedBox(height: 2),
                Text(
                  baseYield,
                  style: theme.textTheme.bodyMedium!.copyWith(
                    fontSize: 13,
                    color: AppColors.cocoaSoft,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusChip(
                      label: recipeBasisLabel(l10n, recipe),
                      tone: cake ? BrandTone.honey : BrandTone.sage,
                    ),
                    Text(
                      l10n.trn('count.ingredients', recipe.ingredients.length),
                      style: theme.textTheme.bodySmall!.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.muted,
            size: 22,
          ),
        ],
      ),
    );
  }
}
