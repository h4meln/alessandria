import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:alessandria/main.dart';

import 'interface_test.dart' show FixtureSession;
import 'menu_utils.dart';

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
    bool audioFirst = false,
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
            'audioFirst': audioFirst,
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

  Future<void> openAudioTool(WidgetTester t, String label) async {
    await t.tap(find.byTooltip('Strumenti audiolibro'));
    await t.pumpAndSettle();
    final tile = find.widgetWithText(ListTile, label);
    await t.ensureVisible(tile);
    await t.pumpAndSettle();
    await t.tap(tile);
    await t.pumpAndSettle();
  }

  testWidgets(
    'Settings shows themes and reading without the Listening section',
    (t) async {
      await start(t);
      await t.tap(find.byTooltip('Disposizione'));
      await t.pumpAndSettle();
      await t.tap(find.text('Scaffali'));
      await t.pumpAndSettle();
      expect(s.prefs['shelfMode'], 'Shelves');
      await useMainMenu(t, 'settings');
      final settings = find
          .ancestor(
            of: find.text('Impostazioni').first,
            matching: find.byType(Scaffold),
          )
          .first;
      expect(t.widget<Scaffold>(settings).bottomNavigationBar, isNull);
      expect(find.byKey(const ValueKey('pin-settings-themes')), findsNothing);
      expect(find.text('Temi'), findsOneWidget);
      for (final name in [
        'Scaffali',
        'Full 3D',
        'Aspetto',
        'Nero puro',
        'Apri su Audio',
        'Cartelle e tag',
        'Ascolto',
        'Durata del salto',
        'Riavvolgimento automatico',
        'Scegli salti',
      ]) {
        expect(find.text(name), findsNothing);
      }
      expect(find.byKey(const ValueKey('palette-Lavanda')), findsNothing);
      await t.tap(find.text('Temi'));
      await t.pumpAndSettle();
      expect(find.text('Aspetto'), findsOneWidget);
      expect(find.text('Nero puro'), findsOneWidget);
      await t.ensureVisible(find.byKey(const ValueKey('palette-Lavanda')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('palette-Lavanda')));
      await t.pumpAndSettle();
      expect(s.prefs['palette'], 'Lavanda');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Lettura e fumetti'), findsOneWidget);
      expect(find.byKey(const ValueKey('rewind-illustration')), findsNothing);
    },
  );

  testWidgets('standalone skip and rewind are available in audiobook tools', (
    t,
  ) async {
    await start(t, player: true, width: 320);
    await openAudioTool(t, 'Salti e ripresa');
    expect(find.byKey(const ValueKey('rewind-illustration')), findsOneWidget);
    await t.ensureVisible(find.text('30').first);
    await t.pumpAndSettle();
    await t.tap(find.text('30').first);
    await t.pumpAndSettle();
    expect(s.prefs['audioSkip'], 30);
    await t.ensureVisible(find.text('20').last);
    await t.pumpAndSettle();
    await t.tap(find.text('20').last);
    await t.pumpAndSettle();
    expect(s.prefs['audioRewind'], 20);
    expect(s.prefs['readerJumps'], null);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byTooltip('Avanti di 30 s'), findsOneWidget);
  });
  testWidgets('the floating menu clears the reading settings on a tall phone', (
    t,
  ) async {
    await start(t);
    await useMainMenu(t, 'settings');
    final menu = t.getRect(find.byKey(const ValueKey('lighthouse')));
    final scroll = t.getRect(
      find.byKey(const PageStorageKey('alessandria-settings')),
    );
    expect(scroll.bottom, lessThan(menu.top));
    await t.tap(find.text('Mantieni lo schermo acceso'));
    await t.pumpAndSettle();
    expect(s.prefs['keepScreenOn'], true);
  });

  testWidgets(
    'Settings keeps the library FAB fixed clear of controls while scrolling',
    (t) async {
      await start(t, width: 320);
      await useMainMenu(t, 'settings');
      final fab = find.byKey(const ValueKey('lighthouse'));
      expect(t.widget(fab), isA<FloatingActionButton>());
      expect(
        find.descendant(of: find.byType(AppBar), matching: fab),
        findsNothing,
      );
      final night = find.text('Colori caldi di notte');
      final startRect = t.getRect(fab);
      await Scrollable.ensureVisible(t.element(night), alignment: .5);
      await t.pumpAndSettle();
      expect(t.getRect(fab), startRect);
      expect(
        t
            .getRect(find.byKey(const PageStorageKey('alessandria-settings')))
            .bottom,
        lessThan(startRect.top),
      );
      await t.tap(night);
      await t.pumpAndSettle();
      expect(s.prefs['night'], true);
      final scroll = t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      scroll.jumpTo(scroll.maxScrollExtent);
      await t.pumpAndSettle();
      expect(t.getRect(fab), startRect);
      scroll.jumpTo(0);
      await t.pumpAndSettle();
      expect(t.getRect(fab), startRect);
    },
  );

  testWidgets('Loading indicator follows the exact Play outline and bounds', (
    t,
  ) async {
    await start(t, player: true);
    s.audio.value = {...s.audio.value, 'starting': true};
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    final loader = find.byType(LoadingIndicator);
    final indicator = t.widget<LoadingIndicator>(loader);
    final play = find
        .ancestor(
          of: find.byType(AnimatedIcon),
          matching: find.byType(IconButton),
        )
        .first;
    expect(
      indicator.containerShape,
      t.widget<IconButton>(play).style!.shape!.resolve({}),
    );
    expect(t.getRect(loader), t.getRect(play));
    s.audio.value = {...s.audio.value, 'starting': false};
    await t.pumpAndSettle();
    expect(loader, findsNothing);
  });

  testWidgets(
    'Long chapter search preserves the source index and absolute time',
    (t) async {
      await start(t, player: true);
      s.audio.value = {
        ...s.audio.value,
        'chapters': [
          for (int i = 1; i <= 16; i++)
            {'title': 'Sezione $i', 'start': (i - 1) * 300.0},
        ],
      };
      await t.pumpAndSettle();
      await t.tap(find.text('Sezione 2'));
      await t.pumpAndSettle();
      final input = find.byType(EditableText);
      await t.enterText(input, '16');
      await t.pumpAndSettle();
      expect(find.text('Sezione 16'), findsOneWidget);
      await t.tap(find.text('Sezione 16'));
      await t.pumpAndSettle();
      expect(messages.last['op'], 'seek');
      expect(messages.last['value'], 4500.0);
    },
  );

  testWidgets(
    'Audio empty state has file and folder actions and start preference',
    (t) async {
      await start(t);
      await t.tap(find.byTooltip('Mostra nella biblioteca'));
      await t.pumpAndSettle();
      await t.tap(find.text('Apri su Audio'));
      await t.pumpAndSettle();
      expect(s.prefs['audioFirst'], true);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      s.library.items('books').removeWhere((b) => b['id'] == 'a');
      await s.receive(MethodCall('library', jsonEncode(s.library)));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Mostra nella biblioteca'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('filter-Books')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('filter-Audio')));
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.folder_open), findsWidgets);
      expect(find.text('Scegli file'), findsOneWidget);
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
    await start(t, audioFirst: true);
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
      expect(find.byIcon(Icons.speed), findsNothing);
      expect(find.byIcon(Icons.bedtime_outlined), findsNothing);
      expect(find.byIcon(Icons.tune_rounded), findsNothing);
      expect(find.byKey(const ValueKey('audio-forward')), findsOneWidget);
      await openAudioTool(t, 'Velocità di ascolto');
      await t.tap(find.text('1,25'));
      await t.pumpAndSettle();
      expect(messages.last['op'], 'speed');
      expect(messages.last['value'], 1.25);
    });
  }
  testWidgets(
    'Full 3D is a fourth layout and reading controls fit a narrow screen',
    (t) async {
      await start(t, width: 320);
      await t.tap(find.byTooltip('Disposizione'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Full 3D').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Full 3D').first);
      await t.pumpAndSettle();
      expect(s.prefs['shelfMode'], 'Full 3D');
      await useMainMenu(t, 'settings');
      await t.ensureVisible(find.text('Lettura e fumetti'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Connected speed choices and adjustment buttons use the same rate',
    (t) async {
      await start(t, player: true);
      await openAudioTool(t, 'Velocità di ascolto');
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
    await openAudioTool(t, 'Timer sospensione');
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
