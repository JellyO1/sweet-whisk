import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/money.dart';
import '../../core/ui_format.dart';
import '../../core/units.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../presentation.dart';
import '../widgets/app_card.dart';
import '../widgets/status_chip.dart';

/// Order summary card shared by the Orders list and the Calendar day list.
class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.summary, required this.onTap});

  final OrderSummary summary;
  final VoidCallback onTap;

  String _remainingText(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final remaining = summary.remainingLines;
    if (remaining.isEmpty) return l10n.tr('orders.all_delivered');
    final parts = remaining
        .take(2)
        .map(
          (line) =>
              '${formatQuantityWithUnit(line.remainingMilli, locale, allowsFraction: line.allowsFraction, unitLabel: line.unitLabel, unitPluralLabel: line.unitPluralLabel)} ${line.itemName}',
        )
        .toList();
    var text = parts.join(' · ');
    if (remaining.length > 2) {
      text =
          '$text · ${l10n.tr('orders.more_items', {'count': remaining.length - 2})}';
    }
    return l10n.tr('orders.still_to_deliver', {'items': text});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final order = summary.order;
    final today = context.read<AppState>().today;
    final overdue = isOrderOverdue(order, today);
    final dueColor = overdue ? AppColors.terracotta : AppColors.cocoa;
    final name = order.customerName?.trim();
    final contact = order.contactName?.trim();
    final handle = order.instagramHandle;
    final display = (name != null && name.isNotEmpty)
        ? name
        : (contact != null && contact.isNotEmpty)
        ? contact
        : (handle != null && handle.isNotEmpty ? '@$handle' : null);
    final extraHandle =
        handle != null && handle.isNotEmpty && display != '@$handle'
        ? handle
        : null;
    final chips = <Widget>[
      ...orderStatusChips(l10n, order, summary),
      if (overdue)
        StatusChip(
          label: l10n.tr('order.overdue'),
          tone: BrandTone.terracotta,
          icon: Icons.warning_amber_rounded,
        ),
    ];

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                order.displayNumber,
                style: theme.textTheme.titleLarge!.copyWith(
                  fontSize: 21,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Icon(Icons.event_outlined, size: 16, color: dueColor),
              const SizedBox(width: 5),
              Text(
                formatDueDate(order.dueDate, today, locale),
                style: theme.textTheme.bodySmall!.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: dueColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: chips),
          if (display != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.person_outline_rounded,
                  size: 16,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: display,
                          style: theme.textTheme.titleSmall!.copyWith(
                            fontSize: 14.5,
                          ),
                        ),
                        if (extraHandle != null)
                          TextSpan(
                            text: '  ·  @$extraHandle',
                            style: theme.textTheme.bodySmall!.copyWith(
                              color: AppColors.muted,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          if (summary.isOpen) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: summary.progress,
                minHeight: 6,
                backgroundColor: AppColors.creamDeep,
                color: AppColors.sage,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    _remainingText(context),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall!.copyWith(
                      fontSize: 12.5,
                      height: 1.35,
                      color: summary.remainingLines.isEmpty
                          ? AppColors.sageDark
                          : AppColors.cocoaSoft,
                      fontWeight: summary.remainingLines.isEmpty
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      l10n.tr('totals.order_value'),
                      style: theme.textTheme.bodySmall!.copyWith(
                        fontSize: 11.5,
                      ),
                    ),
                    Text(
                      formatMoney(summary.expectedOrderValueCents, locale),
                      style: theme.textTheme.titleLarge!.copyWith(
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ] else if (order.status == OrderStatus.closed) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    l10n.tr('totals.sales'),
                    style: theme.textTheme.bodySmall!.copyWith(fontSize: 12),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatMoney(summary.deliveredSalesCents, locale),
                    style: theme.textTheme.titleLarge!.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
