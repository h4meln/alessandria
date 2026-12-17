import 'package:alessandria/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _AlignmentSession extends NativeSession {
  final requests = <String>[];
  bool failInstall = false;
  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    requests.add(op);
    if (op == 'getAlignmentPack') return false;
    if (op == 'installAlignmentPack') return !failInstall;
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
  testWidgets('alignment is opt-in and can be disabled or removed', (
    tester,
  ) async {
    final s = _AlignmentSession();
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
      final item = find.text(label);
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await tap('Open');
    await tap('Data and storage');
    await tap('Word synchronization');
    expect(s.requests, ['getAlignmentPack']);
    s.failInstall = true;
    await tap('Download and enable');
    expect(s.prefs.flag('compactAlignment'), isFalse);
    s.failInstall = false;
    await tap('Download and enable');
    expect(s.prefs.flag('compactAlignment'), isTrue);
    await tap('Forced alignment');
    expect(s.prefs.flag('compactAlignment'), isFalse);
    await tap('Remove alignment model');
    expect(s.requests.last, 'removeAlignmentPack');
    expect(find.text('Download and enable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
