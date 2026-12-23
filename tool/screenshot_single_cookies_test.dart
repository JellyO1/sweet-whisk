import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sweet_whisk/app.dart';

import '../test/support/single_cookie_seed.dart';
import '../test/support/test_harness.dart';

Future<void> _tapTab(WidgetTester tester, String label) async {
  final nav = find.byType(NavigationBar);
  await tester.tap(find.descendant(of: nav, matching: find.text(label)));
  await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, String lang, String name) async {
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../docs/screenshots/single-cookies/$lang/$name.png'),
  );
}

Future<void> _generate(WidgetTester tester, String language) async {
  final isPt = language == 'pt_PT';
  final lang = isPt ? 'pt' : 'en';
  final h = await createHarness(language: language);
  await seedSingleCookieDemo(h, portuguese: isPt);

  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2.0;
  tester.platformDispatcher.textScaleFactorTestValue = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(SweetWhiskApp(state: h.state));
  await tester.pumpAndSettle();

  final invTab = isPt ? 'Inventário' : 'Inventory';
  final ordersTab = isPt ? 'Encomendas' : 'Orders';
  final reportsTab = isPt ? 'Relatórios' : 'Reports';
  final itemName = isPt ? 'Cookies de chocolate' : 'Chocolate chip cookies';
  final editLabel = isPt ? 'Editar artigo' : 'Edit item';

  // Inventory item -> edit form (shows unit, decimals switch, default price).
  await _tapTab(tester, invTab);
  await tester.tap(find.text(itemName).last);
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.more_horiz_rounded));
  await tester.pumpAndSettle();
  await tester.tap(find.text(editLabel).last);
  await tester.pumpAndSettle();
  await _shot(tester, lang, '01-item-setup');

  // Back to item detail: top and stock history.
  await tester.tap(find.byType(BackButton).last);
  await tester.pumpAndSettle();
  await _shot(tester, lang, '03-item-detail');
  await tester.drag(find.byType(ListView).first, const Offset(0, -135));
  await tester.pumpAndSettle();
  await _shot(tester, lang, '04-item-history');

  // Inventory list.
  await tester.tap(find.byType(BackButton).last);
  await tester.pumpAndSettle();
  await _shot(tester, lang, '02-inventory');

  // Orders list and the partial order.
  await _tapTab(tester, ordersTab);
  await _shot(tester, lang, '05-orders');
  await tester.tap(find.text('#0003'));
  await tester.pumpAndSettle();
  await _shot(tester, lang, '06-order-partial');
  await tester.drag(find.byType(ListView).first, const Offset(0, -1600));
  await tester.pumpAndSettle();
  await _shot(tester, lang, '07-order-totals');
  await tester.tap(find.byType(BackButton).last);
  await tester.pumpAndSettle();

  // Monthly report.
  await _tapTab(tester, reportsTab);
  await _shot(tester, lang, '08-reports');
}

void main() {
  setUpAll(setUpTestEnvironment);

  testWidgets('single-cookie screenshots (English)', (tester) async {
    await _generate(tester, 'en');
  });

  testWidgets('single-cookie screenshots (Portuguese)', (tester) async {
    await _generate(tester, 'pt_PT');
  });
}
