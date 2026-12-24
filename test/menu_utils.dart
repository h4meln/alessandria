import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> useMainMenu(WidgetTester t, String action) async {
  final fab = find.byKey(const ValueKey('lighthouse'));
  expect(fab, findsOneWidget);
  await t.tap(fab);
  await t.pumpAndSettle();
  final item = find.byKey(ValueKey('menu-$action'));
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
}
