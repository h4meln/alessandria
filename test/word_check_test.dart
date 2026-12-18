import 'package:alessandria/documents.dart'
    show Section, BookParagraph, ParagraphFormat;
import 'package:flutter/widgets.dart' show TextStyle, Size;
import 'package:alessandria/main.dart';
import 'package:alessandria/narration.dart';
import 'package:flutter/services.dart' show MethodCall;
import 'package:flutter_test/flutter_test.dart';

class _SeekSession extends NativeSession {
  final commands = <Data>[];
  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    if (op == 'media') commands.add(args);
    if (op == 'speech' && args['action'] == 'clip') {
      commands.add(args);
      return true;
    }
    if (op == 'speech' && args['action'] == 'result') return '';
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
    final s = _SeekSession();
    s.prefs = {'compactAlignment': compact};
    s.reader = {'linked': 'sound', 'chrome': false, 'page': 0};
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

  test('a lone timestamp does not suppress automatic phrase recovery', () {
    final t = clock(594, 279000);
    expect(t.hasPhraseNear(280000), isTrue);
    expect(t.hasPhraseNear(280000, radius: 100), isFalse);
    expect(t.hasPhraseNear(100000), isFalse);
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
