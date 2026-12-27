import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:alessandria/main.dart';

import 'interface_test.dart' show FixtureSession;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late FixtureSession s;
  final messages = <Map>[];
  const channel = MethodChannel('alessandria/reader');
  final audio = <String, dynamic>{
    'id': 'a',
    'kind': 'audio',
    'title': 'Echoes of Tomorrow',
    'time': 560.0,
    'duration': 8160.0,
    'author': 'D. Hartwell',
    'tags': [],
  };
  setUp(() {
    s = FixtureSession();
    messages.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      mc,
    ) async {
      messages.add(jsonDecode(mc.arguments));
      return null;
    });
  });
  Future<void> start(
    WidgetTester t, {
    bool player = false,
    bool linked = false,
    double width = 412,
  }) async {
    t.view.physicalSize = Size(width, width < 380 ? 680 : 912);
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
            'locale': 'it',
            'shelfMode': 'List',
          },
          'books': [
            {...audio, if (linked) 'link': 'b'},
            {'id': 'b', 'title': 'Le città', 'kind': 'epub', 'tags': []},
          ],
          'folders': [],
          'tags': [],
          'sorts': [],
          'formats': [],
        }),
      ),
    );
    if (player) {
      s.reader = {...s.books.first, 'ready': true};
      s.audio.value = {...audio, 'paused': true, 'rate': 1.0};
    }
    await t.pumpWidget(
      Alessandria(session: s, canvas: const SizedBox.expand()),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'Real Material islands, immediate layout, palettes, independent skip',
    (t) async {
      await start(t);
      await t.tap(find.byIcon(Icons.settings_outlined).first);
      await t.pumpAndSettle();
      final settings = find
          .ancestor(
            of: find.text('Impostazioni').first,
            matching: find.byType(Scaffold),
          )
          .first;
      expect(t.widget<Scaffold>(settings).bottomNavigationBar, isNull);
      expect(find.byKey(const ValueKey('pin-settings-themes')), findsNothing);
      expect(find.text('Temi'), findsOneWidget);
      await t.tap(find.text('Scaffali').first);
      await t.pumpAndSettle();
      expect(s.prefs['shelfMode'], 'Shelves');
      await t.ensureVisible(find.byKey(const ValueKey('palette-Lavanda')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('palette-Lavanda')));
      await t.pumpAndSettle();
      expect(s.prefs['palette'], 'Lavanda');
      await t.ensureVisible(find.text('30').first);
      await t.pumpAndSettle();
      await t.tap(find.text('30').first);
      await t.pumpAndSettle();
      expect(s.prefs['audioSkip'], 30);
      expect(s.prefs['readerJumps'], null);
    },
  );
  testWidgets(
    'Audio actions use distinct Material shapes and theme containers',
    (t) async {
      await start(t);
      details(t.element(find.byType(LibraryScreen)), s, s.byId['a']!);
      await t.pumpAndSettle();
      Material badge(IconData icon) =>
          t.widget<Material>(find.byKey(ValueKey(('audio-action', icon))));
      final badges = [
        Icons.bookmarks_outlined,
        Icons.star_border_rounded,
        Icons.edit_outlined,
        Icons.image_outlined,
        Icons.link_rounded,
        Icons.description_outlined,
        Icons.delete_outline_rounded,
      ].map(badge).toList();
      expect(
        badges
            .map((e) => (e.shape! as MaterialShapeBorder).shape)
            .toSet()
            .length,
        badges.length,
      );
      expect(
        badges.map((e) => e.color).toSet().length,
        greaterThanOrEqualTo(4),
      );
    },
  );
  testWidgets(
    'The resume cover opens details and its main surface opens the standalone player',
    (t) async {
      await start(t, linked: true);
      s.byId['a']!['opened'] = 123;
      await s.receive(const MethodCall('reader', 'null'));
      s.playerRecording = 'a';
      s.audio.value = {...audio, 'paused': true};
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('listening-details')));
      await t.pumpAndSettle();
      expect(find.text('Leggi e ascolta'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('expand-recording')));
      await t.pumpAndSettle();
      expect(messages.last['op'], 'player');
      expect(messages.last['id'], 'a');
    },
  );
  testWidgets('Audio must play directly without ebook', (t) async {
    await start(t);
    await t.tap(find.byType(AnimatedIcon).first);
    await t.pump();
    expect(messages.last['op'], 'resumeAudio');
    expect(messages.last['id'], 'a');
    await t.pump(const Duration(seconds: 1));
  });
  for (final width in [320.0, 412.0]) {
    testWidgets('Standalone Material player ${width.toInt()}', (t) async {
      await start(t, player: true, width: width);
      expect(find.text('Collega ebook'), findsNothing);
      expect(find.text('Trascrizione'), findsNothing);
      expect(find.text('Leggi e ascolta'), findsNothing);
      final icon = find.byIcon(Icons.speed).first;
      await t.ensureVisible(icon);
      await t.pumpAndSettle();
      await t.tap(icon);
      await t.pumpAndSettle();
      await t.tap(find.text('1,25'));
      await t.pumpAndSettle();
      expect(messages.last['op'], 'speed');
      expect(messages.last['value'], 1.25);
    });
  }
  testWidgets(
    'Full 3D is a fourth layout and listening controls fit a narrow screen',
    (t) async {
      await start(t, width: 320);
      await t.tap(find.byIcon(Icons.settings_outlined).first);
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Full 3D').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Full 3D').first);
      await t.pumpAndSettle();
      expect(s.prefs['shelfMode'], 'Full 3D');
      await t.ensureVisible(find.text('Riavvolgimento automatico').first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Connected speed choices and adjustment buttons use the same rate',
    (t) async {
      await start(t, player: true);
      await t.tap(find.byIcon(Icons.speed).first);
      await t.pumpAndSettle();
      await t.tap(find.text('1,25'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Più lento'));
      await t.pumpAndSettle();
      expect(messages.last['value'], 1.2);
      expect(find.text('1,2×'), findsOneWidget);
      await t.tap(find.byTooltip('Più veloce'));
      await t.pumpAndSettle();
      expect(messages.last['value'], 1.25);
    },
  );
  testWidgets('Only linked title offers combined reading', (t) async {
    await start(t, player: true, linked: true);
    await t.tap(find.text('Leggi e ascolta'));
    await t.pumpAndSettle();
    expect(messages.last['op'], 'open');
    expect(messages.last['id'], 'a');
  });
  testWidgets('Timer cannot pause a different recording', (t) async {
    await start(t, player: true);
    s.audio.value = {...s.audio.value, 'paused': false};
    s.sleepAfter(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 2));
    expect(messages.last['value'], 'pause');
    messages.clear();
    s.sleepAfter(const Duration(seconds: 1));
    s.audio.value = {...s.audio.value, 'id': 'z'};
    await t.pump(const Duration(seconds: 2));
    expect(messages, isEmpty);
  });

  testWidgets('Chapter picker, chapter-relative slider and absolute seeks', (
    t,
  ) async {
    await start(t, player: true);
    s.audio.value = {
      ...s.audio.value,
      'chapters': [
        {'start': 0.0, 'title': 'Uno'},
        {'start': 300.0, 'title': 'Due'},
        {'start': 700.0, 'title': 'Tre'},
      ],
    };
    await t.pumpAndSettle();
    expect(find.text('Capitolo 2 di 3'), findsOneWidget);
    final track = t.widget<Slider>(find.byType(Slider).last);
    expect(track.max, 400.0);
    expect(track.value, 260.0);
    track.onChangeEnd!(99.0);
    await t.pumpAndSettle();
    expect(messages.last['value'], 399.0);
    await t.tap(find.byTooltip('Capitolo successivo'));
    await t.pumpAndSettle();
    expect(messages.last['value'], 700.0);
    await t.tap(find.text('Due'));
    await t.pumpAndSettle();
    await t.tap(find.text('Uno').last);
    await t.pumpAndSettle();
    expect(messages.last['op'], 'seek');
    expect(messages.last['value'], 0.0);
  });

  testWidgets('Chapter sleep tracks playback, not wall time', (t) async {
    await start(t, player: true);
    s.audio.value = {
      ...s.audio.value,
      'paused': false,
      'chapters': [
        {'start': 0.0, 'title': 'Uno'},
        {'start': 600.0, 'title': 'Due'},
      ],
    };
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.bedtime_outlined).first);
    await t.pumpAndSettle();
    await t.tap(find.text('Fine del capitolo'));
    await t.pumpAndSettle();
    expect(s.sleepBoundary, 600.0);
    messages.clear();
    s.audio.value = {...s.audio.value, 'time': 599.9, 'rate': 2.0};
    await t.pump();
    expect(messages, isEmpty);
    s.audio.value = {...s.audio.value, 'time': 600.05};
    await t.pump();
    expect(messages.last['value'], 'pause');
    expect(s.sleepBoundary, isNull);
  });

  testWidgets('A malformed chapter table leaves a full track', (t) async {
    await start(t, player: true);
    s.audio.value = {
      ...s.audio.value,
      'chapters': [
        {'start': 0.0, 'title': 'Uno'},
        {'start': 620.0, 'title': 'Due'},
        {'start': 610.0, 'title': 'Tre'},
      ],
    };
    await t.pumpAndSettle();
    expect(find.byTooltip('Capitoli'), findsNothing);
    expect(t.widget<Slider>(find.byType(Slider).last).max, 8160.0);
  });

  test('Cold restart honors the native clock and never moves a page', () {
    final books = <Data>[
      {
        'id': 'a',
        'kind': 'audio',
        'time': 30.0,
        'duration': 400.0,
        'link': 'b',
      },
      {'id': 'b', 'kind': 'epub', 'page': 23},
      {'id': 'c', 'kind': 'audio', 'time': 91.0},
      {'id': 'd', 'kind': 'audio', 'time': 41.0},
      {'id': 'e', 'kind': 'audio', 'time': 14.0, 'duration': 20.0},
    ];
    restoreAudioPositions(books, {'a': 55321, 'b': 1000, 'd': -1, 'e': 89000});
    expect(books[0]['time'], 55.321);
    expect(books[0]['link'], 'b');
    expect(books[1], {'id': 'b', 'kind': 'epub', 'page': 23});
    expect(books[2]['time'], 91.0);
    expect(books[3]['time'], 41.0);
    expect(books[4]['time'], 20.0);
  });
}
