import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/ui_format.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../presentation.dart';
import '../widgets/app_card.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late DateTime _month;
  String? _loadedKey;
  Future<MonthlyReport>? _future;

  @override
  void initState() {
    super.initState();
    _month = monthStart(context.read<AppState>().today);
  }

  void _ensure(AppState state) {
    final key = '${state.revision}:${toMonthKey(_month)}';
    if (_loadedKey != key) {
      _loadedKey = key;
      _future = state.repository.monthlyReport(_month);
    }
  }

  void _changeMonth(int delta) {
    setState(() => _month = addMonths(_month, delta));
  }

  void _goToCurrentMonth() {
    final today = context.read<AppState>().today;
    setState(() => _month = monthStart(today));
  }

  void _retry() {
    setState(() => _loadedKey = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<AppState>();
    _ensure(state);
    final locale = context.intlLocale;
    final monthLabel = formatMonthYear(_month, locale);
    final monthTitle = capitalizeFirst(monthLabel);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: brandAppBar(context, l10n.tr('nav.reports')),
      body: FutureBuilder<MonthlyReport>(
        future: _future,
        builder: (context, snapshot) {
          Widget content;
          if (snapshot.hasError) {
            content = Padding(
              padding: const EdgeInsets.symmetric(vertical: 60),
              child: Column(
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
            );
          } else if (!snapshot.hasData) {
            content = const Padding(
              padding: EdgeInsets.symmetric(vertical: 80),
              child: Center(child: CircularProgressIndicator()),
            );
          } else {
            final report = snapshot.data!;
            content = _ReportContent(report: report);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            children: [
              PageWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: l10n.tr('reports.prev_month'),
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
                          tooltip: l10n.tr('reports.next_month'),
                          onPressed: () => _changeMonth(1),
                          icon: const Icon(Icons.chevron_right_rounded, size: 28),
                        ),
                      ],
                    ),
                    if (!isSameMonth(_month, state.today))
                      Center(
                        child: TextButton(
                          onPressed: _goToCurrentMonth,
                          child: Text(l10n.tr('common.this_month')),
                        ),
                      ),
                    const SizedBox(height: 8),
                    content,
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ReportContent extends StatelessWidget {
  const _ReportContent({required this.report});

  final MonthlyReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.intlLocale;
    final theme = Theme.of(context);
    final profit = report.profitCents;
    final isLoss = profit < 0;
    final heroColor = isLoss ? AppColors.terracotta : AppColors.sageDark;
    final margin = report.marginPercent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OrnamentedCard(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Eyebrow(
                l10n.tr(isLoss ? 'reports.loss' : 'reports.profit'),
              ),
              const SizedBox(height: 4),
              Text(
                context.money(profit),
                style: theme.textTheme.displaySmall!.copyWith(
                  fontSize: 36,
                  color: heroColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(),
              ),
              AmountRow(
                label: l10n.tr('reports.sales'),
                value: context.money(report.salesCents),
              ),
              AmountRow(
                label: l10n.tr('reports.cost'),
                value: context.money(report.costCents),
              ),
              AmountRow(
                label: l10n.tr('reports.margin'),
                value: margin == null
                    ? l10n.tr('reports.no_margin')
                    : formatPercent(margin, locale),
                valueColor: isLoss ? AppColors.terracotta : AppColors.cocoa,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                l10n.tr('reports.basis_note'),
                style: theme.textTheme.bodySmall!.copyWith(height: 1.4),
              ),
            ),
          ],
        ),
        SectionHeader(
          l10n.tr('reports.by_item'),
          padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
        ),
        if (report.items.isEmpty)
          AppCard(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.creamDeep,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.insights_outlined,
                    size: 21,
                    color: AppColors.cocoa,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.tr('reports.no_sales'),
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        l10n.tr('reports.no_sales_hint'),
                        style: theme.textTheme.bodySmall!.copyWith(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < report.items.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
                  _ItemReportRow(item: report.items[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _ItemReportRow extends StatelessWidget {
  const _ItemReportRow({required this.item});

  final MonthlyItemReport item;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final profit = item.profitCents;
    final icon = categoryIcon(item.category);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.creamDeep,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 20, color: AppColors.cocoa),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.itemName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.tr('reports.item_line', {
                    'sales': context.money(item.salesCents),
                    'cost': context.money(item.costCents),
                  }),
                  style: theme.textTheme.bodySmall!.copyWith(fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            context.money(profit),
            style: theme.textTheme.titleSmall!.copyWith(
              fontWeight: FontWeight.w700,
              color: profit < 0 ? AppColors.terracotta : AppColors.sageDark,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
