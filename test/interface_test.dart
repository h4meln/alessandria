import 'dart:convert';

import 'package:alessandria/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'menu_utils.dart';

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
  Future<void> load(
    WidgetTester t, {
    bool empty = false,
    bool audioFirst = false,
  }) async {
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
        'audioFirst': audioFirst,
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

  Future<void> openFilters(WidgetTester t) async {
    final tag = find.byTooltip('Show in library');
    await t.ensureVisible(tag);
    await t.pumpAndSettle();
    await t.tap(tag);
    await t.pumpAndSettle();
    expect(find.text('Show in library'), findsOneWidget);
  }

  Future<void> closeFilters(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  }

  Finder formatButton(String name) => find.byKey(ValueKey('filter-$name'));
  bool isSelected(WidgetTester t, Finder label) => t
      .widget<Semantics>(
        find
            .ancestor(
              of: label,
              matching: find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.selected != null,
              ),
            )
            .first,
      )
      .properties
      .selected!;
  bool selected(WidgetTester t, String name) =>
      isSelected(t, formatButton(name));
  Finder tagFilter(String name) => find.byKey(ValueKey(('library-tag', name)));
  testWidgets('Books and Audio can be combined in the tag sheet and cleared', (
    t,
  ) async {
    await load(t);
    s.setPref('shelfMode', 'List');
    await t.pumpAndSettle();
    Finder button(String name) => find.byKey(ValueKey(name));
    Future<void> tap(String name) async {
      await openFilters(t);
      await t.tap(formatButton(name));
      await t.pumpAndSettle();
      await closeFilters(t);
    }

    expect(find.byType(FilterChip), findsNothing);
    expect(button('book-row-b'), findsOneWidget);
    expect(button('book-row-a'), findsNothing);
    expect(find.byIcon(Icons.sell_rounded), findsOneWidget);
    await openFilters(t);
    expect(selected(t, 'Books'), isTrue);
    expect(selected(t, 'Audio'), isFalse);
    await t.tap(formatButton('Audio'));
    await t.pumpAndSettle();
    expect(selected(t, 'Books'), isTrue);
    expect(selected(t, 'Audio'), isTrue);
    await closeFilters(t);
    for (final id in ['a', 'b']) {
      expect(button('book-row-$id'), findsOneWidget);
      expect(button('pin-row-$id-bookmarks'), findsNothing);
      expect(button('row-$id-open'), findsNothing);
      expect(button('row-$id-listen'), findsNothing);
    }
    await tap('Books');
    expect(button('book-row-b'), findsNothing);
    expect(button('book-row-a'), findsOneWidget);
    await tap('Audio');
    expect(find.byType(ContinueCard), findsOneWidget);
    expect(button('pin-library-read'), findsOneWidget);
    expect(button('pin-library-listen'), findsOneWidget);
    expect(button('pin-library-bookmarks'), findsOneWidget);
  });

  testWidgets(
    'dragging a filter moves the shelves and survives a library reload',
    (t) async {
      await load(t);
      s.setPref('shelfMode', 'Shelves');
      await t.pumpAndSettle();
      await openFilters(t);
      await t.tap(formatButton('Books'));
      await t.pumpAndSettle();
      final drag = await t.startGesture(t.getCenter(formatButton('Audio')));
      await t.pump(const Duration(milliseconds: 650));
      await drag.moveTo(t.getCenter(formatButton('Books')));
      await t.pump(const Duration(milliseconds: 180));
      await drag.up();
      await t.pumpAndSettle();
      Future<void> verifyOrder() async {
        expect(
          t.getCenter(formatButton('Audio')).dx,
          lessThan(t.getCenter(formatButton('Books')).dx),
        );
        expect(selected(t, 'Audio'), isFalse);
        await closeFilters(t);
        expect(
          t
              .widgetList<Shelves>(find.byType(Shelves, skipOffstage: false))
              .map((row) => row.books.single['id']),
          ['a', 'b'],
        );
      }

      await verifyOrder();
      final saved = jsonDecode(jsonEncode(s.library)) as Data;
      expect(saved['settings']['libraryFilterOrder'].first, 'Audio');
      await event('library', saved);
      await t.pumpAndSettle();
      await openFilters(t);
      await verifyOrder();
      s.setPref('shelfMode', 'Full 3D');
      await t.pumpAndSettle();
      expect(
        t
            .widgetList<ModelShelves>(
              find.byType(ModelShelves, skipOffstage: false),
            )
            .map((row) => row.books.single['id']),
        ['a', 'b'],
      );
      await openFilters(t);
      await t.tap(formatButton('Audio'));
      await t.pumpAndSettle();
      await closeFilters(t);
      await t.tap(find.byTooltip('Layout'));
      await t.pumpAndSettle();
      await t.tap(find.text('Shelves'));
      await t.pumpAndSettle();
      expect(s.prefs['audioShelfMode'], 'Shelves');
      expect(s.prefs['shelfMode'], 'Full 3D');
      expect(t.widget<Shelves>(find.byType(Shelves)).books.single['id'], 'a');
    },
  );
  testWidgets(
    'more filters reorder across rows without selecting the dragged filter',
    (t) async {
      await load(t);
      await openFilters(t);
      final drag = await t.startGesture(t.getCenter(formatButton('Manga')));
      await t.pump(const Duration(milliseconds: 650));
      await drag.moveTo(t.getCenter(formatButton('Books')));
      await t.pump(const Duration(milliseconds: 180));
      await drag.up();
      await t.pumpAndSettle();
      expect(s.prefs.items('libraryFilterOrder').first, 'Manga');
      expect(selected(t, 'Manga'), isFalse);
      await t.tap(formatButton('Manga'));
      await t.pumpAndSettle();
      await closeFilters(t);
      await openFilters(t);
      expect(
        t.getCenter(formatButton('Manga')).dx,
        lessThan(t.getCenter(formatButton('Books')).dx),
      );
      expect(selected(t, 'Manga'), isTrue);
      await t.tap(find.byTooltip('Clear filters'));
      await t.pumpAndSettle();
      await closeFilters(t);
      expect(find.byIcon(Icons.sell_outlined), findsOneWidget);
    },
  );
  testWidgets(
    'reader title pans only on overflow and respects reduced motion',
    (t) async {
      await load(t);
      Future<void> title(String value) async {
        await event('reader', {
          'id': 'b',
          'title': value,
          'text': true,
          'ready': true,
          'chrome': true,
          'tool': 'read',
          'count': 6,
          'page': 0,
        });
        await t.pumpAndSettle();
      }

      ScrollController controller() => t
          .widget<SingleChildScrollView>(
            find.byKey(const ValueKey('reader-title-scroll')),
          )
          .controller!;
      await title('I');
      expect(controller().position.maxScrollExtent, 0);
      await title('Reading the history of the ocean and the coast beyond it');
      expect(controller().position.maxScrollExtent, greaterThan(0));
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(milliseconds: 450));
      expect(controller().offset, greaterThan(0));
      reducedMotion(t);
      await title(
        'Reading another extraordinarily long and expansive book title',
      );
      await t.pump(const Duration(seconds: 3));
      await t.pump(const Duration(milliseconds: 450));
      expect(controller().offset, 0);
    },
  );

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
          final activeTop = t.getTopLeft(find.byKey(ValueKey('tool-$tool'))).dy;
          expect(
            top,
            other == tool ? equals(activeTop) : greaterThan(activeTop + 15),
          );
          expect(t.getSize(image).height, greaterThanOrEqualTo(48));
          expect(t.getBottomLeft(image).dy, closeTo(rim, 1));
        }
        expect(find.byType(Slider), findsNothing);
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
    await t.ensureVisible(find.text('Canti').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Canti').last);
    await t.pumpAndSettle();
    expect(find.text('Book details'), findsOneWidget);
    await t.drag(find.byType(BookInspection), const Offset(50, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit'));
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
      await t.ensureVisible(find.text('Canti').last);
      await t.pumpAndSettle();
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
  testWidgets(
    'Home has no toolbar or filters above the library and tag sits next to sort and layout',
    (t) async {
      await load(t);
      expect(find.byType(AppBar), findsNothing);
      expect(find.byKey(const ValueKey('library-brand')), findsNothing);
      expect(find.byType(FilterChip), findsNothing);
      expect(find.text('More'), findsNothing);
      expect(find.byTooltip('Search'), findsNothing);
      expect(find.byTooltip('Settings'), findsNothing);
      final tag = t.getCenter(find.byTooltip('Show in library'));
      final sort = t.getCenter(find.byTooltip('Sort'));
      final layout = t.getCenter(find.byTooltip('Layout'));
      expect(tag.dy, sort.dy);
      expect(layout.dy, sort.dy);
      expect(tag.dx, lessThan(sort.dx));
      expect(sort.dx, lessThan(layout.dx));
      await openFilters(t);
      expect(find.byType(FilterChip), findsNothing);
      expect(find.text('Filters'), findsOneWidget);
      expect(find.text('Folders'), findsNothing);
      expect(find.text('Tags'), findsNothing);
      for (final target in [
        for (final name in ['Books', 'Audio', 'Images', 'Manga'])
          formatButton(name),
        tagFilter('verse'),
      ]) {
        final group = t.widget<SegmentedButton<int>>(
          find.ancestor(
            of: target,
            matching: find.byType(SegmentedButton<int>),
          ),
        );
        expect(group.multiSelectionEnabled, isTrue);
        expect(group.emptySelectionAllowed, isTrue);
        expect(group.style!.shape!.resolve({}), isA<StadiumBorder>());
        expect(group.style!.side!.resolve({})!.width, 1);
        expect(
          find.descendant(
            of: target,
            matching: find.byIcon(Icons.check_rounded),
          ),
          isSelected(t, target) ? findsOneWidget : findsNothing,
        );
        expect(t.getSize(target).height, greaterThanOrEqualTo(48));
      }
      await t.tap(formatButton('Audio'));
      await t.pumpAndSettle();
      expect(selected(t, 'Audio'), isTrue);
      Finder button(String name) => find.widgetWithText(FilledButton, name);
      final favorites = button('Favorites'), recent = button('Recent');
      final gap = t.getTopLeft(recent).dx - t.getTopRight(favorites).dx;
      expect(gap, inInclusiveRange(2, 4));
      for (final target in [favorites, recent]) {
        final style = t.widget<FilledButton>(target).style!;
        final corners = (style.shape!.resolve({}) as RoundedRectangleBorder)
            .borderRadius
            .resolve(TextDirection.ltr);
        expect(corners.topLeft.x > corners.topRight.x, target == favorites);
        expect(isSelected(t, target), isFalse);
        await t.tap(target);
        await t.pumpAndSettle();
      }
      for (final target in [favorites, recent]) {
        expect(isSelected(t, target), isTrue);
        expect(
          t.widget<FilledButton>(target).style!.shape!.resolve({}),
          isA<StadiumBorder>(),
        );
        expect(
          find.descendant(
            of: target,
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsOneWidget,
        );
      }
      expect(selected(t, 'Books'), isTrue);
    },
  );
  testWidgets(
    'Create tag opens from the filter sheet and keeps the selected formats',
    (t) async {
      await load(t);
      await openFilters(t);
      final create = find.byTooltip('Create tag');
      await t.ensureVisible(create);
      await t.pumpAndSettle();
      await t.tap(create);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), 'Classics');
      await t.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Create tag');
      await t.ensureVisible(save);
      await t.pumpAndSettle();
      await t.tap(save);
      await t.pumpAndSettle();
      expect(find.text('Show in library'), findsOneWidget);
      expect(selected(t, 'Books'), isTrue);
      await closeFilters(t);
      organize(t.element(find.byType(LibraryScreen)), s);
      await t.pumpAndSettle();
      expect(find.text('Create tag'), findsNothing);
      expect(find.text('verse'), findsNothing);
      expect(find.text('Tags'), findsNothing);
    },
  );
  testWidgets(
    'personal tags combine with formats and survive a reader round trip',
    (t) async {
      await load(t);
      await event('library', {
        ...s.library,
        'settings': {...s.prefs, 'shelfMode': 'List'},
        'books': [
          ...s.books,
          {
            'id': 'c',
            'kind': 'epub',
            'title': 'Notes',
            'tags': ['study'],
          },
        ],
        'tags': [
          {'name': 'study', 'symbol': 'star'},
          {'name': 'later', 'symbol': 'tag'},
        ],
      });
      await t.pumpAndSettle();
      Finder tag(String name) => tagFilter(name);
      Future<void> tap(Finder item) async {
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await openFilters(t);
      expect(tag('later'), findsOneWidget);
      await tap(tag('study'));
      await closeFilters(t);
      expect(find.byType(ContinueCard), findsNothing);
      expect(find.byKey(const ValueKey('book-row-c')), findsOneWidget);
      expect(find.byKey(const ValueKey('book-row-b')), findsNothing);
      await event('reader', {
        'id': 'c',
        'title': 'Notes',
        'kind': 'epub',
        'ready': true,
        'text': true,
        'count': 4,
      });
      await t.pumpAndSettle();
      await event('reader', null);
      await t.pumpAndSettle();
      await openFilters(t);
      expect(isSelected(t, tag('study')), isTrue);
      await tap(tag('verse'));
      await closeFilters(t);
      expect(find.byKey(const ValueKey('book-row-c')), findsOneWidget);
      expect(find.byKey(const ValueKey('book-row-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('book-row-a')), findsNothing);
      await openFilters(t);
      await tap(find.byTooltip('Clear filters'));
      expect(isSelected(t, tag('study')), isFalse);
      expect(isSelected(t, tag('verse')), isFalse);
    },
  );
  testWidgets('A tag named Audio is independent of the Audio format', (
    t,
  ) async {
    await load(t);
    await event('library', {
      ...s.library,
      'tags': [
        {'name': 'Audio', 'symbol': 'tag'},
      ],
    });
    await t.pumpAndSettle();
    await openFilters(t);
    final tag = tagFilter('Audio');
    await t.tap(tag);
    await t.pumpAndSettle();
    expect(isSelected(t, tag), isTrue);
    expect(selected(t, 'Audio'), isFalse);
    await t.tap(formatButton('Audio'));
    await t.pumpAndSettle();
    await t.tap(tag);
    await t.pumpAndSettle();
    expect(isSelected(t, tag), isFalse);
    expect(selected(t, 'Audio'), isTrue);
  });
  testWidgets('Start in Audio selects only Audio at launch', (t) async {
    await load(t, audioFirst: true);
    await openFilters(t);
    expect(selected(t, 'Audio'), isTrue);
    expect(selected(t, 'Books'), isFalse);
    await closeFilters(t);
    expect(find.byKey(const ValueKey('book-row-b')), findsNothing);
  });
  testWidgets(
    'Home and the three pinned controls respect the top cutout without Browse',
    (t) async {
      t.view.padding = const FakeViewPadding(top: 48);
      addTearDown(t.view.resetPadding);
      await load(t);
      await event('library', {
        ...s.library,
        'settings': {...s.prefs, 'shelfMode': 'List'},
        'books': [
          ...s.books,
          for (int i = 0; i < 32; i++)
            {'id': 'book-$i', 'kind': 'epub', 'title': 'Book $i'},
        ],
      });
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.byType(ContinueCard)).dy, 48);
      expect(find.textContaining('Browse ·'), findsNothing);
      final header = find.byWidget(
        t.widget<PinnedHeaderSliver>(find.byType(PinnedHeaderSliver)).child!,
      );
      expect(t.getTopLeft(header).dy, greaterThan(0));
      for (int i = 0; i < 2; i++) {
        await t.dragFrom(const Offset(165, 550), const Offset(0, -450));
        await t.pumpAndSettle();
        expect(t.getTopLeft(header).dy, 48);
        for (final name in ['Show in library', 'Sort', 'Layout']) {
          expect(find.byTooltip(name).hitTestable(), findsOneWidget);
        }
      }
      await t.tap(find.byTooltip('Show in library'));
      await t.pumpAndSettle();
      expect(find.text('Show in library'), findsOneWidget);
    },
  );
  testWidgets('reading card separates reading from immediate audio resume', (
    t,
  ) async {
    await load(t);
    s.setPref('bookFont', 'monospace');
    await t.pumpAndSettle();
    final read = find.descendant(
      of: find.byType(ContinueCard),
      matching: find.text('Continue'),
    );
    final listen = find.descendant(
      of: find.byType(ContinueCard),
      matching: find.text('Listen'),
    );
    expect(read, findsOneWidget);
    expect(listen, findsOneWidget);
    await t.tap(read);
    await t.pump();
    expect(sent.last, {'op': 'open', 'id': 'b', 'value': null});
    await t.tap(listen);
    await t.pump();
    expect(sent.last['op'], 'resumeAudio');
    expect(sent.last['id'], 'a');
    await t.pump(const Duration(milliseconds: 810));
  });
  testWidgets('Continue keeps the selected edition of a linked recording', (
    t,
  ) async {
    await load(t);
    await event('library', {
      ...s.library,
      'books': [
        ...s.books,
        {'id': 'other', 'title': 'Another voice', 'kind': 'audio', 'link': 'b'},
      ],
    });
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pin-library-read')));
    await t.pumpAndSettle();
    expect(find.text('Choose an audiobook'), findsOneWidget);
    await t.tap(find.text('Another voice').last);
    await t.pumpAndSettle();
    expect(sent.last, {'op': 'open', 'id': 'other', 'value': null});
  });
  testWidgets('short and wrapping titles have equal covers and spines', (
    t,
  ) async {
    await load(t);
    await event('library', {
      ...s.library,
      'settings': {...s.prefs, 'shelfMode': 'Covers'},
      'books': [
        {'id': '1', 'title': 'A', 'kind': 'epub'},
        {'id': '2', 'title': 'A long title with a second line', 'kind': 'epub'},
      ],
    });
    await t.pumpAndSettle();
    void aligned(Finder items) {
      expect(items, findsNWidgets(2));
      final a = t.getRect(items.first), b = t.getRect(items.last);
      expect(a.height, greaterThan(100));
      expect(a.top, b.top);
      expect(a.bottom, b.bottom);
    }

    aligned(
      find.descendant(
        of: find.byType(SliverGrid),
        matching: find.byType(Cover),
      ),
    );
    s.setPref('shelfMode', 'Shelves');
    await t.pumpAndSettle();
    aligned(
      find.descendant(of: find.byType(Shelves), matching: find.byType(Ink)),
    );
  });
  testWidgets(
    'update announcement opens the actual Updates screen without installing',
    (t) async {
      await load(t);
      s.update.value = {
        'version': '0.6.20',
        'available': '0.6.21',
        'size': 4194304,
      };
      s.onPrompt!('updateAvailable', {'version': '0.6.21'});
      await t.pumpAndSettle();
      await t.tap(find.text('Later'));
      await t.pumpAndSettle();
      expect(s.updatesOpen, isFalse);
      s.onPrompt!('updateAvailable', {'version': '0.6.21'});
      await t.pumpAndSettle();
      await t.tap(find.text('View updates'));
      await t.pumpAndSettle();
      expect(s.updatesOpen, isTrue);
      expect(find.text('Download and install'), findsOneWidget);
      expect(sent.where((e) => e['op'] == 'checkUpdate'), isEmpty);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(s.updatesOpen, isFalse);
    },
  );
  testWidgets('sort and layout use Material selection controls', (t) async {
    await load(t);
    await t.tap(find.byTooltip('Sort'));
    await t.pumpAndSettle();
    expect(find.byType(RadioListTile<String>), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Layout'));
    await t.pumpAndSettle();
    expect(find.text('Library layout'), findsOneWidget);
    final flat = t.getCenter(find.text('Shelves'));
    final threeD = t.getCenter(find.text('Full 3D'));
    final covers = t.getCenter(find.text('Covers'));
    final list = t.getCenter(find.text('List'));
    expect(flat.dy, threeD.dy);
    expect(covers.dy, list.dy);
    expect(flat.dx, covers.dx);
    expect(threeD.dx, list.dx);
    expect(flat.dy, lessThan(covers.dy));
    expect(flat.dx, lessThan(threeD.dx));
    for (final label in ['Shelves', 'Covers', 'List', 'Full 3D']) {
      expect(find.widgetWithText(InkWell, label), findsOneWidget);
    }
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
      await useMainMenu(t, 'settings');
      await t.pumpAndSettle();
      await Scrollable.ensureVisible(
        t.element(find.text('Customize')),
        alignment: .5,
      );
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
      await t.ensureVisible(find.text('Canti').last);
      await t.pumpAndSettle();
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
      expect(sent.where((e) => e['op'] == 'link'), isEmpty);
      await t.tap(find.text('Confirm link'));
      await t.pumpAndSettle();
      expect(sent.last, {'op': 'link', 'id': 'a', 'value': 'b'});
    },
  );

  testWidgets(
    'the cover switch is present even before scanning and is off by default',
    (t) async {
      await load(t);
      organize(t.element(find.byType(LibraryScreen)), s);
      await t.pumpAndSettle();
      final toggle = find.widgetWithText(
        SwitchListTile,
        'Show covers as separate files',
      );
      await t.ensureVisible(toggle);
      await t.pumpAndSettle();
      expect(t.widget<SwitchListTile>(toggle).value, isFalse);
      await t.tap(toggle);
      await t.pumpAndSettle();
      expect(s.prefs['showCoverImages'], true);
      expect(t.widget<SwitchListTile>(toggle).value, isTrue);
      await t.tap(toggle);
      await t.pumpAndSettle();
      expect(s.prefs['showCoverImages'], false);
    },
  );
  testWidgets('empty library opens Android picker', (t) async {
    await load(t, empty: true);
    await t.ensureVisible(find.text('Add books'));
    await t.pumpAndSettle();
    await t.tap(find.text('Add books'));
    await t.pumpAndSettle();
    expect(sent.where((e) => e['op'] == 'files'), isEmpty);
    await t.tap(find.text('Choose files').last);
    await t.pumpAndSettle();
    expect(sent.last['op'], 'files');
  });
  testWidgets(
    'restored image filter is selected in the tag sheet and layout shows the current preview',
    (t) async {
      s.shelfPosition = {'kind': 'Images'};
      await load(t);
      await openFilters(t);
      expect(selected(t, 'Images'), isTrue);
      expect(selected(t, 'Books'), isFalse);
      await closeFilters(t);
      await t.tap(find.byTooltip('Layout'));
      await t.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(of: sheet, matching: find.byType(Card)),
        findsNWidgets(4),
      );
      expect(
        find.descendant(of: sheet, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      await t.tap(find.text('List'));
      await t.pumpAndSettle();
      expect(s.prefs['shelfMode'], 'List');
    },
  );
  testWidgets('paired book shows recording, and removal has an error color', (
    t,
  ) async {
    await load(t);
    reducedMotion(t);
    await t.pump();
    await t.ensureVisible(find.text('Canti').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Canti').last);
    await t.pumpAndSettle();
    expect(find.text('Linked audiobook'), findsOneWidget);
    expect(find.text('Recording'), findsWidgets);
    final more = find.widgetWithText(TextButton, 'More actions');
    await t.ensureVisible(more);
    await t.tap(more);
    await t.pumpAndSettle();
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
    expect(themeFor(p, false).textTheme.bodyMedium!.fontFamily, 'DM Sans');
    p['brightness'] = 'OLED';
    expect(themeFor(p, true).colorScheme.surface, Colors.black);
  });
  testWidgets('library, settings and theme stay usable at 320 dp', (t) async {
    await load(t);
    expect(find.text('Canti'), findsWidgets);
    await useMainMenu(t, 'settings');
    await t.pumpAndSettle();
    await Scrollable.ensureVisible(
      t.element(find.text('Customize')),
      alignment: .5,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Customize'));
    await t.pumpAndSettle();
    await t.tap(find.text('Themes'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Dark'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dark'));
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
        if (item.evaluate().isEmpty)
          await t.scrollUntilVisible(
            item,
            210,
            scrollable: find.byType(Scrollable).first,
          );
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      Future<void> back() async {
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
      }

      await useMainMenu(t, 'settings');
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
      await t.drag(find.byType(Scrollable).first, const Offset(0, 800));
      await t.pumpAndSettle();
      await tap(find.text('Temi'));
      expect(find.text('Sistema'), findsOneWidget);
      expect(find.text('Chiaro'), findsOneWidget);
      await tap(find.text('Scuro'));
      expect(s.prefs['brightness'], 'Dark');
      expect(
        find.descendant(
          of: find
              .ancestor(of: find.text('Scuro'), matching: find.byType(InkWell))
              .first,
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      await tap(find.byTooltip('Laguna'));
      expect(
        t
            .widget<FilledButton>(find.byKey(const ValueKey('palette-Laguna')))
            .isSelected,
        true,
      );
      await tap(find.text('Nero puro'));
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
    await t.tap(find.text('1.25'));
    await t.pumpAndSettle();
    expect(sent.last['value'], 1.25);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    sent.clear();
    final playerButton = find.descendant(
      of: find.byType(Transport),
      matching: find.byTooltip('Play'),
    );
    final button = find
        .ancestor(of: playerButton, matching: find.byType(IconButton))
        .first;
    final style = t.widget<IconButton>(button).style!;
    expect(style.shape!.resolve({}), isA<RoundedRectangleBorder>());
    expect(style.fixedSize, isNull);
    final before = t.getSize(button);
    expect(style.iconSize!.resolve({}), closeTo(before.width * .51, .01));
    expect(style.padding!.resolve({}), EdgeInsets.zero);
    await t.tap(find.byTooltip('Play'));
    await t.pump();
    expect(sent.single['value'], 'toggle');
    expect(find.byType(LoadingIndicator), findsOneWidget);
    expect(t.getSize(find.byType(LoadingIndicator)), before);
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
  testWidgets('the resume card supports reduced motion without delaying play', (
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
      of: find.byType(ContinueCard),
      matching: find.byTooltip('Play'),
    );
    final glyph = find.descendant(
      of: mini,
      matching: find.byType(AnimatedIcon),
    );
    // The full icon box must fit. A clipped animated icon paints off center.
    final box = t.getRect(glyph);
    expect(box.height, closeTo(52 * .51, .01));
    expect(box.width, closeTo(box.height, .01));
    expect(box.center.dy, closeTo(t.getCenter(mini).dy, .01));
    expect(box.center.dx, closeTo(t.getCenter(mini).dx, 1.2));
    await t.tap(mini);
    await t.pump();
    expect(sent.last['value'], 'toggle');
    expect(find.byType(LoadingIndicator), findsNothing);
  });
  testWidgets('only the transcript keeps the inline toolbar above the track', (
    t,
  ) async {
    await load(t);
    await event('reader', {
      'id': 'a',
      'kind': 'audio',
      'ready': true,
      'title': 'Recording',
    });
    await event('audio', {
      'id': 'a',
      'time': 30,
      'duration': 190,
      'paused': true,
      'rate': 1,
      'preview': 'A passage',
    });
    await t.pumpAndSettle();
    final play = find.byTooltip('Play');
    final speed = find.byKey(const ValueKey('pin-player-speed'));
    final fine = find.byKey(const ValueKey('pin-player-fine'));
    final bookmarks = find.byKey(const ValueKey('pin-player-bookmarks'));
    final track = find.descendant(
      of: find.byType(AudioScreen),
      matching: find.byType(Slider),
    );
    for (final transcript in [false, true]) {
      if (transcript) {
        await t.tap(find.byTooltip('Show transcript'));
        await t.pumpAndSettle();
      }
      if (transcript) {
        expect(t.getCenter(speed).dx, lessThan(t.getCenter(fine).dx));
        expect(t.getCenter(fine).dx, lessThan(t.getCenter(bookmarks).dx));
        expect(t.getCenter(fine).dy, lessThan(t.getCenter(track).dy));
      } else {
        for (final tool in [speed, fine, bookmarks]) {
          expect(tool, findsNothing);
        }
        expect(find.bySemanticsLabel('Listening tools'), findsNothing);
        expect(find.byTooltip('Audiobook tools'), findsOneWidget);
      }
      expect(
        t.getCenter(play).dx,
        closeTo(t.getCenter(find.byType(AudioScreen)).dx, 1),
      );
      expect(t.getCenter(track).dy, lessThan(t.getCenter(play).dy));
    }
    expect(sent.where((e) => e['op'] == 'seek'), isEmpty);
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
    await useMainMenu(t, 'activity');
    await t.pumpAndSettle();
    expect(find.text('Reading history'), findsOneWidget);
  });
  testWidgets(
    'scoped library search keeps the query after keyboard dismissal',
    (t) async {
      await load(t);
      await useMainMenu(t, 'search');
      await t.pumpAndSettle();
      expect(find.text('Recent'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      t.view.viewInsets = const FakeViewPadding(bottom: 230);
      addTearDown(t.view.resetViewInsets);
      await t.enterText(find.byType(EditableText), 'Poet');
      await t.pumpAndSettle();
      expect(find.text('1 result'), findsOneWidget);
      await t.tap(find.byTooltip('Hide keyboard'));
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(find.text('Poet'), findsOneWidget);
      await t.enterText(find.byType(EditableText), 'missing title');
      await t.pumpAndSettle();
      expect(
        find.textContaining('No results for “missing title”'),
        findsOneWidget,
      );
      await t.tap(find.byTooltip('Clear search'));
      await t.pumpAndSettle();
      expect(find.text('Recent'), findsOneWidget);
      await t.tap(find.byTooltip('Close search'));
      await t.pumpAndSettle();
      await openFilters(t);
      await t.tap(find.text('Favorites'));
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('No favorites yet'), findsOneWidget);
      await t.tap(find.text('Show all'));
      await t.pumpAndSettle();
      expect(find.byType(ContinueCard), findsOneWidget);
    },
  );

  testWidgets(
    'page entry validates before dispatch and the last page cannot advance',
    (t) async {
      await load(t);
      await event('reader', {
        'id': 'b',
        'title': 'Canti',
        'kind': 'epub',
        'page': 89,
        'count': 90,
        'text': true,
        'ready': true,
        'chrome': true,
      });
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Next page'));
      await t.pump();
      expect(sent.where((e) => e['op'] == 'turnPage'), isEmpty);
      await t.tap(find.text('90 / 90'));
      await t.pumpAndSettle();
      final go = find.text('Go to page').last;
      await t.enterText(find.byType(EditableText), '91');
      await t.tap(go);
      await t.pumpAndSettle();
      expect(find.text('Choose a whole number from 1 to 90.'), findsOneWidget);
      expect(sent.where((e) => e['op'] == 'page'), isEmpty);
      await t.enterText(find.byType(EditableText), '7');
      await t.tap(go);
      await t.pumpAndSettle();
      expect(sent.last, containsPair('op', 'page'));
      expect(sent.last, containsPair('value', 6));
    },
  );

  testWidgets('single-image tools offer only relevant fits and one bookmark', (
    t,
  ) async {
    await load(t);
    await event('reader', {
      'id': 'i',
      'title': 'Map',
      'imageOnly': true,
      'kind': 'manga',
      'ready': true,
      'chrome': true,
      'count': 1,
    });
    await t.pumpAndSettle();
    expect(find.byTooltip('Next page'), findsNothing);
    expect(find.byTooltip('Find in book'), findsNothing);
    await t.tap(find.text('Fit'));
    await t.pumpAndSettle();
    expect(find.text('Two pages'), findsNothing);
    await t.tap(find.text('Fit page'));
    await t.pumpAndSettle();
    expect(sent.last, containsPair('value', 'page'));
    await t.tap(find.byTooltip('Image tools'));
    await t.pumpAndSettle();
    await t.tap(find.text('Image bookmark'));
    await t.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    await t.tap(find.text('Bookmark image'));
    await t.pumpAndSettle();
    expect(sent.last, containsPair('op', 'bookmark'));
  });

  testWidgets('ink changes validate typed colors and apply swatches on tap', (
    t,
  ) async {
    await load(t);
    final image = {
      'id': 'i',
      'title': 'Map',
      'imageOnly': true,
      'ready': true,
      'chrome': true,
      'count': 1,
      'color': '#ffcd42',
      'tool': 'eraser',
    };
    await event('reader', image);
    await t.pumpAndSettle();
    expect(find.byTooltip('Ink color'), findsNothing);
    expect(find.byTooltip('Eraser · Ink only'), findsOneWidget);
    await event('reader', {...image, 'tool': 'pen'});
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Stroke width'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ink color'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText), 'g12');
    await t.pumpAndSettle();
    expect(find.text('Enter six hexadecimal digits.'), findsOneWidget);
    expect(sent.where((e) => e['op'] == 'ink'), isEmpty);
    await t.tap(find.byTooltip('Purple').hitTestable());
    await t.pumpAndSettle();
    expect(find.text('Apply'), findsNothing);
    expect(sent.last['value'], {'color': '#944f95'});
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Finish drawing'));
    await t.pumpAndSettle();
    expect(sent.last, containsPair('value', 'read'));
  });

  testWidgets(
    'linked dock expands, seeks by fractions and collapses without turning pages',
    (t) async {
      await load(t);
      s.prefs['readerDockFolded'] = true;
      await event('reader', {
        'id': 'b',
        'title': 'Canti',
        'text': true,
        'count': 90,
        'page': 3,
        'ready': true,
        'linked': 'a',
        'chrome': true,
      });
      await event('audio', {
        'id': 'a',
        'time': 2,
        'duration': 190,
        'paused': true,
      });
      await t.pumpAndSettle();
      expect(find.byType(Slider), findsNothing);
      await t.tap(find.byTooltip('Expand audio'));
      await t.pumpAndSettle();
      expect(find.byType(Slider), findsOneWidget);
      await t.tap(find.byTooltip('Fine seek'));
      await t.pumpAndSettle();
      await t.tap(find.text('+0.25 s'));
      await t.pumpAndSettle();
      expect(sent.last, containsPair('op', 'seek'));
      expect(sent.last, containsPair('value', 2.25));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Collapse audio'));
      await t.pumpAndSettle();
      expect(find.text('4 / 90'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
    },
  );

  testWidgets(
    'unknown duration has no seek range and the transcript is optional',
    (t) async {
      await load(t);
      await event('reader', {'id': 'a', 'kind': 'audio', 'ready': true});
      await event('audio', {
        'id': 'a',
        'time': 12,
        'duration': 0,
        'paused': true,
        'preview': 'Along the shore',
      });
      await t.pumpAndSettle();
      expect(find.text('Duration pending'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      expect(find.text('Along the shore'), findsNothing);
      await t.tap(find.byTooltip('Show transcript'));
      await t.pumpAndSettle();
      expect(find.text('Along the shore'), findsOneWidget);
      await t.tap(find.byTooltip('Show cover'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Audiobook tools'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Fine seek'));
      await t.pumpAndSettle();
      await t.tap(find.text('Fine seek'));
      await t.pumpAndSettle();
      expect(find.textContaining('Seeking is unavailable'), findsOneWidget);
      expect(find.byType(EditableText), findsNothing);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Audiobook tools'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Playback speed'));
      await t.pumpAndSettle();
      await t.tap(find.text('Playback speed'));
      await t.pumpAndSettle();
      expect(find.text('1.0×'), findsOneWidget);
      await t.tap(find.text('1.25'));
      await t.pumpAndSettle();
      expect(sent.last, containsPair('value', 1.25));
      expect(sent.where((e) => e['op'] == 'seek'), isEmpty);
    },
  );
  testWidgets('a section draft survives back until discard is confirmed', (
    t,
  ) async {
    await load(t);
    s.onPrompt!('edit', {'value': 'Original text'});
    await t.pumpAndSettle();
    expect(find.text('Edit section'), findsOneWidget);
    await t.enterText(find.byType(EditableText), 'My local draft');
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Discard draft?'), findsOneWidget);
    await t.tap(find.text('Cancel').last);
    await t.pumpAndSettle();
    expect(find.text('My local draft'), findsOneWidget);
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(sent.last, containsPair('op', 'edit'));
    expect(sent.last, containsPair('value', 'My local draft'));
  });
  testWidgets('reader search stays in place through keyboard animation', (
    t,
  ) async {
    t.view.padding = const FakeViewPadding(top: 32);
    addTearDown(t.view.resetPadding);
    await load(t);
    await event('reader', {
      'id': 'b',
      'title': 'Canti',
      'kind': 'epub',
      'page': 4,
      'count': 90,
      'text': true,
      'ready': true,
      'chrome': true,
    });
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Find in book'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    final page = find.byKey(const ValueKey('book-search'));
    final field = find.byType(SearchBar);
    final heading = find.byKey(const ValueKey('sheet-masthead'));
    expect(t.getTopLeft(heading).dy, 0);
    expect(
      t.getTopLeft(find.text('Find in book')).dy,
      greaterThanOrEqualTo(32),
    );
    final anchor = t.getTopLeft(field);
    // Measure the toolbar below the simulated display cutout.
    expect(
      anchor.dy - t.view.padding.top / t.view.devicePixelRatio,
      lessThan(180),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText), 'passage');
    addTearDown(t.view.resetViewInsets);
    for (final inset in [64.0, 180.0, 286.0, 130.0, 0.0]) {
      t.view.viewInsets = FakeViewPadding(bottom: inset);
      await t.pumpAndSettle();
      expect(t.getRect(page), const Rect.fromLTWH(0, 0, 320, 640));
      expect(t.getTopLeft(field), anchor);
      expect(find.text('passage'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('5 / 90'), findsOneWidget);
  });
  testWidgets('landscape search keeps page position with the keyboard open', (
    t,
  ) async {
    await load(t);
    t.view.physicalSize = const Size(640, 320);
    await event('reader', {
      'id': 'b',
      'title': 'Canti',
      'kind': 'epub',
      'page': 4,
      'count': 90,
      'text': true,
      'ready': true,
      'chrome': true,
    });
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Find in book'));
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 195);
    addTearDown(t.view.resetViewInsets);
    await t.enterText(find.byType(EditableText), 'passage');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Search'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Hide keyboard'));
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('No matches for “passage”'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('5 / 90'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'large type fits on a narrow phone across library, image and player',
    (t) async {
      t.binding.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.binding.platformDispatcher.clearTextScaleFactorTestValue);
      await load(t);
      expect(t.takeException(), isNull);
      await useMainMenu(t, 'settings');
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await event('reader', {
        'id': 'i',
        'title': 'An image with a long title',
        'imageOnly': true,
        'ready': true,
        'chrome': true,
        'count': 1,
      });
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await event('reader', {'id': 'a', 'kind': 'audio', 'ready': true});
      await event('audio', {
        'id': 'a',
        'time': 112,
        'duration': 190,
        'paused': true,
      });
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('a paired recording offers both entry points without relinking', (
    t,
  ) async {
    reducedMotion(t);
    await load(t);
    final recording = s.byId['a']!;
    for (final (label, operation) in [
      ('Listen', 'resumeAudio'),
      ('Read along', 'open'),
      ('Read', 'readText'),
    ]) {
      details(t.element(find.byType(LibraryScreen)), s, recording);
      await t.pumpAndSettle();
      final choice = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(label),
      );
      await Scrollable.ensureVisible(t.element(choice), alignment: .5);
      await t.pumpAndSettle();
      await t.tap(choice);
      await t.pumpAndSettle();
      expect(sent.last, {
        'op': operation,
        'id': operation == 'readText' ? 'b' : 'a',
        'value': null,
      });
      expect(recording['link'], 'b');
    }
    expect(sent.where((e) => e['op'] == 'link'), isEmpty);
  });
  testWidgets('folder removal and Android handoffs can all be cancelled', (
    t,
  ) async {
    await load(t);
    s.library['folders'] = [
      {'id': 'f', 'sourceId': 'f', 'path': 'Books/Stories'},
    ];
    final c = t.element(find.byType(LibraryScreen));
    Future<void> tap(Finder item) async {
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    Future<void> back() async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }

    organize(c, s);
    await t.pumpAndSettle();
    await tap(find.byTooltip('Remove folder'));
    expect(find.textContaining('Books/Stories'), findsWidgets);
    await tap(find.text('Cancel').last);
    await tap(find.text('Add folder'));
    expect(find.text('Choose folder'), findsOneWidget);
    await back();
    await back();
    await useMainMenu(t, 'settings');
    await t.scrollUntilVisible(
      find.text('About'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(find.text('About'));
    await tap(find.text('Privacy'));
    expect(find.text('On this device'), findsOneWidget);
    await back();
    await tap(find.text('Share'));
    expect(find.text('Share link'), findsOneWidget);
    await back();
    expect(
      sent.where((e) => ['folder', 'forget', 'share'].contains(e['op'])),
      isEmpty,
    );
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
