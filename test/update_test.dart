import 'dart:async';

import 'package:alessandria/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _UpdateStore extends Store {
  _UpdateStore() : super('.');
  @override
  Future<void> save() async {}
}

class _UpdateSession extends NativeSession {
  Completer<Data> pending = Completer<Data>();
  String? installerResult;
  final calls = <String>[];
  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    calls.add(op);
    if (op == 'takeUpdateResult') return installerResult;
    if (op == 'checkUpdate') return pending.future;
    if (op == 'cancelUpdate')
      pending.complete({'message': 'Paused', 'paused': true});
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'an installer result survives returning with automatic updates off',
    () async {
      final s = _UpdateSession()
        ..ready = true
        ..installerResult =
            'Android rejected the APK (INSTALL_FAILED_INVALID_APK)';
      addTearDown(s.dispose);
      s.prefs['automaticUpdates'] = false;
      s.update.value = {'version': '0.6.4', 'message': 'Sent to Android'};
      await s.checkUpdate();
      expect(s.update.value['message'], s.installerResult);
      expect(s.update.value['version'], '0.6.4');
      expect(s.calls, ['takeUpdateResult']);
    },
  );
  const progress = MethodCall('updateProgress', {
    'stage': 'download',
    'available': '0.6.5',
    'bytes': 1048576,
    'size': 4194304,
  });
  testWidgets(
    'updater shows transfer progress, pauses and resumes on a narrow phone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final s = _UpdateSession()
        ..ready = true
        ..store = _UpdateStore();
      addTearDown(s.dispose);
      s.update.value = {'version': '0.6.4'};
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () => settings(c, s),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Updates'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check now'));
      await tester.pump();
      await s.receive(progress);
      await tester.pump();
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        .25,
      );
      expect(find.textContaining('25%'), findsOneWidget);
      expect(find.textContaining('MiB /'), findsOneWidget);
      await tester.ensureVisible(find.text('Pause update'));
      await tester.tap(find.text('Pause update'));
      await tester.pumpAndSettle();
      expect(s.calls, ['checkUpdate', 'cancelUpdate']);
      expect(find.text('Resume update'), findsOneWidget);
      await s.receive(progress);
      expect(s.update.value.flag('paused'), true);
      s.pending = Completer<Data>();
      await tester.tap(find.text('Resume update'));
      await tester.pump();
      expect(s.calls.last, 'checkUpdate');
      await s.receive(
        const MethodCall('updateResult', 'INSTALL_FAILED_INVALID_APK'),
      );
      s.pending.complete({'message': 'Sent to Android'});
      await tester.pumpAndSettle();
      expect(find.text('INSTALL_FAILED_INVALID_APK'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
