import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> useMainMenu(WidgetTester t, String action) async {
  final fab = find.byKey(const ValueKey('lighthouse'));
  // Settings makes room for controls while scrolling. Return to the top
  // before requesting the floating menu.
  if (fab.evaluate().isEmpty) {
    final scroll = find.byKey(const PageStorageKey('alessandria-settings'));
    final scrollable = find
        .descendant(of: scroll, matching: find.byType(Scrollable))
        .first;
    t.state<ScrollableState>(scrollable).position.jumpTo(0);
    await t.pumpAndSettle();
  }
  expect(fab, findsOneWidget);
  await t.tap(fab);
  await t.pumpAndSettle();
  final item = find.byKey(ValueKey('menu-$action'));
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
}
