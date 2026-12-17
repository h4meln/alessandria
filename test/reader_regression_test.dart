import 'package:alessandria/main.dart';
import 'package:alessandria/documents.dart';
import 'package:alessandria/narration.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Row;

class _MemoryStore extends Store {
  _MemoryStore() : super('.');
  @override
  Future<void> save() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
      await t.tapAt(const Offset(170, 200));
      await t.pump();
      expect(s.reader.flag('chrome'), true);
      await t.pumpWidget(const SizedBox());
      s.dispose();
    },
  );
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
      expect(n.rank[67], 1);
      expect(n.evidence, isEmpty);
      for (int i = 1; i < n.times.length; i++)
        expect(n.times[i], greaterThanOrEqualTo(n.times[i - 1]));
    },
  );
}
