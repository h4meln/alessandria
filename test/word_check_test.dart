import 'package:alessandria/documents.dart' show Section;
import 'package:alessandria/main.dart';
import 'package:alessandria/narration.dart';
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
