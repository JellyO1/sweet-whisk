import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../helpers.dart';
import '../widgets/brand_app_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_chip.dart';
import 'order_card.dart';
import 'order_detail_screen.dart';
import 'order_form_screen.dart';

class _OrdersData {
  const _OrdersData({required this.hasActiveItems, required this.summaries});

  final bool hasActiveItems;
  final List<OrderSummary> summaries;
}

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.onOpenInventory});

  final VoidCallback onOpenInventory;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _searchController = TextEditingController();
  String _search = '';
  OrderFilter _filter = OrderFilter.all;
  int _revision = -1;
  Future<_OrdersData>? _future;

  void _ensure(AppState state) {
    if (_revision != state.revision) {
      _revision = state.revision;
      _future = _load(state);
    }
  }

  Future<_OrdersData> _load(AppState state) async {
    final repo = state.repository;
    final items = await repo.listItems();
    final summaries = await repo.listOrderSummaries();
    return _OrdersData(
      hasActiveItems: items.isNotEmpty,
      summaries: summaries,
    );
  }

  void _retry() {
    final state = context.read<AppState>();
    setState(() {
      _revision = state.revision;
      _future = _load(state);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _createOrder() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const OrderFormScreen()),
    );
  }

  Future<void> _openOrder(int orderId) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderDetailScreen(orderId: orderId),
      ),
    );
  }

  List<OrderSummary> _visibleOrders(List<OrderSummary> all) {
    final tokens = _search
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    bool matchesFilter(OrderSummary summary) {
      return switch (_filter) {
        OrderFilter.all => true,
        OrderFilter.active => summary.order.status == OrderStatus.open,
        OrderFilter.partial => summary.order.status == OrderStatus.open &&
            summary.isPartiallyFulfilled,
        OrderFilter.closed => summary.order.status == OrderStatus.closed,
        OrderFilter.cancelled => summary.order.status == OrderStatus.cancelled,
      };
    }

    return all.where((summary) {
      if (!matchesFilter(summary)) return false;
      if (tokens.isEmpty) return true;
      final haystack = summary.order.searchText;
      return tokens.every(haystack.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<AppState>();
    _ensure(state);

    return FutureBuilder<_OrdersData>(
      future: _future,
      builder: (context, snapshot) {
        final data = snapshot.data;
        return Scaffold(
          appBar: brandAppBar(context, l10n.tr('nav.orders')),
          floatingActionButton: data != null && data.hasActiveItems
              ? FloatingActionButton.extended(
                  heroTag: null,
                  onPressed: _createOrder,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n.tr('orders.new')),
                )
              : null,
          body: _buildBody(context, snapshot, data),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    AsyncSnapshot<_OrdersData> snapshot,
    _OrdersData? data,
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
    if (data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (data.summaries.isEmpty) {
      if (!data.hasActiveItems) {
        return SingleChildScrollView(
          child: EmptyState(
            title: l10n.tr('orders.empty_no_items_title'),
            message: l10n.tr('orders.empty_no_items_body'),
            actionLabel: l10n.tr('orders.go_inventory'),
            onAction: widget.onOpenInventory,
          ),
        );
      }
      return SingleChildScrollView(
        child: EmptyState(
          title: l10n.tr('orders.empty_title'),
          message: l10n.tr('orders.empty_body'),
          actionLabel: l10n.tr('orders.create_first'),
          onAction: _createOrder,
        ),
      );
    }

    final visible = _visibleOrders(data.summaries);
    final hasActiveQuery = _search.trim().isNotEmpty || _filter != OrderFilter.all;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
      children: [
        PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onChanged: (value) => setState(() => _search = value),
                decoration: InputDecoration(
                  hintText: l10n.tr('orders.search_hint'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.isEmpty
                      ? null
                      : IconButton(
                          tooltip: l10n.tr('common.clear'),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _search = '');
                          },
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  children: [
                    for (final filter in OrderFilter.values) ...[
                      if (filter != OrderFilter.values.first)
                        const SizedBox(width: 8),
                      AppFilterChip(
                        label: l10n.tr('filter.${filter.name}'),
                        selected: _filter == filter,
                        onTap: () => setState(() => _filter = filter),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (visible.isEmpty && hasActiveQuery)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.search_off_rounded,
                        size: 40,
                        color: AppColors.muted,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.tr('orders.no_results_title'),
                        style: Theme.of(context).textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.tr('orders.no_results_body'),
                        style: Theme.of(context).textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _search = '';
                            _filter = OrderFilter.all;
                          });
                        },
                        child: Text(l10n.tr('common.clear')),
                      ),
                    ],
                  ),
                )
              else
                for (var i = 0; i < visible.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  OrderCard(
                    summary: visible[i],
                    onTap: () => _openOrder(visible[i].order.id),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}
