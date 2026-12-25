import 'dart:typed_data';

import 'package:alessandria/documents.dart'
    show Section, BookParagraph, ParagraphFormat;
import 'package:material_ui/material_ui.dart';
import 'package:alessandria/main.dart';
import 'package:alessandria/narration.dart';
import 'package:flutter/services.dart' show MethodCall;
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore extends Store {
  _MemoryStore() : super('');
  @override
  Future<void> save() async {}
}

class _SeekSession extends NativeSession {
  final commands = <Data>[];
  final appends = <Data>[];
  final probes = <int>[];
  bool emptyProbes = false;
  String result = '';
  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    if (op == 'media') commands.add(args);
    if (emptyProbes && op == 'speech' && args['action'] == 'compact') {
      probes.add(args.integer('center'));
      return [];
    }
    if (op == 'speech' && args['action'] == 'append') {
      appends.add(args);
      return true;
    }
    if (op == 'speech' && args['action'] == 'clip') {
      commands.add(args);
      return true;
    }
    if (op == 'speech' && args['action'] == 'result') return result;
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final text = List.generate(
    1200,
    (i) => 'word${i.toString().padLeft(4, '0')}',
  ).join(' ');
  Narration clock([int? first, int time = 0]) => Narration.build(
    [text],
    480000,
    [],
    {
      'repairWindows': [
        if (first != null)
          {
            'located': true,
            'cues': [
              for (int i = first; i < first + 16; i++)
                {
                  'word': text.substring(i * 9, i * 9 + 8),
                  'offset': i * 9,
                  'start': (time + (i - first) * 400) / 1000,
                },
            ],
          },
      ],
    },
    [],
  );
  _SeekSession session({bool compact = true}) {
    final s = _SeekSession()..store = _MemoryStore();
    s.prefs = {'compactAlignment': compact};
    s.reader = {'linked': 'sound', 'chrome': false, 'page': 0, 'tool': 'read'};
    s.sound = {'id': 'sound', 'duration': 480};
    s.current = {'id': 'text'};
    s.doc = ReaderDocument('', [Section(text)], true)..pages = [const Leaf(0)];
    s.timing = clock();
    s.speech.book = s.sound;
    addTearDown(s.dispose);
    return s;
  }

  test(
    'normal rolling checks preserve the audio search that located the passage',
    () {
      List saved = [];
      Data window(int bucket, {bool recovered = false}) => {
        'bookId': 'book',
        'bucket': bucket,
        if (recovered) 'recovered': true,
      };
      saved = LocalRepairs.keepWindows(saved, window(20, recovered: true));
      for (int i = 20; i < 70; i++) {
        saved = LocalRepairs.keepWindows(saved, window(i));
        if (i == 20) expect(saved, hasLength(2));
      }
      expect(saved, hasLength(32));
      expect(saved.first['recovered'], isTrue);
      expect(saved.last['bucket'], 69);
      saved = LocalRepairs.keepWindows(saved, window(20, recovered: true));
      expect(saved, hasLength(32));
      expect(saved.last['recovered'], isTrue);
    },
  );

  test(
    'a rolling recovery includes the approaching speech at a bucket edge',
    () {
      expect(LocalRepairs.recoveryCenter(104, 111900, 1, 200), 121);
      expect(LocalRepairs.recoveryCenter(104, 111900, .5, 200), 116);
      expect(LocalRepairs.recoveryCenter(104, 111900, 2, 200), 121);
      expect(LocalRepairs.recoveryCenter(104, 111900, 1, 124), 112);
      expect(LocalRepairs.recoveryCenter(136, 111900, 1, 200), 136);
    },
  );

  Future<void> clockEvent(
    _SeekSession s,
    int serial,
    int t, {
    bool paused = true,
  }) => s.receive(
    MethodCall('clock', {
      'id': 'sound',
      'ms': t,
      'length': 480000,
      'serial': serial,
      'paused': paused,
      'seeking': false,
    }),
  );

  test(
    'unmatched audio pauses once and resumes only at the stopped phrase',
    () async {
      final s = session();
      s.audioInfo({'paused': false});
      s.sample = 281400;
      s.highlight.value = 42;
      s.syncTime();
      expect(s.commands.single['action'], 'pause');
      expect(s.highlight.value, -1);
      expect(s.repairs.holding, isTrue);
      final owner = s.serial;
      s.timing = clock(594, 279000);
      s.syncTime(); // even a matching clip must wait for the real pause
      expect(s.commands, hasLength(1));
      await clockEvent(s, owner - 1, 281400, paused: false);
      expect(s.commands, hasLength(1));
      s.timing = clock(594, 245000);
      await clockEvent(s, owner, 281430);
      expect(s.repairs.holding, isTrue);
      expect(s.highlight.value, -1);
      expect(s.reader['page'], 0);
      s.timing = clock(594, 279000);
      s.syncTime();
      expect(s.commands.map((v) => v['action']), ['pause', 'play']);
      expect(s.highlight.value, 600);
      expect(s.repairs.holding, isFalse);
      expect(s.sample, 281430);
      await clockEvent(s, owner, 281430, paused: false);
      expect(s.commands, hasLength(2));
      await clockEvent(s, owner, 286500, paused: false);
      expect(s.commands.last['action'], 'pause');
      expect(s.highlight.value, -1);
    },
  );

  test(
    'a completed or paused transcript never silently falls back to audio only',
    () async {
      for (final compact in [false, true]) {
        final s = session(compact: compact);
        s.speech.book = null;
        s.sound!['transcriptionPaused'] = true;
        s.prefs['autoSpeech'] = false;
        s.audioInfo({'paused': false});
        s.sample = 149854;
        s.syncTime();
        expect(s.commands.single['action'], 'pause');
        await clockEvent(s, s.serial, 149854);
        expect(s.repairs.holding, isTrue);
        expect(s.audio.value.flag('matchUnavailable'), !compact);
        expect(s.speech.book, isNull);
        expect(s.highlight.value, -1);
        expect(s.commands, hasLength(1));
        if (compact) {
          s.timing = clock(430, 147454);
          s.syncTime();
          expect(s.highlight.value, 436);
          expect(s.speech.book, isNull);
          expect(s.commands.last['action'], 'play');
        } else {
          s.repairs.listenOnly();
          expect(s.following, isFalse);
          expect(s.commands.last['action'], 'play');
        }
      }
    },
  );

  test(
    'page browsing pauses the decoder, a new tap supersedes that pause',
    () async {
      final s = session();
      s.state = {'marks': <String, dynamic>{}};
      s.doc!
        ..measuring = true
        ..pages = [const Leaf(0, 0, 4500), const Leaf(0, 4500, 10799)];
      s.audioInfo({'paused': false});
      s.highlight.value = 126;
      s.timing = clock(594, 279000);
      s.turnPage(true);
      final oldSerial = s.serial;
      expect(s.following, isFalse);
      expect(s.highlight.value, -1);
      expect(s.reader['page'], 1);
      expect(s.audio.value.flag('paused'), isTrue);
      expect(s.commands.single['action'], 'pause');
      s.seekWord(0, 600 * 9);
      expect(s.commands.last['action'], 'word');
      expect(s.commands.last['bufferWord'], isNull);
      await clockEvent(s, oldSerial, 29000);
      expect(s.highlight.value, 600);
      expect(s.sample, 281400);
      await clockEvent(s, s.serial, 281800, paused: false);
      expect(s.highlight.value, 601);
      expect(s.following, isTrue);
    },
  );

  test(
    'automatic page turns keep a verified passage playing across leaves',
    () {
      final s = session();
      s.state = {'marks': <String, dynamic>{}};
      s.doc!
        ..measuring = true
        ..pages = [const Leaf(0, 0, 5400), const Leaf(0, 5400, 10799)];
      s.audioInfo({'paused': false});
      s.timing = clock(594, 279000);
      for (final i in [598, 599, 600, 601, 602]) {
        s.sample = s.timing!.times[i];
        s.syncTime();
        expect(s.reader['page'], i < 600 ? 0 : 1);
        expect(s.highlight.value, i);
      }
      expect(s.commands, isEmpty);
    },
  );

  test(
    'a completed audio check survives a delayed Android seek acknowledgement',
    () async {
      final s = session();
      s.seekWord(0, 600 * 9);
      final q = s.repairs.active!;
      q.center = 280000;
      q.waiting = true;
      s.timing = clock(594, 279000);
      s.repairs.reconcile(s.timing!, q);
      expect(s.commands, hasLength(1));
      await clockEvent(s, s.serial, q.initial);
      expect(s.commands, hasLength(2));
      expect(s.commands.last['value'], 281400);
      expect(s.repairs.checking, isFalse);
      expect(s.highlight.value, 600);
    },
  );

  test('no worker and no verified word prepare a silent seek with an explicit choice', () async {
    final s = session(compact: false);
    s.speech.book = null;
    s.seekWord(0, 600 * 9);
    expect(s.commands.single['bufferWord'], isTrue);
    expect(s.audio.value.flag('matchUnavailable'), isTrue);
    await clockEvent(s, s.serial, s.pinnedAt);
    expect(s.commands, hasLength(1));
    expect(s.highlight.value, 600);
    s.repairs.cancelWaiting();
    expect(s.audio.value.flag('matchUnavailable'), isFalse);
    expect(s.highlight.value, -1);
  });

  test('narrow refinements seek instantly only inside a located phrase', () {
    final s = session();
    final index = s.timing = clock(594, 279000);
    index.rank.fillRange(598, 603, 5);
    expect(s.repairs.needsCheck(index, 600), isFalse);
    index.rank.fillRange(594, 610, 5);
    expect(s.repairs.needsCheck(index, 600), isTrue);
  });

  test('the current page is exact once earlier sections are measured', () {
    final d = ReaderDocument('', [Section(text), Section(text)], true)
      ..measuring = true
      ..pages = [const Leaf(0), const Leaf(1, 0, 50), const Leaf(1, 50, 100)];
    expect(d.pageNumber(2), isNull);
    d.measuredStarts.addAll([0, 8]);
    expect(d.pageNumber(2), 10);
    expect(d.pageNumber(0), 1);
  });

  testWidgets(
    'a narrow reader always shows a number, including during reflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final s = session();
      s.reader = {
        'ready': true,
        'chrome': true,
        'text': true,
        'tool': 'read',
        'page': 4,
        'count': 363,
      };
      final doc = s.doc!..measuring = true;
      doc.pages = [for (int i = 0; i < 5; i++) Leaf(0, i * 40, i * 40 + 40)];
      Future<void> draw() => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: ReaderOverlay(s))),
      );
      await draw();
      expect(find.text('≈5'), findsOneWidget);
      expect(find.text('Page'), findsNothing);
      doc.measuredStarts.add(0);
      await draw();
      expect(find.text('5'), findsOneWidget);
      doc.measuring = false;
      s.reader['count'] = 1388;
      await draw();
      expect(find.text('5 / 1388'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'cold play scans past omitted print and waits for a verified phrase',
    () async {
      final s = session(compact: false);
      s.audioInfo({'paused': true});
      s.state = {'marks': <String, dynamic>{}};
      s.doc!.pages = [const Leaf(0, 0, 4500), const Leaf(0, 4500, 10799)];
      await s.media('play');
      await clockEvent(s, s.serial, 0);
      expect(
        s.repairs.heldClip,
        isNull,
        reason: 'cold play shares the initial sequential window',
      );
      await s.speech.refill(s.sound!, s.speech.epoch);
      expect(s.commands.where((c) => c['action'] == 'clip'), isEmpty);
      s.speech.through = 12;
      expect(s.repairs.heldClip, isNull);
      expect(s.repairs.findingOpening, isTrue);
      final index = Narration.build(
        [text],
        480000,
        [
          {
            'words': [
              for (int i = 0; i < 16; i++)
                {
                  'text': text.substring((610 + i) * 9, (610 + i) * 9 + 8),
                  'start': 62 + i * .37,
                  'end': 62 + i * .37 + .3,
                },
            ],
          },
        ],
        {},
        [],
      );
      expect(index.spokenOpening, 610);
      s.timing = index;
      s.syncTime();
      expect(s.readingMap!.opening(0), isNull);
      expect(
        s.commands,
        hasLength(1),
        reason: 'do not jump to a later cached seek',
      );
      expect(s.highlight.value, -1);
      s.repairs.scannedOpening(72);
      expect(s.readingMap!.opening(0)?.word, 610);
      s.syncTime();
      expect(s.repairs.openingBufferMs, 62000);
      expect(s.repairs.buffering, isTrue);
      expect(s.sample, 0);
      expect(s.highlight.value, -1);
      s.repairs.playBuffered();
      expect(s.commands.last['action'], 'word');
      expect(s.commands.last['value'], 62000);
      expect(s.highlight.value, 610);
      expect(s.reader.integer('page'), 1);
      expect(s.repairs.holding, isFalse);
    },
  );

  test(
    'a missed name does not cut the first measured clause off a sentence',
    () {
      Narration opening(String separator) => Narration.build(
        [text.replaceRange(607 * 9 - 1, 607 * 9, separator)],
        480000,
        [
          {
            'words': [
              for (int i = 600; i < 628; i++)
                if (i < 607 || i >= 614)
                  {
                    'text': text.substring(i * 9, i * 9 + 8),
                    'start': 17 + (i - 600) * .43,
                    'end': 17.3 + (i - 600) * .43,
                  },
            ],
          },
        ],
        {},
        [],
      );
      final joined = opening(', ');
      expect(joined.spokenOpening, 600);
      expect(joined.rank[610], lessThan(2));
      expect(opening('. ').spokenOpening, 614);
      expect(opening('\n\n').spokenOpening, 614);
    },
  );

  test(
    'silence can retime an opening without discarding the recognized phrase',
    () {
      final s = session(compact: false);
      final index = Narration.build(
        [text],
        480000,
        [
          {
            'pauses': [
              [17.06, 20.18],
            ],
            'words': [
              for (int i = 0; i < 32; i++)
                {
                  'text': text.substring((610 + i) * 9, (610 + i) * 9 + 8),
                  'start': 17 + i * .47,
                  'end': 17.4 + i * .47,
                },
            ],
          },
        ],
        {},
        [],
      );
      expect(index.spokenOpening, 610);
      expect(index.rank[610], greaterThanOrEqualTo(3));
      expect(index.rank[611], 1, reason: 'timing moved after the pause');
      expect(s.repairs.firstGap(index, 17000, 22000, continuous: true), isNull);
    },
  );

  test('cold play fills from the first speech and starts only once', () async {
    final s = session(compact: false);
    s.audioInfo({'paused': true});
    s.state = {'marks': <String, dynamic>{}};
    await s.media('play');
    await clockEvent(s, s.serial, 0);
    Narration batch(int n) => Narration.build(
      [text],
      480000,
      [
        {
          'words': [
            for (int i = 0; i < n; i++)
              {
                'text': text.substring((610 + i) * 9, (610 + i) * 9 + 8),
                'start': 17 + i * .4,
                'end': 17.3 + i * .4,
              },
          ],
        },
      ],
      {},
      [],
    );
    s.speech.through = 40;
    s.timing = batch(57);
    s.syncTime();
    expect(s.repairs.openingBufferMs, 17000);
    expect(s.audio.value.integer('bufferSeconds'), inInclusiveRange(21, 24));
    s.speech.buffer();
    expect(
      s.speech.queued,
      isEmpty,
      reason: 'do not preempt the sequential decoder',
    );
    expect(s.commands.where((c) => c['action'] == 'word'), isEmpty);
    s.speech.through = 68;
    s.timing = batch(126);
    s.syncTime();
    s.syncTime();
    expect(
      s.commands.where((c) => c['action'] == 'word').single['value'],
      17000,
    );
    expect(s.repairs.openingBufferMs, isNull);
    expect(s.repairs.holding, isFalse);
    expect(s.highlight.value, 610);
  });

  test(
    'a cancelled opening search cannot jump when a result arrives',
    () async {
      final s = session(compact: false);
      s.audioInfo({'paused': true});
      await s.media('play');
      await clockEvent(s, s.serial, 0);
      s.repairs.cancelWaiting();
      s.repairs.scannedOpening(75);
      s.timing = clock(300, 18000)..spokenOpening = 300;
      s.syncTime();
      expect(s.commands, hasLength(1));
      expect(s.highlight.value, -1);
    },
  );

  testWidgets('empty compact opening probes scan forward until cancelled', (
    t,
  ) async {
    final s = session()..emptyProbes = true;
    s.audioInfo({'paused': true});
    await s.media('play');
    await clockEvent(s, s.serial, 0);
    for (int i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 155));
    }
    expect(s.probes, [12, 28, 44, 60, 76]);
    expect(s.repairs.findingOpening, isTrue);
    expect(s.highlight.value, -1);
    expect(s.commands.single['action'], 'pause');
    s.repairs.cancelWaiting();
    await t.pump(const Duration(seconds: 1));
    expect(s.probes, hasLength(5));
  });

  test(
    'a repeated line or estimated-only words cannot authorize a chapter jump',
    () {
      const phrase =
          'the bright harbour stands beyond the silent northern waters';
      for (final estimated in [false, true]) {
        final index = Narration.build(
          [estimated ? phrase : '$phrase. $phrase.'],
          60000,
          [
            {
              'words': [
                for (final (i, word) in phrase.split(' ').indexed)
                  {
                    'word': word,
                    'start': 5 + i * .4,
                    'end': 5.3 + i * .4,
                    'estimated': estimated,
                  },
              ],
            },
          ],
          {},
          [],
        );
        expect(index.spokenOpening, -1);
      }
    },
  );

  test(
    'only explicit play from zero can join a verified printed opening',
    () async {
      for (final cold in [true, false]) {
        final s = session();
        s.audioInfo({'paused': cold});
        if (cold) {
          await s.media('play');
        } else {
          await s.media('seek', 0);
        }
        final serial = s.serial;
        s.timing = clock(110, 20460)..openingWord = 108;
        await clockEvent(s, serial, 0);
        if (cold) {
          expect(s.commands.last['action'], 'word');
          expect(s.commands.last['value'], 20460);
          expect(s.highlight.value, 110);
          expect(s.repairs.holding, isFalse);
        } else {
          expect(s.commands, hasLength(1));
          expect(s.highlight.value, -1);
          expect(s.repairs.holding, isTrue);
        }
      }
    },
  );

  test(
    'a distant chapter or an unverified opening cannot skip credits',
    () async {
      for (final first in [110, 600]) {
        final s = session();
        s.audioInfo({'paused': true});
        await s.media('play');
        s.timing = clock(first, 20460)..openingWord = 108;
        if (first == 110) s.timing!.rank.fillRange(110, 126, 4);
        await clockEvent(s, s.serial, 0);
        expect(s.commands, hasLength(1));
        expect(s.repairs.holding, isTrue);
      }
    },
  );

  test('a short missing word starts after the measured sentence pause', () {
    const sample =
        'alpha bravo charlie delta echo gesserit. Così, proseguiamo la storia qui';
    final words = wordExpression.allMatches(sample).toList();
    Narration narration({bool observed = false}) => Narration.build(
      [sample],
      50000,
      [],
      {
        'repairWindows': [
          {
            'located': true,
            'pauses': [
              [32.8, 33.62],
            ],
            'cues': [
              for (final e in [
                29.0,
                29.9,
                30.5,
                31.0,
                31.6,
                32.14,
                33.57,
                33.90,
                34.4,
                34.6,
                35.0,
              ].indexed)
                if (observed || e.$1 != 6)
                  {
                    'word': words[e.$1].group(0),
                    'offset': words[e.$1].start,
                    'start': e.$2,
                  },
            ],
          },
        ],
      },
      [],
    );
    final t = narration();
    expect(t.times[6], 33620);
    expect(t.rank[6], lessThan(2));
    expect(t.times[5], 32140);
    expect(t.times[7], 33900);
    final verified = narration(observed: true);
    expect(verified.times[6], 33570);
    expect(verified.rank[6], 9);
  });

  test('a slider jump prepares a paused destination and never follows a stale clock', () async {
    final s = session();
    s.audioInfo({'paused': false});
    s.highlight.value = 599;
    await s.media('seek', 281400);
    expect(s.commands.single['bufferWord'], true);
    expect(s.highlight.value, -1);
    await clockEvent(s, s.serial, 281410);
    expect(s.commands, hasLength(1));
    expect(s.repairs.holding, isTrue);
    s.timing = clock(594, 279000);
    s.syncTime();
    expect(s.commands.last['action'], 'play');
    expect(s.highlight.value, 600);
  });

  test(
    'an old match cannot resume a user pause, page turn or replacement seek',
    () async {
      for (final action in ['pause', 'page', 'seek', 'cancel']) {
        final s = session();
        s.audioInfo({'paused': false});
        s.sample = 281400;
        s.syncTime();
        await clockEvent(s, s.serial, 281400);
        if (action == 'page') {
          s.state = {'marks': <String, dynamic>{}};
          s.doc!.measuring = true;
          s.jump(0);
        } else if (action == 'cancel') {
          s.repairs.cancelWaiting();
        } else {
          await s.media(action, 45000);
        }
        s.timing = clock(594, 279000);
        s.syncTime();
        expect(s.repairs.holding, isFalse);
        expect(s.commands.where((v) => v['action'] == 'play'), isEmpty);
      }
    },
  );

  test('a narrow supported gap may follow but an isolated word may not', () {
    final s = session();
    final index = clock(594, 279000);
    index.rank[600] = 0;
    expect(s.repairs.supports(index, 600, 281400), isTrue);
    expect(s.repairs.supports(index, 605, 290000), isFalse);
    index.rank.fillRange(597, 602, 0);
    expect(s.repairs.supports(index, 600, 281400), isTrue);
    index.rank.fillRange(602, 606, 0);
    expect(s.repairs.supports(index, 600, 281400), isFalse);
    index.rank.fillRange(594, 610, 0);
    index.rank[600] = 9;
    expect(s.repairs.supports(index, 600, 281400), isFalse);
  });

  test(
    'short rapid speech needs two surrounding runs to follow across a name',
    () {
      final s = session(compact: false);
      final t = clock(594, 279000);
      t.rank.fillRange(597, 605, 0);
      expect(s.repairs.firstGap(t, 279800, 283400), isNull);
      expect(s.repairs.needsCheck(t, 600), isFalse);
      expect(t.timedWord(600, minimumRank: 3), isFalse);
      expect(t.rank[600], 0);
      t.rank[606] = 0;
      expect(s.repairs.supports(t, 600, 281400), isFalse);
      t.rank[606] = 9;
      t.times[605]++;
      expect(s.repairs.supports(t, 600, 281400), isFalse);
    },
  );

  test('a repeated line is located by the next sentence across segments', () {
    final line = 'la voce dice che la strada per la grande valle finisce qui'
        .split(' ');
    final next = 'poi riparte verso nord con tutti gli amici'.split(' ');
    final book = [
      ...line,
      ...'dove comincia invece un altro lungo viaggio'.split(' '),
      ...line,
      ...next,
    ];
    Narration probe(List<String> tail) {
      final words = [...line, ...tail];
      final rows = [
        for (int j = 0; j < words.length; j++)
          {'text': words[j], 'start': 1 + j * .4, 'end': 1.35 + j * .4},
      ];
      return Narration.build(
        [book.join(' ')],
        20000,
        [],
        {},
        [
          {
            'segments': [
              {'words': rows.take(line.length).toList()},
              {'words': rows.skip(line.length).toList()},
            ],
          },
        ],
      );
    }

    final hit = probe(['eh', ...next]);
    final second = book.length - next.length - line.length;
    expect(hit.rank[0], lessThan(3));
    expect(hit.rank[second], 3);
    expect(hit.times[second + 4], 2600);
    expect(probe([]).evidence, isEmpty);
  });

  test(
    'a missed article between close phrases can replay without another probe',
    () {
      final s = session(compact: false);
      final t = s.timing = clock(594, 279000);
      t.rank.fillRange(598, 603, 0);
      final i = 598;
      expect(s.repairs.needsCheck(t, i), isFalse);
      s.seekWord(0, i * 9);
      expect(s.commands.single['value'], t.times[i]);
      expect(s.commands.single['bufferWord'], isNull);
      expect(s.repairs.active, isNull);
      expect(t.rank[i], 0);
    },
  );

  Narration interrupted(int end) {
    final t = clock(300, 120000);
    t.rank.fillRange(end, end + 140, 4);
    t.evidence = Int32List.fromList([
      for (int i = 0; i < t.rank.length; i++)
        if (t.rank[i] >= 3) i,
    ]);
    return t;
  }

  test('continuous reading crosses a missed sentence without seeking or promoting words', () {
    final s = session(compact: false);
    final t = s.timing = interrupted(341);
    s.audioInfo({'paused': false});
    s.doc!
      ..measuring = true
      ..pages = [const Leaf(0, 0, 3006), const Leaf(0, 3006, 10799)];
    s.state = {'marks': <String, dynamic>{}};
    expect(s.repairs.firstGap(t, 121000, 160000), isNotNull);
    expect(s.repairs.firstGap(t, 121000, 160000, continuous: true), isNull);
    for (int i = 310; i < 430; i++) {
      s.sample = t.times[i];
      s.syncTime();
      expect(s.highlight.value, i);
    }
    expect(s.reader['page'], 1);
    expect(s.commands, isEmpty);
    expect(t.rank[328], 0);
    expect(s.repairs.needsCheck(t, 328), isFalse);
    s.timing = interrupted(380);
    s.sample = 132000;
    s.syncTime();
    expect(s.commands.single['action'], 'pause');
  });

  test('a newly heard next sentence releases a hold on the same clock', () {
    final s = session(compact: false);
    s.sample = 130000;
    s.timing = clock(300, 120000);
    s.audioInfo({'paused': false});
    s.syncTime();
    expect(s.commands.single['action'], 'pause');
    s.repairs.pausedClock();
    s.timing = interrupted(341);
    s.syncTime();
    expect(s.commands.last['action'], 'play');
    expect(s.sample, 130000);
    expect(s.highlight.value, 325);
  });

  test('a queued clip earns only a bounded extension from measured speech', () {
    final s = session(compact: false);
    s.timing = clock(300, 120000);
    s.audioInfo({'paused': false});
    s.speech
      ..clip = 'live'
      ..priority = 132;
    for (int i = 313; i < 335; i++) {
      s.sample = s.timing!.times[i];
      s.syncTime();
      expect(s.commands, isEmpty);
    }
    s.sample = 135000;
    s.syncTime();
    expect(s.commands.single['action'], 'pause');
  });

  test('a lone timestamp does not suppress automatic phrase recovery', () {
    final t = clock(594, 279000);
    expect(t.hasPhraseNear(280000), isTrue);
    expect(t.hasPhraseNear(280000, radius: 100), isFalse);
    expect(t.hasPhraseNear(100000), isFalse);
  });

  test('sparse speech brackets recover every intermediate tap but never a long gap', () {
    final s = session(compact: false);
    final t = s.timing = interrupted(344);
    t.rank.fillRange(300, 358, 0);
    for (final i in [300, 305, 310, 315, 344, 349, 354, 358]) {
      t.rank[i] = 4;
    }
    for (int i = 316; i < 344; i++) {
      expect(s.repairs.coversPosition(t, t.times[i]), isTrue);
      s.seekWord(0, i * 9);
      expect(s.commands.last['value'], t.times[i]);
      expect(s.commands.last['bufferWord'], isNull);
      expect(s.repairs.checking, isFalse);
      expect(t.rank[i], 0);
    }
    final lost = interrupted(399);
    expect(s.repairs.needsCheck(lost, 330), isTrue);
    expect(s.repairs.coversPosition(lost, lost.times[330]), isFalse);
    t.rank.fillRange(344, t.rank.length, 0);
    expect(s.repairs.needsCheck(t, 330), isTrue);
  });

  test('the first few cues after a sparse sentence still support replay', () {
    final s = session(compact: false);
    final t = s.timing = interrupted(343);
    t.rank.fillRange(316, 362, 0);
    for (final i in [343, 345, 352, 358]) {
      t.rank[i] = 4;
    }
    t.evidence = Int32List.fromList([
      for (int i = 0; i < t.rank.length; i++)
        if (t.rank[i] >= 3) i,
    ]);
    for (int i = 315; i < 362; i++) {
      expect(s.repairs.needsCheck(t, i), isFalse, reason: 'word $i');
      expect(s.repairs.canFollow(t, i, t.times[i]), isTrue);
    }
  });

  test('a collapsed decoder interval is rebuilt from the flanking phrases', () {
    final s = session(compact: false);
    final t = Narration.build(
      [text],
      480000,
      [
        {
          'words': [
            for (final i in [
              for (int i = 280; i <= 300; i++) i,
              312,
              313,
              for (int i = 326; i < 346; i++) i,
            ])
              {
                'text': text.substring(i * 9, i * 9 + 8),
                'start': i == 312
                    ? 120.5
                    : i == 313
                    ? 120.7
                    : i * .4,
                'end': i == 312
                    ? 120.7
                    : i == 313
                    ? 121.0
                    : i * .4 + .4,
              },
          ],
        },
      ],
      {},
      [],
    );
    expect(t.rank[300], 4);
    expect(t.rank[326], 4);
    expect(t.rank[312], lessThan(2));
    expect(t.times[312], closeTo(124800, 100));
    for (int i = 301; i < 326; i++) {
      expect(s.repairs.needsCheck(t, i), isFalse);
      expect(
        s.repairs.canFollow(t, t.following(t.times[i]), t.times[i]),
        isTrue,
      );
    }
  });

  test('a recognized short syllable between supported phrases does not stop playback', () {
    final s = session(compact: false);
    final t = interrupted(343);
    t.rank.fillRange(300, 365, 0);
    for (final i in [300, 304, 308, 313, 316, 317, 319, 333, 334, 337, 340]) {
      t.rank[i] = 4;
    }
    t.times[317] = t.times[316] + 70;
    t.evidence = Int32List.fromList([
      for (int i = 300; i < 365; i++)
        if (t.rank[i] >= 3) i,
    ]);
    expect(s.repairs.needsCheck(t, 316), isFalse);
    expect(s.repairs.canFollow(t, 316, t.times[316] + 35), isTrue);
    t.rank.fillRange(318, 365, 0);
    expect(s.repairs.needsCheck(t, 316), isTrue);
  });

  test('a decoder burst followed by a stalled clock is retimed without promoting estimates', () {
    final s = session(compact: false);
    Narration burst({
      bool manual = false,
      bool quiet = false,
      bool omitted = false,
    }) => Narration.build(
      [text],
      480000,
      [
        {
          'words': [
            for (final i in [
              for (int i = 288; i <= 300; i++) i,
              309,
              310,
              for (int i = 313; i <= 327; i++) i,
            ])
              {
                'text': text.substring(i * 9, i * 9 + 8),
                'start': i == 309
                    ? 120.03
                    : i == 310
                    ? 120.13
                    : i * .4,
                'end': i == 309
                    ? 120.13
                    : i == 310
                    ? 120.33
                    : i * .4 + .4,
              },
          ],
          if (quiet)
            'pauses': [
              [120.4, 124.9],
            ],
        },
      ],
      {
        if (omitted)
          'omissions': [
            {
              'offset': 305 * 9,
              'endOffset': 305 * 9 + 8,
              'word': text.substring(305 * 9, 305 * 9 + 8),
            },
          ],
        if (manual)
          'spokenWordCorrections': [
            {
              'offset': 310 * 9,
              'word': text.substring(310 * 9, 310 * 9 + 8),
              'start': 120.13,
            },
          ],
      },
      [],
    );
    final t = burst();
    expect(t.times[300], 120000);
    expect(t.times[313], 125200);
    expect(t.times[309], closeTo(123600, 100));
    expect(t.rank[309], lessThan(2));
    expect(t.timedWord(309), isFalse);
    expect(s.repairs.needsCheck(t, 309), isFalse);
    final pinned = burst(manual: true);
    expect(pinned.protectedWord(310), isTrue);
    expect(pinned.times[310], 120130);
    final silence = burst(quiet: true);
    expect(silence.inPassage(309), isFalse);
    // The usual pause adjustment can put words on either side of the
    // silence. Do not spread an entire missing phrase across the break.
    for (int i = 301; i <= 310; i++) {
      expect(
        silence.times[i],
        anyOf(lessThanOrEqualTo(120400), greaterThanOrEqualTo(124900)),
      );
    }
    final skip = burst(omitted: true);
    expect(skip.times[305], skip.times[306]);
    expect(skip.inPassage(305), isFalse);
  });

  test('a damaged long decoder window needs matching recorded breaks for continuous replay', () {
    final s = session(compact: false);
    final source = StringBuffer();
    for (int i = 0; i < 1200; i++) {
      source.write(text.substring(9 * i, 9 * i + 8));
      source.write([317, 336, 355].contains(i) ? '.' : ' ');
    }
    Narration damaged(List pauses) => Narration.build(
      [source.toString()],
      480000,
      [
        {
          'pauses': pauses,
          'words': [
            for (final i in [
              for (int i = 285; i <= 300; i++) i,
              366,
              367,
              368,
              369,
              for (int i = 376; i < 395; i++) i,
            ])
              {
                'text': text.substring(i * 9, i * 9 + 8),
                'start': i >= 366 && i <= 369 ? 130 + (i - 366) * 2.7 : i * .4,
                'end': i >= 366 && i <= 369
                    ? 132 + (i - 366) * 2.7
                    : i * .4 + .4,
              },
          ],
        },
      ],
      {},
      [],
    );
    final t = damaged([
      [126.6, 127.2],
      [134.3, 134.8],
      [141.8, 142.4],
    ]);
    s.timing = t;
    for (int i = 301; i < 376; i++) {
      expect(t.times[i], greaterThan(t.times[i - 1]));
      expect(t.rank[i], lessThan(2));
      expect(t.inPassage(i), isTrue, reason: 'word $i');
      expect(s.repairs.needsCheck(t, i), isFalse);
    }
    expect(t.times[337], closeTo(134800, 100));
    expect(s.repairs.firstGap(t, 120000, 150400, continuous: true), isNull);
    s.seekWord(0, 337 * 9);
    expect(s.commands.last['value'], t.times[337]);
    expect(s.commands.last['bufferWord'], isNull);
    final missing = damaged([]);
    expect(missing.inPassage(337), isFalse);
    expect(s.repairs.needsCheck(missing, 337), isTrue);
    final unrelated = damaged([
      [120.1, 120.8],
      [121.1, 121.5],
      [121.7, 122.4],
    ]);
    expect(unrelated.inPassage(337), isFalse);
  });

  test('a backward search discounts a skipped printed introduction', () {
    final t = clock();
    final q = WordCheck(500, 200000, 1, buffered: true);
    q.predictFrom(t, 700, 239000);
    expect(q.projection, closeTo(143000, 500));
  });

  test('a later heard phrase calibrates an uneven printed introduction', () {
    final old = clock(900, 280000);
    final check = WordCheck(500, old.times[500], 1, buffered: true);
    check.predictFrom(old, 700, 200000);
    expect(check.projection, 120000);
    expect(check.center, old.times[500]);
  });

  test('a fifth check does not discard an improving search', () {
    final t = clock();
    final check = WordCheck(600, 220000, 1, buffered: true)
      ..attempts = 4
      ..lower = (580, 233000)
      ..upper = (610, 245000);
    expect(check.advance(t, 480000), isTrue);
    expect(check.center, inInclusiveRange(233000, 245000));
  });

  test('old clips keep their measured words without storing guesses or moving to a different edition', () {
    final s = session(compact: false);
    final b = s.sound!;
    b['link'] = 'text';
    final t = s.timing = clock(300, 120000);
    t.rank.fillRange(300, 316, 3);
    t.rank[306] = 0;
    final data = s.speech.data = <String, dynamic>{
      'recognizedClips': List.generate(48, (i) => {'center': 123 + i * 20.0}),
    };
    s.speech.retainPassage(b);
    final link = data['ebookLink'] as Data;
    expect(link['bookId'], 'text');
    final saved = Narration.build([text], 480000, [], link, []);
    expect(saved.times[304], t.times[304]);
    expect(saved.rank[304], 3);
    expect(saved.rank[306], lessThan(2));
    expect(s.repairs.needsCheck(saved, 306), isFalse);
    final changed = Narration.build(
      [text.replaceFirst('word0305', 'edit0305')],
      480000,
      [],
      link,
      [],
    );
    expect(changed.evidence, isEmpty);
    final fresh = Narration.build(
      [text],
      480000,
      [
        {
          'words': [
            for (int i = 300; i < 316; i++)
              {
                'text': text.substring(i * 9, i * 9 + 8),
                'start': 121 + (i - 300) * .4,
                'end': 121.3 + (i - 300) * .4,
              },
          ],
        },
      ],
      link,
      [],
    );
    expect(fresh.rank[304], 4);
    expect(fresh.times[304], 122600);
  });

  test(
    'a reflow during a correction keeps the requested word on its new page',
    () {
      final s = session();
      s.doc!
        ..measuring = true
        ..pages = [const Leaf(0), const Leaf(0, 4500)];
      s.state = {'marks': <String, dynamic>{}};
      s.seekWord(0, 600 * 9);
      final check = s.repairs.active!;
      s.audioInfo({'seeking': false});
      s.timing = clock(594, 279000);
      s.highlight.value = -1;
      check.center = 280000;
      check.waiting = true;
      s.repairs.reconcile(s.timing!, check);
      expect(s.reader['page'], 1);
      expect(s.highlight.value, 600);
    },
  );

  test('a distant tap dispatches immediately and follows the requested word across repairs', () async {
    final s = session();
    s.seekWord(0, 600 * 9);
    final check = s.repairs.active!;
    expect(s.commands.single['value'], check.initial);
    expect(s.highlight.value, 600);
    s.audioInfo({'seeking': false});
    s.sample += 10000;
    final distant = clock(490, check.initial - 3200);
    check.waiting = true;
    s.timing = distant;
    s.repairs.reconcile(distant, check);
    expect(check.center, distant.times[600]);
    expect(check.center, greaterThan(check.initial + 25000));
    expect(s.commands, hasLength(1));
    expect(s.repairs.checking, isTrue);
    final confirmed = clock(594, 279000);
    s.timing = confirmed;
    check.waiting = true;
    s.repairs.reconcile(confirmed, check);
    expect(s.commands.last['value'], 281400);
    expect(s.commands.last['action'], 'word');
    expect(s.pinned, 600);
    expect(s.repairs.checking, isFalse);
    s.repairs.reconcile(confirmed, check);
    expect(s.commands, hasLength(2));
  });

  test(
    'a located phrase outranks stale ASR while manual corrections stay fixed',
    () {
      final old = [
        {
          'words': [
            for (int i = 380; i < 820; i++)
              {
                'text': text.substring(i * 9, i * 9 + 8),
                'start': i * .4,
                'end': i * .4 + .35,
              },
          ],
        },
      ];
      Narration withConfirmation(bool confirmed) => Narration.build(
        [text],
        480000,
        old,
        {
          // The legacy importer also stored automatic matches as passages.
          'passages': [
            {
              'offset': 599 * 9,
              'text': text.substring(599 * 9, 603 * 9),
              'start': 239.6,
              'anchors': [
                [9, 240.0, 240.35],
              ],
            },
          ],
          'spokenWordCorrections': [
            {'offset': 603 * 9, 'start': 301.23},
          ],
          if (confirmed)
            'repairWindows': [
              {
                'recovered': true,
                'audioLocated': true,
                'cues': [
                  for (int i = 591; i <= 612; i++)
                    {
                      'word': text.substring(i * 9, i * 9 + 8),
                      'offset': i * 9,
                      'start': i * .4 + 60,
                    },
                ],
              },
            ],
        },
        [],
      );
      final initial = withConfirmation(false);
      expect(initial.rank[600], 4);
      expect(initial.times[600], 240000);
      final s = session()..timing = initial;
      s.seekWord(0, 600 * 9);
      final pending = s.repairs.active!;
      expect(s.commands.single['bufferWord'], true);
      s.audioInfo({'seeking': false});
      s.repairs.reconcile(initial, null);
      expect(s.repairs.checking, isTrue);
      final located = withConfirmation(true);
      expect(located.rank[600], 9);
      expect(located.times[600], 300000);
      expect(located.times[603], 301230);
      expect(located.rank[603], 10);
      // The old clock catches up 150 words later. Never race through
      // those words on leaving the last matched syllable.
      expect(located.rank[765], 0);
      expect(located.at(located.times[612] + 3000), inInclusiveRange(613, 632));
      pending.center = 300000;
      pending.waiting = true;
      s.timing = located;
      s.repairs.reconcile(located, pending);
      expect(s.commands.last['value'], 300000);
      expect(s.commands.last.containsKey('bufferWord'), isFalse);
      expect(s.repairs.checking, isFalse);
    },
  );

  test('overlapping recognition preserves a measured onset at a clip seam', () {
    List<Data> clip(double time) => [
      {
        'words': [
          for (int i = 0; i < 16; i++)
            {
              'text': text.substring(i * 9, i * 9 + 8),
              'start': i == 8 ? time : 1 + i * .4,
              'end': i == 8 ? time + .12 : 1.2 + i * .4,
            },
        ],
      },
    ];
    // The later clip begins at the disputed word, before the preceding
    // word from the earlier clip. A real earlier observation is available.
    final second = clip(3.79);
    (second.single['words'] as List).removeRange(0, 8);
    final t = Narration.build(
      [text],
      480000,
      [],
      {},
      [
        {'segments': clip(4.12)},
        {'segments': second},
      ],
    );
    expect(t.rank[8], 3);
    expect(t.times[8], 4120);
  });

  test('joined and shifted speech boundaries need matching neighbours', () {
    const phrase =
        'dal ponte vediamo il transatlantico spaziale quando il sole sale fa parte della flotta intera oggi';
    Narration transcript(String split) => Narration.build(
      [phrase],
      12500,
      [],
      {},
      [
        {
          'segments': [
            {
              'words': [
                for (final e
                    in 'dal ponte vediamo il $split quando il sole sale faparte della flotta intera oggi'
                        .split(' ')
                        .asMap()
                        .entries)
                  {
                    'word': e.value,
                    'start': .5 + e.key * .45,
                    'end': .9 + e.key * .45,
                  },
              ],
            },
          ],
        },
      ],
    );
    for (final split in [
      'transatlanti cospaziale',
      'tranzatlanti cospaziale',
    ]) {
      final result = transcript(split);
      expect(result.rank[4], 3);
      expect(result.times[4], 2300);
      expect(result.rank[5], lessThan(2));
      expect(result.rank[10], 3);
      expect(result.rank[11], lessThan(2));
    }
    expect(transcript('transazione postale').rank[4], lessThan(2));
  });

  test('a distant tap samples adjacent audio when the first clip is empty', () {
    final t = clock();
    final pending = WordCheck(600, t.times[600], 1, buffered: true);
    for (final delta in [20000, -20000, 40000, -40000]) {
      expect(pending.advance(t, 480000), isTrue);
      expect(pending.center, pending.initial + delta);
      expect(pending.fullWindow, isTrue);
    }
    expect(pending.advance(t, 480000), isFalse);
    expect(t.rank[600], 0);
  });

  test('a split long word before an elision retains both spoken onsets', () {
    Narration heard(String split, String tail) => Narration.build(
      [
        "lungo la strada una carrozzellina l'aveva portata fino alla porta della casa",
      ],
      11000,
      [],
      {},
      [
        {
          'segments': [
            {
              'words': [
                for (final e
                    in 'lungo la strada una $split la $tail portata fino alla porta della casa'
                        .split(' ')
                        .asMap()
                        .entries)
                  {
                    'text': e.value,
                    'start': 1 + e.key * .4,
                    'end': 1.35 + e.key * .4,
                  },
              ],
            },
          ],
        },
      ],
    );
    final t = heard('carro zellina', 'aveva');
    expect(t.rank[4], 3);
    expect(t.times[4], 2600);
    expect(t.rank[5], 3);
    expect(t.times[5], 3400);
    final mismatch = heard('carro verde', 'altra');
    expect(mismatch.rank[4], lessThan(2));
    expect(mismatch.rank[5], lessThan(2));
  });

  test('a missed window continues past the last heard passage', () {
    final index = clock();
    final pending = WordCheck(600, 180000, 1, buffered: true)
      ..lower = (480, 184000)
      ..projection = 225000;
    expect(pending.advance(index, 480000), isTrue);
    expect(pending.fullWindow, isTrue);
    expect(pending.advance(index, 480000), isTrue);
    expect(pending.center, 235000);
  });

  test('playing the estimate cancels buffering and unblocks playback', () {
    final s = session();
    s.seekWord(0, 600 * 9);
    expect(s.audio.value.flag('waitingForWord'), isTrue);
    s.repairs.playEstimate();
    expect(s.commands.length, 2);
    expect(s.commands.last.containsKey('bufferWord'), isFalse);
    expect(s.audio.value.flag('waitingForWord'), isFalse);
  });

  testWidgets('a section ending in a single word keeps neighbouring lines', (
    t,
  ) async {
    final sample = List.generate(11, (i) => 'line$i').join('\n');
    final section = Section(
      sample,
      paragraphs: [BookParagraph(0, sample.length, const ParagraphFormat())],
    );
    final p = paginate(
      section,
      0,
      const Size(240, 202),
      const TextStyle(fontSize: 20, height: 1),
    );
    expect(p.length, 2);
    expect(p.first.end, p.last.start);
    expect(p.last.end, sample.length);
    expect(
      sample.substring(p.last.start).split('\n').length,
      greaterThanOrEqualTo(3),
    );
  });

  test('a measured word needs just the original seek', () {
    final s = session();
    s.timing = clock(594, 279000);
    s.seekWord(0, 600 * 9);
    expect(s.commands.single['value'], 281400);
    expect(s.repairs.checking, isFalse);
  });

  test(
    'a new word, user seek or pause cancels the outstanding check',
    () async {
      for (final action in ['pause', 'seek', 'word']) {
        final s = session();
        s.seekWord(0, 600 * 9);
        final stale = s.repairs.active!;
        if (action == 'word') {
          s.seekWord(0, 900 * 9);
        } else {
          await s.media(action, 10000);
        }
        s.audioInfo({'seeking': false});
        s.repairs.reconcile(clock(594, 279000), stale);
        expect(s.commands, hasLength(2));
        expect(s.repairs.check?.word, action == 'word' ? 900 : null);
        expect(s.repairs.check?.attempts, action == 'word' ? 0 : null);
      }
    },
  );

  test('estimated or absent evidence never forces an automatic seek', () {
    final s = session();
    s.seekWord(0, 600 * 9);
    final current = s.repairs.active!;
    s.audioInfo({'seeking': false});
    for (int i = 0; i < 6; i++) {
      current.waiting = true;
      s.repairs.reconcile(clock(), current);
    }
    expect(s.commands, hasLength(1));
    expect(s.repairs.checking, isFalse);
    expect(s.pinned, -1);
  });

  test('fine seek preserves fractional seconds and rejects invalid clocks', () {
    expect(parseSeekTime('326.065', 500), 326.065);
    expect(parseSeekTime('05:26,065', 500), 326.065);
    expect(parseSeekTime('1:47:53.615', 7000), 6473.615);
    for (final bad in ['1:60', '-1', 'NaN', '1:2:3:4', '500.01', '00:99:00']) {
      expect(parseSeekTime(bad, 500), isNull);
    }
  });

  test(
    'slow recognition checks the first unverified words before later pages',
    () async {
      final s = session(compact: false);
      final t = s.timing = clock(300, 120000);
      s.audioInfo({'paused': false});
      s.sound!['time'] = 120.0;
      s.speech.lead = 55;
      t.rank[303] = 0;
      await s.speech.refill(s.sound!, 0);
      final clip = s.commands.single;
      expect(clip['action'], 'clip');
      expect(clip['urgent'], isTrue);
      expect(clip['center'], closeTo(t.times[316] / 1000 + 6, .001));
      expect(t.rank[303], 0);
      expect(s.speech.queued.length, lessThanOrEqualTo(5));
    },
  );

  test('read-ahead queues two more clips before the first merge', () async {
    final s = session(compact: false);
    s.timing = clock(300, 120000);
    s.audioInfo({'paused': false});
    s.sound!['time'] = 120.0;
    await s.speech.refill(s.sound!, 0);
    expect(s.appends, hasLength(2));
    expect(s.appends.first['after'], s.commands.single['clip']);
    expect(s.appends.last['after'], s.appends.first['clip']);
    expect(
      s.appends.first['center'],
      closeTo(s.commands.single.number('center') + 16, .001),
    );
    s.result = '{}';
    await s.speech.refill(s.sound!, 0);
    expect(s.speech.clip, s.appends.first['clip']);
    s.seekWord(0, 800 * 9);
    await s.speech.refill(s.sound!, 0);
    expect(s.speech.clip, isNull);
    await s.speech.refill(s.sound!, 0);
    expect(s.speech.priority, s.pinnedAt / 1000);
  });

  test('a slow worker goes past an already bracketed gap and keeps the next sentence', () async {
    final s = session(compact: false);
    final t = s.timing = interrupted(341);
    s.audioInfo({'paused': false});
    s.sound!['time'] = 120.0;
    s.speech.lead = 23;
    await s.speech.refill(s.sound!, 0);
    final next = s.commands.single.number('center');
    expect(next, closeTo(t.times[481] / 1000 + 6, .001));
    expect(s.appends.first['center'], closeTo(next + 19, .001));
    final pending = s.speech.clip;
    s.sample = ((next - 17) * 1000).round();
    s.repairs.hold(rolling: true);
    s.repairs.pausedClock();
    await s.speech.refill(s.sound!, 0);
    expect(s.speech.clip, pending);
    expect(s.speech.priority, next);
    expect(s.commands, hasLength(1));
  });

  test('retiming for silence keeps the passage but lowers word confidence', () {
    final s = session(compact: false);
    final words = List.generate(20, (i) => 'unique${i}token');
    final track = Narration.build(
      [words.join(' ')],
      12000,
      [],
      {},
      [
        {
          'segments': [
            {
              'words': [
                for (int i = 0; i < words.length; i++)
                  {'text': words[i], 'start': 1 + .4 * i, 'end': 1.3 + .4 * i},
              ],
            },
          ],
          'pauses': [
            [2.75, 3.55],
          ],
        },
      ],
    );
    expect(track.rank[5], 1);
    expect(track.times[5], 3550);
    expect(track.inPassage(5), isTrue);
    expect(s.repairs.firstGap(track, 2000, 7100), isNull);
    final checkpoint = Narration.build(
      [words.join(' ')],
      12000,
      [
        {
          'words': [
            for (int i = 0; i < words.length; i++)
              {'text': words[i], 'start': 1 + .4 * i, 'end': 1.3 + .4 * i},
          ],
          'pauses': [
            [2.75, 3.55],
          ],
        },
      ],
      {},
      [],
    );
    expect(checkpoint.rank[5], 1);
    expect(checkpoint.inPassage(5), isTrue);
    expect(s.repairs.firstGap(checkpoint, 2000, 7100), isNull);
  });

  test('speech confirmed in one clip spans a pause without confirming hidden words', () {
    final s = session(compact: false);
    final words = List.generate(23, (i) => 'unique${i}token');
    Narration withClips(bool split) {
      final rows = [
        for (int i = 0; i < words.length; i++)
          {
            'text': i >= 6 && i < 16 ? 'unheard$i' : words[i],
            'start': 1 + i * .4,
            'end': 1.32 + i * .4,
          },
      ];
      return Narration.build(
        [words.join(' ')],
        14000,
        [],
        {},
        [
          for (final group
              in split
                  ? [rows.take(11).toList(), rows.skip(11).toList()]
                  : [rows])
            {
              'segments': [
                {'words': group},
              ],
            },
        ],
      );
    }

    final t = withClips(false);
    expect(t.rank[10], 0);
    expect(t.inPassage(10), isTrue);
    expect(s.repairs.needsCheck(t, 10), isFalse);
    expect(t.timedWord(10, minimumRank: 3), isFalse);
    expect(s.repairs.firstGap(t, 2000, 8400), isNull);
    final unrelated = withClips(true);
    expect(unrelated.inPassage(10), isFalse);
    expect(s.repairs.firstGap(unrelated, 2000, 8400), isNotNull);
  });

  test(
    'two damaged phrases only bridge a short gap with similar speech density',
    () {
      final s = session(compact: false);
      final words = List.generate(30, (i) => 'unique${i}token');
      Narration damaged({int inserted = 0}) {
        final tokens = [
          for (int i = 0; i < words.length; i++) ...[
            if (i == 14)
              for (int j = 0; j < inserted; j++) 'extra${j}speech',
            i == 6 || i >= 8 && i < 17 || i == 19 ? 'unheard$i' : words[i],
          ],
        ];
        return Narration.build(
          [words.join(' ')],
          14000,
          [],
          {},
          [
            {
              'segments': [
                {
                  'words': [
                    for (int i = 0; i < tokens.length; i++)
                      {
                        'text': tokens[i],
                        'start': 1 + .26 * i,
                        'end': 1.21 + .26 * i,
                      },
                  ],
                },
              ],
            },
          ],
        );
      }

      final t = damaged();
      expect(t.inPassage(12), isTrue);
      expect(t.rank[12], 0);
      expect(s.repairs.needsCheck(t, 12), isFalse);
      expect(t.timedWord(12, minimumRank: 3), isFalse);
      expect(s.repairs.firstGap(t, 2600, 5750), isNull);
      expect(damaged(inserted: 5).inPassage(12), isFalse);
    },
  );

  test('a second tap cancels prefill and seeks immediately inside a verified phrase', () async {
    final s = session(compact: false);
    s.audioInfo({'paused': true});
    s.sample = 120400;
    s.sound!['time'] = 120.4;
    s.timing = clock(300, 120000);
    s.repairs.hold(rolling: true);
    s.repairs.pausedClock();
    s.repairs.reconcileHeld(s.timing!);
    expect(s.repairs.buffering, isTrue);
    await s.speech.refill(s.sound!, 0);
    expect(s.commands.last['action'], 'clip');
    s.seekWord(0, 304 * 9);
    expect(s.commands.last['action'], 'word');
    expect(s.commands.last['bufferWord'], isNull);
    expect(s.repairs.buffering, isFalse);
    s.repairs.playBuffered();
    expect(s.commands.last['action'], 'word');
  });

  test(
    'standard holds retry the paused clock behind a completed checkpoint',
    () async {
      final s = session(compact: false);
      s.sample = 171686;
      s.sound!['time'] = s.sample / 1000;
      s.speech.through = 240;
      s.speech.attempted.add(11);
      s.repairs.hold(rolling: true);
      await s.speech.refill(s.sound!, 0);
      expect(s.commands, isEmpty);
      s.repairs.pausedClock();
      s.result = '{}';
      for (final center in [176.686, 168.686, 186.686]) {
        await s.speech.refill(s.sound!, 0);
        expect(s.commands.last['center'], closeTo(center, .001));
        expect(s.commands.last['urgent'], isTrue);
        await s.speech.refill(s.sound!, 0);
      }
      await s.speech.refill(s.sound!, 0);
      expect(s.commands, hasLength(3));
      expect(s.repairs.holding, isFalse);
      expect(s.audio.value['paused'], isTrue);
      expect(s.highlight.value, -1);
    },
  );

  testWidgets('a slow first clip cannot restart a few seconds of speech', (
    tester,
  ) async {
    final s = session(compact: false);
    s.sample = 120400;
    s.sound!['time'] = 120.4;
    s.timing = clock(300, 120000);
    s.repairs.hold(rolling: true);
    s.repairs.pausedClock();
    s.repairs.reconcileHeld(s.timing!);
    await tester.pump(const Duration(seconds: 56));
    expect(s.repairs.buffering, isTrue);
    expect(s.commands.where((m) => m['action'] == 'play'), isEmpty);
    final more = clock(300, 120000);
    more.rank.fillRange(300, 370, 4);
    more.evidence = Int32List.fromList(List.generate(70, (i) => 300 + i));
    s.timing = more;
    s.repairs.reconcileHeld(more);
    expect(s.commands.last['action'], 'play');
    expect(s.repairs.holding, isFalse);
    await tester.pump(const Duration(seconds: 100));
    expect(s.commands.where((m) => m['action'] == 'play'), hasLength(1));
  });

  testWidgets('only a closer spoken phrase renews a slow search', (
    tester,
  ) async {
    final s = session(compact: false);
    final t = s.timing!;
    s.seekWord(0, 600 * 9);
    final q = s.repairs.active!;
    await tester.pump(const Duration(seconds: 132));
    q.upper = (750, 240000);
    s.repairs.advance(q, t);
    await tester.pump(const Duration(seconds: 20));
    expect(s.repairs.active, same(q));
    expect(q.extensions, 1);
    s.repairs.advance(q, t);
    expect(q.extensions, 1);
    await tester.pump(const Duration(seconds: 126));
    expect(s.repairs.active, isNull);
    expect(s.commands, hasLength(1));
  });

  testWidgets(
    'a late match has its own bounded wait for the following speech',
    (tester) async {
      final s = session(compact: false);
      s.sample = 120400;
      s.sound!['time'] = 120.4;
      s.repairs.hold(rolling: true);
      s.repairs.pausedClock();
      await tester.pump(const Duration(seconds: 120));
      s.timing = clock(300, 120000);
      s.repairs.reconcileHeld(s.timing!);
      await tester.pump(const Duration(seconds: 30));
      expect(s.repairs.buffering, isTrue);
      expect(s.repairs.holding, isTrue);
      s.repairs.playBuffered();
      expect(s.commands.last['action'], 'play');
      await tester.pump(const Duration(seconds: 150));
      expect(s.following, isTrue);
      expect(s.commands, hasLength(1));
    },
  );

  test(
    'screen-off listening queues speech, a paused hidden reader does not',
    () async {
      final s = session(compact: false);
      s.visible = false;
      s.timing = clock(300, 120000);
      s.sound!['time'] = 120.0;
      s.audioInfo({'paused': true});
      await s.speech.refill(s.sound!, 0);
      expect(s.commands, isEmpty);
      s.audioInfo({'paused': false});
      await s.speech.refill(s.sound!, 0);
      expect(s.appends, hasLength(2));
      expect(s.commands.single['action'], 'clip');
    },
  );

  test(
    'standard recovery needs a match at the acknowledged playhead',
    () async {
      final s = session(compact: false);
      s.sample = 120400;
      s.sound!['time'] = 120.4;
      s.repairs.hold(rolling: true);
      s.repairs.pausedClock();
      await s.speech.refill(s.sound!, 0);
      s.repairs.reconcileHeld(clock(320, 128000));
      expect(s.repairs.holding, isTrue);
      s.timing = clock(300, 120000);
      s.repairs.reconcileHeld(s.timing!);
      expect(s.repairs.buffering, isTrue);
      expect(s.commands.where((m) => m['action'] == 'play'), isEmpty);
      expect(s.audio.value['bufferSeconds'], inInclusiveRange(4, 7));
      final full = clock(300, 120000);
      full.rank.fillRange(300, 420, 4);
      full.evidence = Int32List.fromList(List.generate(120, (i) => 300 + i));
      s.timing = full;
      s.repairs.reconcileHeld(full);
      expect(s.commands.last['action'], 'play');
      expect(s.highlight.value, 301);
      expect(s.repairs.holding, isFalse);
    },
  );

  test(
    'standard transcription keeps the clip on the word as playback advances',
    () async {
      final s = session(compact: false);
      s.seekWord(0, 600 * 9);
      final initial = s.pinnedAt;
      s.audioInfo({'seeking': false});
      s.sound!['time'] = initial / 1000 + 18;
      await s.speech.refill(s.sound!, 0);
      expect(s.commands.last['action'], 'clip');
      expect(s.commands.last['center'], initial / 1000);
      await s.speech.refill(s.sound!, 0);
      expect(s.speech.priority, initial / 1000);
      expect(s.commands, hasLength(2));
    },
  );
}
