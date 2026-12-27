import 'dart:typed_data';

import 'package:alessandria/documents.dart' show Section, chapter;
import 'package:html/parser.dart' as html;
import 'package:alessandria/main.dart';
import 'package:alessandria/narration.dart' show Narration, wordExpression;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Store extends Store {
  _Store() : super('') {
    index = {'books': [], 'folders': [], 'tags': []};
  }
  @override
  Future<void> save() async {}
}

class _Reader extends NativeSession {
  final commands = <Data>[];
  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    if (op == 'media') commands.add(args);
    return null;
  }
}

const passage =
    'Il vento soffia. Le dune cantano! La notte arriva. Tutto tace.';
_Reader fixture() {
  final tokens = wordExpression.allMatches(passage).toList();
  final n = tokens.length;
  final track = Narration(
    Int32List.fromList([0]),
    Int32List.fromList(tokens.map((m) => m.start).toList()),
    Int32List.fromList(tokens.map((m) => m.end).toList()),
    Int32List.fromList(List.generate(n, (i) => 1000 * i)),
    Uint8List.fromList(List.filled(n, 3)),
  );
  final reader = _Reader()
    ..store = _Store()
    ..sound = {'id': 'audio', 'duration': 120, 'time': 4}
    ..current = {'id': 'book', 'page': 0}
    ..doc = (ReaderDocument('', [Section(passage)], true)
      ..pages = [
        Leaf(0, 0, tokens[3].start),
        Leaf(0, tokens[3].start, tokens[6].start),
        Leaf(0, tokens[6].start, passage.length),
      ])
    ..reader = {
      'id': 'book',
      'kind': 'epub',
      'title': 'Example',
      'linked': 'audio',
      'text': true,
      'ready': true,
      'page': 1,
      'count': 3,
      'tool': 'read',
      'chrome': true,
    }
    ..state = {'marks': <String, dynamic>{}, 'ink': <String, dynamic>{}}
    ..sample = 4000
    ..timing = track;
  reader.audioInfo({'paused': true});
  addTearDown(reader.dispose);
  return reader;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final rapid in [true, false]) {
    testWidgets('closing the reader while dismissing bookmarks, rapid=$rapid', (
      t,
    ) async {
      final s = fixture();
      final key = GlobalKey();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(key: key, body: const Text('Book')),
        ),
      );
      pages(key.currentContext!, s);
      await t.pumpAndSettle();
      expect(find.text('Go to page'), findsWidgets);
      Navigator.pop(key.currentContext!);
      if (!rapid) await t.pumpAndSettle();
      s.close();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
    'a real chapter opening gets Dune artwork and the next leaf stays clear',
    (t) async {
      final s = fixture();
      final section = chapter(
        html.parse('<h1>La rotta</h1><p>Il vento.</p><p>Ancora.</p>'),
        '',
        (_) => null,
        (_) => null,
      ).first;
      final doc = ReaderDocument('', [section], true);
      final split = section.text.indexOf('Ancora');
      t.view.physicalSize = const Size(360, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      addTearDown(doc.dispose);
      for (final leaf in [
        Leaf(0, 0, split),
        Leaf(0, split, section.text.length),
      ]) {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LeafView(
                s,
                doc,
                leaf,
                const TextStyle(fontSize: 16),
                const Size(360, 780),
                key: ValueKey(leaf.start),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reader-illustration')),
          leaf.start == 0 ? findsOneWidget : findsNothing,
        );
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'pausing transcript follow keeps the visible line and resuming recenters it',
    (t) async {
      final s = fixture();
      s.reader = {'id': 'audio', 'kind': 'audio', 'ready': true};
      s.sound!['time'] = 6.1;
      s.soundState = {
        'continuousTranscript': <Data>[
          for (int i = 0; i < 12; i++)
            {'start': i.toDouble(), 'end': i + 1.0, 'text': 'Line $i'},
        ],
      };
      s.audioInfo({'paused': true});
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(height: 360, child: Transcript(s, s.audio.value)),
          ),
        ),
      );
      await t.pumpAndSettle();
      double y() => t.getCenter(find.text('Line 6')).dy;
      final before = y();
      expect(before, inInclusiveRange(60, 350));
      await t.tap(find.text('Follow narration'));
      await t.pumpAndSettle();
      expect(y(), closeTo(before, 1));
      await t.drag(find.byType(SingleChildScrollView), const Offset(0, 100));
      await t.pumpAndSettle();
      expect(y(), greaterThan(before + 20));
      await t.tap(find.text('Follow narration'));
      await t.pumpAndSettle();
      expect(y(), closeTo(before, 1));
    },
  );
  testWidgets(
    'standalone transport respects paired steps, transcript boundaries and time clamping',
    (t) async {
      final s = fixture();
      s.reader = {'id': 'audio', 'kind': 'audio', 'ready': true};
      s.sound!['time'] = 4.0;
      s.prefs['readerJumps'] = {
        'steps': [15, 'phrase'],
        'compact': true,
      };
      s.soundState = {
        'continuousTranscript': <Data>[
          {'start': 0.0, 'text': 'first'},
          {'start': 3.0, 'text': 'second'},
          {'start': 8.0, 'text': 'third'},
        ],
      };
      s.audioInfo({'paused': true});
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: s.audio,
              builder: (_, a, _) => Transport(s, a),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> jump(String key, int time) async {
        final button = find.byKey(ValueKey('audio-$key'));
        expect(t.getSize(button).height, greaterThanOrEqualTo(48));
        await t.tap(button);
        await t.pumpAndSettle();
        expect(s.commands.last['action'], 'seek');
        expect(s.commands.last['value'], time);
      }

      await jump('phrase-1', 8000);
      expect(
        t
            .widget<FilledButton>(find.byKey(const ValueKey('audio-phrase-1')))
            .onPressed,
        isNull,
      );
      await jump('phrase--1', 3000);
      await jump('fifteen--1', 0);
      await jump('fifteen-1', 15000);
      expect(s.commands.length, 4);
      await t.pumpWidget(const SizedBox());
    },
  );
  test('an explicit rewind returns to page one before speech without inventing a word', () async {
    final s = fixture();
    s.timing!.times[0] = 100;
    s.highlight.value = 4;
    await s.media('seek', 0);
    expect(s.reader['page'], 0);
    expect(s.current!['pageOffset'], 0);
    expect(s.highlight.value, -1);
    expect(s.spokenWord, -1);
    final map = s.readingMap!;
    final first = map.target(-1, TextJump.word, 1, clockMs: 0);
    expect(first?.ms, 100);
    expect(map.target(-1, TextJump.phrase, 1, clockMs: 0), first);
    expect(map.target(-1, TextJump.page, 1, clockMs: 0)?.ms, 3000);
    expect(map.target(-1, TextJump.word, -1, clockMs: 0), isNull);
    expect(map.target(-1, TextJump.word, 1, clockMs: 200), isNull);
    s.jumpAudio(first!);
    expect(s.highlight.value, 0);
    expect(s.sample, 100);
    expect(s.audio.value.flag('paused'), true);
    s.timing!.rank[0] = 1;
    expect(map.target(-1, TextJump.word, 1, clockMs: 0), isNull);
  });
  test('phrase skips cross printed line wraps but keep real stops', () {
    final lines = [
      for (int i = 0; i < 10; i++)
        'these are the words that continue onto another printed line',
    ];
    lines[4] += '.';
    final section = chapter(
      html.parse('<p>${lines.join('</p><p>')}</p>'),
      '',
      (_) => null,
      (_) => null,
    ).single;
    final doc = ReaderDocument('', [section], true);
    addTearDown(doc.dispose);
    final map = ReadingMap(
      doc,
      Narration.build([section.text], 60000, [], {}, []),
    );
    expect(map.phrase(0), (first: 0, last: 49));
    expect(map.phrase(51), (first: 50, last: 99));
  });
  test('a silent clock alone never overwrites a saved reading page', () {
    final s = fixture()
      ..sample = 0
      ..following = false;
    s.timing!.times[0] = 100;
    s.syncTime();
    expect(s.reader['page'], 1);
    expect(s.commands, isEmpty);
  });
  test('a real title stays in the text and ink coordinate system', () {
    Section parse(String markup) =>
        chapter(html.parse(markup), '', (_) => null, (_) => null).first;
    final section = parse('<h1>La rotta</h1><p>Il vento.</p>');
    expect(section.hasOpeningHeading, true);
    expect(parse('<h1>Autore</h1><h2>Titolo</h2>').hasOpeningHeading, false);
    expect(parse('<p>Uno</p><p>Due</p>').hasOpeningHeading, false);
    expect(section.text, 'La rotta\n\nIl vento.');
    final layout = layoutText(
      section,
      const TextStyle(fontSize: 16, height: 1.4),
      550,
    );
    addTearDown(layout.dispose);
    Rect box(int offset) => layout
        .getBoxesForSelection(
          TextSelection(baseOffset: offset, extentOffset: offset + 1),
        )
        .first
        .toRect();
    final old = box(10);
    layout.placeChapterHeading(138, 550);
    expect(box(10).top, greaterThan(138));
    expect(box(0).bottom, lessThan(138));
    expect(
      layout.getPositionForOffset(box(10).center).offset,
      inInclusiveRange(10, 11),
    );
    layout.placeChapterHeading(0, 550);
    expect(box(10), old);
  });
  test('time and text each get two places and remember compact mode', () {
    for (final first in JumpStep.values) {
      final j = ReaderJumps({
        'readerJumps': {
          'steps': [first.key],
        },
        'compact': true,
      });
      expect(j.quiet, false);
      expect(j.toggle(first), false);
      j.compact = true;
      for (final second in JumpStep.values.where((v) => v != first)) {
        expect(j.toggle(second), isTrue);
        expect(j.precision, isTrue);
        expect(j.quiet, isFalse);
        final restored = ReaderJumps({'readerJumps': j.toJson()});
        expect(restored.steps, unorderedEquals([first, second]));
        for (final third in JumpStep.values.where(
          (v) => !j.steps.contains(v),
        )) {
          final sameKind = j.steps.where(
            (v) => (v.seconds != null) == (third.seconds != null),
          );
          expect(restored.canToggle(third), sameKind.length < 2);
        }
        expect(restored.toggle(first), isTrue);
        expect(restored.quiet, isTrue);
        expect(restored.steps, [second]);
        expect(j.toggle(second), isTrue);
        expect(j.quiet, isTrue);
      }
    }
  });
  test('two time and two text steps round-trip with independent limits', () {
    final all = JumpStep.values,
        times = all.where((v) => v.seconds != null),
        text = all.where((v) => v.unit != null);
    var cases = 0;
    for (final x in text)
      for (final y in text.where((v) => x.index < v.index)) {
        for (final a in times)
          for (final b in times.where((v) => a.index < v.index)) {
            final j = ReaderJumps({
              'readerJumps': {
                'steps': [x.key],
                'compact': true,
              },
            });
            for (final v in [y, a, b]) expect(j.toggle(v), true);
            expect(j.split, true);
            expect(j.quiet, false);
            final copy = ReaderJumps({'readerJumps': j.toJson()});
            expect(copy.steps, unorderedEquals([x, y, a, b]));
            for (final v in all.where((v) => !copy.steps.contains(v)))
              expect(copy.toggle(v), false);
            expect(copy.toggle(b), true);
            expect(copy.fallback, a);
            expect(copy.toggle(a), true);
            expect(copy.toggle(y), true);
            expect(copy.quiet, true);
            cases++;
          }
      }
    expect(cases, 63);
  });
  testWidgets(
    'all eight Precision targets seek independently and remain paused',
    (t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final (name, sign, expected) in [
        ('word', 1, 5000),
        ('word', -1, 3000),
        ('phrase', 1, 6000),
        ('phrase', -1, 0),
        ('half', 1, 4500),
        ('half', -1, 3500),
        ('second', 1, 5000),
        ('second', -1, 3000),
      ]) {
        final s = fixture();
        s.prefs['readerJumps'] = {
          'steps': ['word', 'phrase', .5, 1],
          'compact': true,
        };
        await t.pumpWidget(
          MaterialApp(
            theme: themeFor({}, false),
            home: Scaffold(body: ReaderOverlay(s)),
          ),
        );
        await t.pumpAndSettle();
        final button = find.byKey(ValueKey('linked-$name-$sign'));
        expect(button, findsOneWidget);
        final rect = t.getRect(button);
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(
          t.getRect(find.byKey(const ValueKey('linked-word-1'))).top,
          greaterThan(
            t.getRect(find.byKey(const ValueKey('linked-half-1'))).bottom,
          ),
        );
        await t.tap(button);
        await t.pumpAndSettle();
        expect(s.commands.single['action'], 'seek');
        expect(s.commands.single['value'], expected, reason: '$name $sign');
        expect(s.audio.value.flag('paused'), true);
        await t.pumpWidget(const SizedBox());
      }
    },
  );
  testWidgets(
    'time quota stays separate when selecting text, even in compact mode',
    (t) async {
      final s = fixture();
      s.prefs['readerJumps'] = {
        'steps': [15],
        'compact': true,
      };
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: themeFor({}, false),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: s,
              builder: (_, _) => ReaderOverlay(s),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Customize jumps'));
      await t.pumpAndSettle();
      Finder chip(String name) => find.widgetWithText(FilterChip, name);
      for (final step in ['Word', 'Phrase', '1 min']) {
        await t.tap(chip(step));
        await t.pumpAndSettle();
      }
      expect(t.widget<FilterChip>(chip('Page')).onSelected, isNull);
      expect(t.widget<FilterChip>(chip('10 s')).onSelected, isNull);
      expect(find.text('Split controls'), findsOneWidget);
      expect(ReaderJumps(s.prefs).steps, hasLength(4));
      await t.tap(chip('1 min'));
      await t.pumpAndSettle();
      expect(t.widget<FilterChip>(chip('10 s')).onSelected, isNotNull);
      expect(t.widget<FilterChip>(chip('Page')).onSelected, isNull);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('linked-word-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('linked-fifteen-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('linked-phrase-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('linked-minute-1')), findsNothing);
      expect(s.sample, 4000);
      expect(s.commands, isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Android float playback speeds fit the toolbar and reopen selected',
    (t) async {
      final s = fixture();
      t.view.physicalSize = const Size(320, 680);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final value in [0.75, 1.0, 1.15, 1.25, 1.5, 1.75, 2.0]) {
        final native = Float32List.fromList([value]).single;
        final label = '${value == value.toInt() ? value.toInt() : value}×';
        s.audio.value = {...s.audio.value, 'rate': native};
        await t.pumpWidget(
          MaterialApp(
            theme: themeFor({}, false),
            home: Scaffold(
              body: ValueListenableBuilder(
                valueListenable: s.audio,
                builder: (_, _, _) => ReaderOverlay(s),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text(label), findsOneWidget);
        await t.tap(find.byTooltip('Playback speed'));
        await t.pumpAndSettle();
        final checked = find.byWidgetPredicate(
          (w) => w is FilledButton && w.isSelected == true,
        );
        final preset = [0.75, 1.0, 1.25, 1.5, 2.0].contains(value);
        expect(checked, preset ? findsOneWidget : findsNothing);
        expect(
          t.widget<Text>(find.byKey(const ValueKey('rate-display'))).data,
          '${value}×',
        );
        expect(
          t.widget<Slider>(find.byType(Slider).last).value,
          closeTo(value, .001),
        );
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
      }
      await t.pumpWidget(const SizedBox());
    },
  );
  test('old jump settings load without losing selected time or text', () {
    expect(ReaderJumps({}).steps, [JumpStep.phrase, JumpStep.fifteen]);
    ReaderJumps read(Data raw) => ReaderJumps({'readerJumps': raw});
    expect(
      read({
        'steps': [1],
      }).steps,
      [JumpStep.second],
    );
    expect(
      read({
        'units': ['word', 'page'],
      }).steps,
      [JumpStep.word, JumpStep.page],
    );
    expect(
      read({
        'units': ['phrase'],
        'seconds': 60,
        'byTime': true,
        'compact': true,
      }).steps,
      [JumpStep.minute],
    );
    expect(
      read({
        'units': ['bad'],
      }).steps,
      [JumpStep.phrase],
    );
    expect(
      read({
        'steps': ['bad', 15, 15, 'page'],
      }).steps,
      [JumpStep.fifteen, JumpStep.page],
    );
  });
  test('text jumps from audio use measured pages and phrase starts', () {
    final s = fixture(), m = s.readingMap!;
    expect(m.target(4, TextJump.word, -1)?.ms, 3000);
    expect(m.target(4, TextJump.word, 1)?.ms, 5000);
    expect(m.target(4, TextJump.phrase, -1)?.ms, 0);
    expect(m.target(4, TextJump.phrase, 1)?.ms, 6000);
    expect(m.target(4, TextJump.page, 1)?.ms, 6000);
    expect(m.target(4, TextJump.page, -1)?.ms, 0);
    expect(m.target(0, TextJump.phrase, -1), null);
    expect(m.target(10, TextJump.word, 1), null);
    expect(m.target(9, TextJump.page, 1), null);
    expect(m.loop(4), (3000, 6000));
    s.doc!.measuring = true;
    expect(m.target(4, TextJump.page, 1), null);
    s.timing!.rank[5] = 1;
    s.timing!.rank[6] = 1;
    expect(m.target(4, TextJump.word, 1), null);
    expect(m.target(4, TextJump.phrase, 1)?.estimated, true);
    expect(m.loop(4), null);
  });
  test('paused stepping keeps controls open, keeps pause and advances on rapid taps', () {
    final s = fixture(), m = s.readingMap!;
    s.jumpAudio(m.target(s.spokenWord, TextJump.word, 1)!);
    s.jumpAudio(m.target(s.spokenWord, TextJump.word, 1)!);
    expect(s.commands.map((v) => v['action']), ['seek', 'seek']);
    expect(s.commands.last['value'], 6000);
    expect(s.reader['page'], 2);
    expect(s.reader.flag('chrome'), true);
    expect(s.audio.value.flag('paused'), true);
    expect(s.highlight.value, 6);
  });
  test('a manual page turn pauses once and can return to the same word', () {
    final s = fixture();
    s.audioInfo({'paused': false});
    s.turnPage(true);
    expect(s.commands.single['action'], 'pause');
    expect(s.audio.value.flag('paused'), true);
    expect(s.following, false);
    expect(s.reader['page'], 2);
    expect(s.sample, 4000);
    s.followAudio();
    expect(s.reader['page'], 1);
    expect(s.highlight.value, 4);
    expect(s.commands, hasLength(1));
  });
  test('a phrase repeat ends on an explicit pause and never seeks twice while waiting', () {
    final s = fixture();
    s.audioInfo({'paused': false});
    s.repeatRange = (3000, 6000);
    s.sample = 6000;
    s.syncTime();
    s.syncTime();
    expect(s.commands.single['value'], 3000);
    expect(s.repeatRange, (3000, 6000));
    s.media('pause');
    expect(s.repeatRange, isNull);
  });
  testWidgets(
    'a linked seek previews the actual word and marks estimates before a single seek',
    (t) async {
      final s = fixture();
      s.prefs['readerJumps'] = {
        'steps': [15, 'phrase'],
      };
      s.timing!.rank[7] = 1;
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: themeFor({}, false),
          home: Scaffold(body: ReaderOverlay(s)),
        ),
      );
      await t.pumpAndSettle();
      final slider = find.byType(Slider);
      final word = find.byKey(const ValueKey('scrub-word'));
      t.widget<Slider>(slider).onChanged!(5.0);
      await t.pump();
      expect(t.widget<Text>(word).data, 'cantano');
      expect(t.widget<Text>(word).style?.decoration, TextDecoration.none);
      t.widget<Slider>(slider).onChanged!(7.0);
      await t.pump();
      expect(t.widget<Text>(word).data, 'notte');
      expect(
        t.widget<Text>(word).style?.decorationStyle,
        TextDecorationStyle.dotted,
      );
      expect(s.sample, 4000);
      expect(s.commands, isEmpty);
      t.widget<Slider>(slider).onChangeEnd!(7.0);
      await t.pumpAndSettle();
      expect(word, findsNothing);
      expect(s.commands.single['value'], 7000);
      expect(s.audio.value.flag('paused'), true);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('picker moves between all three designs without a seek', (
    tester,
  ) async {
    final s = fixture();
    s.prefs['readerJumps'] = {
      'steps': ['phrase'],
    };
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: themeFor({}, false),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: s,
            builder: (_, _) => ReaderOverlay(s),
          ),
        ),
      ),
    );
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tester.pumpAndSettle();
    expect(find.text('Phrase'), findsNWidgets(2));
    await tap(find.text('Jumps'));
    expect(find.text('Standard controls'), findsOneWidget);
    final oldAccent = Theme.of(tester.element(find.text('Done')))
        .colorScheme
        .primary;
    await tap(find.widgetWithText(FilterChip, 'Phrase'));
    expect(
      find.text('Choose another step before removing this one.'),
      findsOneWidget,
    );
    List<Offset> positions() => find
        .byType(FilterChip)
        .evaluate()
        .map((e) => tester.getCenter(find.byWidget(e.widget)))
        .toList();
    final initial = positions();
    await tap(find.widgetWithText(FilterChip, 'Word'));
    expect(positions(), initial);
    expect(find.text('Precision'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.text('Done'))).colorScheme.primary,
      oldAccent,
    );
    expect(
      tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, 'Page'))
          .onSelected,
      isNull,
    );
    await tap(find.widgetWithText(FilterChip, 'Phrase'));
    await tap(find.widgetWithText(FilterChip, 'Page'));
    await tap(find.text('Done'));
    expect(find.text('Page'), findsNWidgets(2));
    expect(find.text('Word'), findsNWidgets(2));
    expect(find.text('+0.5 s'), findsNothing);
    await tap(find.text('Jumps'));
    await tap(find.widgetWithText(FilterChip, 'Page'));
    await tap(find.text('Compact mode'));
    expect(find.text('Quiet dock'), findsOneWidget);
    await tap(find.text('Done'));
    expect(find.byTooltip('Forward by Word'), findsOneWidget);
    await tap(find.byTooltip('Customize jumps'));
    final fifteen = find.widgetWithText(FilterChip, '15 s');
    await tester.ensureVisible(fifteen);
    await tester.pumpAndSettle();
    final beforeTime = positions();
    await tester.tap(fifteen);
    await tester.pumpAndSettle();
    expect(positions(), beforeTime);
    expect(find.text('Precision'), findsOneWidget);
    await tap(find.widgetWithText(FilterChip, 'Word'));
    expect(find.text('Quiet dock'), findsOneWidget);
    await tap(find.text('Done'));
    expect(find.byTooltip('Forward by 15 s'), findsOneWidget);
    await tap(find.byTooltip('Customize jumps'));
    await tap(find.widgetWithText(FilterChip, 'Page'));
    expect(find.text('Precision'), findsOneWidget);
    await tap(find.text('Done'));
    expect(find.byTooltip('Forward by Page'), findsOneWidget);
    expect(find.byTooltip('Forward by 15 s'), findsOneWidget);
    expect(s.commands, isEmpty);
    expect(s.sample, 4000);
    await tap(find.byTooltip('Forward by 15 s'));
    expect(s.commands.single['value'], 19000);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('chapter preview and book-only choices never navigate or seek', (
    t,
  ) async {
    final s = fixture();
    final key = GlobalKey();
    s.doc!.sections.addAll(
      chapter(
        html.parse('<h1>New dawn</h1><p>Body of chapter.</p>'),
        '',
        (_) => null,
        (_) => null,
      ),
    );
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: themeFor({}, false),
        home: Scaffold(key: key, body: const Text('Book')),
      ),
    );
    customize(key.currentContext!, s);
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.text('Reader illustrations'));
    await tap(find.text('Check chapter openings'));
    await tap(find.byTooltip('Preview').last);
    expect(find.byKey(const ValueKey('opening-preview')), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(find.text('New dawn'));
    expect(s.prefs['chapterRules']['book']['skip'], ['1:0']);
    expect(s.current!['page'], 0);
    expect(s.sample, 4000);
    expect(s.commands, isEmpty);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'illustration picker leaves ordinary pages and their anchors intact',
    (tester) async {
      final s = fixture();
      tester.view.physicalSize = const Size(360, 780);
      s.reader['kind'] = 'text';
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      s.current!['pageOffset'] = 18;
      await tester.pumpWidget(
        MaterialApp(
          theme: themeFor({}, false),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: s,
              builder: (_, _) => Stack(
                fit: StackFit.expand,
                children: [BookView(s), ReaderOverlay(s)],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final pages = s.doc!.pages;
      final anchor = s.current!['pageOffset'];
      final view = tester.state(find.byType(LeafView));
      for (final choice in ['Plain paper', 'Dune']) {
        customize(tester.element(find.byType(ReaderOverlay)), s);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reader illustrations'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(choice).last);
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          s.prefs['readerIllustration'],
          choice == 'Dune' ? 'dune' : 'none',
        );
        expect(s.doc!.pages, same(pages));
        expect(s.current!['pageOffset'], anchor);
        expect(tester.state(find.byType(LeafView)), same(view));
        expect(s.commands, isEmpty);
        expect(find.byKey(const ValueKey('reader-illustration')), findsNothing);
        expect(find.text('Section 1'), findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'restored word stays above a late measuring dock without seeking',
    (tester) async {
      final s = fixture();
      final text = List.filled(52, 'one').join(' ');
      final doc = s.doc = ReaderDocument('', [Section(text)], true);
      final track = s.timing = Narration.build([text], 52000, [], {}, []);
      final page = Leaf(0, 0, text.length);
      doc.pages = [page];
      s.prefs['readerIllustration'] = 'none';
      s.highlight.value = 48;
      s.sample = track.times[48];
      final time = s.sample;
      const style = TextStyle(fontSize: 18, height: 1.4);
      const size = Size(300, 500);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox.fromSize(
              size: size,
              child: LeafView(s, doc, page, style, size),
            ),
          ),
        ),
      );
      await tester.pump();
      s.readerPanelHeight.value = 230;
      await tester.pumpAndSettle();
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      final layout = layoutText(
        doc.sections.single,
        style,
        size.width,
        size.height,
      );
      final box = layout
          .getBoxesForSelection(
            TextSelection(
              baseOffset: track.starts[48],
              extentOffset: track.ends[48],
            ),
          )
          .first;
      final y = 12 + box.top - scroll.pixels;
      expect(scroll.pixels, greaterThan(0));
      expect(y, greaterThanOrEqualTo(0));
      expect(
        y + box.bottom - box.top,
        lessThanOrEqualTo(scroll.viewportDimension),
      );
      expect(s.sample, time);
      expect(s.commands, isEmpty);
      layout.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('unavailable timing keeps time controls and large text usable', (
    tester,
  ) async {
    final s = fixture()..timing = null;
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final compact in [true, false]) {
      for (final units in [
        ['word', 'page'],
        ['phrase'],
      ]) {
        s.prefs['readerJumps'] = {'units': units, 'compact': compact};
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 680),
                textScaler: TextScaler.linear(1.6),
              ),
              child: Scaffold(body: ReaderOverlay(s)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(Slider), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
    await tester.pumpWidget(const SizedBox());
  });
}
