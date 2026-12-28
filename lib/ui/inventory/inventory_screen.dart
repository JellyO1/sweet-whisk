import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/money.dart';
import '../../core/units.dart';
import '../../data/models.dart';
import '../../data/shop_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../presentation.dart';
import '../widgets/app_card.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_chip.dart';
import '../recipes/recipe_detail_screen.dart';
import '../recipes/recipe_form_screen.dart';
import '../recipes/recipes_list.dart';
import 'item_detail_screen.dart';
import 'item_form_screen.dart';

enum _InventorySection { stock, recipes }

class _InventoryData {
  const _InventoryData({required this.items, required this.needs});

  final List<StockItem> items;
  final List<StockNeed> needs;
}

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  ItemCategory? _filter;
  bool _showArchived = false;
  bool _needsClosed = false;
  int _revision = -1;
  Future<_InventoryData>? _future;
  Future<List<Recipe>>? _recipesFuture;
  _InventorySection _section = _InventorySection.stock;

  void _ensure(AppState state) {
    if (_revision != state.revision) {
      _revision = state.revision;
      _future = _load(state.repository);
      _recipesFuture = state.repository.listRecipes();
    }
  }

  Future<_InventoryData> _load(ShopRepository repo) async {
    final items = await repo.listItems(includeArchived: true);
    final needs = await repo.listStockNeeds();
    return _InventoryData(items: items, needs: needs);
  }

  void _retry() {
    final state = context.read<AppState>();
    setState(() {
      _revision = state.revision;
      _future = _load(state.repository);
    });
  }

  void _retryRecipes() {
    final state = context.read<AppState>();
    setState(() {
      _revision = state.revision;
      _recipesFuture = state.repository.listRecipes();
    });
  }

  Future<void> _createItem() {
    return Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const ItemFormScreen()));
  }

  Future<void> _openItem(int itemId) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ItemDetailScreen(itemId: itemId)),
    );
  }

  Future<void> _createRecipe() {
    return Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const RecipeFormScreen()));
  }

  Future<void> _openRecipe(int recipeId) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecipeDetailScreen(recipeId: recipeId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    _ensure(state);
    if (_section == _InventorySection.recipes) {
      return FutureBuilder<List<Recipe>>(
        future: _recipesFuture,
        builder: (context, snapshot) {
          final recipes = snapshot.data;
          return _buildScaffold(
            context,
            floatingActionButton: recipes != null && recipes.isNotEmpty
                ? FloatingActionButton.extended(
                    heroTag: null,
                    onPressed: _createRecipe,
                    icon: const Icon(Icons.add_rounded),
                    label: Text(context.l10n.tr('recipes.add_recipe')),
                  )
                : null,
            body: _buildRecipesBody(context, snapshot),
          );
        },
      );
    }
    return FutureBuilder<_InventoryData>(
      future: _future,
      builder: (context, snapshot) {
        final items = snapshot.data?.items;
        return _buildScaffold(
          context,
          floatingActionButton: items != null && items.isNotEmpty
              ? FloatingActionButton.extended(
                  heroTag: null,
                  onPressed: _createItem,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.l10n.tr('inventory.add_item')),
                )
              : null,
          body: _buildStockBody(context, snapshot),
        );
      },
    );
  }

  Widget _buildScaffold(
    BuildContext context, {
    required Widget body,
    Widget? floatingActionButton,
  }) {
    return Scaffold(
      appBar: brandAppBar(context, context.l10n.tr('nav.inventory')),
      floatingActionButton: floatingActionButton,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: PageWidth(
              child: _InventorySectionSwitch(
                section: _section,
                onChanged: (section) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  if (_section == section) return;
                  setState(() => _section = section);
                },
              ),
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _buildRecipesBody(
    BuildContext context,
    AsyncSnapshot<List<Recipe>> snapshot,
  ) {
    final l10n = context.l10n;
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
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: _retryRecipes,
                child: Text(l10n.tr('common.retry')),
              ),
            ],
          ),
        ),
      );
    }
    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }
    final recipes = snapshot.data!;
    if (recipes.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          title: l10n.tr('recipes.empty_title'),
          message: l10n.tr('recipes.empty_body'),
          actionLabel: l10n.tr('recipes.add_first'),
          onAction: _createRecipe,
        ),
      );
    }
    return RecipesList(recipes: recipes, onOpenRecipe: _openRecipe);
  }

  Widget _buildStockBody(
    BuildContext context,
    AsyncSnapshot<_InventoryData> snapshot,
  ) {
    final l10n = context.l10n;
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
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: _retry,
                child: Text(l10n.tr('common.retry')),
              ),
            ],
          ),
        ),
      );
    }
    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }
    final all = snapshot.data!.items;
    final active = all.where((i) => !i.isArchived).toList();
    final archived = all.where((i) => i.isArchived).toList();
    final locale = context.intlLocale;

    if (all.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          title: l10n.tr('inventory.empty_title'),
          message: l10n.tr('inventory.empty_body'),
          actionLabel: l10n.tr('inventory.add_first'),
          onAction: _createItem,
        ),
      );
    }

    final totalValue = active.fold<int>(
      0,
      (sum, item) => sum + item.stockValueCents,
    );
    final filtered = active
        .where((item) => _filter == null || item.category == _filter)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.tr('inventory.stock_overview', {
                  'items': l10n.trn('count.items', active.length),
                  'value': formatMoney(totalValue, locale),
                }),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall!.copyWith(fontSize: 13),
              ),
              const SizedBox(height: 12),
              _NeedsOverview(
                items: snapshot.data!.needs,
                onOpenItem: _openItem,
                collapsed: _needsClosed,
                onToggleCollapsed: () =>
                    setState(() => _needsClosed = !_needsClosed),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  children: [
                    AppFilterChip(
                      label: l10n.tr('common.all'),
                      selected: _filter == null,
                      onTap: () => setState(() => _filter = null),
                    ),
                    for (final category in ItemCategory.values) ...[
                      const SizedBox(width: 8),
                      AppFilterChip(
                        label: categoryLabel(l10n, category),
                        icon: categoryIcon(category),
                        selected: _filter == category,
                        onTap: () => setState(() => _filter = category),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (filtered.isEmpty)
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    l10n.tr('inventory.no_results'),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              else
                for (var i = 0; i < filtered.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _ItemCard(
                    item: filtered[i],
                    onTap: () => _openItem(filtered[i].id),
                  ),
                ],
              if (archived.isNotEmpty) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () =>
                        setState(() => _showArchived = !_showArchived),
                    icon: Icon(
                      _showArchived
                          ? Icons.unarchive_outlined
                          : Icons.archive_outlined,
                      size: 18,
                    ),
                    label: Text(
                      _showArchived
                          ? l10n.tr('inventory.hide_archived')
                          : l10n.tr('inventory.show_archived', {
                              'count': archived.length,
                            }),
                    ),
                  ),
                ),
                if (_showArchived) ...[
                  const SizedBox(height: 4),
                  for (var i = 0; i < archived.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _ItemCard(
                      item: archived[i],
                      onTap: () => _openItem(archived[i].id),
                    ),
                  ],
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _InventorySectionSwitch extends StatelessWidget {
  const _InventorySectionSwitch({
    required this.section,
    required this.onChanged,
  });

  final _InventorySection section;
  final ValueChanged<_InventorySection> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.creamDeep,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _InventorySectionButton(
              label: l10n.tr('inventory.stock_tab'),
              selected: section == _InventorySection.stock,
              onTap: () => onChanged(_InventorySection.stock),
            ),
          ),
          const SizedBox(width: 3),
          Expanded(
            child: _InventorySectionButton(
              label: l10n.tr('inventory.recipes_tab'),
              selected: section == _InventorySection.recipes,
              onTap: () => onChanged(_InventorySection.recipes),
            ),
          ),
        ],
      ),
    );
  }
}

class _InventorySectionButton extends StatelessWidget {
  const _InventorySectionButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderRadius = BorderRadius.circular(11);
    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: selected ? AppColors.ivory : Colors.transparent,
          borderRadius: borderRadius,
          border: Border.all(
            color: selected
                ? AppColors.line.withValues(alpha: 0.8)
                : Colors.transparent,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppColors.cocoa.withValues(alpha: 0.12),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall!.copyWith(
                  fontSize: 13,
                  color: selected ? AppColors.cocoa : AppColors.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NeedsOverview extends StatelessWidget {
  const _NeedsOverview({
    required this.items,
    required this.onOpenItem,
    required this.collapsed,
    required this.onToggleCollapsed,
  });

  final List<StockNeed> items;
  final ValueChanged<int> onOpenItem;
  final bool collapsed;
  final VoidCallback onToggleCollapsed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final hasNeeds = items.isNotEmpty;
    final hasMissing = items.any((item) => item.missingMilli > 0);
    final hasToCook = items.any((item) => item.toCookMilli > 0);
    final accent = !hasNeeds
        ? AppColors.sageDark
        : hasMissing
        ? AppColors.terracotta
        : AppColors.honey;
    final accentBackground = !hasNeeds
        ? AppColors.sageLight
        : hasMissing
        ? AppColors.terracottaLight
        : AppColors.honeyLight;
    final IconData headerIcon;
    if (!hasNeeds) {
      headerIcon = Icons.check_circle_outline_rounded;
    } else if (hasMissing) {
      headerIcon = Icons.production_quantity_limits_rounded;
    } else if (hasToCook) {
      headerIcon = Icons.local_fire_department_outlined;
    } else {
      headerIcon = Icons.local_shipping_outlined;
    }
    final summary = hasNeeds
        ? l10n.trn('inventory.needs_count', items.length)
        : l10n.tr('inventory.needs_none');

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(14, 14, 4, hasNeeds ? 12 : 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accentBackground,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(headerIcon, size: 21, color: accent),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.tr('inventory.needs_title'),
                        style: theme.textTheme.titleMedium!.copyWith(
                          fontSize: 15.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        summary,
                        style: theme.textTheme.bodySmall!.copyWith(
                          fontSize: 12.5,
                          color: hasNeeds ? AppColors.cocoaSoft : accent,
                          fontWeight: hasNeeds
                              ? FontWeight.w400
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (hasNeeds)
                  IconButton(
                    onPressed: onToggleCollapsed,
                    tooltip: l10n.tr(
                      collapsed
                          ? 'inventory.needs_show'
                          : 'inventory.needs_close',
                    ),
                    color: AppColors.muted,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    icon: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      child: Icon(
                        collapsed
                            ? Icons.expand_more_rounded
                            : Icons.close_rounded,
                        key: ValueKey(collapsed),
                        size: 20,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (hasNeeds)
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              reverseDuration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                return SizeTransition(
                  sizeFactor: animation,
                  axisAlignment: -1,
                  child: FadeTransition(opacity: animation, child: child),
                );
              },
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: Alignment.topCenter,
                children: [...previousChildren, ?currentChild],
              ),
              child: collapsed
                  ? const SizedBox(
                      key: ValueKey('needs-collapsed'),
                      width: double.infinity,
                    )
                  : Column(
                      key: const ValueKey('needs-expanded'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Divider(height: 1),
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0)
                            const Divider(height: 1, indent: 14, endIndent: 14),
                          _NeedRow(
                            item: items[i],
                            onTap: () => onOpenItem(items[i].itemId),
                          ),
                        ],
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}

class _NeedRow extends StatelessWidget {
  const _NeedRow({required this.item, required this.onTap});

  final StockNeed item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    String withUnit(int milli) => formatQuantityWithUnit(
      milli,
      locale,
      allowsFraction: item.allowsFraction,
      unitLabel: item.unitLabel,
      unitPluralLabel: item.unitPluralLabel,
    );
    final needed = withUnit(item.neededMilli);
    final reserved = withUnit(item.reservedMilli);
    final missingQty = withUnit(item.missingMilli);
    final cookQty = withUnit(item.toCookMilli);
    final reservedQty = reserved;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.creamDeep,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    categoryIcon(item.category),
                    size: 19,
                    color: AppColors.cocoa,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.itemName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.tr('inventory.needs_meta', {
                          'needed': needed,
                          'reserved': reserved,
                        }),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall!.copyWith(
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.muted,
                ),
              ],
            ),
            const SizedBox(height: 9),
            Padding(
              padding: const EdgeInsets.only(left: 46, right: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (item.missingMilli > 0)
                    StatusChip(
                      label: l10n.tr('inventory.needs_missing', {
                        'qty': missingQty,
                      }),
                      tone: BrandTone.terracotta,
                      icon: Icons.error_outline_rounded,
                    ),
                  if (item.toCookMilli > 0)
                    StatusChip(
                      label: l10n.tr('inventory.needs_cook', {'qty': cookQty}),
                      tone: BrandTone.neutral,
                      icon: Icons.local_fire_department_outlined,
                    ),
                  if (item.reservedMilli > 0)
                    StatusChip(
                      label: l10n.tr('inventory.needs_reserved', {
                        'qty': reservedQty,
                      }),
                      tone: BrandTone.honey,
                      icon: Icons.bookmark_added_outlined,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.onTap});

  final StockItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final availableColor = item.availableMilli > 0
        ? AppColors.sageDark
        : item.stockQtyMilli == 0
        ? AppColors.terracotta
        : AppColors.honey;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: item.isArchived
                      ? AppColors.creamDeep.withValues(alpha: 0.7)
                      : AppColors.creamDeep,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  categoryIcon(item.category),
                  color: AppColors.cocoa,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium!.copyWith(
                        fontSize: 16,
                        color: item.isArchived
                            ? AppColors.muted
                            : AppColors.cocoa,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${categoryLabel(l10n, item.category, singular: true)} · ${item.unitLabel}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (item.isArchived)
                StatusChip(
                  label: l10n.tr('common.archived'),
                  tone: BrandTone.muted,
                )
              else
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.muted,
                  size: 22,
                ),
            ],
          ),
          const SizedBox(height: 13),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    label: l10n.tr('inventory.stat_on_hand'),
                    value: formatQuantity(
                      item.stockQtyMilli,
                      locale,
                      allowsFraction: item.allowsFraction,
                    ),
                    color: AppColors.cocoa,
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: l10n.tr('inventory.stat_reserved'),
                    value: formatQuantity(
                      item.allocatedMilli,
                      locale,
                      allowsFraction: item.allowsFraction,
                    ),
                    color: item.allocatedMilli > 0
                        ? AppColors.honey
                        : AppColors.mutedLight,
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: l10n.tr('inventory.stat_available'),
                    value: formatQuantity(
                      item.availableMilli,
                      locale,
                      allowsFraction: item.allowsFraction,
                    ),
                    color: availableColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleLarge!.copyWith(
            fontFamily: 'Fraunces',
            fontSize: 22,
            fontWeight: FontWeight.w600,
            height: 1.1,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall!.copyWith(fontSize: 12),
        ),
      ],
    );
  }
}
