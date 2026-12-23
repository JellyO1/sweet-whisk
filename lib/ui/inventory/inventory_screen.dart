import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/money.dart';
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
import 'item_detail_screen.dart';
import 'item_form_screen.dart';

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

  void _ensure(AppState state) {
    if (_revision != state.revision) {
      _revision = state.revision;
      _future = _load(state.repository);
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

  Future<void> _createItem() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ItemFormScreen()),
    );
  }

  Future<void> _openItem(int itemId) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ItemDetailScreen(itemId: itemId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<AppState>();
    _ensure(state);
    return FutureBuilder<_InventoryData>(
      future: _future,
      builder: (context, snapshot) {
        final items = snapshot.data?.items;
        return Scaffold(
          appBar: brandAppBar(context, l10n.tr('nav.inventory')),
          floatingActionButton: items != null && items.isNotEmpty
              ? FloatingActionButton.extended(
                  heroTag: null,
                  onPressed: _createItem,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n.tr('inventory.add_item')),
                )
              : null,
          body: _buildBody(context, snapshot),
        );
      },
    );
  }

  Widget _buildBody(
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

    final totalValue =
        active.fold<int>(0, (sum, item) => sum + item.stockValueCents);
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
                style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      fontSize: 13,
                    ),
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
                    onPressed: () => setState(
                      () => _showArchived = !_showArchived,
                    ),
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
                  child: Icon(
                    headerIcon,
                    size: 21,
                    color: accent,
                  ),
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
                          fontWeight:
                              hasNeeds ? FontWeight.w400 : FontWeight.w600,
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
                  child: FadeTransition(
                    opacity: animation,
                    child: child,
                  ),
                );
              },
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: Alignment.topCenter,
                children: [
                  ...previousChildren,
                  ?currentChild,
                ],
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
                            const Divider(
                              height: 1,
                              indent: 14,
                              endIndent: 14,
                            ),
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
    String qty(int milli) => formatQuantity(
          milli,
          locale,
          allowsFraction: item.allowsFraction,
        );
    String withUnit(int milli) => '${qty(milli)} ${item.unitLabel}';
    final needed = withUnit(item.neededMilli);
    final reserved = qty(item.reservedMilli);
    final missingQty = withUnit(item.missingMilli);
    final cookQty = withUnit(item.toCookMilli);
    final reservedQty = withUnit(item.reservedMilli);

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
                      label: l10n.tr(
                        'inventory.needs_missing',
                        {'qty': missingQty},
                      ),
                      tone: BrandTone.terracotta,
                      icon: Icons.error_outline_rounded,
                    ),
                  if (item.toCookMilli > 0)
                    StatusChip(
                      label: l10n.tr(
                        'inventory.needs_cook',
                        {'qty': cookQty},
                      ),
                      tone: BrandTone.neutral,
                      icon: Icons.local_fire_department_outlined,
                    ),
                  if (item.reservedMilli > 0)
                    StatusChip(
                      label: l10n.tr(
                        'inventory.needs_reserved',
                        {'qty': reservedQty},
                      ),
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
