import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/dates.dart';
import '../../core/ui_format.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../orders/order_card.dart';
import '../orders/order_detail_screen.dart';
import '../widgets/app_card.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  int _revision = -1;
  Future<List<OrderSummary>>? _future;
  late DateTime _month;
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    _month = monthStart(context.read<AppState>().today);
  }

  void _ensure(AppState state) {
    if (_revision != state.revision) {
      _revision = state.revision;
      _future = state.repository.listOrderSummaries();
    }
  }

  void _retry() {
    final state = context.read<AppState>();
    setState(() {
      _revision = state.revision;
      _future = state.repository.listOrderSummaries();
    });
  }

  void _changeMonth(int delta) {
    setState(() {
      _month = addMonths(_month, delta);
      _selectedDate = null;
    });
  }

  void _goToToday() {
    final today = context.read<AppState>().today;
    setState(() {
      _month = monthStart(today);
      _selectedDate = today;
    });
  }

  DateTime _defaultSelected(
    List<OrderSummary> summaries,
    DateTime today,
  ) {
    if (isSameMonth(today, _month)) return today;
    final inMonth = summaries
        .where((s) => isSameMonth(s.order.dueDate, _month))
        .map((s) => dateOnly(s.order.dueDate))
        .toList()
      ..sort();
    if (inMonth.isNotEmpty) return inMonth.first;
    return DateTime(_month.year, _month.month, 1);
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
    final l10n = context.l10n;
    final state = context.watch<AppState>();
    _ensure(state);

    return Scaffold(
      appBar: brandAppBar(context, l10n.tr('nav.calendar')),
      body: FutureBuilder<List<OrderSummary>>(
        future: _future,
        builder: (context, snapshot) {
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
          return _buildContent(context, snapshot.data!);
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, List<OrderSummary> summaries) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final today = context.read<AppState>().today;
    final monthSummaries = summaries
        .where((s) => isSameMonth(s.order.dueDate, _month))
        .toList();
    final byDay = <String, List<OrderSummary>>{};
    for (final summary in monthSummaries) {
      byDay.putIfAbsent(toIsoDate(summary.order.dueDate), () => []).add(summary);
    }
    for (final list in byDay.values) {
      list.sort((a, b) => a.order.dueDate.compareTo(b.order.dueDate));
    }
    final selected = (_selectedDate != null && isSameMonth(_selectedDate!, _month))
        ? _selectedDate!
        : _defaultSelected(summaries, today);
    final selectedOrders = byDay[toIsoDate(selected)] ?? const <OrderSummary>[];
    final isCurrentMonth = isSameMonth(_month, today);
    final monthLabel = formatMonthYear(_month, locale);
    final monthTitle = capitalizeFirst(monthLabel);

    final firstDay = DateTime(_month.year, _month.month, 1);
    final totalDays = daysInMonth(_month.year, _month.month);
    final leading = firstDay.weekday - 1; // Monday-first grid
    final cellCount = ((leading + totalDays + 6) ~/ 7) * 7;
    final weekdayLabels = mondayFirstWeekdayLabels(locale);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Month switcher
              Row(
                children: [
                  IconButton(
                    tooltip: l10n.tr('calendar.prev_month'),
                    onPressed: () => _changeMonth(-1),
                    icon: const Icon(Icons.chevron_left_rounded, size: 28),
                  ),
                  Expanded(
                    child: Text(
                      monthTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge!.copyWith(
                        fontSize: 22,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.tr('calendar.next_month'),
                    onPressed: () => _changeMonth(1),
                    icon: const Icon(Icons.chevron_right_rounded, size: 28),
                  ),
                ],
              ),
              if (!isCurrentMonth)
                Center(
                  child: TextButton(
                    onPressed: _goToToday,
                    child: Text(l10n.tr('common.this_month')),
                  ),
                ),
              const SizedBox(height: 6),
              AppCard(
                padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        for (final label in weekdayLabels)
                          Expanded(
                            child: Center(
                              child: Text(
                                label.toUpperCase(),
                                style: theme.textTheme.labelSmall!.copyWith(
                                  color: AppColors.muted,
                                  fontSize: 11,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: cellCount,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        childAspectRatio: 0.86,
                      ),
                      itemBuilder: (context, index) {
                        final dayNumber = index - leading + 1;
                        if (dayNumber < 1 || dayNumber > totalDays) {
                          return const SizedBox.shrink();
                        }
                        final date =
                            DateTime(_month.year, _month.month, dayNumber);
                        final orders = byDay[toIsoDate(date)] ?? const [];
                        return _DayCell(
                          date: date,
                          orders: orders,
                          isToday: isSameDate(date, today),
                          isSelected: isSameDate(date, selected),
                          onTap: () => setState(() => _selectedDate = date),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (monthSummaries.isEmpty)
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.tr('calendar.no_orders_month', {'month': monthLabel}),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.tr('calendar.empty_hint'),
                        style: theme.textTheme.bodySmall!.copyWith(fontSize: 13),
                      ),
                    ],
                  ),
                )
              else ...[
                Text(
                  l10n.trn('calendar.orders_due', monthSummaries.length, {
                    'month': monthLabel,
                  }),
                  style: theme.textTheme.bodySmall!.copyWith(fontSize: 13),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.tr('calendar.day_orders', {
                    'date': formatLongDate(selected, locale),
                  }),
                  style: theme.textTheme.titleLarge!.copyWith(fontSize: 20),
                ),
                const SizedBox(height: 10),
                if (selectedOrders.isEmpty)
                  AppCard(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      l10n.tr('calendar.no_orders_day'),
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: AppColors.muted,
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < selectedOrders.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    OrderCard(
                      summary: selectedOrders[i],
                      onTap: () => _openOrder(selectedOrders[i].order.id),
                    ),
                  ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.orders,
    required this.isToday,
    required this.isSelected,
    required this.onTap,
  });

  final DateTime date;
  final List<OrderSummary> orders;
  final bool isToday;
  final bool isSelected;
  final VoidCallback onTap;

  Color _dotColor(OrderSummary summary, bool selected) {
    final order = summary.order;
    if (order.status == OrderStatus.cancelled) {
      return selected ? AppColors.terracottaLight : AppColors.terracotta;
    }
    if (order.status == OrderStatus.closed) {
      return selected ? AppColors.sageLight : AppColors.sage;
    }
    if (summary.isFullyFulfilled) {
      return selected ? AppColors.sageLight : AppColors.sage;
    }
    if (summary.isPartiallyFulfilled) {
      return selected ? AppColors.honeyLight : AppColors.honey;
    }
    return selected ? AppColors.cream : AppColors.cocoa;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final dots = orders.take(3).toList();
    final dayColor = isSelected
        ? AppColors.ivory
        : isToday
            ? AppColors.sageDark
            : AppColors.cocoa;
    return Semantics(
      button: true,
      selected: isSelected,
      label: l10n.tr('calendar.day_semantics', {
        'date': formatLongDate(date, locale),
        'count': orders.length,
      }),
      child: Padding(
        padding: const EdgeInsets.all(2.5),
        child: Material(
          color: isSelected
              ? AppColors.cocoa
              : isToday
                  ? AppColors.sageLight.withValues(alpha: 0.65)
                  : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: isToday && !isSelected
                ? const BorderSide(color: AppColors.sage, width: 1.3)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${date.day}',
                  style: theme.textTheme.bodyMedium!.copyWith(
                    fontSize: 14.5,
                    fontWeight:
                        isSelected || isToday ? FontWeight.w700 : FontWeight.w500,
                    color: dayColor,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 3),
                SizedBox(
                  height: 5,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final summary in dots)
                        Container(
                          width: 4.5,
                          height: 4.5,
                          margin: const EdgeInsets.symmetric(horizontal: 1.2),
                          decoration: BoxDecoration(
                            color: _dotColor(summary, isSelected),
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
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
