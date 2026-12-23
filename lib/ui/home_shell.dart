import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../state/app_state.dart';
import 'calendar/calendar_screen.dart';
import 'inventory/inventory_screen.dart';
import 'orders/orders_screen.dart';
import 'reports/reports_screen.dart';
import 'settings/settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AppState>().maybeAutoCheckForUpdates();
    });
  }

  void _select(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_index == index) return;
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasUpdate = context.select<AppState, bool>(
      (state) => state.updateAvailable,
    );
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          OrdersScreen(onOpenInventory: () => _select(2)),
          const CalendarScreen(),
          const InventoryScreen(),
          const ReportsScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.ivory,
          border: Border(top: BorderSide(color: AppColors.line, width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.receipt_long_outlined),
              selectedIcon: const Icon(Icons.receipt_long_rounded),
              label: l10n.tr('nav.orders'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              selectedIcon: const Icon(Icons.calendar_month_rounded),
              label: l10n.tr('nav.calendar'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.inventory_2_outlined),
              selectedIcon: const Icon(Icons.inventory_2_rounded),
              label: l10n.tr('nav.inventory'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.insights_outlined),
              selectedIcon: const Icon(Icons.insights_rounded),
              label: l10n.tr('nav.reports'),
            ),
            NavigationDestination(
              icon: _UpdateBadge(
                show: hasUpdate,
                child: const Icon(Icons.settings_outlined),
              ),
              selectedIcon: _UpdateBadge(
                show: hasUpdate,
                child: const Icon(Icons.settings_rounded),
              ),
              label: l10n.tr('nav.settings'),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateBadge extends StatelessWidget {
  const _UpdateBadge({required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Badge(
      isLabelVisible: show,
      backgroundColor: AppColors.terracotta,
      smallSize: 8,
      child: child,
    );
  }
}
