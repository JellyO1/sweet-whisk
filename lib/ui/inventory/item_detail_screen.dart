import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/money.dart';
import '../../core/ui_format.dart';
import '../../core/units.dart';
import '../../data/models.dart';
import '../../data/shop_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../orders/order_detail_screen.dart';
import '../presentation.dart';
import '../widgets/app_card.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_chip.dart';
import 'item_form_screen.dart';
import 'stock_sheets.dart';

class _ItemDetailData {
  const _ItemDetailData({
    required this.item,
    required this.allocations,
    required this.movements,
  });

  final StockItem item;
  final List<ItemAllocation> allocations;
  final List<ItemMovement> movements;
}

class ItemDetailScreen extends StatefulWidget {
  const ItemDetailScreen({super.key, required this.itemId});

  final int itemId;

  @override
  State<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends State<ItemDetailScreen> {
  int _revision = -1;
  Future<_ItemDetailData>? _future;

  Future<_ItemDetailData> _load(ShopRepository repo) async {
    final item = await repo.getItem(widget.itemId);
    final allocations = await repo.listItemAllocations(widget.itemId);
    final movements = await repo.listItemMovements(widget.itemId);
    return _ItemDetailData(
      item: item,
      allocations: allocations,
      movements: movements,
    );
  }

  void _ensure(AppState state) {
    if (_revision != state.revision) {
      _revision = state.revision;
      _future = _load(state.repository);
    }
  }

  Future<void> _edit(StockItem item) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => ItemFormScreen(item: item)));
  }

  Future<void> _toggleArchive(StockItem item) async {
    final l10n = context.l10n;
    final state = context.read<AppState>();
    final archiving = !item.isArchived;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.tr(
        archiving ? 'item.archive_confirm_title' : 'item.restore_confirm_title',
      ),
      message: l10n.tr(
        archiving ? 'item.archive_confirm_body' : 'item.restore_confirm_body',
      ),
      confirmLabel: l10n.tr(archiving ? 'item.archive_ok' : 'item.restore_ok'),
      cancelLabel: l10n.tr('common.cancel'),
    );
    if (!confirmed || !mounted) return;
    try {
      await state.run(
        () => state.repository.setItemArchived(item.id, archiving),
      );
      if (!mounted) return;
      showAppSnack(
        context,
        l10n.tr(archiving ? 'item.archived_snack' : 'item.restored_snack'),
      );
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    }
  }

  Future<void> _addStock(StockItem item) async {
    final result = await showAddStockSheet(context, item);
    if (result == true && mounted) {
      showAppSnack(context, context.l10n.tr('stock.added_snack'));
    }
  }

  Future<void> _correctStock(StockItem item) async {
    final result = await showCorrectStockSheet(context, item);
    if (result == true && mounted) {
      showAppSnack(context, context.l10n.tr('stock.corrected_snack'));
    }
  }

  Future<void> _openOrder(int orderId) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderDetailScreen(orderId: orderId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    _ensure(state);
    final l10n = context.l10n;
    return FutureBuilder<_ItemDetailData>(
      future: _future,
      builder: (context, snapshot) {
        final data = snapshot.data;
        return Scaffold(
          appBar: detailAppBar(
            context,
            data?.item.name ?? l10n.tr('nav.inventory'),
            actions: [
              if (data != null)
                PopupMenuButton<String>(
                  tooltip: MaterialLocalizations.of(context).showMenuTooltip,
                  icon: const Icon(Icons.more_horiz_rounded),
                  color: AppColors.ivory,
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: AppColors.line),
                  ),
                  onSelected: (value) {
                    if (value == 'edit') {
                      _edit(data.item);
                    } else if (value == 'archive') {
                      _toggleArchive(data.item);
                    }
                  },
                  itemBuilder: (menuContext) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: _MenuRow(
                        icon: Icons.edit_outlined,
                        label: l10n.tr('inventory.edit_item'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'archive',
                      child: _MenuRow(
                        icon: data.item.isArchived
                            ? Icons.unarchive_outlined
                            : Icons.archive_outlined,
                        label: l10n.tr(
                          data.item.isArchived
                              ? 'item.restore'
                              : 'item.archive',
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          body: _buildBody(context, snapshot, data),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    AsyncSnapshot<_ItemDetailData> snapshot,
    _ItemDetailData? data,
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
    if (data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final item = data.item;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final archived = item.isArchived;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header card
              AppCard(
                padding: const EdgeInsets.all(18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: AppColors.creamDeep,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        categoryIcon(item.category),
                        size: 28,
                        color: AppColors.cocoa,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.name, style: theme.textTheme.headlineSmall),
                          const SizedBox(height: 4),
                          Text(
                            '${categoryLabel(l10n, item.category, singular: true)} · ${item.unitLabel}',
                            style: theme.textTheme.bodySmall!.copyWith(
                              fontSize: 13,
                              color: AppColors.muted,
                            ),
                          ),
                          if (archived) ...[
                            const SizedBox(height: 8),
                            StatusChip(
                              label: l10n.tr('common.archived'),
                              tone: BrandTone.muted,
                              icon: Icons.archive_outlined,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (archived) ...[
                const SizedBox(height: 12),
                AppCard(
                  color: AppColors.creamDeep,
                  borderColor: AppColors.lineStrong,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 19,
                        color: AppColors.cocoa,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.tr('item.archived_banner'),
                          style: theme.textTheme.bodySmall!.copyWith(
                            color: AppColors.cocoa,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              // Stock pool card
              AppCard(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _Stat(
                            label: l10n.tr('inventory.stat_on_hand'),
                            value: formatQuantity(
                              item.stockQtyMilli,
                              locale,
                              allowsFraction: item.allowsFraction,
                            ),
                            valueColor: AppColors.cocoa,
                          ),
                        ),
                        Expanded(
                          child: _Stat(
                            label: l10n.tr('inventory.stat_reserved'),
                            value: formatQuantity(
                              item.allocatedMilli,
                              locale,
                              allowsFraction: item.allowsFraction,
                            ),
                            valueColor: item.allocatedMilli > 0
                                ? AppColors.honey
                                : AppColors.mutedLight,
                          ),
                        ),
                        Expanded(
                          child: _Stat(
                            label: l10n.tr('inventory.stat_available'),
                            value: formatQuantity(
                              item.availableMilli,
                              locale,
                              allowsFraction: item.allowsFraction,
                            ),
                            valueColor: item.availableMilli > 0
                                ? AppColors.sageDark
                                : item.stockQtyMilli == 0
                                ? AppColors.terracotta
                                : AppColors.honey,
                          ),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(),
                    ),
                    AmountRow(
                      label: l10n.tr('inventory.stock_value'),
                      value: context.money(item.stockValueCents),
                    ),
                    AmountRow(
                      label: l10n.tr('inventory.avg_cost'),
                      caption: l10n.tr('inventory.per_unit', {
                        'unit': item.unitLabel,
                      }),
                      value: item.stockQtyMilli == 0
                          ? '—'
                          : formatAverageUnitCost(
                              item.stockValueCents,
                              item.stockQtyMilli,
                              locale,
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: archived ? null : () => _addStock(item),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 50),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 19),
                      label: Text(
                        l10n.tr('stock.add'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: archived || item.stockQtyMilli == 0
                          ? null
                          : () => _correctStock(item),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 50),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 19),
                      label: Text(
                        l10n.tr('stock.correct'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              if (item.stockQtyMilli == 0 && !archived) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.tr('item.stock_empty'),
                  style: theme.textTheme.bodySmall!.copyWith(fontSize: 13),
                ),
              ],
              SectionHeader(
                l10n.tr('stock.reserved_for'),
                padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
              ),
              if (data.allocations.isEmpty)
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    l10n.tr('stock.no_reservations'),
                    style: theme.textTheme.bodySmall!.copyWith(fontSize: 13.5),
                  ),
                )
              else
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < data.allocations.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _AllocationRow(
                          allocation: data.allocations[i],
                          unit: item.unitLabel,
                          unitPlural: item.unitPluralLabel,
                          allowsFraction: item.allowsFraction,
                          onTap: () => _openOrder(data.allocations[i].orderId),
                        ),
                      ],
                    ],
                  ),
                ),
              SectionHeader(
                l10n.tr('stock.history'),
                padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
              ),
              if (data.movements.isEmpty)
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    l10n.tr('stock.no_history'),
                    style: theme.textTheme.bodySmall!.copyWith(fontSize: 13.5),
                  ),
                )
              else
                AppCard(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < data.movements.length; i++) ...[
                        if (i > 0)
                          const Divider(height: 1, indent: 14, endIndent: 14),
                        _MovementRow(
                          movement: data.movements[i],
                          unit: item.unitLabel,
                          unitPlural: item.unitPluralLabel,
                          allowsFraction: item.allowsFraction,
                          onTap: data.movements[i].orderId == null
                              ? null
                              : () => _openOrder(data.movements[i].orderId!),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.cocoa),
        const SizedBox(width: 10),
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.headlineMedium!.copyWith(
            fontSize: 26,
            fontWeight: FontWeight.w600,
            color: valueColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall!.copyWith(fontSize: 12),
        ),
      ],
    );
  }
}

class _AllocationRow extends StatelessWidget {
  const _AllocationRow({
    required this.allocation,
    required this.unit,
    required this.unitPlural,
    required this.allowsFraction,
    required this.onTap,
  });

  final ItemAllocation allocation;
  final String unit;
  final String unitPlural;
  final bool allowsFraction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final orderLabel = '#${allocation.orderId.toString().padLeft(4, '0')}';
    final title = allocation.customerName == null
        ? orderLabel
        : '$orderLabel · ${allocation.customerName}';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.honeyLight,
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.receipt_long_outlined,
                size: 19,
                color: AppColors.honey,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${l10n.tr('order.due_date')}: ${formatDueDate(allocation.dueDate, context.read<AppState>().today, locale)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatQuantityWithUnit(
                allocation.quantityMilli,
                locale,
                allowsFraction: allowsFraction,
                unitLabel: unit,
                unitPluralLabel: unitPlural,
              ),
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                color: AppColors.honey,
                fontWeight: FontWeight.w700,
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
      ),
    );
  }
}

class _MovementRow extends StatelessWidget {
  const _MovementRow({
    required this.movement,
    required this.unit,
    required this.unitPlural,
    required this.allowsFraction,
    required this.onTap,
  });

  final ItemMovement movement;
  final String unit;
  final String unitPlural;
  final bool allowsFraction;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final String title;
    final IconData icon;
    final Color iconBg;
    final Color iconColor;
    switch (movement.kind) {
      case ItemMovementKind.addition:
        title = l10n.tr('stock.movement_added');
        icon = Icons.add_rounded;
        iconBg = AppColors.sageLight;
        iconColor = AppColors.sageDark;
      case ItemMovementKind.adjustment:
        title = l10n.tr('stock.movement_corrected');
        icon = Icons.tune_rounded;
        iconBg = AppColors.creamDeep;
        iconColor = AppColors.cocoa;
      case ItemMovementKind.fulfillment:
        final order = '#${(movement.orderId ?? 0).toString().padLeft(4, '0')}';
        title = l10n.tr('stock.movement_delivered', {'order': order});
        icon = Icons.local_shipping_outlined;
        iconBg = AppColors.honeyLight;
        iconColor = AppColors.honey;
    }
    final date = formatMediumDate(movement.occurredOn, locale);
    final note = movement.note?.trim();
    final subtitle = note == null || note.isEmpty ? date : '$date · $note';
    final positive = movement.quantityDeltaMilli >= 0;
    final qtyText = formatQuantityWithUnit(
      movement.quantityDeltaMilli,
      locale,
      allowsFraction: allowsFraction,
      unitLabel: unit,
      unitPluralLabel: unitPlural,
      signed: true,
    );
    final valueText = movement.valueDeltaCents == 0
        ? l10n.tr('stock.no_cost')
        : '${movement.valueDeltaCents > 0 ? '+' : '−'}${context.money(movement.valueDeltaCents.abs())}';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 19, color: iconColor),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  qtyText,
                  style: theme.textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.w700,
                    color: positive ? AppColors.sageDark : AppColors.terracotta,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  valueText,
                  style: theme.textTheme.bodySmall!.copyWith(
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            if (onTap != null) ...[
              const SizedBox(width: 2),
              const Padding(
                padding: EdgeInsets.only(top: 7),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
