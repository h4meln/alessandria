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
  testWidgets('highlight badges filter in book order without editing strokes', (
    tester,
  ) async {
    final s = NativeSession();
    addTearDown(s.dispose);
    s.doc = ReaderDocument('', [Section('first second third')], true)
      ..pages = [const Leaf(0)];
    final strokes = [
      {
        'color': '#3D8969',
        'ranges': [
          [13, 18],
        ],
      },
      {
        'color': '#B64F34',
        'ranges': [
          [0, 5],
        ],
      },
      {
        'ranges': [
          [6, 12],
        ],
      },
    ];
    s.state = {
      'ink': {'0': strokes},
    };
    final rows = await s.matches(true, '');
    expect(rows.map((e) => e['match']), ['first', 'second', 'third']);
    expect(rows.map((e) => e['color']), ['#b64f34', '#ffcd42', '#3d8969']);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => findInBook(context, s, highlights: true),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 · Red'), findsOneWidget);
    expect(find.text('Page 1 · Green'), findsOneWidget);
    expect(find.text('Page 1 · Yellow'), findsOneWidget);
    await tester.tap(find.text('Green · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 · Green'), findsOneWidget);
    expect(find.text('Page 1 · Red'), findsNothing);
    expect(find.text('Page 1 · Yellow'), findsNothing);
    expect(strokes.first['color'], '#3D8969');
    expect(strokes.last.containsKey('color'), isFalse);
    strokes.addAll(
      List.generate(
        305,
        (_) => {
          'color': '#b64f34',
          'ranges': [
            [0, 5],
          ],
        },
      ),
    );
    expect(await s.matches(true, ''), hasLength(308));
  });
  test(
    'moved repair windows recover a unique passage without rewriting it',
    () {
      const phrase = 'river cloud mountain wind shore evening';
      final cues = [
        for (final (i, word) in phrase.split(' ').indexed)
          {
            'word': word,
            'offset': phrase.indexOf(word),
            'start': i + 1.0,
            'end': i + 1.25,
          },
      ];
      final source = {
        'repairWindows': [
          {'ctc': true, 'cues': cues},
        ],
        'spokenWordCorrections': [
          {...cues[2], 'start': 3.14},
        ],
      };
      final track = Narration.build(['\n\n' + phrase], 9000, [], source, []);
      expect(track.times, [1000, 2000, 3140, 4000, 5000, 6000]);
      expect(track.rank[2], 10);
      expect(cues.first['offset'], 0);
      final repeated = Narration.build(
        ['\n\n' + phrase + '\n' + phrase],
        16000,
        [],
        source,
        [],
      );
      expect(repeated.evidence, isEmpty);
    },
  );

  test(
    'source-clock pauses correct premature words and keep manual timings',
    () {
      const text = 'river cloud. mountain wind shore evening';
      final words = [
        for (final (i, word) in text.replaceAll('.', '').split(' ').indexed)
          {
            'text': word,
            'start': [.1, .4, 1.3, 1.6, 3.8, 4.2][i],
          },
      ];
      final track = Narration.build(
        [text],
        5000,
        [
          {
            'words': words,
            'pauses': [
              [1.0, 3.0],
            ],
          },
        ],
        {
          'spokenWordCorrections': [
            {'word': 'shore', 'offset': text.indexOf('shore'), 'start': 3.7},
          ],
        },
        [],
      );
      expect(track.times[2], 3000);
      expect(track.rank[2], lessThan(2));
      expect(track.times[4], 3700);
      expect(track.following(2400), 1);
      expect(track.following(3000), 2);
      expect(track.times, orderedEquals(track.times.toList()..sort()));
    },
  );

  test('legacy capture pause times are relative to the clip origin', () {
    final track = Narration.build(
      ['zero one two three four five'],
      6000,
      [],
      {},
      [
        {
          'origin': 2.0,
          'result': {
            'pauses': [
              [.5, 1.5],
            ],
          },
        },
      ],
    );
    expect(track.times[1], lessThan(2000));
    expect(track.times[3], 3500);
    expect(track.evidence, isEmpty);
  });

  test('a free acoustic decode needs a compact, distinctive phrase', () {
    const phrase = 'river cloud mountain wind shore evening';
    final heard = [
      for (final (i, word) in phrase.split(' ').indexed)
        {'word': word, 'start': i + 1.0, 'end': i + 1.25},
    ];
    Narration read(List words, {bool repeat = false}) => Narration.build(
      [repeat ? '$phrase $phrase' : 'front ' * 1600 + phrase],
      900000,
      [],
      {
        'repairWindows': [
          {'ctc': true, 'decodedWords': words, 'cues': []},
        ],
      },
      [],
    );
    expect(read(heard.take(5).toList()).evidence, isEmpty);
    expect(read(heard, repeat: true).evidence, isEmpty);
    final recovered = read(heard);
    expect(recovered.evidence.length, 6);
    expect(recovered.following(3130), 1602);
    expect(recovered.rank[1602], 7);
  });

  test('unrelated opening words cannot give a word on page 950 a four-second timestamp', () {
    final sections = [
      'the book begins ' +
          ('here ' * 28000) +
          'distant coast ' +
          ('here ' * 12000),
    ];
    final n = Narration.build(
      sections,
      15000000,
      [
        {
          'start': 4,
          'end': 6,
          'words': [
            {'text': 'distant', 'start': 4},
            {'text': 'coast', 'start': 4.3},
          ],
        },
      ],
      {},
      [],
    );
    expect(n.evidence, isEmpty);
    expect(n.times[211], greaterThan(60000));
    expect(n.at(4200), lessThan(16));
  });
  test('a common word at the start is still found after thousands of later occurrences', () {
    final sections = [
      'the green lake sparkles in sunlight ' + ('the world ' * 3000),
    ];
    final n = Narration.build(
      sections,
      2500000,
      [
        {
          'start': 4,
          'end': 6,
          'words': [
            for (final entry in 'the green lake sparkles'.split(' ').indexed)
              {'text': entry.$2, 'start': 4 + entry.$1 * .45},
          ],
        },
      ],
      {},
      [],
    );
    expect(n.times[0], 4000);
    expect(n.evidence.toList(), [0, 1, 2, 3]);
  });
  test(
    'a provisional section resolves to the word being read before full layout',
    () {
      final d =
          ReaderDocument('', [Section('one'), Section('two three four')], true)
            ..measuring = true
            ..pages = [const Leaf(0, 0, 3), const Leaf(1)]
            ..measure = (i) => [Leaf(i, 0, 4), Leaf(i, 4, 10), Leaf(i, 10, 14)];
      expect(d.resolve(1, 11), 3);
      expect(d.pages[3].start, 10);
      expect(d.pageAt(1, 6), 2);
      expect(d.resolve(2, 7), 2);
      expect(d.pages.length, 4);
    },
  );
  test(
    'a page boundary between taps must not detach the selected word',
    () async {
      final s = NativeSession();
      final calls = <MethodCall>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(s.channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      s.reader = {'linked': 'sound', 'page': 0};
      s.current = {'id': 'text'};
      s.sound = {'id': 'sound', 'duration': 3};
      s.state = {'marks': <String, dynamic>{}};
      s.audio.value = {'paused': true};
      s.doc = ReaderDocument('', [Section('one two three')], true)
        ..pages = [const Leaf(0, 0, 8), const Leaf(0, 8, 13)];
      s.timing = Narration.build(['one two three'], 3000, [], {}, []);
      s.sample = s.timing!.times[2] - 100;
      s.syncTime();
      expect(s.highlight.value, 1);
      s.retainTouchedPage();
      s.sample = s.timing!.times[2] + 30;
      s.syncTime();
      expect(s.reader['page'], 0);
      expect(s.highlight.value, 1);
      s.seekWord(0, 2);
      expect(calls.single.arguments['value'], 0);
      expect(s.highlight.value, 0);
      s.dispose();
    },
  );
  test('sampled words and newer acoustic repairs survive migration', () {
    final n = Narration.build(
      ['one two three four five six'],
      6000,
      [],
      {
        'sampledTranscript': [
          {
            'start': 0,
            'words': [
              for (final (i, w) in 'one two three four'.split(' ').indexed)
                {'text': w, 'start': .2 + i, 'end': .8 + i},
            ],
          },
        ],
        'repairWindows': [
          for (final time in [1.4, 1.52])
            {
              'ctc': true,
              'cues': [
                {'offset': 4, 'word': 'two', 'start': time},
              ],
            },
          {
            'cues': [
              {'offset': 4, 'word': 'two', 'start': 1.32},
            ],
          },
          {
            'fillOnly': true,
            'cues': [
              {'offset': 8, 'word': 'three', 'start': 2.61},
            ],
          },
        ],
      },
      [],
    );
    expect(n.times.take(5), [200, 1520, 2200, 3200, 3800]);
    expect(n.evidence, [0, 1, 2, 3]);
    expect(n.rank[4], 0);
  });
  test('long words and paragraph breaks get more estimated time', () {
    final n = Narration.build(
      ['a story.\n\nA complicated beginning'],
      4000,
      [],
      {},
      [],
    );
    expect(n.times[2] - n.times[1], greaterThan(n.times[1]));
    expect(n.times[4] - n.times[3], greaterThan(n.times[3] - n.times[2]));
    expect(n.evidence, isEmpty);
  });
  test('an updated estimate keeps advancing from the word that was tapped', () {
    final t = Narration.build(
      ['one two three four five six seven eight'],
      8000,
      [],
      {},
      [],
    );
    expect(t.following(1220, selected: 3, selectedAt: 1200), 3);
    expect(t.following(2500, selected: 3, selectedAt: 1200), 4);
    expect(t.following(3500, selected: 3, selectedAt: 1200), 5);
  });
  test('pause spans and saved omissions never displace a measured word', () {
    final t = Narration.build(
      ['one two three four five six seven eight'],
      8000,
      [],
      {
        'omissions': [
          {'word': 'six', 'offset': 24, 'endOffset': 27},
        ],
        'repairWindows': [
          {
            'pauses': [
              [.5, 1.3],
              [2.5, 3.8],
            ],
            'cues': [
              {'word': 'four', 'offset': 14, 'start': 3},
            ],
          },
        ],
      },
      [],
    );
    expect(t.times[1], greaterThanOrEqualTo(1300));
    expect(t.times[3], 3000);
    expect(t.times[5], t.times[6]);
    expect(t.following(t.times[5]), 6);
  });
  test('spoken credits may skip plates and short legal pages, without claiming verified timing', () {
    final sections = [
      '',
      'Title',
      '',
      'Author',
      'legal ' * 70,
      '',
      'dedication ' * 24,
      'Chapter ' + ('story ' * 3000),
    ];
    final pauses = [
      [1, 2],
      [4, 5],
      [13, 16],
      [22, 25],
    ];
    final n = Narration.build(sections, 1200000, [], {
      'openingPauses': pauses,
    }, []);
    expect(n.times[96], 16000);
    expect(n.evidence, isEmpty);
    expect(n.at(16000), 96);
    expect(openingSection(['ordinary ' * 230, ...sections]), isNull);
    final measured = Narration.build(sections, 1200000, [], {
      'openingPauses': pauses,
      'spokenWordCorrections': [
        {'word': 'Chapter', 'offset': n.starts[96], 'start': 41},
      ],
    }, []);
    expect(measured.times[96], 41000);
    expect(measured.evidence, [96]);
  });
  test(
    'a priority clip stretched across breaths loses only its drifting tail',
    () {
      final words = List.generate(3000, (i) => 'word$i');
      final sections = [
        '',
        'Title',
        '',
        'Author',
        'legal ' * 70,
        'dedication ' * 24,
        words.join(' '),
      ];
      final pauses = [
        [1, 2],
        [4, 5],
        [13, 16],
        [22, 23],
        [27, 28],
        [33, 34],
        [39, 40],
        [45, 46],
        [55, 56],
        [63, 64],
      ];
      final link = {'openingPauses': pauses};
      final initial = Narration.build(sections, 1200000, [], link, []);
      final first = initial.openingWord + 22;
      expect(initial.openingWord, 96);
      final clip = {
        'segments': [
          {
            'words': [
              for (int i = 0; i < 20; i++)
                {
                  'word': words[22 + i],
                  'start':
                      initial.times[first + i] / 1000 +
                      (i < 10 ? 0.0 : (i - 9) * .45),
                },
            ],
          },
        ],
      };
      final updated = Narration.build(sections, 1200000, [], link, [clip]);
      expect(updated.rank[first + 4], 3);
      expect(updated.times[first + 4], initial.times[first + 4]);
      expect(updated.rank[first + 19], lessThan(2));
      expect(
        (updated.times[first + 19] - initial.times[first + 19]).abs(),
        lessThan(1000),
      );
      expect(updated.evidence, isNot(contains(first + 19)));
      final manual = Narration.build(
        sections,
        1200000,
        [],
        {
          ...link,
          'spokenWordCorrections': [
            {
              'offset': initial.starts[first + 19],
              'word': words[41],
              'start': (initial.times[first + 19] + 4200) / 1000,
            },
          ],
        },
        [clip],
      );
      expect(manual.times[first + 19], initial.times[first + 19] + 4200);
    },
  );
  test('repeated silence windows refine only estimates between later anchors', () {
    const passage =
        'begin one two three. Blue gray red. Four five six. Seven eight nine. Stop';
    final gaps = [
      [202.1, 203.0],
      [204.1, 205.0],
      [206.1, 207.0],
      [208.1, 209.0],
    ];
    Narration build(List pauses) => Narration.build(
      [passage],
      211000,
      [],
      {
        'spokenWordCorrections': [
          {'word': 'begin', 'offset': 0, 'start': 201.0},
          {'word': 'Stop', 'offset': passage.indexOf('Stop'), 'start': 209.8},
        ],
        'repairWindows': [
          {'pauses': pauses},
        ],
      },
      [],
    );
    final single = build(gaps), repeated = build([...gaps.reversed, ...gaps]);
    expect(repeated.times, single.times);
    expect(single.times.first, 201000);
    expect(single.times.last, 209800);
    expect(single.evidence, [0, 13]);
    expect(single.times[4], 203000);
    expect(single.times[7], 205000);
    expect(single.times[10], 207000);
    for (int i = 1; i < single.times.length; i++) {
      expect(single.times[i], greaterThanOrEqualTo(single.times[i - 1]));
    }
  });
  test('storage uses binary sizes for private files', () {
    expect(storageAmount(0), '0 B');
    expect(storageAmount(3 * 1024 * 1024), '3.00 MiB');
    expect(storageAmount(7 * 1024 * 1024 * 1024), '7.00 GiB');
  });
  test('background priority clips retry after busy, are bounded, and reuse one speech job', () async {
    final s = NativeSession();
    final b = s.sound = {'id': 'sound', 'time': 150.0, 'duration': 600.0};
    s.reader = {'linked': 'sound', 'page': 0};
    s.speech.book = b;
    s.timing = Narration.build(['one two three'], 600000, [], {}, []);
    s.doc = ReaderDocument('', [Section('one two three')], true)
      ..pages = [const Leaf(0)];
    final requests = <double>[];
    final ahead = <double>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(s.channel, (
      call,
    ) async {
      expect(call.method, 'speech');
      expect(call.arguments['id'], 'sound');
      if (call.arguments['action'] == 'clip') {
        requests.add(call.arguments['center']);
        return requests.length > 1;
      }
      if (call.arguments['action'] == 'append') {
        expect(call.arguments['after'], isNotEmpty);
        ahead.add(call.arguments['center']);
        return true;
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
    expect(ahead, [172, 188]);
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
      expect(calls.single.arguments['value'], s.timing!.times[1]);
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
      '<p>First</p><div class="poetry"><div>Stella<br/>Luna</div><div>Notte</div></div>'
          '<blockquote class="calibre_10"><blockquote class="calibre_11">'
          '<span class="italic">River, carry my song</span></blockquote>'
          '<blockquote><span class="italic">Across the valley</span></blockquote></blockquote>'
          '<p>Last <a href="notes.html#fn1"><sup>1</sup></a></p>',
    );
    add('book/notes.html', '<aside id="fn1"><p>Nota in italiano.</p></aside>');
    final section = EpubPackage(archive).chapters().single;
    expect(section.text, contains('Stella\nLuna'));
    expect(section.text, contains('Notte'));
    expect(
      section.text,
      contains('River, carry my song\n\nAcross the valley\n\nLast'),
    );
    expect(
      EpubPackage(archive).chapters(legacy: true).single.text,
      isNot(contains('River,')),
    );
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
      s.timing = Narration.build(
        ['one two three'],
        3000,
        [],
        {
          'spokenWordCorrections': [
            {'word': 'two', 'offset': 4, 'start': 1},
            {'word': 'three', 'offset': 8, 'start': 2},
          ],
        },
        [],
      );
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
