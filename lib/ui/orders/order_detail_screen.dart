import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_exception.dart';
import '../../core/money.dart';
import '../../core/ui_format.dart';
import '../../core/units.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../presentation.dart';
import '../widgets/app_card.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_chip.dart';
import 'order_form_screen.dart';
import 'order_sheets.dart';
import 'order_summary_screen.dart';

class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final int orderId;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  int _revision = -1;
  Future<OrderDetail>? _future;

  void _ensure(AppState state) {
    if (_revision != state.revision) {
      _revision = state.revision;
      _future = state.repository.getOrderDetail(widget.orderId);
    }
  }

  Future<void> _edit(OrderDetail detail) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderFormScreen(existing: detail),
      ),
    );
  }

  Future<void> _shareSummary(OrderDetail detail) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderSummaryScreen(detail: detail),
      ),
    );
  }

  Future<void> _repeatOrder(OrderDetail detail) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderFormScreen(template: detail),
      ),
    );
  }

  Future<void> _reserve(OrderLineView line) async {
    final result = await showReserveSheet(context, line);
    if (result == true && mounted) {
      showAppSnack(context, context.l10n.tr('order.reserved_snack'));
    }
  }

  Future<void> _deliver(OrderDetail detail, OrderLineView line) async {
    final qty = await showDeliverSheet(context, line);
    if (qty == null || !mounted) return;
    final allDelivered = detail.lines.every(
      (l) => l.id == line.id ? l.remainingMilli == qty : l.remainingMilli == 0,
    );
    showAppSnack(
      context,
      context.l10n.tr(
        allDelivered ? 'order.delivered_all_snack' : 'order.delivered_snack',
      ),
    );
  }

  Future<void> _undoLast(OrderDetail detail) async {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    if (detail.fulfillments.isEmpty) return;
    final last = detail.fulfillments.last;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.tr('order.undo_confirm_title'),
      message: l10n.tr('order.undo_confirm_body', {
        'qty': formatQuantityWithUnit(
          last.quantityMilli,
          locale,
          allowsFraction: last.allowsFraction,
          unitLabel: last.unitLabel,
          unitPluralLabel: last.unitPluralLabel,
        ),
        'item': last.itemName,
      }),
      confirmLabel: l10n.tr('order.undo_ok'),
      cancelLabel: l10n.tr('common.cancel'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final state = context.read<AppState>();
    try {
      await state.run(
        () => state.repository.undoLastFulfillment(detail.order.id),
      );
      if (!mounted) return;
      showAppSnack(context, l10n.tr('order.undo_snack'));
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    }
  }

  Future<void> _closeOrder(
    OrderDetail detail, {
    required bool withRemainder,
  }) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.tr(
        withRemainder
            ? 'order.close_with_remainder_title'
            : 'order.close_confirm_title',
      ),
      message: l10n.tr(
        withRemainder
            ? 'order.close_with_remainder_body'
            : 'order.close_confirm_body',
      ),
      confirmLabel: l10n.tr('order.close_ok'),
      cancelLabel: l10n.tr('common.cancel'),
    );
    if (!confirmed || !mounted) return;
    final state = context.read<AppState>();
    try {
      await state.run(() => state.repository.closeOrder(detail.order.id));
      if (!mounted) return;
      showAppSnack(context, l10n.tr('order.closed_snack'));
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    }
  }

  Future<void> _cancelOrder(OrderDetail detail) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.tr('order.cancel_confirm_title'),
      message: l10n.tr('order.cancel_confirm_body'),
      confirmLabel: l10n.tr('order.cancel_ok'),
      cancelLabel: l10n.tr('order.keep_order'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final state = context.read<AppState>();
    try {
      await state.run(() => state.repository.cancelOrder(detail.order.id));
      if (!mounted) return;
      showAppSnack(context, l10n.tr('order.cancelled_snack'));
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    }
  }

  Future<void> _openInstagram(String handle) async {
    final opened = await context.read<AppState>().device.openExternalUrl(
      'https://www.instagram.com/$handle/',
    );
    if (!opened && mounted) {
      showErrorSnack(context, const AppException('open_link_failed'));
    }
  }

  Future<void> _callPhone(String phone) async {
    final opened = await context.read<AppState>().device.openPhone(phone);
    if (!opened && mounted) {
      showErrorSnack(context, const AppException('open_link_failed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    _ensure(state);
    final l10n = context.l10n;
    return FutureBuilder<OrderDetail>(
      future: _future,
      builder: (context, snapshot) {
        final detail = snapshot.data;
        return Scaffold(
          appBar: detailAppBar(
            context,
            detail?.order.displayNumber ?? l10n.tr('order.number'),
            actions: [
              if (detail != null && detail.order.status == OrderStatus.open)
                IconButton(
                  tooltip: l10n.tr('order.edit_title'),
                  onPressed: () => _edit(detail),
                  icon: const Icon(Icons.edit_outlined),
                ),
              if (detail != null)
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
                    if (value == 'summary') {
                      _shareSummary(detail);
                    } else if (value == 'repeat') {
                      _repeatOrder(detail);
                    }
                  },
                  itemBuilder: (menuContext) => [
                    if (detail.order.status != OrderStatus.cancelled)
                      PopupMenuItem(
                        value: 'summary',
                        child: _OrderMenuRow(
                          icon: Icons.ios_share_rounded,
                          label: l10n.tr('order.share_summary'),
                        ),
                      ),
                    PopupMenuItem(
                      value: 'repeat',
                      child: _OrderMenuRow(
                        icon: Icons.replay_rounded,
                        label: l10n.tr('order.repeat'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          body: _buildBody(context, snapshot, detail),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    AsyncSnapshot<OrderDetail> snapshot,
    OrderDetail? detail,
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
                onPressed: () => setState(() => _revision = -1),
                child: Text(l10n.tr('common.retry')),
              ),
            ],
          ),
        ),
      );
    }
    if (detail == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final order = detail.order;
    final locale = context.intlLocale;
    final today = context.read<AppState>().today;
    final isOpen = order.status == OrderStatus.open;
    final overdue = isOrderOverdue(order, today);
    final summary = OrderSummary(
      order: order,
      lines: detail.lines,
      deliveredSalesCents: detail.deliveredSalesCents,
      deliveredCostCents: detail.deliveredCostCents,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header card
              AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ...orderStatusChips(l10n, order, summary),
                        if (order.status == OrderStatus.closed &&
                            summary.hasAnyFulfillment &&
                            !summary.isFullyFulfilled)
                          StatusChip(
                            label: l10n.tr('order.state.partial'),
                            tone: BrandTone.honey,
                          ),
                        if (overdue)
                          StatusChip(
                            label: l10n.tr('order.overdue'),
                            tone: BrandTone.terracotta,
                            icon: Icons.warning_amber_rounded,
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _HeaderInfoRow(
                      icon: Icons.event_outlined,
                      label: l10n.tr('order.due_date'),
                      value: formatLongDate(order.dueDate, locale),
                      valueColor: overdue ? AppColors.terracotta : null,
                    ),
                    if ((order.customerName ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _HeaderInfoRow(
                        icon: Icons.person_outline_rounded,
                        value: order.customerName!.trim(),
                      ),
                    ],
                    if ((order.contactName ?? '').isNotEmpty ||
                        (order.contactPhone ?? '').isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _HeaderInfoRow(
                        icon: Icons.contact_page_outlined,
                        value: (order.contactName ?? '').trim().isNotEmpty
                            ? order.contactName!.trim()
                            : order.contactPhone!.trim(),
                        trailingSubtitle:
                            (order.contactName ?? '').trim().isNotEmpty
                            ? order.contactPhone?.trim()
                            : null,
                        onTap: (order.contactPhone ?? '').trim().isNotEmpty
                            ? () => _callPhone(order.contactPhone!.trim())
                            : null,
                        trailingIcon:
                            (order.contactPhone ?? '').trim().isNotEmpty
                            ? Icons.phone_outlined
                            : null,
                      ),
                    ],
                    if (order.instagramHandle != null) ...[
                      const SizedBox(height: 12),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _openInstagram(order.instagramHandle!),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.alternate_email_rounded,
                                  size: 19,
                                  color: AppColors.muted,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '@${order.instagramHandle}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall!
                                        .copyWith(
                                          color: AppColors.sageDark,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                                const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 17,
                                  color: AppColors.sageDark,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (order.status == OrderStatus.closed &&
                        order.closedAt != null) ...[
                      const SizedBox(height: 12),
                      _BannerLine(
                        icon: Icons.check_circle_outline_rounded,
                        color: AppColors.sageDark,
                        text: l10n.tr('order.closed_banner', {
                          'date': formatMediumDate(
                            order.closedAt!.toLocal(),
                            locale,
                          ),
                        }),
                      ),
                    ],
                    if (order.status == OrderStatus.cancelled &&
                        order.cancelledAt != null) ...[
                      const SizedBox(height: 12),
                      _BannerLine(
                        icon: Icons.block_rounded,
                        color: AppColors.terracotta,
                        text: l10n.tr('order.cancelled_banner', {
                          'date': formatMediumDate(
                            order.cancelledAt!.toLocal(),
                            locale,
                          ),
                        }),
                      ),
                    ],
                    if ((order.notes ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.cream,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          order.notes!.trim(),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              SectionHeader(
                l10n.tr('order.items_section'),
                padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
              ),
              if (detail.lines.isEmpty)
                AppCard(child: Text(l10n.tr('totals.no_items')))
              else
                for (var i = 0; i < detail.lines.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _OrderLineCard(
                    line: detail.lines[i],
                    isOpen: isOpen,
                    onReserve: () => _reserve(detail.lines[i]),
                    onDeliver: () => _deliver(detail, detail.lines[i]),
                  ),
                ],

              if (detail.fulfillments.isNotEmpty) ...[
                SectionHeader(
                  l10n.tr('order.deliveries'),
                  padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
                ),
                AppCard(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < detail.fulfillments.length; i++) ...[
                        if (i > 0)
                          const Divider(height: 1, indent: 14, endIndent: 14),
                        _FulfillmentRow(
                          fulfillment: detail
                              .fulfillments[detail.fulfillments.length - 1 - i],
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              if (order.status != OrderStatus.cancelled) ...[
                const SizedBox(height: 18),
                _OrderTotalsCard(detail: detail),
              ],

              const SizedBox(height: 16),
              if (isOpen) _buildActions(context, detail, summary),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActions(
    BuildContext context,
    OrderDetail detail,
    OrderSummary summary,
  ) {
    final l10n = context.l10n;
    final allDelivered = !detail.hasRemaining;
    final hasDelivered = detail.hasAnyFulfillment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (allDelivered) ...[
          FilledButton.icon(
            onPressed: () => _closeOrder(detail, withRemainder: false),
            icon: const Icon(Icons.lock_outline_rounded, size: 19),
            label: Text(l10n.tr('order.close')),
          ),
          const SizedBox(height: 4),
        ] else if (hasDelivered) ...[
          OutlinedButton.icon(
            onPressed: () => _closeOrder(detail, withRemainder: true),
            icon: const Icon(Icons.lock_outline_rounded, size: 19),
            label: Text(
              l10n.tr('order.close_with_remainder'),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (hasDelivered)
          TextButton.icon(
            onPressed: () => _undoLast(detail),
            icon: const Icon(Icons.undo_rounded, size: 19),
            label: Text(l10n.tr('order.undo_last')),
          )
        else
          TextButton.icon(
            onPressed: () => _cancelOrder(detail),
            style: TextButton.styleFrom(foregroundColor: AppColors.terracotta),
            icon: const Icon(Icons.cancel_outlined, size: 19),
            label: Text(l10n.tr('order.cancel')),
          ),
      ],
    );
  }
}

class _HeaderInfoRow extends StatelessWidget {
  const _HeaderInfoRow({
    required this.icon,
    required this.value,
    this.label,
    this.valueColor,
    this.trailingSubtitle,
    this.onTap,
    this.trailingIcon,
  });

  final IconData icon;
  final String value;
  final String? label;
  final Color? valueColor;
  final String? trailingSubtitle;
  final VoidCallback? onTap;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final child = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 19, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (label != null)
                  Text(
                    label!,
                    style: theme.textTheme.bodySmall!.copyWith(fontSize: 12),
                  ),
                Text(
                  value,
                  style: theme.textTheme.titleSmall!.copyWith(
                    fontSize: 15,
                    color: valueColor ?? AppColors.cocoa,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (trailingSubtitle != null &&
                    trailingSubtitle!.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      trailingSubtitle!.trim(),
                      style: theme.textTheme.bodySmall!.copyWith(
                        fontSize: 13,
                        color: AppColors.sageDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (trailingIcon != null)
            Icon(trailingIcon, size: 18, color: AppColors.sageDark),
        ],
      ),
    );
    if (onTap == null) return child;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: child,
      ),
    );
  }
}

class _BannerLine extends StatelessWidget {
  const _BannerLine({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}

class _OrderLineCard extends StatelessWidget {
  const _OrderLineCard({
    required this.line,
    required this.isOpen,
    required this.onReserve,
    required this.onDeliver,
  });

  final OrderLineView line;
  final bool isOpen;
  final VoidCallback onReserve;
  final VoidCallback onDeliver;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final remainingColor = line.remainingMilli > 0
        ? (isOpen ? AppColors.terracotta : AppColors.muted)
        : AppColors.mutedLight;
    final canReserve =
        line.qtyAllocatedMilli > 0 || line.maxReservableAllocationMilli > 0;
    final canDeliver = line.maxDeliverableMilli > 0;

    return AppCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.creamDeep,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  categoryIcon(line.itemCategory),
                  size: 21,
                  color: AppColors.cocoa,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(line.itemName, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      '${formatMoney(line.unitPriceCents, locale)} ${l10n.tr('inventory.per_unit', {'unit': line.unitLabel})}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _LineStat(
                  label: l10n.tr('order.line_ordered'),
                  value: formatQuantity(
                    line.qtyOrderedMilli,
                    locale,
                    allowsFraction: line.allowsFraction,
                  ),
                  color: AppColors.cocoa,
                ),
              ),
              Expanded(
                child: _LineStat(
                  label: l10n.tr('order.line_reserved'),
                  value: formatQuantity(
                    line.qtyAllocatedMilli,
                    locale,
                    allowsFraction: line.allowsFraction,
                  ),
                  color: line.qtyAllocatedMilli > 0
                      ? AppColors.honey
                      : AppColors.mutedLight,
                ),
              ),
              Expanded(
                child: _LineStat(
                  label: l10n.tr('order.line_delivered'),
                  value: formatQuantity(
                    line.qtyFulfilledMilli,
                    locale,
                    allowsFraction: line.allowsFraction,
                  ),
                  color: line.qtyFulfilledMilli > 0
                      ? AppColors.sageDark
                      : AppColors.mutedLight,
                ),
              ),
              Expanded(
                child: _LineStat(
                  label: l10n.tr('order.line_remaining'),
                  value: formatQuantity(
                    line.remainingMilli,
                    locale,
                    allowsFraction: line.allowsFraction,
                  ),
                  color: remainingColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: line.progress,
              minHeight: 6,
              backgroundColor: AppColors.creamDeep,
              color: AppColors.sage,
            ),
          ),
          if (!isOpen && line.remainingMilli == 0) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: StatusChip(
                label: l10n.tr('order.state.fulfilled'),
                tone: BrandTone.sage,
                icon: Icons.check_circle_outline_rounded,
              ),
            ),
          ],
          if (isOpen) ...[
            const SizedBox(height: 12),
            if (line.remainingMilli == 0)
              Align(
                alignment: Alignment.centerLeft,
                child: StatusChip(
                  label: l10n.tr('order.state.fulfilled'),
                  tone: BrandTone.sage,
                  icon: Icons.check_circle_outline_rounded,
                ),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: canReserve ? onReserve : null,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(Icons.inventory_2_outlined, size: 18),
                      label: Text(
                        l10n.tr('order.reserve'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: canDeliver ? onDeliver : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.sage,
                        foregroundColor: AppColors.white,
                        minimumSize: const Size(0, 46),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(Icons.local_shipping_outlined, size: 18),
                      label: Text(
                        l10n.tr('order.deliver_action'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              if (!canDeliver) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.tr('order.no_stock_to_deliver'),
                  style: theme.textTheme.bodySmall!.copyWith(
                    color: AppColors.terracotta,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ] else if (!canReserve) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.tr('order.no_stock_for_reserve'),
                  style: theme.textTheme.bodySmall!.copyWith(fontSize: 12.5),
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }
}

class _LineStat extends StatelessWidget {
  const _LineStat({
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
            fontWeight: FontWeight.w600,
            fontSize: 21,
            height: 1.1,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                style: theme.textTheme.bodySmall!.copyWith(fontSize: 11.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FulfillmentRow extends StatelessWidget {
  const _FulfillmentRow({required this.fulfillment});

  final FulfillmentEvent fulfillment;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final qty = formatQuantityWithUnit(
      fulfillment.quantityMilli,
      locale,
      allowsFraction: fulfillment.allowsFraction,
      unitLabel: fulfillment.unitLabel,
      unitPluralLabel: fulfillment.unitPluralLabel,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.sageLight,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 19,
              color: AppColors.sageDark,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$qty · ${fulfillment.itemName}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.tr('order.delivery_on', {
                    'date': formatMediumDate(fulfillment.fulfilledOn, locale),
                  }),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatMoney(fulfillment.saleCents, locale),
            style: theme.textTheme.titleSmall!.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderTotalsCard extends StatelessWidget {
  const _OrderTotalsCard({required this.detail});

  final OrderDetail detail;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final order = detail.order;
    final openWithRemaining =
        order.status == OrderStatus.open && detail.hasRemaining;

    if (openWithRemaining) {
      final projected = detail.projectedProfitCents;
      final totalCost = detail.totalEstimatedCostCents;
      final remainingCost = detail.estimatedRemainingCostCents;
      final heroColor = projected == null
          ? AppColors.muted
          : projected < 0
          ? AppColors.terracotta
          : AppColors.sageDark;
      final String caption;
      if (projected == null) {
        caption = l10n.tr('totals.estimate_unavailable');
      } else if (detail.hasAnyFulfillment) {
        caption = l10n.tr('totals.projected_actual_caption', {
          'actual': context.money(detail.deliveredProfitCents),
        });
      } else {
        caption = l10n.tr('totals.estimate_caption');
      }
      return OrnamentedCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Eyebrow(l10n.tr('totals.projected_profit')),
            const SizedBox(height: 4),
            Text(
              projected == null ? '—' : context.money(projected),
              style: theme.textTheme.displaySmall!.copyWith(
                fontSize: 34,
                color: heroColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            Text(caption, style: theme.textTheme.bodySmall),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(),
            ),
            AmountRow(
              label: l10n.tr('totals.order_value'),
              value: context.money(detail.expectedOrderValueCents),
              caption: detail.hasAnyFulfillment
                  ? l10n.tr('totals.order_value_partial_caption', {
                      'delivered': context.money(detail.deliveredSalesCents),
                      'remaining': context.money(detail.remainingValueCents),
                    })
                  : null,
            ),
            AmountRow(
              label: l10n.tr('totals.cost'),
              value: totalCost == null ? '—' : context.money(totalCost),
              caption: totalCost != null && detail.hasAnyFulfillment
                  ? l10n.tr('totals.cost_partial_caption', {
                      'actual': context.money(detail.deliveredCostCents),
                      'estimated': context.money(remainingCost ?? 0),
                    })
                  : (totalCost != null && remainingCost != null
                        ? l10n.tr('totals.estimate_caption')
                        : null),
            ),
            if (detail.hasAnyFulfillment) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(),
              ),
              AmountRow(
                label: l10n.tr('totals.profit_so_far'),
                value: context.money(detail.deliveredProfitCents),
                caption: l10n.tr('totals.profit_so_far_caption'),
                valueColor: detail.deliveredProfitCents < 0
                    ? AppColors.terracotta
                    : AppColors.cocoa,
              ),
            ],
          ],
        ),
      );
    }

    if (order.status == OrderStatus.cancelled) {
      return const SizedBox.shrink();
    }

    final profit = detail.deliveredProfitCents;
    final heroColor = profit < 0 ? AppColors.terracotta : AppColors.sageDark;
    final caption = order.status == OrderStatus.open
        ? l10n.tr('totals.all_delivered_caption')
        : l10n.tr('totals.final_caption');
    return OrnamentedCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Eyebrow(l10n.tr('totals.profit')),
          const SizedBox(height: 4),
          Text(
            context.money(profit),
            style: theme.textTheme.displaySmall!.copyWith(
              fontSize: 34,
              color: heroColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(caption, style: theme.textTheme.bodySmall),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(),
          ),
          AmountRow(
            label: l10n.tr('totals.sales'),
            value: context.money(detail.deliveredSalesCents),
          ),
          AmountRow(
            label: l10n.tr('totals.cost'),
            value: context.money(detail.deliveredCostCents),
          ),
          if (order.status == OrderStatus.closed && detail.hasRemaining) ...[
            const SizedBox(height: 8),
            Text(
              l10n.tr('order.closed_short_note'),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _OrderMenuRow extends StatelessWidget {
  const _OrderMenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: AppColors.cocoa),
        const SizedBox(width: 9),
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
            color: AppColors.cocoa,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
