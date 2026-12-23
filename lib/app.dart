import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/app_theme.dart';
import 'l10n/app_localizations.dart';
import 'state/app_state.dart';
import 'ui/home_shell.dart';
import 'ui/orders/order_detail_screen.dart';

class SweetWhiskApp extends StatefulWidget {
  const SweetWhiskApp({super.key, required this.state});

  final AppState state;

  @override
  State<SweetWhiskApp> createState() => _SweetWhiskAppState();
}

class _SweetWhiskAppState extends State<SweetWhiskApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.addListener(_openPendingOrder);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingOrder());
  }

  @override
  void didUpdateWidget(covariant SweetWhiskApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      oldWidget.state.removeListener(_openPendingOrder);
      widget.state.addListener(_openPendingOrder);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.state.onAppResumed();
    }
  }

  void _openPendingOrder() {
    if (widget.state.pendingOrderId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final navigator = _navigatorKey.currentState;
      if (navigator == null) {
        // Navigator is not mounted yet; try again after the next frame.
        _openPendingOrder();
        return;
      }
      final orderId = widget.state.consumePendingOrderId();
      if (orderId == null) return;
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => OrderDetailScreen(orderId: orderId),
        ),
      );
    });
  }

  @override
  void dispose() {
    widget.state.removeListener(_openPendingOrder);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppState>.value(
      value: widget.state,
      child: Consumer<AppState>(
        builder: (context, appState, _) {
          return MaterialApp(
            navigatorKey: _navigatorKey,
            title: 'Sweet Whisk',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            themeMode: ThemeMode.light,
            locale: appState.localeOverride,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const HomeShell(),
          );
        },
      ),
    );
  }
}
