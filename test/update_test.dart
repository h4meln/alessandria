import 'dart:async';

import 'package:alessandria/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _UpdateStore extends Store {
  _UpdateStore() : super('.');
  final recorded = <String>[];
  @override
  Future<void> record(Data b, Data state) async => recorded.add(b.str('id'));
  @override
  Future<void> save() async {}
}

class _UpdateSession extends NativeSession {
  Completer<Data> pending = Completer<Data>();
  String? installerResult;
  final calls = <String>[];
  final downloads = <bool>[];
  final actions = <String>[];
  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    calls.add(op);
    if (op == 'takeUpdateResult') return installerResult;
    if (op == 'checkUpdate') {
      downloads.add(args.flag('manual'));
      return pending.future;
    }
    if (args.containsKey('action')) actions.add(args.str('action'));
    if (op == 'cancelUpdate')
      pending.complete({'message': 'Paused', 'paused': true});
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _UpdateSession session() {
    final s = _UpdateSession()
      ..ready = true
      ..store = _UpdateStore();
    s.prefs['automaticUpdates'] = true;
    s.update.value = {'version': '0.6.20'};
    addTearDown(s.dispose);
    return s;
  }

  const release = {'available': '0.6.21', 'size': 4194304};
  test('a deferred launch check runs when playback stops', () async {
    final s = session();
    s.prefs['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
    s.sound = {'id': 'a'};
    s.pending.complete(release);
    final prompts = <String>[];
    s.onPrompt = (name, data) => prompts.add(name);
    await s.checkUpdate();
    expect(s.downloads, isEmpty);
    await s.media('stop');
    await Future<void>.delayed(Duration.zero);
    expect(s.downloads, [false]);
    expect(prompts, ['updateAvailable']);
  });
  test(
    'automatic discovery announces once without starting a download',
    () async {
      final s = session();
      final prompts = <String>[];
      s.onPrompt = (name, data) => prompts.add('$name ${data['version']}');
      s.pending.complete(release);
      await s.checkUpdate();
      await s.checkUpdate();
      expect(prompts, ['updateAvailable 0.6.21']);
      expect(s.downloads, [false]);
      expect(s.update.value['available'], '0.6.21');
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(s.downloads, [false]);
      expect(prompts, hasLength(1));
    },
  );
  test(
    'discovery respects opt-out, ongoing tasks, and an open Updates page',
    () async {
      final s = session();
      s.pending.complete(release);
      s.onPrompt = (_, _) => fail('Unexpected update prompt');
      s.prefs['automaticUpdates'] = false;
      await s.checkUpdate();
      s.prefs['automaticUpdates'] = true;
      s.sound = {'id': 'a'};
      await s.checkUpdate();
      expect(s.downloads, isEmpty);
      s.sound = null;
      s.updatesOpen = true;
      await s.checkUpdate();
      expect(s.downloads, [false]);
    },
  );
  test('declining a manual check leaves all work running', () async {
    final s = session();
    s.sound = {'id': 'a'};
    s.speech.book = {'id': 'b'};
    s.importFinished = Completer<void>();
    s.onPrompt = (name, data) {
      expect(name, 'confirm');
      expect(data['steps'], hasLength(3));
      s.send('confirm', id: data.str('key'), value: false);
    };
    await s.checkUpdate(manual: true);
    expect(s.calls, isEmpty);
    expect(s.sound, isNotNull);
    expect(s.speech.book, isNotNull);
    expect(s.cancelImport, isFalse);
  });
  for (final result in <Data>[
    {'message': 'Up to date'},
    {...release, 'permission': true},
  ]) {
    test(
      'manual check keeps playback if no install is possible $result',
      () async {
        final s = session();
        s.sound = {'id': 'a'};
        s.pending.complete(result);
        s.onPrompt = (_, data) =>
            s.send('confirm', id: data.str('key'), value: true);
        await s.checkUpdate(manual: true);
        expect(s.downloads, [false]);
        expect(s.sound, isNotNull);
        expect(s.actions, isEmpty);
      },
    );
  }
  test(
    'confirmed update checkpoints speech and waits for the current import',
    () async {
      final s = session();
      s.sound = {'id': 'a'};
      final transcript = s.speech.book = {'id': 'b'};
      final done = s.importFinished = Completer<void>();
      s.pending.complete(release);
      s.onPrompt = (_, data) =>
          s.send('confirm', id: data.str('key'), value: true);
      final future = s.checkUpdate(manual: true);
      await Future<void>.delayed(Duration.zero);
      expect(s.cancelImport, isTrue);
      expect(s.actions, ['stop', 'cancel']);
      expect(transcript['transcriptionPaused'], isTrue);
      expect((s.store as _UpdateStore).recorded, ['b']);
      expect(s.downloads, [false]);
      s.importFinished = null;
      done.complete();
      await future;
      expect(s.downloads, [false, true]);
      expect(s.sound, isNull);
      expect(s.speech.book, isNull);
    },
  );
  test('confirmation cannot stop a replacement recording', () async {
    final s = session();
    s.sound = {'id': 'first'};
    s.onPrompt = (_, data) {
      s.sound = {'id': 'replacement'};
      s.send('confirm', id: data.str('key'), value: true);
    };
    await s.checkUpdate(manual: true);
    expect(s.calls, isEmpty);
    expect(s.sound!['id'], 'replacement');
  });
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
      await Scrollable.ensureVisible(
        tester.element(find.text('Updates')),
        alignment: .5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Updates'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check now'));
      await tester.pump();
      await s.receive(progress);
      await tester.pump();
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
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
