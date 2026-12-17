import 'dart:io';

import 'package:alessandria/main.dart';
import 'package:alessandria/documents.dart';
import 'package:alessandria/narration.dart';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Row;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  test('background priority clips retry after busy, are bounded, and reuse one speech job', () async {
    final s = NativeSession();
    final b = s.sound = {'id': 'sound', 'time': 150.0, 'duration': 600.0};
    s.reader = {'linked': 'sound', 'page': 0};
    s.speech.book = b;
    s.timing = Narration.build(['one two three'], 600000, [], {}, []);
    s.doc = ReaderDocument('', [Section('one two three')], true)
      ..pages = [const Leaf(0)];
    final requests = <double>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(s.channel, (
      call,
    ) async {
      expect(call.method, 'speech');
      expect(call.arguments['id'], 'sound');
      if (call.arguments['action'] == 'clip') {
        requests.add(call.arguments['center']);
        return requests.length > 1;
      }
      if (call.arguments['action'] == 'result') return '';
      fail('Unexpected action');
    });
    final speech = s.speech..prioritize(150);
    expect(speech.queued.length, inInclusiveRange(2, 5));
    await speech.refill(b, 0);
    await speech.refill(b, 0);
    await speech.refill(b, 0);
    expect(requests, [156, 156]);
    expect(speech.clip, isNotNull);
    s.dispose();
  });
  test('timing files reject uncertain cues and repeated passages', () {
    const ref = 'one two six ten now';
    final input = {
      'reference': ref,
      'cues': [
        for (int i = 0; i < 5; i++)
          {
            'offset': 4 * i,
            'endOffset': 4 * i + 3,
            'start': i,
            'end': i + .8,
            'confidence': .95,
          },
      ],
    };
    expect(checkCues(input, 'Hello ' + ref).first['offset'], 6);
    expect(() => checkCues(input, ref + ref), throwsFormatException);
    (input['cues'] as List)[2]['confidence'] = .2;
    expect(() => checkCues(input, ref), throwsFormatException);
  });
  test('a short audio excerpt cannot race through 10000 unrelated words', () {
    final n = Narration.build(
      ['Uno due tre ' + 'word ' * 10000],
      22000,
      [],
      {
        'spokenWordCorrections': [
          {'offset': 8, 'start': 9, 'word': 'tre'},
        ],
      },
      [],
    );
    expect(n.following(9000), 2);
    expect(n.following(22000), lessThan(50));
    expect(
      n.following(n.times[7830], selected: 7830, selectedAt: n.times[7830]),
      7830,
    );
    expect(
      n.following(
        n.times[7830] + 800,
        selected: 7830,
        selectedAt: n.times[7830],
      ),
      inInclusiveRange(7831, 7834),
    );
  });
  test(
    'MVP and measured word imports normalize numbers and preserve estimates',
    () async {
      final dir = Directory.systemTemp.createTempSync('alessandria-timestamps');
      try {
        final file = File('${dir.path}/test.json')
          ..writeAsStringSync(
            '{"paragraphs":[{"phrases":[{"words":[{"word":"two","start":"1","end":2,"estimated":true},{"word":"one","start":0,"end":1}]}]}]}',
          );
        final entry = (await parseAlignment(file.path)).single;
        expect(entry['text'], 'one two');
        expect(entry['start'], 0);
        expect(entry['end'], 2);
        expect(entry.rows('words').last['estimated'], true);
      } finally {
        dir.deleteSync(recursive: true);
      }
    },
  );
  testWidgets(
    'a single tap only toggles tools and double tap dispatches one seek',
    (t) async {
      final calls = <MethodCall>[];
      final s = NativeSession();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(s.channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      s.reader = {'linked': 'sound', 'chrome': false, 'tool': 'read'};
      s.sound = {'id': 'sound', 'duration': 3};
      s.state = {'ink': <String, dynamic>{}};
      final d = s.doc = ReaderDocument('', [Section('one two three')], true);
      s.timing = Narration.build(['one two three'], 3000, [], {}, []);
      await t.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 320,
              height: 480,
              child: LeafView(
                s,
                d,
                const Leaf(0, 0, 13),
                const TextStyle(fontSize: 20),
                const Size(320, 480),
              ),
            ),
          ),
        ),
      );
      await t.tapAt(const Offset(91, 12));
      await t.pump(const Duration(milliseconds: 410));
      expect(s.reader['chrome'], true);
      expect(calls, isEmpty);
      await t.tapAt(const Offset(91, 12));
      await t.pump(const Duration(milliseconds: 80));
      await t.tapAt(const Offset(91, 12));
      await t.pump();
      expect(s.reader['chrome'], false);
      expect(calls.single.arguments['action'], 'word');
      expect(calls.single.arguments['value'], 1000);
      await t.pump(const Duration(milliseconds: 80));
      await t.pumpWidget(const SizedBox());
      s.dispose();
    },
  );
  test('mixed poem, line breaks, cross-spine notes and styled prose survive EPUB parsing', () {
    final archive = Archive();
    void add(String file, String text) =>
        archive.addFile(ArchiveFile.string(file, text));
    add(
      'META-INF/container.xml',
      '<container><rootfile full-path="package.opf"/></container>',
    );
    add(
      'package.opf',
      '<package><manifest><item id="a" href="book/a.html"/></manifest><spine><itemref idref="a"/></spine></package>',
    );
    add(
      'book/a.html',
      '<p>First</p><div class="poetry"><div>Stella<br/>Luna</div><div>Notte</div></div><p>Last <a href="notes.html#fn1"><sup>1</sup></a></p>',
    );
    add('book/notes.html', '<aside id="fn1"><p>Nota in italiano.</p></aside>');
    final section = EpubPackage(archive).chapters().single;
    expect(section.text, contains('Stella\nLuna'));
    expect(section.text, contains('Notte'));
    expect(section.styles.any((s) => s['italic'] == true), isTrue);
    expect(
      section.styles.singleWhere((s) => s['note'] != null)['note'],
      'Nota in italiano.',
    );
  });
  test('passage and correction timings beat estimates, with no silent gap between pages', () {
    final index = Narration.build(
      ['Uno due tre', 'Quattro è qui'],
      6000,
      [],
      {
        'passages': [
          {
            'offset': 0,
            'text': 'Uno due tre',
            'start': 0,
            'end': 2.8,
            'anchors': [
              [4, 1.04, 1.3],
            ],
          },
        ],
        'spokenWordCorrections': [
          {'word': 'Quattro', 'offset': 13, 'start': 3.3},
        ],
      },
      [],
    );
    expect(index.times[1], 1040);
    expect(index.times[3], 3300);
    expect(index.at(3300), 3);
    expect(index.section(3), 1);
    expect(index.word(1, 2), 3);
    expect(index.word(1, 8), 4);
    expect(index.rank[1], greaterThan(1));
    expect(index.rank[4], 0);
    for (int i = 1; i < index.times.length; i++) {
      expect(index.times[i], greaterThan(index.times[i - 1]));
    }
  });
  test('recognized words recover after skipped text without replacing stronger evidence', () {
    final index = Narration.build(
      ['l’inizio qui una poesia mancante poi torna la voce'],
      9000,
      [
        {
          'start': 0,
          'end': 8,
          'words': [
            for (final (i, word) in [
              "l'inizio",
              'qui',
              'poi',
              'torna',
              'la',
              'voce',
            ].indexed)
              {'text': word, 'start': i < 2 ? i : i + 3, 'end': i + 1},
          ],
        },
      ],
      {
        'repairWindows': [
          {
            'cues': [
              {'offset': 9, 'word': 'qui', 'start': 1.32},
            ],
          },
        ],
      },
      [],
    );
    expect(index.times[1], 1320);
    expect(index.times[5], 5000);
    expect(index.rank[3], 0);
    expect(index.at(6200), 6);
  });
  test('linear memory index can seek anywhere in 100000 words', () {
    final track = Narration.build(
      List.filled(1000, 'lettura ' * 100),
      30000000,
      [],
      {},
      [],
    );
    expect(track.times.length, 100000);
    expect(track.word(999, 794), 99999);
    expect(track.at(29999999), 99999);
    expect(
      track.times.lengthInBytes +
          track.rank.lengthInBytes +
          track.starts.lengthInBytes +
          track.ends.lengthInBytes +
          track.bases.lengthInBytes,
      lessThan(1400000),
    );
  });
  test(
    'double tap seeks immediately and stale audio samples cannot detach it',
    () async {
      final calls = <MethodCall>[];
      final s = NativeSession();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(s.channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      s.reader = {'linked': 'sound', 'chrome': true};
      s.sound = {'id': 'sound', 'duration': 3};
      s.doc = ReaderDocument('', [Section('one two three')], true);
      s.timing = Narration.build(['one two three'], 3000, [], {}, []);
      s.seekWord(0, 5);
      s.seekWord(0, 10);
      expect(s.highlight.value, 2);
      expect(calls.map((x) => x.arguments['value']), [1000, 2000]);
      expect(calls.last.arguments['action'], 'word');
      Future<void> clock(int seq, int t) => s.receive(
        MethodCall('clock', {
          'id': 'sound',
          'ms': t,
          'length': 3000,
          'serial': seq,
          'paused': true,
          'seeking': false,
        }),
      );
      await clock(1, 1000);
      expect(s.highlight.value, 2);
      expect(s.audio.value['time'], 2);
      await clock(2, 2000);
      expect(s.highlight.value, 2);
      await s.media('toggle');
      expect(calls.last.arguments['action'], 'toggle');
      s.dispose();
    },
  );
  testWidgets(
    'measured text reflows around the same saved word at a larger size',
    (t) async {
      final section = Section('Lettura e musica. ' * 160);
      const size = Size(295, 460);
      final doc = ReaderDocument('', [section], true);
      for (final px in [16.0, 24.0, 32.0]) {
        doc.pages = paginate(
          section,
          0,
          size,
          TextStyle(fontSize: px, height: 1.55),
        );
        final p = doc.pages[doc.pageAt(0, 800)];
        expect(p.start, lessThanOrEqualTo(800));
        expect(p.end, greaterThan(800));
        expect(
          doc.pages.map((p) => section.text.substring(p.start, p.end)).join(),
          section.text,
        );
      }
    },
  );
  test('migration-shaped records persist annotations, source URIs and resume offsets', () async {
    final root = Directory.systemTemp.createTempSync('alessandria-test');
    try {
      final s = Store(root.path);
      final b = {
        'id': 'epub',
        'page': 4,
        'pageOffset': 117,
        'folderFile': {
          'tree': 'content://example/tree/test',
          'documentId': 'test',
        },
      };
      final data = {
        'marks': {'4:117': true},
        'edits': {'3': 'edited'},
        'ink': {
          '4': [
            {
              'tool': 'marker',
              'ranges': [
                [118, 120],
              ],
            },
          ],
        },
      };
      s.index = {
        'books': [b],
        'last': 'epub',
      };
      await s.save();
      await s.record(b, data);
      final next = Store(root.path);
      await next.load();
      expect(next.index.rows('books').single, b);
      expect(await next.details(b), data);
    } finally {
      root.deleteSync(recursive: true);
    }
  });
}
