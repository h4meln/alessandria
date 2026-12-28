import 'dart:convert';

import 'package:alessandria/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'interface_test.dart' show FixtureSession;
import 'menu_utils.dart';

class _Recorded extends FixtureSession {
  @override
  Future<dynamic> ask(String op, {String? id, dynamic value}) async {
    if (op != 'listeningStats') return null;
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day, 7);
    return [
      for (final days in [14, 2, 1, 0])
        [
          days == 2 ? 'b' : 'a',
          today.subtract(Duration(days: days)).millisecondsSinceEpoch,
          today
              .subtract(Duration(days: days))
              .add(const Duration(hours: 2))
              .millisecondsSinceEpoch,
          0,
          7200000,
          10800000,
          days == 2,
        ],
    ];
  }
}

void main() {
  testWidgets(
    'Activity changes periods on a narrow phone and shows local listening facts',
    (t) async {
      final s = _Recorded();
      t.view.physicalSize = const Size(320, 680);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await s.receive(
        MethodCall(
          'library',
          jsonEncode({
            'settings': {
              'formats': ['epub'],
              'sort': 'recent',
              'shelfMode': 'List',
            },
            'books': [
              for (final id in ['a', 'b'])
                {
                  'id': id,
                  'kind': 'audio',
                  'title': 'Listen $id',
                  'time': 150,
                  'duration': 6000,
                  'tags': [],
                },
            ],
            'folders': [],
            'tags': [],
            'sorts': [],
            'formats': [],
          }),
        ),
      );
      await t.pumpWidget(
        Alessandria(session: s, canvas: const SizedBox.expand()),
      );
      await t.pumpAndSettle();
      await useMainMenu(t, 'activity');
      expect(find.text('Listening'), findsOneWidget);
      await t.tap(find.byTooltip('Previous period'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Next period'));
      await t.pumpAndSettle();
      for (final period in ['month', 'year', 'all']) {
        final key = find.byKey(ValueKey(('listening-period', period)));
        await t.tap(key);
        await t.pumpAndSettle();
        expect(t.widget<ChoiceChip>(key).selected, isTrue);
      }
      expect(find.text('8 h'), findsOneWidget);
      expect(find.byTooltip('Next period'), findsNothing);
      for (final label in [
        'Time saved',
        'When you listen',
        'Most listened',
        'Finished audiobooks · 1',
        'Reading history',
      ]) {
        await t.scrollUntilVisible(
          find.text(label),
          175,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(label), findsOneWidget);
      }
      await t.pumpWidget(const SizedBox());
    },
  );
}
