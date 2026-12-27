import 'package:alessandria/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _AlignmentSession extends NativeSession {
  final requests = <String>[];
  bool installed = false;
  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    requests.add(op);
    if (op == 'getAlignmentPack') return installed;
    if (op == 'removeAlignmentPack') return true;
    throw StateError(op);
  }

  @override
  Future<bool> confirmAction(
    String title,
    String message,
    String action,
  ) async => true;
  @override
  void setPref(String key, dynamic value) {
    prefs[key] = value;
    announce();
  }
}

void main() {
  for (final existing in [false, true]) {
    testWidgets(
      existing
          ? 'Existing alignment can be disabled or removed'
          : 'Whisper works without an additional model download',
      (tester) async {
        final s = _AlignmentSession()..installed = existing;
        addTearDown(s.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(useMaterial3: true),
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () => settings(c, s),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        Future<void> tap(String label) async {
          final item = label == 'Forced alignment'
              ? find.widgetWithText(SwitchListTile, label)
              : find.text(label);
          if (item.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              item,
              240,
              scrollable: find.byType(Scrollable).first,
            );
          }
          await tester.ensureVisible(item);
          await tester.pumpAndSettle();
          await tester.tap(item);
          await tester.pumpAndSettle();
        }

        await tap('Open');
        await tap('Data and storage');
        await tap('Word synchronization');
        expect(s.requests, ['getAlignmentPack']);
        expect(find.textContaining('Whisper Tiny'), findsOneWidget);
        expect(find.text('Download and enable'), findsNothing);
        expect(find.text('Verified word'), findsOneWidget);
        expect(find.text('Estimated word'), findsOneWidget);
        if (existing) {
          await tap('Forced alignment');
          expect(s.prefs.flag('compactAlignment'), isTrue);
          await tap('Forced alignment');
          expect(s.prefs.flag('compactAlignment'), isFalse);
          await tap('Remove alignment model');
          expect(s.requests.last, 'removeAlignmentPack');
        }
        expect(find.text('Download and enable'), findsNothing);
        expect(find.text('CavaAlign v1'), findsNothing);
        expect(find.text('Forced alignment'), findsNothing);
        expect(s.requests, isNot(contains('installAlignmentPack')));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
