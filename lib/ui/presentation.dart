import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../data/models.dart';
import 'widgets/status_chip.dart';

IconData categoryIcon(ItemCategory category) {
  return switch (category) {
    ItemCategory.cookie => Icons.cookie_outlined,
    ItemCategory.cake => Icons.cake_outlined,
    ItemCategory.batter => Icons.soup_kitchen_outlined,
    ItemCategory.other => Icons.kitchen_outlined,
  };
}

String categoryLabel(
  AppLocalizations l10n,
  ItemCategory category, {
  bool singular = false,
}) {
  final suffix = singular ? '.singular' : '';
  return l10n.tr('category.${category.name}$suffix');
}

Color toneColor(BrandTone tone) => BrandToneColors.of(tone).foreground;
Color toneBackground(BrandTone tone) => BrandToneColors.of(tone).background;

/// Two compact badges describing an order's lifecycle and delivery state.
List<Widget> orderStatusChips(
  AppLocalizations l10n,
  Order order,
  OrderSummary summary,
) {
  final chips = <Widget>[];
  switch (order.status) {
    case OrderStatus.closed:
      chips.add(StatusChip(
        label: l10n.tr('status.closed'),
        tone: BrandTone.sage,
        icon: Icons.check_circle_outline_rounded,
      ));
    case OrderStatus.cancelled:
      chips.add(StatusChip(
        label: l10n.tr('status.cancelled'),
        tone: BrandTone.terracotta,
        icon: Icons.block_rounded,
      ));
    case OrderStatus.open:
      if (summary.isFullyFulfilled) {
        chips.add(StatusChip(
          label: l10n.tr('order.ready_to_close'),
          tone: BrandTone.sage,
          icon: Icons.check_circle_outline_rounded,
        ));
      } else if (summary.isPartiallyFulfilled) {
        chips.add(StatusChip(
          label: l10n.tr('order.state.partial'),
          tone: BrandTone.honey,
          icon: Icons.timelapse_rounded,
        ));
        chips.add(StatusChip(
          label: l10n.tr('status.open'),
          tone: BrandTone.neutral,
        ));
      } else {
        chips.add(StatusChip(
          label: l10n.tr('status.open'),
          tone: BrandTone.neutral,
          icon: Icons.schedule_rounded,
        ));
      }
  }
  return chips;
}

/// True when an open order's due date is before today.
bool isOrderOverdue(Order order, DateTime today) =>
    order.status == OrderStatus.open && order.dueDate.isBefore(today);
