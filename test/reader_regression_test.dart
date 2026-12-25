import 'dart:ui' as ui;

import 'package:alessandria/main.dart';
import 'package:alessandria/documents.dart';
import 'package:alessandria/narration.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:html/parser.dart' as html;
import 'package:material_ui/material_ui.dart' hide Row;

class _MemoryStore extends Store {
  _MemoryStore() : super('.');
  @override
  Future<void> save() async {}
  @override
  Future<void> record(Data book, Data state) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('italic strokes extend past the right advance into the margin', (
    t,
  ) async {
    await t.runAsync(() async {
      await (FontLoader('Ink overhang')..addFont(
            rootBundle.load('assets/fonts/InstrumentSerif-Italic.ttf'),
          ))
          .load();
    });
    final s = NativeSession()
      ..current = {'id': 'ink'}
      ..state = {'ink': <String, dynamic>{}, 'marks': <String, dynamic>{}}
      ..reader = {'tool': 'read', 'chrome': false, 'layout': 'width'};
    addTearDown(s.dispose);
    final section = chapter(
      html.parse('<p align="right"><i>ff</i></p>'),
      '',
      (_) => null,
      (_) => null,
    ).single;
    final doc = ReaderDocument('', [section], true);
    addTearDown(doc.dispose);
    final key = GlobalKey();
    await t.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: SizedBox(
                  width: 240,
                  height: 160,
                  child: LeafView(
                    s,
                    doc,
                    const Leaf(0, 0, 2),
                    const TextStyle(
                      fontFamily: 'Ink overhang',
                      fontSize: 70,
                      color: Colors.black,
                    ),
                    const Size(240, 160),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final pixels = await t.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      var ink = 0;
      for (int y = 0; y < image.height; y++) {
        for (int x = 273; x < image.width; x++) {
          if (bytes!.getUint8(4 * (y * image.width + x)) < 128) ink++;
        }
      }
      image.dispose();
      return ink;
    });
    expect(pixels, greaterThan(0));
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('standalone title and subtitle share the page center', (t) async {
    final doc = html.parse(
      '<body><h1>Title</h1><p class="subtitle">Chapter</p></body>',
    );
    final section = chapter(
      doc,
      'body {text-indent:1em} h1 {margin-left:3em}',
      (_) => null,
      (_) => null,
    ).single;
    final layout = layoutText(
      section,
      const TextStyle(fontSize: 16, height: 1.5),
      300,
      540,
    );
    addTearDown(layout.dispose);
    final boxes = layout.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: section.text.length),
    );
    expect(boxes, hasLength(2));
    for (final b in boxes) {
      expect(b.toRect().center.dx, closeTo(150, 1));
    }
    expect((boxes.first.top + boxes.last.bottom) / 2, closeTo(270, 6));
  });
  testWidgets(
    'paragraph typography preserves song offsets and word hit targets',
    (t) async {
      final doc = html.parse(
        '<body><p>First line</p><p>Second line</p>'
        '<blockquote><blockquote><span class="italic">My song</span></blockquote></blockquote>'
        '<p class="credit"><span class="small">From a book</span></p></body>',
      );
      final section = chapter(
        doc,
        'p {margin:0;text-indent:1em} blockquote {margin:0 0 0 2em}'
        '.small{font-size:80%} .credit{text-align:right} .italic{font-style:italic}',
        (_) => null,
        (_) => null,
      ).single;
      expect(
        section.text,
        'First line\n\nSecond line\n\nMy song\n\nFrom a book',
      );
      final layout = layoutText(
        section,
        const TextStyle(fontSize: 16, height: 1.5),
        360,
      );
      addTearDown(layout.dispose);
      Rect box(String word) {
        final start = section.text.indexOf(word);
        final r = layout
            .getBoxesForSelection(
              TextSelection(
                baseOffset: start,
                extentOffset: start + word.length,
              ),
            )
            .first
            .toRect();
        expect(
          layout.getPositionForOffset(r.center).offset,
          inInclusiveRange(start, start + word.length),
        );
        return r;
      }

      final first = box('First'),
          second = box('Second'),
          verse = box('song'),
          credit = box('From');
      expect(first.left, closeTo(16, .1));
      expect(second.top - first.top, closeTo(24, 1));
      expect(verse.left, greaterThan(first.left));
      expect(credit.left, greaterThan(170));
      expect(credit.height, lessThan(first.height));
      expect(section.styles.any((s) => s['italic'] == true), isTrue);
      expect(layout.inlinePlaceholderBoxes, isEmpty);
    },
  );
  test('part headings and short closing lines can move into prose', () {
    final source = [
      Section('PART ONE\n The river through the mountains'),
      Section('END.'),
    ];
    final pages = [
      Section('Preface\n\nPART ONE\n\nThe river through the mountains\n\nEND.'),
    ];
    final state = {
      'edits': <String, dynamic>{},
      'ink': <String, dynamic>{},
      'marks': <String, dynamic>{'0:0': true, '1:0': true},
    };
    final result = relocateSections(source, pages, {'page': 1}, state)!;
    expect(result.$3, pages.single.text.indexOf('END.'));
    expect(result.$2['marks']['0:9'], isTrue);
    expect(
      relocateSections(
        source,
        [...pages, Section('END.\n\nFirst')],
        {'page': 1},
        state,
      ),
      isNull,
    );
  });
  test('legacy saved positions and ink survive a restored nested song', () {
    const before = 'The musician picked up his instrument and started to play.';
    const after =
        'The listeners clapped their hands at the end of the concert.';
    const verse = 'The river passes through the valley';
    final old = [Section('$before\n\n$after')];
    final fresh = [Section('$before\n\n$verse\n\n$after')];
    final start = old.single.text.indexOf('listeners');
    final end = start + 9;
    final saved = <String, dynamic>{
      'edits': <String, dynamic>{},
      'marks': <String, dynamic>{'0:$start': true},
      'ink': <String, dynamic>{
        '0': [
          <String, dynamic>{
            'anchor': start,
            'ranges': [
              [start, end],
            ],
          },
        ],
      },
    };
    final moved = relocateSections(old, fresh, {'pageOffset': start}, saved)!;
    final n = fresh.single.text.indexOf('listeners');
    expect(moved.$3, n);
    expect(moved.$2['marks'], {'0:$n': true});
    expect(moved.$2['ink']['0'].first['ranges'], [
      [n, n + 9],
    ]);
    expect(saved['ink']['0'].first['anchor'], start);
    expect(
      relocateSections(old, [...fresh, ...fresh], {'pageOffset': start}, saved),
      isNull,
    );
  });
  test('old priority windows are relative to the captured playback origin', () {
    final index = Narration.build(
      ['river cloud mountain wind shore'],
      80000,
      [],
      {},
      [
        {
          'origin': 34.0,
          'result': {
            'segments': [
              {
                'words': [
                  for (final (i, w)
                      in 'river cloud mountain wind shore'.split(' ').indexed)
                    {'text': w, 'start': i + .25, 'end': i + .6},
                ],
              },
            ],
          },
        },
      ],
    );
    expect(index.times[0], 34250);
    expect(index.evidence.length, 5);
    expect(index.following(36260), 2);
  });
  test('sequential words reject a stale repair on a different clock', () {
    const phrase = 'river cloud mountain wind shore sky evening';
    final index = Narration.build(
      [phrase],
      120000,
      [
        {
          'start': 1,
          'words': [
            for (final (i, w) in phrase.split(' ').indexed)
              {'text': w, 'start': i + 1, 'end': i + 1.5},
          ],
        },
      ],
      {
        'repairWindows': [
          {
            'live': true,
            'cues': [
              {'offset': 6, 'word': 'cloud', 'start': 96},
            ],
          },
        ],
      },
      [],
    );
    expect(index.evidence.length, 7);
    expect(index.times[1], 2000);
  });
  test('a unique spoken phrase recovers beyond a long omitted section', () {
    const phrase = 'cloud mountain wind shore evening';
    final index = Narration.build(
      ['intro ' * 1800 + phrase],
      1200000,
      [
        {
          'start': 1,
          'words': [
            for (final (i, w) in phrase.split(' ').indexed)
              {'text': w, 'start': i + 1, 'end': i + 1.5},
          ],
        },
      ],
      {},
      [],
    );
    expect(index.evidence.first, 1800);
    expect(index.following(2010), 1801);
  });
  test('forced text alone cannot promote a word to acoustic evidence', () {
    const phrase = 'cielo mare neve fiume vela terra';
    final heard = <Data>[], cues = <Data>[];
    for (final (i, w) in phrase.split(' ').indexed) {
      final start = phrase.indexOf(w);
      heard.add({'start': i, 'end': i + .4, 'word': w, 'confidence': .95});
      cues.add({
        'start': i,
        'end': i + .4,
        'offset': start,
        'endOffset': start + w.length,
        'confidence': .95,
      });
    }
    final data = {'heard': heard, 'cues': cues};
    expect(corroboratedCues(phrase, 80, data).first['offset'], 80);
    heard.first['word'] = 'sole';
    expect(corroboratedCues(phrase, 80, data), isEmpty);
  });
  testWidgets(
    'ebook alone turns at both margins, slow swipes work and reflow keeps the paragraph',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(340, 540);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final s = NativeSession()
        ..store = _MemoryStore()
        ..state = {'marks': <String, dynamic>{}, 'ink': <String, dynamic>{}}
        ..current = {'id': 'text'}
        ..reader = {
          'id': 'text',
          'tool': 'read',
          'kind': 'text',
          'chrome': false,
          'layout': 'width',
        };
      final doc = s.doc = ReaderDocument(
        '',
        List.generate(
          11,
          (i) => Section(
            'Chapter $i\n\n' + 'one two three four five six seven eight ' * 32,
          ),
        ),
        true,
      );
      await t.pumpWidget(
        MaterialApp(
          home: ListenableBuilder(
            listenable: s,
            builder: (_, _) => BookView(s),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(doc.pages.length, greaterThan(11));
      final initial = doc.pages.length;
      await t.tapAt(const Offset(335, 200));
      await t.pump();
      expect(s.reader['page'], 1);
      await t.tapAt(const Offset(4, 200));
      await t.pump();
      expect(s.reader['page'], 0);
      await t.timedDragFrom(
        const Offset(235, 202),
        const Offset(-110, 0),
        const Duration(milliseconds: 1700),
      );
      await t.pump();
      expect(s.reader['page'], 1);
      final anchor = s.current!.integer('pageOffset');
      await s.send('appearance', id: 'reading-margin-x', value: 55);
      await t.pumpAndSettle();
      expect(doc.pages.length, greaterThan(initial));
      expect(s.current!.integer('pageOffset'), anchor);
      final leaf = doc.pages[s.reader.integer('page')];
      expect(leaf.start, lessThanOrEqualTo(anchor));
      expect(leaf.end, greaterThan(anchor));
      await s.send('appearance', id: 'reading-margin-y', value: 64);
      await t.pumpAndSettle();
      expect(t.getSize(find.byType(LeafView)), const Size(230, 412));
      expect(s.current!.integer('pageOffset'), anchor);
      s.reader['layout'] = 'spread';
      s.announce();
      await t.pumpAndSettle();
      expect(t.getSize(find.byType(LeafView).first), const Size(96, 412));
      expect(
        t.widget<LeafView>(find.byType(LeafView).first).size,
        const Size(96, 412),
      );
      await t.tapAt(const Offset(170, 200));
      await t.pump();
      expect(s.reader.flag('chrome'), true);
      await t.pumpWidget(const SizedBox());
      s.dispose();
    },
  );
  test('spreads resolve both placeholder leaves in either direction', () {
    final s = NativeSession()
      ..current = {'id': 'book'}
      ..state = {'marks': <String, dynamic>{}}
      ..reader = {'tool': 'read', 'layout': 'spread'};
    final doc = s.doc =
        ReaderDocument('', [
            Section('abcdef'),
            Section('x'),
            Section('abcdef'),
          ], true)
          ..pages = [const Leaf(0), const Leaf(1, 0, 1), const Leaf(2)]
          ..measuring = true
          ..measure = (j) => [Leaf(j, 0, 2), Leaf(j, 2, 4), Leaf(j, 4, 6)];
    s.jump(1);
    expect(doc.pages[2].end, 2);
    s.turnPage(true);
    expect(s.current!['pageOffset'], 2);
    s.turnPage(false);
    expect(s.current!['page'], 1);
    s.turnPage(false);
    expect(s.current!['page'], 0);
    expect(s.current!['pageOffset'], 2);
    s.dispose();
  });
  testWidgets(
    'overlay, appearance and a collapsed pen case preserve the same leaf',
    (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final s = NativeSession()..store = _MemoryStore();
      addTearDown(s.dispose);
      s.current = {'id': 'book', 'page': 0, 'pageOffset': 1000};
      s.state = {'marks': <String, dynamic>{}, 'ink': <String, dynamic>{}};
      s.reader = {'ready': true, 'tool': 'read', 'chrome': true, 'text': true};
      s.doc = ReaderDocument('', [
        Section('one two three four five six. ' * 160),
      ], true);
      await tester.pumpWidget(
        MaterialApp(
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
      final view = find.byType(LeafView);
      final leaf = tester.state(view);
      final bounds = tester.getRect(view);
      final canvas = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is LeafPainter,
      );
      final pageBounds = tester.getRect(canvas);
      final pages = s.doc!.pages;
      final offset = s.current!['pageOffset'];
      expect(s.reader.integer('page'), greaterThan(0));
      Future<void> check() async {
        await tester.pumpAndSettle();
        expect(tester.state(view), same(leaf));
        expect(tester.getRect(view), bounds);
        expect(tester.getRect(canvas), pageBounds);
        expect(s.doc!.pages, same(pages));
        expect(s.current!['pageOffset'], offset);
      }

      await tester.tap(find.byTooltip('Appearance'));
      await check();
      expect(find.text('Page appearance'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await check();
      await tester.tap(find.byTooltip('Drawing tools'));
      await check();
      await tester.tap(find.byTooltip('Hide drawing tools'));
      await check();
      expect(s.reader['tool'], 'pencil');
      await tester.tap(find.byTooltip('Show drawing tools'));
      await check();
      for (final layout in [0, 1, 2, 3]) {
        s.prefs['screenStyles'] = {
          'drawing': {'layout': layout},
        };
        s.announce();
        await check();
        if (layout == 0) {
          final pocket = tester.getRect(find.byKey(const ValueKey('ink-case')));
          expect(pageBounds.overlaps(pocket), isTrue);
          final scroll = tester.getRect(
            find.descendant(
              of: view,
              matching: find.byType(SingleChildScrollView),
            ),
          );
          expect(scroll.bottom, greaterThan(pocket.bottom - 2));
        }
        if (layout == 3) {
          await tester.tap(find.byTooltip('Fold tools'));
          await check();
        }
      }
      await tester.pump(const Duration(milliseconds: 500));
    },
  );
  testWidgets('drawing, undo and redo keep the chapter and older ink intact', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = NativeSession()..store = _MemoryStore();
    addTearDown(s.dispose);
    final section = chapter(
      html.parse(
        '<h1>PARTE I<br/>ORIZZONTE</h1><p>' + ('Prosa. ' * 200) + '</p>',
      ),
      '',
      (_) => null,
      (_) => null,
    ).first;
    final older = <String, dynamic>{
      'anchor': section.text.length - 1,
      'points': [
        [.5, .5],
      ],
    };
    final ink = <dynamic>[older];
    s.current = {'id': 'book', 'page': 0};
    s.state = {
      'ink': <String, dynamic>{'0': ink},
      'marks': <String, dynamic>{},
    };
    s.reader = {
      'id': 'book',
      'page': 0,
      'ready': true,
      'tool': 'pencil',
      'chrome': true,
      'text': true,
      'width': 2.0,
      'color': '#3d8969',
    };
    s.doc = ReaderDocument('', [section], true);
    await tester.pumpWidget(
      MaterialApp(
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
    expect(find.byKey(const ValueKey('reader-illustration')), findsOneWidget);
    expect(s.lastVisibleStroke, isNull);
    await tester.dragFrom(const Offset(90, 318), const Offset(130, 20));
    await tester.pumpAndSettle();
    expect(ink, hasLength(2));
    expect(ink.last['points'].length, greaterThan(1));
    expect(find.byKey(const ValueKey('reader-illustration')), findsOneWidget);
    final drawn = ink.last;
    await tester.tap(find.byTooltip('Undo stroke'));
    await tester.pumpAndSettle();
    expect(ink, [older]);
    await tester.tap(find.byTooltip('Redo stroke'));
    await tester.pumpAndSettle();
    expect(ink, [older, drawn]);
    await s.send('undo');
    await tester.dragFrom(const Offset(90, 335), const Offset(90, 0));
    await tester.pumpAndSettle();
    expect(s.canRedoInk, isFalse);
    expect(ink.first, same(older));
    expect(s.reader.integer('page'), 0);
  });
  test('drawing widths and colors are per instrument', () async {
    final s = NativeSession()..store = _MemoryStore();
    await s.send('tool', value: 'pencil');
    await s.send('ink', value: {'color': '#df9303', 'width': 1.5});
    await s.send('tool', value: 'eraser');
    await s.send('ink', value: {'width': 9.0});
    await s.send('tool', value: 'pencil');
    expect(s.reader['width'], 1.5);
    expect(s.reader['color'], '#df9303');
    await s.send('tool', value: 'eraser');
    expect(s.reader['width'], 9);
    s.dispose();
  });
  test('layout changes move only exact and unambiguous records', () {
    final state = {
      'marks': <String, dynamic>{'1:2': true},
      'edits': <String, dynamic>{'1': 'a'},
      'ink': <String, dynamic>{'1': []},
    };
    final old = [Section('one'), Section('two')];
    final moved = relocateSections(
      old,
      [Section('extra'), ...old],
      {'page': 1},
      state,
    )!;
    expect(moved.$1, 2);
    expect(moved.$2['marks'], {'2:2': true});
    expect(moved.$2['edits'], {'2': 'a'});
    expect(state['marks'], {'1:2': true});
    expect(
      relocateSections(old, [Section('two'), ...old], {'page': 1}, state),
      isNull,
    );
  });
  test('stanzas, embedded graphics, subtitles, prose and named notes retain boundaries', () {
    final archive = Archive();
    void add(String file, String text) =>
        archive.addFile(ArchiveFile.string(file, text));
    add(
      'META-INF/container.xml',
      '<container><rootfile full-path="package.opf"/></container>',
    );
    add(
      'package.opf',
      '<package><metadata><language>it-IT</language></metadata><manifest><item id="a" href="a.xhtml"/></manifest><spine><itemref idref="a"/></spine></package>',
    );
    add('a.xhtml', '''<h1>Title</h1><p class="subtitle">Section</p>
    <p>There
        are <img width="16" src="fig.jpg"/> two.</p>
    <div class="song"><span class="line">A</span>
      <span class="line">B</span></div>
    <p>Last <a role="doc-noteref" href="more.xhtml#ref">[1]</a></p>''');
    add('fig.jpg', 'unused');
    add(
      'more.xhtml',
      '<p><a name="ref"></a>Note<a role="doc-backlink" href="a.xhtml">↩</a></p>',
    );
    final section = EpubPackage(archive).chapters().single;
    expect(
      section.text,
      'Title\n\nSection\n\nThere are \uFFFC two.\n\nA\nB\n\nLast [1]',
    );
    expect(section.language, 'it-IT');
    expect(section.styles.where((s) => s['scale'] != null).length, 2);
    expect(
      section.styles.singleWhere((s) => s['note'] != null)['note'],
      'Note',
    );
    expect(
      section.styles.singleWhere((s) => s['image'] != null)['inline'],
      true,
    );
    final painter = layoutText(section, const TextStyle(fontSize: 20), 300);
    expect(painter.inlinePlaceholderBoxes!.single.toRect().width, 16);
    painter.dispose();
  });
  test(
    'nearby phrases can cross recognition batches and preserve word times',
    () {
      final index = Narration.build(
        ['skip ' * 220 + 'Città già lontana sul mare'],
        130000,
        [
          for (final (i, word) in [
            'citta',
            'gia',
            'lontana',
            'sul',
            'mare',
          ].indexed)
            {
              'start': 10 + i * .4,
              'words': [
                {'text': word, 'start': 10 + i * .4, 'end': 10.3 + i * .4},
              ],
            },
        ],
        {},
        [],
      );
      expect(index.evidence, [220, 221, 222, 223, 224]);
      expect(index.times[220], 10000);
    },
  );
  test(
    'embedded plates count as front matter and silence stays provisional',
    () {
      final sections = [
        '',
        '\uFFFC Title',
        'copyright ' * 39,
        'dedication ' * 27,
        'Chapter ' + ('story ' * 2600),
      ];
      final n = Narration.build(sections, 1200000, [], {
        'openingPauses': [
          [1, 2],
          [4, 5],
          [13, 16],
          [22, 25],
          [31, 34],
        ],
      }, []);
      expect(n.openingWord, 67);
      expect(n.following(5000), -1);
      expect(n.following(16000), 67);
      expect(n.following(36000, selected: 50, selectedAt: 36000), 50);
      expect(
        n.following(42500, selected: 50, selectedAt: 36000),
        n.following(42500),
      );
      expect(n.rank[67], 1);
      expect(n.evidence, isEmpty);
      for (int i = 1; i < n.times.length; i++)
        expect(n.times[i], greaterThanOrEqualTo(n.times[i - 1]));
    },
  );
}
