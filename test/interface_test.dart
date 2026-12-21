import 'dart:convert';

import 'package:alessandria/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('alessandria/reader');
  late Session s;
  final sent = <Data>[];
  Future<void> event(String type, dynamic v) =>
      s.receive(MethodCall(type, jsonEncode(v)));
  setUp(() {
    sent.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      sent.add(jsonDecode(call.arguments));
      return null;
    });
    s = FixtureSession();
  });
  Future<void> load(WidgetTester t, {bool empty = false}) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      Alessandria(session: s, canvas: const SizedBox.expand()),
    );
    await event('library', {
      'settings': {
        'formats': ['epub'],
        'sort': 'recent',
        'automaticUpdates': true,
      },
      'books': empty
          ? []
          : [
              {
                'id': 'b',
                'kind': 'epub',
                'title': 'Canti',
                'author': 'Poet',
                'opened': 123,
                'position': 'Page 1 of 90',
                'pages': 90,
                'tags': ['verse'],
              },
              {
                'id': 'a',
                'kind': 'audio',
                'title': 'Recording',
                'link': 'b',
                'tags': [],
              },
            ],
      'folders': [],
      'tags': [],
      'sorts': [
        ['recent', 'Recent'],
      ],
      'formats': [
        ['epub', 'book', 'EPUB'],
      ],
    });
    await t.pumpAndSettle();
  }

  void reducedMotion(WidgetTester t) {
    t.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
  }

  testWidgets(
    'page numbers have no progress track and the selected tool clears the rim',
    (t) async {
      await load(t);
      Future<void> show(String tool, bool chrome) async {
        await event('reader', {
          'id': 'b',
          'title': 'Canti',
          'ready': true,
          'chrome': chrome,
          'tool': tool,
          'text': true,
          'count': 90,
          'page': 8,
        });
        await t.pumpAndSettle();
        expect(find.byType(LinearProgressIndicator), findsNothing);
      }

      await show('read', false);
      await show('read', true);
      expect(find.text('9 / 90'), findsOneWidget);
      await show('marker', true);
      await t.tap(find.byTooltip('Hide drawing tools'));
      await t.pump();
      expect(sent.last, containsPair('value', false));
      await show('marker', false);
      expect(find.byKey(const ValueKey('ink-case')), findsNothing);
      await t.tap(find.byTooltip('Show drawing tools'));
      await t.pump();
      expect(sent.last, containsPair('value', true));
      for (final tool in ['pencil', 'pen', 'eraser', 'marker']) {
        await show(tool, true);
        final rim = t.getTopLeft(find.byKey(const ValueKey('ink-case'))).dy;
        for (final other in ['pencil', 'pen', 'eraser', 'marker']) {
          final image = find.byKey(ValueKey('tool-$other'));
          final top = t.getTopLeft(image).dy;
          expect(top, other == tool ? lessThan(rim - 20) : greaterThan(rim));
          expect(
            t.getBottomLeft(image).dy,
            lessThan(t.getTopLeft(find.byType(Slider)).dy - 12),
          );
        }
        expect(find.byType(ImageFiltered), findsOneWidget);
        expect(t.takeException(), isNull);
      }
    },
  );

  testWidgets('Android navigation follows surface, system and OLED at 320 dp', (
    t,
  ) async {
    t.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(t.view.resetPadding);
    final platform = t.binding.platformDispatcher;
    addTearDown(platform.clearPlatformBrightnessTestValue);
    platform.platformBrightnessTestValue = Brightness.light;
    await load(t);
    void verify(Color surface, Brightness icons) {
      final inset = find.byKey(const ValueKey('navigation-surface'));
      expect(t.getSize(inset), const Size(320, 48));
      expect(t.widget<ColoredBox>(inset).color, surface);
      final overlay = t
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byKey(const ValueKey('system-bars')),
          )
          .value;
      expect(overlay.systemNavigationBarIconBrightness, icons);
      expect(overlay.systemNavigationBarContrastEnforced, false);
    }

    verify(palettes['Salvia']!.$2, Brightness.dark);
    s.setPref('palette', 'Laguna');
    await t.pumpAndSettle();
    verify(palettes['Laguna']!.$2, Brightness.dark);
    platform.platformBrightnessTestValue = Brightness.dark;
    await t.pumpAndSettle();
    verify(const Color(0xff0d1413), Brightness.light);
    s.setPref('brightness', 'OLED');
    platform.platformBrightnessTestValue = Brightness.light;
    await t.pumpAndSettle();
    verify(Colors.black, Brightness.light);
  });
  testWidgets('book inspection and metadata editing fit a small screen', (
    t,
  ) async {
    await load(t);
    reducedMotion(t);
    await t.pump();
    await t.tap(find.text('Canti').last);
    await t.pumpAndSettle();
    expect(find.text('Book details'), findsOneWidget);
    await t.drag(find.byType(BookInspection), const Offset(50, 0));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Edit details'));
    await t.pumpAndSettle();
    expect(find.text('Publisher'), findsOneWidget);
  });
  test('3D layout packs upright and stacked volumes in reading order', () {
    final books = List.generate(
      28,
      (i) => <String, dynamic>{'id': '$i', 'pages': i * 54},
    );
    for (final width in [140.0, 260.0, 425.0, 800.0]) {
      final rows = packModels(books, width);
      expect(rows.expand((r) => r.map((v) => v.book)), books);
      for (final row in rows) {
        expect(row.where((v) => v.flat).length, lessThanOrEqualTo(2));
        expect(row.every((v) => v.bounds.right <= width + .01), isTrue);
      }
    }
  });
  testWidgets(
    'fourth layout opens the six-face model and rotates on both axes',
    (t) async {
      await load(t);
      await t.tap(find.byTooltip('Layout'));
      await t.pumpAndSettle();
      await t.tapAt(t.getCenter(find.text('Full 3D')));
      await t.pumpAndSettle();
      expect(s.prefs['shelfMode'], 'Full 3D');
      expect(find.byType(ModelShelves), findsOneWidget);
      final models = find.byType(BookModel);
      await t.ensureVisible(models.first);
      await t.pumpAndSettle();
      final spine = find.byKey(const ValueKey('spine')).first;
      reducedMotion(t);
      await t.pump();
      await t.longPressAt(t.getCenter(spine));
      await t.pumpAndSettle();
      expect(find.byType(BookInspection), findsNothing);
      expect(sent.where((e) => e['op'] == 'open'), isEmpty);
      await t.tapAt(t.getCenter(spine));
      await t.pumpAndSettle();
      final inspect = find.byType(BookInspection);
      expect(inspect, findsOneWidget);
      Finder face(String id) =>
          find.descendant(of: inspect, matching: find.byKey(ValueKey(id)));
      expect(face('front'), findsOneWidget);
      expect(face('fore'), findsOneWidget);
      expect(face('top'), findsOneWidget);
      await t.drag(inspect, const Offset(135, -68));
      await t.pumpAndSettle();
      expect(face('spine'), findsOneWidget);
      expect(face('bottom'), findsOneWidget);
      await t.drag(inspect, const Offset(110, 0));
      await t.pumpAndSettle();
      expect(face('back'), findsOneWidget);
    },
  );
  testWidgets(
    'inspection keeps rotating after its first revolution and a drag',
    (t) async {
      await load(t);
      await t.tap(find.text('Canti').last);
      await t.pump();
      await t.pump(const Duration(seconds: 4));
      final model = find.descendant(
        of: find.byType(BookInspection),
        matching: find.byType(BookModel),
      );
      double yaw() => t.widget<BookModel>(model).yaw;
      final first = yaw();
      await t.pump(const Duration(seconds: 2));
      expect(yaw(), isNot(closeTo(first, .01)));
      await t.drag(find.byType(BookInspection), const Offset(52, 0));
      await t.pump();
      final dragged = yaw();
      await t.pump(const Duration(seconds: 2));
      expect(yaw(), isNot(closeTo(dragged, .01)));
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('home resume uses the stock scallop and contained loader', (
    t,
  ) async {
    await load(t);
    s.setPref('bookFont', 'monospace');
    await t.pumpAndSettle();
    expect(
      t.widget<Text>(find.text('Alessandria')).style?.fontFamily,
      'monospace',
    );
    final button = find.descendant(
      of: find.byType(ContinueCard),
      matching: find.byType(IconButton),
    );
    final style = t.widget<IconButton>(button).style!;
    final shape = style.shape!.resolve({}) as MaterialShapeBorder;
    expect(shape.shape, same(MaterialShapes.cookie9Sided));
    expect(style.fixedSize, isNull);
    expect(style.iconSize, isNull);
    final before = t.getSize(button);
    await t.tap(button);
    await t.pump();
    expect(sent.last['op'], 'resumeAudio');
    expect(sent.last['id'], 'a');
    expect(find.byType(LoadingIndicator), findsOneWidget);
    expect(t.getSize(find.byType(LoadingIndicator)), before);
    await t.pump(const Duration(milliseconds: 810));
    expect(find.byType(LoadingIndicator), findsNothing);
  });
  testWidgets('sort and layout use Material selection controls', (t) async {
    await load(t);
    await t.tap(find.byTooltip('Sort'));
    await t.pumpAndSettle();
    expect(find.byType(RadioListTile<String>), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Layout'));
    await t.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsNWidgets(4));
  });
  testWidgets(
    'Material Expressive is enabled for every supported button family',
    (t) async {
      final theme = themeFor({}, false);
      expect([
        theme.iconButtonTheme.variant,
        theme.filledButtonTheme.variant,
        theme.textButtonTheme.variant,
        theme.elevatedButtonTheme.variant,
        theme.outlinedButtonTheme.variant,
        theme.floatingActionButtonTheme.variant,
      ], everyElement(StyleVariant.material3Expressive));
      expect(theme.textTheme.titleMediumEmphasized, isNotNull);
    },
  );
  testWidgets(
    'system palette is a checked Customize switch and restores the manual palette',
    (t) async {
      await load(t);
      s.setPref('palette', 'Laguna');
      s.setPref('systemPalette', [
        0xff773311,
        0xffddbbaa,
        0xfffff8ef,
        0xff211303,
        0xffc7ac87,
      ]);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Settings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Customize'));
      await t.pumpAndSettle();
      await t.tap(find.text('System colors'));
      await t.pumpAndSettle();
      expect(s.prefs['palette'], 'System colors');
      final thumb = SwitchTheme.of(t.element(find.byType(Switch).first))
          .thumbIcon!;
      expect(thumb.resolve({WidgetState.selected})?.icon, Icons.check_rounded);
      expect(thumb.resolve({}), isNull);
      await t.tap(find.text('Themes'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('palette-System colors')), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.text('System colors'));
      await t.pumpAndSettle();
      expect(s.prefs['palette'], 'Laguna');
    },
  );
  testWidgets(
    'unpaired ebook can select a recording and writes the link on audio only',
    (t) async {
      reducedMotion(t);
      await load(t);
      s.byId['a']!.remove('link');
      await t.tap(find.text('Canti').last);
      await t.pumpAndSettle();
      expect(find.text('Link an audiobook'), findsOneWidget);
      expect(find.text('Link an ebook'), findsNothing);
      await t.ensureVisible(find.text('Link an audiobook'));
      await t.pumpAndSettle();
      await t.tap(find.text('Link an audiobook'));
      await t.pumpAndSettle();
      await t.tap(find.text('Recording').last);
      await t.pumpAndSettle();
      expect(sent.last, {'op': 'link', 'id': 'a', 'value': 'b'});
    },
  );

  testWidgets('empty library opens Android picker', (t) async {
    await load(t, empty: true);
    await t.tap(find.text('Add books'));
    await t.pump();
    expect(sent.last['op'], 'files');
  });
  testWidgets('restored filter scrolls into view and layout shows icons', (
    t,
  ) async {
    s.shelfPosition = {'kind': 'Images'};
    await load(t);
    expect(t.getRect(find.text('Images')).right, lessThan(320));
    await t.tap(find.byTooltip('Layout'));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.view_in_ar_outlined), findsOneWidget);
    expect(find.byIcon(Icons.grid_view_rounded), findsWidgets);
  });
  testWidgets('paired book shows recording, and removal has an error color', (
    t,
  ) async {
    await load(t);
    reducedMotion(t);
    await t.pump();
    await t.tap(find.text('Canti').last);
    await t.pumpAndSettle();
    expect(find.text('Linked audiobook'), findsOneWidget);
    expect(find.text('Recording'), findsWidgets);
    final remove = find.widgetWithText(TextButton, 'Remove from library');
    expect(
      t.widget<TextButton>(remove).style!.foregroundColor!.resolve({}),
      Theme.of(t.element(remove)).colorScheme.error,
    );
  });
  test('system palette follows Android tones independently of brightness', () {
    final p = <String, dynamic>{
      'palette': 'System colors',
      'bookFont': 'Instrument Serif',
      'systemPalette': [
        0xff773311,
        0xffddbbaa,
        0xfffff8ef,
        0xff211303,
        0xffc7ac87,
      ],
    };
    expect(themeFor(p, false).colorScheme.primary, const Color(0xff773311));
    expect(themeFor(p, true).colorScheme.primary, const Color(0xffddbbaa));
    expect(
      themeFor(p, false).textTheme.bodyMedium!.fontFamily,
      'Instrument Serif',
    );
    p['brightness'] = 'OLED';
    expect(themeFor(p, true).colorScheme.surface, Colors.black);
  });
  testWidgets('library, settings and theme stay usable at 320 dp', (t) async {
    await load(t);
    expect(find.text('Canti'), findsWidgets);
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    await t.tap(find.text('Customize'));
    await t.pumpAndSettle();
    await t.tap(find.text('Themes'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Dark'));
    await t.pumpAndSettle();
    expect(sent.last['value'], {'brightness': 'Dark'});
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Open last book at launch'));
    await t.pumpAndSettle();
    await t.tap(find.text('Open last book at launch'));
    await t.pumpAndSettle();
    expect(sent.last['value'], {'resume': true});
  });
  testWidgets(
    'Italian customization, OLED contrast and per-device controls survive navigation',
    (t) async {
      await load(t);
      Future<void> tap(Finder item) async {
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      Future<void> back() async {
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
      }

      await tap(find.byTooltip('Settings'));
      await tap(find.text('Language'));
      await tap(find.text('Italiano'));
      expect(s.prefs['locale'], 'it');
      await back();
      await tap(find.text('Personalizza'));
      await tap(find.text('Modalità compatta'));
      expect(s.prefs.flag('compact'), true);
      await tap(find.text('Carattere di lettura'));
      await tap(find.text('Instrument Serif'));
      expect(s.prefs['bookFont'], 'Instrument Serif');
      await tap(find.text('Temi'));
      expect(find.byTooltip('Sistema'), findsOneWidget);
      expect(find.byTooltip('Chiaro'), findsOneWidget);
      await tap(find.byTooltip('Scuro'));
      expect(
        t
            .widget<IconButton>(find.byKey(const ValueKey('mode-Dark')))
            .isSelected,
        true,
      );
      await tap(find.byTooltip('Laguna'));
      expect(
        t
            .widget<FilledButton>(find.byKey(const ValueKey('palette-Laguna')))
            .isSelected,
        true,
      );
      expect(find.byIcon(Icons.check), findsNothing);
      await tap(find.text('OLED'));
      await tap(find.text('Alto'));
      expect(themeFor(s.prefs, true).scaffoldBackgroundColor, Colors.black);
      expect(s.prefs['contrast'], 'High');
      await back();
      expect(find.text('Laguna · OLED'), findsOneWidget);
      await back();
      await tap(find.text('Aggiornamenti'));
      await tap(find.text('Aggiornamenti automatici'));
      expect(s.prefs['automaticUpdates'], false);
      await tap(find.text('Includi versioni preliminari'));
      expect(s.prefs['prereleases'], false);
    },
  );
  testWidgets('linked play sends one immediate toggle and page stays mounted', (
    t,
  ) async {
    await load(t);
    await event('reader', {
      'id': 'b',
      'title': 'Canti',
      'kind': 'epub',
      'ready': true,
      'chrome': true,
      'linked': 'a',
      'count': 90,
      'text': true,
      'tool': 'read',
    });
    await event('audio', {
      'id': 'a',
      'time': 2,
      'duration': 190,
      'paused': true,
      'rate': 1,
      'label': '12%',
    });
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Playback speed'));
    await t.pumpAndSettle();
    await t.tap(find.text('1.25×'));
    await t.pumpAndSettle();
    expect(sent.last['value'], 1.25);
    sent.clear();
    await t.tap(find.byTooltip('Play'));
    await t.pump();
    expect(sent.single['value'], 'toggle');
    expect(find.byType(LoadingIndicator), findsOneWidget);
    // When the native clock arrives quickly the loader must never eat Pause.
    await event('audio', {...s.audio.value, 'paused': false});
    await t.pump(const Duration(milliseconds: 80));
    expect(find.byType(LoadingIndicator), findsOneWidget);
    await t.tap(find.byTooltip('Pause'));
    await t.pump();
    expect(sent.map((v) => v['value']), ['toggle', 'toggle']);
    expect(find.byType(LoadingIndicator), findsNothing);
    await t.tap(find.byTooltip('Next page'));
    await t.pump();
    expect(sent.last['op'], 'turnPage');
    expect(sent.last['value'], isTrue);
    await t.tap(find.byTooltip('Appearance'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sans'));
    await t.pumpAndSettle();
    expect(sent.last['value'], 'sans');
  });
  testWidgets('mini player supports reduced motion without delaying play', (
    t,
  ) async {
    reducedMotion(t);
    await load(t);
    await event('audio', {
      'id': 'a',
      'paused': true,
      'duration': 165,
      'time': 5,
    });
    await t.pumpAndSettle();
    final mini = find.descendant(
      of: find.byType(MiniPlayer),
      matching: find.byTooltip('Play'),
    );
    await t.tap(mini);
    await t.pump();
    expect(sent.last['value'], 'toggle');
    expect(find.byType(LoadingIndicator), findsNothing);
  });
  testWidgets('activity and standalone audio player render', (t) async {
    await load(t);
    await event('reader', {
      'id': 'a',
      'kind': 'audio',
      'ready': true,
      'title': 'Recording',
    });
    await event('audio', {
      'id': 'a',
      'time': 2,
      'duration': 190,
      'paused': true,
      'rate': 1,
    });
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Play'));
    await t.pump();
    expect(sent.last['value'], 'toggle');
    expect(find.byType(LoadingIndicator), findsOneWidget);
    await event('audio', {...s.audio.value, 'starting': true});
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LoadingIndicator), findsOneWidget);
    expect(find.byTooltip('Pause'), findsOneWidget);
    await event('audio', {
      ...s.audio.value,
      'starting': false,
      'paused': false,
    });
    await t.pump();
    expect(find.byType(LoadingIndicator), findsNothing);
    await event('reader', null);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Activity'));
    await t.pumpAndSettle();
    expect(find.text('READING HISTORY'), findsOneWidget);
  });
}

class FixtureSession extends Session {
  @override
  Future<void> receive(MethodCall event) async {
    final data = jsonDecode(event.arguments);
    switch (event.method) {
      case 'library':
        library = data;
        prefs = library['settings'];
        byId = {for (final b in books) b.str('id'): b};
        ready = true;
      case 'audio':
        audio.value = data;
        return;
      case 'reader':
        reader = data ?? <String, dynamic>{};
    }
    notifyListeners();
  }

  @override
  Future<void> send(String op, {String? id, dynamic value}) => channel
      .invokeMethod('event', jsonEncode({'op': op, 'id': id, 'value': value}));
  @override
  Future<dynamic> ask(String op, {String? id, dynamic value}) async => null;
}
