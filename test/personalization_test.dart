import 'dart:convert';
import 'dart:io';

import 'package:alessandria/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'menu_utils.dart';

class StyleFixture extends Session {
  final events = <String>[];
  StyleFixture([Data overrides = const {}]) {
    prefs = {
      'sort': 'recent',
      'formats': ['epub'],
      ...overrides,
    };
    library = {
      'settings': prefs,
      'books': <Data>[
        {
          'id': 'b',
          'kind': 'epub',
          'title': 'Canti',
          'author': 'Poet',
          'opened': 123,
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
      'folders': <Data>[
        {'id': 'home', 'name': 'Novels', 'path': 'Novels'},
      ],
      'tags': <Data>[],
      'sorts': [
        ['recent', 'Recent'],
      ],
      'formats': [
        ['epub', 'book', 'EPUB'],
      ],
    };
    byId = {for (final b in books) b.str('id'): b};
    ready = true;
  }
  void show(Data state) {
    reader = state;
    notifyListeners();
  }

  @override
  Future<void> receive(MethodCall event) async {}
  @override
  Future<void> send(String op, {String? id, dynamic value}) async {
    events.add(op);
    if (op == 'open' || op == 'player') {
      show({
        ...byId[id]!,
        'ready': true,
        'chrome': true,
        'text': op == 'open',
        'count': 90,
      });
    }
    if (op == 'tool') show({...reader, 'tool': value});
  }

  @override
  Future<dynamic> ask(String op, {String? id, dynamic value}) async => [];
}

Future<StyleFixture> loadStyle(WidgetTester t, [Data styles = const {}]) async {
  t.view.physicalSize = const Size(360, 780);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final s = StyleFixture({'screenStyles': styles});
  await t.pumpWidget(Alessandria(session: s, canvas: const SizedBox.expand()));
  await t.pumpAndSettle();
  return s;
}

Future<void> tapStyle(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Finder key(String name) => find.byKey(ValueKey(name));

void main() {
  testWidgets('compact shelves keep a 48 dp target around the filter labels', (
    t,
  ) async {
    final s = await loadStyle(t);
    s.prefs['compact'] = true;
    s.show({});
    await t.pumpAndSettle();
    final resume = key('compact-resume-details');
    expect(t.getSize(resume).height, greaterThanOrEqualTo(66));
    expect(find.byType(FilterChip), findsNothing);
    await tapStyle(t, find.byTooltip('Show in library'));
    for (final name in ['Books', 'Manga', 'Audio', 'Images']) {
      expect(t.getSize(key('filter-$name')).height, greaterThanOrEqualTo(48));
    }
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tapAt(t.getTopLeft(resume) + const Offset(22, 33));
    // The book inspector keeps rotating after the route has opened.
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(key('details-open'), findsOneWidget);
    expect(s.events, isEmpty);
  });

  testWidgets(
    'radius scales across cards, lighthouse, connected buttons and pressed corners',
    (t) async {
      final s = await loadStyle(t);
      for (final value in [0.0, 12.0, 30.0, 32.0, 36.0]) {
        s.setPref('radius', value);
        await t.pumpAndSettle();
        final fab = t.widget<FloatingActionButton>(key('lighthouse'));
        double corner(ShapeBorder? shape) => (shape as RoundedRectangleBorder)
            .borderRadius
            .resolve(TextDirection.ltr)
            .topLeft
            .x;
        final theme = Theme.of(t.element(key('lighthouse')));
        expect(fab.shape, isA<RoundedRectangleBorder>());
        expect(corner(fab.shape), closeTo(value.clamp(0, 32) * 18 / 32, .01));
        expect(corner(theme.cardTheme.shape), value);
        final buttons = theme.filledButtonTheme.style!.shape!;
        expect(corner(buttons.resolve({})), closeTo(value * .5, .01));
        expect(
          corner(buttons.resolve({WidgetState.pressed})),
          closeTo(value * .3, .01),
        );
        expect(corner(theme.chipTheme.shape), closeTo(value * 14 / 30, .01));
      }
    },
  );
  testWidgets('cover choices apply directly from Add', (t) async {
    final s = await loadStyle(t);
    await useMainMenu(t, 'add');
    expect(find.text('Source folders'), findsOneWidget);
    expect(find.text('Book covers'), findsOneWidget);
    expect(find.text('Add files'), findsNothing);
    for (final (name, mode) in [
      ('Book file', 'book'),
      ('Illustrated', 'illustrated'),
      ('Folder', 'folder'),
    ]) {
      await tapStyle(t, find.text(name));
      expect(s.prefs['jacketSource'], mode);
    }
    expect(
      s.events.where(
        (v) => ['remove', 'seek', 'open', 'forget', 'changeCover'].contains(v),
      ),
      isEmpty,
    );
  });
  testWidgets('one resume card opens the player without transport buttons', (
    t,
  ) async {
    final s = await loadStyle(t);
    expect(find.byType(ContinueCard), findsOneWidget);
    s.audio.value = {'id': 'a', 'time': 2, 'duration': 170, 'paused': true};
    await t.pumpAndSettle();
    expect(find.byType(ContinueCard), findsOneWidget);
    expect(key('expand-recording'), findsOneWidget);
    expect(find.byTooltip('Play'), findsNothing);
    expect(find.byTooltip('Stop playback'), findsNothing);
    expect(find.byIcon(Icons.headphones_rounded), findsWidgets);
    expect(s.events, isNot(contains('media')));
    s.audio.value = {};
    await t.pumpAndSettle();
    expect(find.byType(ContinueCard), findsOneWidget);
  });
  testWidgets(
    'book commands respond to a press and cancel without opening the title',
    (t) async {
      final s = await loadStyle(t);
      final b = s.byId['b']!;
      details(t.element(find.byType(LibraryScreen)), s, b);
      await t.pump();
      await t.pump(const Duration(milliseconds: 620));
      final left = key('pin-details-bookmarks'),
          main = key('details-open'),
          right = key('details-listen');
      final original = t.getRect(main);
      expect(t.getRect(left).right, lessThan(original.left));
      expect(t.getRect(right).left, greaterThan(original.right));
      final press = await t.startGesture(original.center);
      await t.pump(const Duration(milliseconds: 110));
      await t.pump(const Duration(milliseconds: 120));
      expect(t.getSize(main).width, greaterThan(original.width));
      await press.cancel();
      await t.pump();
      await t.pump(const Duration(milliseconds: 450));
      expect(t.getRect(main), original);
      expect(s.events, isEmpty);
      await t.tap(right);
      await t.pumpAndSettle();
      expect(s.events.last, 'resumeAudio');
      s.byId['a']!.remove('link');
      details(t.element(find.byType(LibraryScreen)), s, b);
      await t.pump();
      await t.pump(const Duration(milliseconds: 620));
      expect(right, findsNothing);
      await t.tap(main);
      await t.pumpAndSettle();
      expect(s.events.last, 'open');
      expect(s.reader['id'], 'b');
    },
  );

  testWidgets('rotating with fine seek open keeps its time and controls', (
    t,
  ) async {
    final s = await loadStyle(t, {
      'player': {
        'pins': ['speed', 'fine'],
      },
    });
    s.audio.value = {
      'id': 'a',
      'time': 30.0,
      'duration': 190.0,
      'paused': true,
      'rate': 1.0,
    };
    s.show({...s.byId['a']!, 'ready': true});
    await t.pumpAndSettle();
    await tapStyle(t, find.byTooltip('Audiobook tools'));
    await tapStyle(t, find.text('Fine seek'));
    await t.enterText(find.byType(EditableText), '01:05');
    for (final size in [const Size(780, 360), const Size(360, 780)]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('01:05'), findsOneWidget);
    }
    await tapStyle(t, find.text('Go'));
    expect(s.events, ['seek']);
  });

  testWidgets(
    'the lighthouse skips the current destination and Back dismisses without navigating',
    (t) async {
      final s = await loadStyle(t);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      await tapStyle(t, key('lighthouse'));
      for (final n in ['Search', 'Add', 'Settings', 'Activity']) {
        expect(find.text(n), findsOneWidget);
      }
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Activity'), findsNothing);
      expect(s.events, isEmpty);
      await useMainMenu(t, 'add');
      expect(find.text('Add to library'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await useMainMenu(t, 'settings');
      await useMainMenu(t, 'library');
      expect(find.byType(ContinueCard), findsOneWidget);
      await useMainMenu(t, 'activity');
      expect(find.text('Activity'), findsOneWidget);
      await tapStyle(t, key('lighthouse'));
      expect(key('menu-activity'), findsNothing);
      await tapStyle(t, key('menu-search'));
      await tapStyle(t, key('lighthouse'));
      expect(key('menu-search'), findsNothing);
      await tapStyle(t, key('menu-library'));
      expect(s.events, isEmpty);
    },
  );

  testWidgets('Close follows the search FAB when the keyboard collapses', (
    t,
  ) async {
    await loadStyle(t);
    await useMainMenu(t, 'search');
    t.view.viewInsets = const FakeViewPadding(bottom: 246);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    await tapStyle(t, key('lighthouse'));
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(key('menu-search'), findsNothing);
    expect(
      t.getCenter(find.byTooltip('Close')),
      t.getCenter(key('lighthouse')),
    );
  });
  testWidgets(
    'the sheet illustration covers the full width and starts at the top',
    (t) async {
      final s = await loadStyle(t);
      for (final dark in [false, true]) {
        s.prefs['brightness'] = dark ? 'Dark' : 'Light';
        s.show({});
        await t.pumpAndSettle();
        await tapStyle(t, find.byTooltip('Layout'));
        final sheet = t.getRect(find.byType(BottomSheet));
        final art = t.getRect(key('sheet-masthead'));
        expect(art.topLeft, sheet.topLeft);
        expect(art.right, sheet.right);
        expect(
          art.bottom,
          lessThanOrEqualTo(t.getTopLeft(find.text('Shelves')).dy),
        );
        expect(t.getRect(key('sheet-artwork')), sheet);
        expect(
          t.widget<Material>(key('sheet-masthead')).color,
          Colors.transparent,
        );
        expect(
          find.descendant(
            of: key('sheet-artwork'),
            matching: find.byType(ImageFiltered),
          ),
          findsOneWidget,
        );
        expect(
          find.ancestor(
            of: find.text('Shelves'),
            matching: find.byType(ImageFiltered),
          ),
          findsNothing,
        );
        await t.drag(key('sheet-masthead'), const Offset(0, 400));
        await t.pumpAndSettle();
        expect(key('sheet-masthead'), findsNothing);
      }
      expect(s.events, isEmpty);
    },
  );

  testWidgets(
    'plain paper, extra-large labels and a keyboard keep entered tag text',
    (t) async {
      t.binding.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(t.binding.platformDispatcher.clearTextScaleFactorTestValue);
      final s = await loadStyle(t, {
        'library': {'paper': true},
      });
      t.view.physicalSize = const Size(320, 680);
      await t.pumpAndSettle();
      await tapStyle(t, find.byTooltip('Layout'));
      expect(
        t.widget<Material>(key('sheet-masthead')).color,
        Colors.transparent,
      );
      expect(key('sheet-artwork'), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      editTag(t.element(find.byType(Scaffold).first), s, '');
      await t.pumpAndSettle();
      await t.enterText(find.byType(EditableText), 'Astronomia');
      t.view.viewInsets = const FakeViewPadding(bottom: 390);
      await t.pumpAndSettle();
      expect(
        t.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Astronomia',
      );
      expect(find.widgetWithText(Chip, 'Astronomia'), findsOneWidget);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(s.events, isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'changing the card slider and a complete hex code needs no save button',
    (t) async {
      final s = await loadStyle(t);
      await useMainMenu(t, 'settings');
      for (final n in ['Customize', 'Card corners']) {
        await tapStyle(t, find.text(n));
      }
      await t.tapAt(t.getCenter(find.byType(Slider)));
      await t.pumpAndSettle();
      expect(s.prefs['radius'], 18);
      double top() => t
          .widget<Material>(key('corner-surface'))
          .borderRadius!
          .resolve(TextDirection.ltr)
          .topLeft
          .x;
      expect(top(), 18);
      await tapStyle(t, find.text('Restore default'));
      expect(s.prefs['radius'], 30);
      expect(top(), 30);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tapStyle(t, find.text('Themes'));
      await tapStyle(t, find.byTooltip('Custom color'));
      await t.enterText(find.byType(EditableText), 'zz3');
      await t.pumpAndSettle();
      expect(s.prefs['custom'], isNull);
      await t.enterText(find.byType(EditableText), '#346F98');
      await t.pumpAndSettle();
      expect(s.prefs['palette'], 'Custom color');
      expect(s.prefs['custom'], 0xff346f98);
      expect(find.text('Apply'), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(s.prefs['custom'], 0xff346f98);
    },
  );

  testWidgets(
    'player always uses the large cover and can still switch remaining time',
    (t) async {
      final s = await loadStyle(t, {
        'player': {'layout': 1},
      });
      t.view.physicalSize = const Size(412, 980);
      s.audio.value = {
        'id': 'a',
        'time': 30.0,
        'duration': 120.0,
        'paused': true,
        'rate': 1.5,
      };
      s.show({...s.byId['a']!, 'ready': true});
      await t.pumpAndSettle();
      expect(find.text('−01:00 · 1.5×'), findsOneWidget);
      await tapStyle(t, find.byTooltip('Total duration'));
      expect(find.text('02:00'), findsOneWidget);
      await tapStyle(t, find.byTooltip('Time remaining'));
      expect(find.text('−01:00 · 1.5×'), findsOneWidget);
      final cover = find.byType(Cover);
      expect(t.getSize(cover).height, 402);
      await t.tapAt(t.getCenter(cover));
      await t.pumpAndSettle();
      expect(t.getSize(cover).height, 402);
      expect(s.prefs['screenStyles']['player']['layout'], 1);
      expect(find.byTooltip('Switch player layout'), findsNothing);
      expect(find.text('Listening tools'), findsNothing);
      t.view.physicalSize = const Size(780, 360);
      await t.pumpAndSettle();
      expect(
        t.getCenter(find.byType(Cover)).dx,
        lessThan(t.getCenter(find.byType(Slider)).dx),
      );
      await tapStyle(t, find.byTooltip('Audiobook tools'));
      await tapStyle(t, find.text('Skip and resume'));
      expect(find.text('Skip and resume'), findsOneWidget);
      expect(s.events.where((v) => v != 'settings'), isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'a linked player restores the transcript and preserves the theme across routes',
    (t) async {
      final s = await loadStyle(t, {
        'library': {'accent': 'Rust'},
        'player': {
          'accent': 'Sage',
          'pins': ['transcript'],
        },
      });
      s.prefs['palette'] = 'Indaco';
      s.prefs['readerJumps'] = {
        'steps': [5, 15],
      };
      s.playerRecording = 'a';
      s.audio.value = {
        'id': 'a',
        'time': 30,
        'duration': 140,
        'paused': true,
        'preview': 'Spoken passage',
      };
      s.show({});
      await t.pumpAndSettle();
      final mini = key('expand-recording');
      Color primary(Finder f) => Theme.of(t.element(f)).colorScheme.primary;
      final expected = themeFor(s.prefs, false).colorScheme.primary;
      expect(primary(mini), expected);
      await tapStyle(t, mini);
      expect(s.events.last, 'player');
      expect(primary(key('audio-forward')), expected);
      expect(find.byTooltip('Show transcript'), findsNothing);
      await tapStyle(t, key('audio-back'));
      expect(s.events.last, 'seek');
      await tapStyle(t, find.byTooltip('Audiobook tools'));
      expect(
        t.getCenter(find.text('Transcript')).dy,
        lessThan(t.getCenter(find.text('Playback speed')).dy),
      );
      await tapStyle(t, find.text('Transcript'));
      expect(find.text('Spoken passage'), findsOneWidget);
      s.show({});
      await t.pumpAndSettle();
      await tapStyle(t, mini);
      expect(find.text('Spoken passage'), findsOneWidget);
      await tapStyle(t, key('pin-player-transcript'));
      expect(find.text('Spoken passage'), findsNothing);
      s.playerRecording = null;
      s.show({});
      await t.pumpAndSettle();
      await tapStyle(t, mini);
      expect(s.events.last, 'open');
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'legacy accent IDs do not override a change of app palette or density',
    (t) async {
      final s = await loadStyle(t, {
        'library': {
          'accent': 'Indigo',
          'pins': ['read', 'bookmarks'],
        },
      });
      for (final name in [...palettes.keys, 'Custom color']) {
        s.setPref('palette', name);
        await t.pumpAndSettle();
        final ctx = t.element(key('pin-library-read'));
        expect(
          Theme.of(ctx).colorScheme.primary,
          themeFor(s.prefs, false).colorScheme.primary,
          reason: name,
        );
        expect(
          t.getSize(key('pin-library-read')).height,
          greaterThanOrEqualTo(48),
        );
      }
      expect(s.prefs['screenStyles']['library']['accent'], 'Indigo');
    },
  );
  testWidgets(
    'large text and dark high contrast keep personalized controls usable at 320 dp',
    (t) async {
      t.binding.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.binding.platformDispatcher.clearTextScaleFactorTestValue);
      final s = await loadStyle(t, {
        'library': {
          'compact': true,
          'accent': 'Indigo',
          'pins': ['read', 'bookmarks'],
        },
        'settings': {
          'paper': true,
          'accent': 'Rust',
          'pins': ['language', 'themes'],
        },
        'reader': {'layout': 2, 'accent': 'Indigo'},
      });
      t.view.physicalSize = const Size(320, 640);
      s.prefs.addAll({
        'brightness': 'OLED',
        'contrast': 'High',
        'readerJumps': {
          'steps': [15, 'phrase'],
        },
      });
      s.show({});
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final theme = Theme.of(t.element(key('pin-library-read')));
      expect(theme.scaffoldBackgroundColor, Colors.black);
      expect(
        theme.colorScheme.primary,
        themeFor(s.prefs, true).colorScheme.primary,
      );
      await useMainMenu(t, 'settings');
      await tapStyle(t, find.text('Customize'));
      await tapStyle(t, find.text('Personalize screens'));
      await tapStyle(t, key('choose-read'));
      await tapStyle(t, key('choose-listen'));
      await tapStyle(t, find.text('Plain paper'));
      expect(s.prefs['screenStyles']['library']['paper'], true);
      expect(t.takeException(), isNull);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      s.audio.value = {'id': 'a', 'time': 30, 'duration': 100, 'paused': true};
      s.show({
        ...s.byId['b']!,
        'ready': true,
        'chrome': true,
        'text': true,
        'linked': 'a',
        'count': 90,
      });
      await t.pumpAndSettle();
      await tapStyle(t, find.byTooltip('Forward by 15 s'));
      expect(s.events.last, 'seek');
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'unknown saved shortcuts and unsupported content have safe fallbacks',
    (t) async {
      final s = await loadStyle(t, {
        'library': {
          'pins': ['missing'],
          'accent': 'gone',
          'layout': 'other',
          'compact': 'no',
        },
        'details': {
          'pins': ['find', 'highlights'],
        },
      });
      expect(key('pin-library-read'), findsOneWidget);
      expect(key('pin-library-listen'), findsOneWidget);
      s.byId['b']!['kind'] = 'pdf';
      details(t.element(key('pin-library-read')), s, s.byId['b']!);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(key('pin-details-bookmarks'), findsOneWidget);
      expect(key('pin-details-find'), findsNothing);
      expect(s.events, isEmpty);
    },
  );
  testWidgets(
    'compare layouts saves on selection and keeps the choice on dismissal',
    (t) async {
      final s = await loadStyle(t);
      await useMainMenu(t, 'settings');
      for (final n in ['Customize', 'Personalize screens']) {
        await tapStyle(t, find.text(n));
      }
      await tapStyle(t, key('compare-layouts'));
      await tapStyle(t, find.text('Compact resume').last);
      expect(s.prefs['screenStyles']['library']['compact'], true);
      expect(find.text('Use this layout'), findsNothing);
      await tapStyle(t, find.text('Back to choices'));
      expect(s.prefs['screenStyles']['library']['compact'], true);
      expect(s.events, ['settings']);
    },
  );
  testWidgets('customize, limit, swap and reset only one screen', (t) async {
    final s = await loadStyle(t, {
      'player': {'accent': 'Sage'},
    });
    Future<void> tap(String title) => tapStyle(t, find.text(title));
    await useMainMenu(t, 'settings');
    await tap('Customize');
    await tap('Personalize screens');
    expect(t.widget<FilterChip>(key('choose-bookmarks')).onSelected, isNull);
    await tapStyle(t, key('choose-listen'));
    await tapStyle(t, key('choose-read'));
    expect(find.text('Select another shortcut first.'), findsOneWidget);
    await tapStyle(t, key('choose-bookmarks'));
    await tap('Compact');
    expect(key('screen-theme'), findsOneWidget);
    expect(find.text('Rust'), findsNothing);
    await tap('Plain paper');
    final data = jsonDecode(jsonEncode(s.prefs['screenStyles']));
    expect(data['library'], {
      'pins': ['read', 'bookmarks'],
      'compact': true,
      'paper': true,
    });
    expect(s.prefs.containsKey('compact'), isFalse);
    await tap('Reset this screen');
    expect(s.prefs['screenStyles'], {
      'player': {'accent': 'Sage'},
    });
    await tap('Compact resume');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await useMainMenu(t, 'library');
    expect(key('pin-library-read'), findsOneWidget);
    expect(find.text('Listen'), findsNothing);
    expect(find.byTooltip('Listen'), findsOneWidget);
  });
  testWidgets(
    'all eleven screen groups are selectable and keep separate settings',
    (t) async {
      final s = await loadStyle(t);
      await useMainMenu(t, 'settings');
      for (final name in ['Customize', 'Personalize screens']) {
        await tapStyle(t, find.text(name));
      }
      for (final pair in const [
        ('Library', 'read'),
        ('Browse', 'series'),
        ('Add to library', 'folder'),
        ('Details', 'notes'),
        ('EPUB reader', 'draw'),
        ('Image reader', 'fit'),
        ('Drawing', 'eraser'),
        ('Audiobook', 'fine'),
        ('Settings', 'language'),
        ('Data and storage', 'device'),
        ('About', 'privacy'),
      ]) {
        await tapStyle(t, key('personalize-screen'));
        await tapStyle(t, find.text(pair.$1).last);
        expect(key('choose-${pair.$2}'), findsOneWidget);
        expect(key('screen-theme'), findsOneWidget);
        await tapStyle(t, find.text('Plain paper'));
      }
      expect((s.prefs['screenStyles'] as Data).length, 11);
    },
  );
  testWidgets(
    'resume and title shortcuts open the requested book and do not seek',
    (t) async {
      final s = await loadStyle(t, {
        'library': {
          'pins': ['details', 'bookmarks'],
          'compact': true,
        },
        'details': {
          'pins': ['find', 'notes'],
          'paper': true,
        },
      });
      await t.tap(key('pin-library-details'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(key('pin-details-find'));
      await t.pumpAndSettle();
      expect(find.byType(EditableText), findsOneWidget);
      expect(s.reader['id'], 'b');
      expect(s.events, ['open']);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      s.show({});
      await t.pumpAndSettle();
      await tapStyle(t, key('pin-library-bookmarks'));
      expect(find.text('Go to page'), findsWidgets);
      expect(s.events, ['open', 'open']);
    },
  );
  testWidgets(
    'four drawing layouts switch live, mirror, fold and select each tool',
    (t) async {
      final s = await loadStyle(t);
      s.show({
        ...s.byId['b']!,
        'ready': true,
        'chrome': true,
        'text': true,
        'tool': 'pencil',
        'page': 4,
      });
      await t.pumpAndSettle();
      expect(key('ink-case'), findsOneWidget);
      for (final layout in [
        'Margin rail',
        'Split controls',
        'Thumb fan',
        'Pencil case',
      ]) {
        await tapStyle(t, find.byTooltip('Drawing tools'));
        expect(find.text('Floating dock'), findsNothing);
        await tapStyle(t, find.text(layout));
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        if (layout == 'Margin rail') {
          expect(t.getCenter(key('tool-pencil')).dx, greaterThan(250));
          await tapStyle(t, find.byTooltip('Switch sides'));
          expect(t.getCenter(key('tool-pencil')).dx, lessThan(90));
        }
        if (layout == 'Split controls')
          expect(find.byType(Slider), findsOneWidget);
        if (layout == 'Thumb fan') {
          await tapStyle(t, find.byTooltip('Fold tools'));
          expect(key('tool-pencil').hitTestable(), findsNothing);
          await tapStyle(t, find.byTooltip('Show drawing tools'));
        }
        for (final name in ['pen', 'marker', 'eraser', 'pencil']) {
          await t.tap(key('tool-$name'));
          await t.pumpAndSettle();
          expect(s.reader['tool'], name, reason: layout);
          expect(s.reader['page'], 4);
          expect(t.takeException(), isNull);
        }
      }
      await tapStyle(t, find.byTooltip('Finish drawing'));
      expect(s.reader['tool'], 'read');
    },
  );
  testWidgets('read along, reader pins, margin rail and unpinned tools', (
    t,
  ) async {
    final s = await loadStyle(t, {
      'reader': {
        'pins': ['bookmarks', 'highlights'],
        'layout': 2,
        'accent': 'Rust',
        'paper': true,
      },
      'drawing': {
        'layout': 1,
        'compact': true,
        'pins': ['eraser', 'pencil'],
      },
    });
    s.prefs['readerJumps'] = {
      'steps': [15, 'page'],
    };
    s.audio.value = {'id': 'a', 'time': 30, 'duration': 100, 'paused': true};
    s.show({
      ...s.byId['b']!,
      'ready': true,
      'chrome': true,
      'text': true,
      'linked': 'a',
      'count': 90,
    });
    await t.pumpAndSettle();
    expect(find.textContaining('Read along'), findsOneWidget);
    expect(find.byTooltip('Highlighted phrases'), findsOneWidget);
    expect(find.byTooltip('Drawing tools'), findsNothing);
    await tapStyle(t, find.byTooltip('Expand audio'));
    expect(find.byTooltip('Playback speed'), findsOneWidget);
    await tapStyle(t, find.byTooltip('Reading tools'));
    expect(find.text('Find in book'), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
    expect(find.text('Reading and comics'), findsOneWidget);
    expect(find.text('Open last book at launch'), findsOneWidget);
    expect(find.text('Draw with stylus only'), findsOneWidget);
    await tapStyle(t, find.text('Annotate'));
    expect(t.getTopLeft(key('tool-eraser')).dx, greaterThan(250));
    expect(
      t.getTopLeft(key('tool-eraser')).dy,
      lessThan(t.getTopLeft(key('tool-pen')).dy),
    );
    expect(ReaderJumps(s.prefs).precision, isTrue);
    expect(s.events, ['tool']);
  });
  testWidgets(
    'image fit, full screen and alternative player pins keep their actions',
    (t) async {
      final s = await loadStyle(t, {
        'images': {
          'pins': ['fit', 'full'],
          'compact': true,
        },
        'player': {
          'pins': ['fine', 'transcript'],
          'layout': 1,
          'accent': 'Indigo',
        },
      });
      s.show({
        'id': 'i',
        'imageOnly': true,
        'kind': 'manga',
        'ready': true,
        'chrome': true,
        'count': 1,
      });
      await t.pumpAndSettle();
      await tapStyle(t, key('pin-images-fit'));
      expect(find.text('Fit page'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tapStyle(t, key('pin-images-full'));
      expect(s.events, ['chrome']);
      s.audio.value = {
        'id': 'a',
        'time': 10,
        'duration': 120,
        'preview': 'Spoken passage',
        'paused': true,
      };
      s.show({...s.byId['a']!, 'ready': true});
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel('Listening tools'), findsNothing);
      await tapStyle(t, find.byTooltip('Audiobook tools'));
      expect(
        t.getCenter(find.text('Transcript')).dy,
        lessThan(t.getCenter(find.text('Playback speed')).dy),
      );
      await tapStyle(t, find.text('Transcript'));
      expect(find.text('Spoken passage'), findsOneWidget);
      await tapStyle(t, key('pin-player-fine'));
      expect(find.byType(EditableText), findsOneWidget);
      expect(s.events, ['chrome']);
    },
  );
  testWidgets(
    'the four Browse by cards use the active palette and open directly from the tag sheet',
    (t) async {
      final s = await loadStyle(t);
      for (final (palette, brightness) in [
        ('Lavanda', 'Light'),
        ('Indaco', 'OLED'),
      ]) {
        s.setPref('palette', palette);
        s.setPref('brightness', brightness);
        await t.pumpAndSettle();
        final scheme = Theme.of(t.element(find.byTooltip('Show in library')))
            .colorScheme;
        await tapStyle(t, find.byTooltip('Show in library'));
        expect(find.text('Browse by'), findsOneWidget);
        expect(t.widget<Text>(find.text('Browse by')).style?.fontSize, 26);
        expect(find.text('Browse by folder or tag'), findsNothing);
        for (final (label, background, foreground) in [
          ('Series', scheme.primaryContainer, scheme.onPrimaryContainer),
          ('Publishers', scheme.tertiaryContainer, scheme.onTertiaryContainer),
          (
            'Publication years',
            scheme.tertiaryContainer,
            scheme.onTertiaryContainer,
          ),
          ('Authors', scheme.secondaryContainer, scheme.onSecondaryContainer),
        ]) {
          final card = find.descendant(
            of: key(label),
            matching: find.byType(Card),
          );
          expect(t.widget<Card>(card).color, background);
          final counter = t.widget<Material>(
            find.byKey(ValueKey(('browse-count', label))),
          );
          expect(counter.shape, isA<StadiumBorder>());
          final landscape = find.descendant(
            of: card,
            matching: key('browse-landscape'),
          );
          expect(t.getSize(landscape), t.getSize(card));
          final title = find.descendant(of: card, matching: find.text(label));
          expect(t.widget<Text>(title).style?.color, foreground);
          expect(
            t.widget<Text>(title).style?.fontSize,
            greaterThanOrEqualTo(21),
          );
        }
        expect(
          t.getTopLeft(key('Series')).dy,
          t.getTopLeft(key('Publishers')).dy,
        );
        expect(
          t.getTopLeft(key('Series')).dx,
          t.getTopLeft(key('Publication years')).dx,
        );
        if (brightness == 'Light') {
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
        }
      }
      expect(key('Tags'), findsNothing);
      await tapStyle(t, key('Authors'));
      await tapStyle(t, find.text('Poet').last);
      expect(find.byType(BottomSheet), findsNothing);
      await tapStyle(t, find.byTooltip('Show in library'));
      expect(find.widgetWithText(InputChip, 'Poet'), findsOneWidget);
    },
  );
  testWidgets(
    'browse, organize, settings, formats and about tools navigate without importing',
    (t) async {
      final s = await loadStyle(t, {
        'browse': {
          'pins': ['folders', 'series'],
        },
        'organize': {
          'pins': ['tag', 'files'],
        },
        'settings': {
          'pins': ['storage', 'language'],
          'accent': 'Sage',
        },
        'storage': {
          'pins': ['formats'],
        },
        'about': {
          'pins': ['privacy', 'licenses'],
        },
      });
      Future<void> back() async {
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
      }

      await tapStyle(t, find.byTooltip('Show in library'));
      expect(find.text('Browse by'), findsOneWidget);
      expect(key('pin-browse-folders'), findsNothing);
      expect(find.text('Folders'), findsNothing);
      expect(key('pin-browse-series'), findsOneWidget);
      expect(find.text('Manage library'), findsNothing);
      await back();
      await useMainMenu(t, 'add');
      expect(find.text('Create tag'), findsNothing);
      expect(key('pin-organize-files'), findsNothing);
      expect(find.text('Choose files'), findsOneWidget);
      expect(find.text('Source folders'), findsOneWidget);
      await back();
      await useMainMenu(t, 'settings');
      await tapStyle(t, key('pin-settings-storage'));
      await tapStyle(t, key('pin-storage-formats'));
      expect(find.text('EPUB'), findsOneWidget);
      await back();
      await back();
      await t.scrollUntilVisible(
        find.text('About'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tapStyle(t, find.text('About'));
      await tapStyle(t, key('pin-about-privacy'));
      expect(find.text('On this device'), findsOneWidget);
      expect(s.events, isEmpty);
    },
  );
  test('screen preferences survive reopening the native store without changing positions', () async {
    final dir = await Directory.systemTemp.createTemp('alessandria-style-');
    final s = NativeSession()..store = Store(dir.path);
    addTearDown(() async {
      s.dispose();
      await s.store.queue;
      await dir.delete(recursive: true);
    });
    await s.store.load();
    s.prefs = s.store.index['prefs'];
    s.store.index.items('books').add(<String, dynamic>{
      'id': 'b',
      'kind': 'epub',
      'title': 'Example',
      'page': 6,
      'pageOffset': 120,
      'opened': 3,
    });
    final styles = {
      'settings': {
        'accent': 'Indigo',
        'pins': ['themes', 'font'],
        'paper': true,
      },
    };
    s.setPref('screenStyles', styles);
    s.setPref('libraryFilterOrder', ['Audio', 'Books']);
    await s.store.queue;
    final copy = Store(dir.path);
    await copy.load();
    expect(copy.index['prefs']['screenStyles'], styles);
    expect(copy.index['prefs']['libraryFilterOrder'], ['Audio', 'Books']);
    expect(copy.index.rows('books').single['pageOffset'], 120);
  });
}
