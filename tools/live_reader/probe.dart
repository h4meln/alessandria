// Separate release-mode entry point. The normal reader never loads fixtures.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:alessandria/main.dart';
import 'package:alessandria/narration.dart' show Narration;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const probeId = 'it.alessandria.reader.liveprobe';
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 6 << 20;
  final probe = LiveProbe();
  runApp(Alessandria(session: probe));
  probe.listen();
}

class LiveProbe extends NativeSession {
  final watch = Stopwatch()..start();
  final run = uniqueId();
  final List<({int offset, int ms})> truth = [];
  int lastPage = -1,
      lastWord = -1,
      lastClock = 0,
      lastPosition = 0,
      taps = 0,
      secondUp = 0,
      awaiting = 0,
      playedAt = 0;
  int lastProgress = -1,
      frames = 0,
      misses = 0,
      lastTapWord = -1,
      expected = -1,
      target = -1;
  bool prepared = false, started = false, tapping = false, done = false;
  final List<int> attempts = [6500, 18000, 34000, 53000, 76000, 105000];
  final wordTargets = <int>[];
  int observeMs = 152000;
  int firstMeasured = 0;
  Narration? lastTiming;
  bool verifiedTap = false;
  bool longSeeks = false, secondSeek = false, finishWithScrub = false;
  int correctedSerial = 0, correctedWord = -1;
  int get now => watch.elapsedMilliseconds;
  void log(String kind, [Data more = const {}]) {
    print(
      'LIVETEST ' +
          jsonEncode({
            'event': kind,
            'wall': now,
            'ms': sample,
            'page': reader.integer('page') + 1,
            'word': highlight.value,
            'busy': speech.book != null,
            'through': speech.through,
            'segments': segments.length,
            ...more,
          }),
    );
  }

  @override
  void notice(String message) {
    log('error', {
      'reason': message.substring(0, message.length.clamp(0, 120)),
    });
    super.notice(message);
  }

  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    if (op == 'bootstrap') {
      final root = await super.platform(op, args) as String;
      if (!root.contains('/$probeId/'))
        throw StateError('Requires -PliveReaderProbe');
      const dir = '/sdcard/Android/data/$probeId/files',
          base = 'content://$probeId.fixture/source';
      final synthetic =
          await File('$dir/live.wav').exists() &&
          !await File('$dir/use-epub').exists();
      final book = synthetic ? 'live.txt' : 'probe.epub',
          audio = synthetic ? 'live.wav' : 'probe.mp3';
      if (synthetic) {
        for (final line in await File('$dir/reference.csv').readAsLines()) {
          final row = line.split(',');
          truth.add((offset: int.parse(row.first), ms: int.parse(row.last)));
        }
      }

      // Java resolves media through a provider. All record IDs are new, so
      // neither previous recognition checkpoints nor resume clocks match.
      final pack = File('$dir/cavaalign.onnx');
      final compact = await pack.exists();
      longSeeks = !synthetic && await File('$dir/long-seeks').exists();
      final observation = File('$dir/observe-ms');
      if (await observation.exists()) {
        observeMs =
            (int.tryParse((await observation.readAsString()).trim()) ??
                    observeMs)
                .clamp(15000, 480000);
      }
      final targets = File('$dir/word-seeks');
      if (!synthetic && await targets.exists()) {
        wordTargets.addAll(
          (await targets.readAsLines())
              .where((l) => l.trim().isNotEmpty)
              .map(int.parse),
        );
        attempts
          ..clear()
          ..addAll(List.generate(wordTargets.length, (i) => 7000 + 78000 * i));
        final schedule = File('$dir/tap-times');
        if (await schedule.exists()) {
          final times = (await schedule.readAsLines()).map(int.parse).toList();
          if (times.length != attempts.length)
            throw FormatException('Tap count');
          attempts
            ..clear()
            ..addAll(times);
        }
        finishWithScrub = longSeeks;
        longSeeks = false;
      }
      if (longSeeks) {
        attempts
          ..clear()
          ..addAll([50000, 117000]);
      }
      if (compact) {
        await pack.copy('${Directory(root).parent.path}/cavaalign-v1.onnx');
      }
      // Optional synthetic saved ASR with deliberately inaccurate times.
      // Keep the independent reference entirely outside the test device.
      final saved = File('$dir/shifted-transcript.json');
      final oldRows = !synthetic && await saved.exists()
          ? jsonDecode(await saved.readAsString()) as List
          : const [];
      final textId = uniqueId();
      final state = {
        'last': textId,
        'prefs': {'resume': true, 'compactAlignment': compact},
        'books': [
          {
            'id': textId,
            'kind': synthetic ? 'text' : 'epub',
            'title': 'Test document',
            'filename': book,
            'uri': '$base/$book',
            'readingSize': synthetic ? 195 : 155,
            'readingLeading': 1.65,
            'readingMarginX': 18,
            'readingMarginY': 24,
          },
          {
            'id': run,
            'kind': 'audio',
            'link': textId,
            'title': 'Test audio',
            'filename': audio,
            'uri': '$base/$audio',
          },
        ],
      };
      await File('$root/library.json').writeAsString(jsonEncode(state));
      await File('$root/$run.record').writeAsString(
        jsonEncode({
          'ebookLink': {'bookId': textId},
          if (oldRows.isNotEmpty) 'continuousTranscript': oldRows,
        }),
      );
      log('bootstrap', {
        'fixture': book,
        'id': run,
        'compact': compact,
        'targets': wordTargets.length,
        'seedRows': oldRows.length,
      });
      return root;
    }
    if (op == 'media' && started && !done) {
      log('transport', {
        'action': args['action'],
        'serial': args['serial'],
        'buffered': args['bufferWord'] == true,
        'held': repairs.holding,
      });
    }
    if (op == 'media' && args['action'] == 'word') {
      if (wordTargets.isNotEmpty && !tapping) {
        correctedSerial = args['serial'];
        correctedWord = expected;
        log('correction', {
          'wanted': expected,
          'dest': args['value'],
          'serial': args['serial'],
        });
        return super.platform(op, args);
      }
      awaiting = args['serial'];
      target = args['value'];
      log('dispatch', {
        'delay': now - secondUp,
        'buffered': args['bufferWord'] == true,
        'dest': target,
        'wanted': expected,
        'serial': awaiting,
        if (truth.isNotEmpty) 'reference': reference(expected),
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        log('paint', {'delay': now - secondUp, 'wanted': expected});
      });
    }
    final before = now;
    final result = await super.platform(op, args);
    if (op == 'speech' && args['action'] == 'compact') {
      log('acoustic', {
        'center': args['center'],
        'locate': args['locate'] == true,
        'elapsed': now - before,
        'cues': result is List ? result.length : (result == null ? -1 : -2),
      });
    }
    if (op == 'speech' && args['action'] == 'start')
      log('recognizer', {'ok': result});
    if (op == 'speech' && args['action'] == 'clip')
      log('clip', {
        'accepted': result,
        'center': args['center'],
        'targeted': args['checkWord'] == true,
      });
    return result;
  }

  int? reference(int i) {
    final index = timing;
    if (truth.isEmpty || index == null || i < 0 || i >= index.starts.length)
      return null;
    final offset = index.starts[i];
    int l = 0, h = truth.length;
    while (l < h) {
      final m = (l + h) >> 1;
      if (truth[m].offset < offset) {
        l = m + 1;
      } else {
        h = m;
      }
    }
    return l < truth.length && truth[l].offset == offset ? truth[l].ms : null;
  }

  @override
  Future<void> receive(MethodCall event) async {
    await super.receive(event);
    if (event.method != 'clock' || done) return;
    final m = event.arguments;
    if (m['ready'] == true) prepared = true;
    if (started &&
        m['serial'] == serial &&
        m['seeking'] == false &&
        (m['paused'] != lastPause || lastSerial != serial)) {
      lastPause = m['paused'];
      lastSerial = serial;
      log('transportAck', {
        'serial': serial,
        'paused': lastPause,
        'held': repairs.holding,
      });
    }
    if (awaiting != 0 && m['serial'] == awaiting && m['seeking'] == false) {
      log('ack', {
        'delay': now - secondUp,
        'wanted': expected,
        'dest': target,
        'paused': m['paused'],
      });
      awaiting = 0;
    }
    if (correctedSerial != 0 &&
        m['serial'] == correctedSerial &&
        m['seeking'] == false) {
      final index = correctedWord, track = timing!;
      final section = track.section(index);
      final offset = track.starts[index] - track.bases[section];
      final acknowledged = sample;
      correctedSerial = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (done || doc == null) return;
        final page = doc!.pageAt(section, offset);
        log('correctionAck', {
          'wanted': index,
          'received': acknowledged,
          'verified': track.rank[index] >= 2,
          'onPage':
              reader.integer('page') == page &&
              leaf()?.page == doc!.pages[page],
          'paused': m['paused'],
        });
      });
      WidgetsBinding.instance.scheduleFrame();
    }
    if (started && lastClock > 0 && now - lastClock > 650)
      log('clockGap', {
        'delay': now - lastClock,
        'jump': sample - lastPosition,
      });
    lastClock = now;
    lastPosition = sample;
  }

  int lastSerial = -1;
  bool? lastPause;

  void listen() {
    highlight.addListener(() {
      final n = highlight.value;
      if (n < 0 || done || !started) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (n != highlight.value || timing == null || done) return;
        final track = timing!, section = track.section(n);
        final offset = track.starts[n] - track.bases[section];
        final wanted = doc!.pageAt(section, offset),
            actual = reader.integer('page');
        final rendered = leaf();
        final onPage = rendered != null && rendered.page == doc!.pages[wanted];
        if (n == lastWord && wanted == lastPage && onPage) return;
        frames++;
        if (!onPage || actual != wanted) misses++;
        log('word', {
          'verified': track.rank[n] >= 2,
          'rank': track.rank[n],
          'onPage': onPage,
          'expectedPage': wanted + 1,
          'time': track.times[n],
          'offset': offset,
          'section': section,
          if (reference(n) != null) 'reference': reference(n),
        });
        lastPage = wanted;
        lastWord = n;
      });
    });
    Timer.periodic(const Duration(milliseconds: 300), (timer) async {
      if (done) {
        timer.cancel();
        return;
      }
      if (startupError != null) {
        log('startupError', {'error': startupError});
        timer.cancel();
        return;
      }
      if (!started) {
        if (!prepared ||
            doc == null ||
            doc!.pages.isEmpty ||
            timing == null ||
            speech.book == null)
          return;
        started = true;
        playedAt = now;
        log('play', {
          'words': timing!.starts.length,
          'pages': doc!.pages.length,
          'length': sound!['duration'],
        });
        await send('chrome', value: false);
        if (longSeeks) await media('seek', 3580000);
        await media('play');
        return;
      }
      final age = now - playedAt;
      if (finishWithScrub && !secondSeek && age >= attempts.last + 74000) {
        secondSeek = true;
        log('scrub');
        await media('seek', 7180000);
      }
      if (longSeeks && !secondSeek && age >= 68000) {
        secondSeek = true;
        await media('seek', 7180000);
      }
      if (timing != null && timing != lastTiming) {
        lastTiming = timing;
        final evidence = timing!.evidence;
        log('align', {
          'verified': evidence.length,
          'first': evidence.firstOrNull,
          'last': evidence.lastOrNull,
        });
      }
      if (age ~/ 3000 != lastProgress) {
        lastProgress = age ~/ 3000;
        log('status', {
          'paused': audio.value['paused'],
          'label': audio.value['label'],
          'pages': doc!.pages.length,
          'clips': soundState.items('recognizedClips').length,
          if (expected >= 0) 'targetTime': timing!.times[expected],
          if (expected >= 0) 'targetRank': timing!.rank[expected],
          'pin': pinned,
          'checking': repairs.checking,
          'checkCenter': repairs.check?.center,
          'checkAttempt': repairs.check?.attempts,
          'held': repairs.holding,
          'prefill': repairs.buffering,
          'bufferSeconds': audio.value['bufferSeconds'],
          'activeRepair': repairs.busy,
          'deferred': repairs.retry?.isAfter(DateTime.now()) ?? false,
        });
      }
      if (!tapping &&
          taps < attempts.length &&
          age >= attempts[taps] &&
          awaiting == 0) {
        tapping = true;
        try {
          final wanted = wordTargets.isEmpty ? null : wordTargets[taps];
          if (wanted != null) {
            final track = timing!;
            final section = track.section(wanted),
                offset = track.starts[wanted] - track.bases[section];
            jump(doc!.pageAt(section, offset), position: offset);
            await WidgetsBinding.instance.endOfFrame;
            await Future<void>.delayed(const Duration(milliseconds: 200));
          }
          if (await inject(wanted: wanted)) taps++;
        } finally {
          tapping = false;
        }
      }
      if (wordTargets.isEmpty &&
          !longSeeks &&
          !verifiedTap &&
          timing!.evidence.length >= 5 &&
          speech.book != null &&
          !tapping &&
          awaiting == 0) {
        firstMeasured = age;
        verifiedTap = true;
        final track = timing!;
        final index =
            track.evidence[truth.isNotEmpty ? 0 : track.evidence.length ~/ 2];
        final section = track.section(index);
        final p = doc!.pageAt(
          section,
          track.starts[index] - track.bases[section],
        );
        log('review', {
          'verified': track.evidence.length,
          'toPage': p + 1,
          'toWord': index,
        });
        tapping = true;
        jump(p);
        await WidgetsBinding.instance.endOfFrame;
        await Future<void>.delayed(const Duration(milliseconds: 200));
        if (await inject(first: truth.isNotEmpty)) taps++;
        tapping = false;
      }
      if (wordTargets.isNotEmpty &&
              age >=
                  attempts.last +
                      (finishWithScrub
                          ? 140000
                          : wordTargets.length == 1
                          ? observeMs
                          : 72000) ||
          longSeeks && age >= 140000 ||
          age >= 600000 ||
          age >= 130000 && firstMeasured > 0 && age - firstMeasured > 35000 ||
          age > 10000 &&
              !tapping &&
              awaiting == 0 &&
              audio.value.flag('paused') &&
              !repairs.checking) {
        done = true;
        timer.cancel();
        log('end', {'frames': frames, 'misses': misses, 'taps': taps});
        await media('pause');
        await speech.stop();
        log('stopped');
      }
    });
  }

  LeafView? leaf() {
    LeafView? result;
    void walk(Element e) {
      if (e.widget is LeafView) {
        result = e.widget as LeafView;
      } else {
        e.visitChildren(walk);
      }
    }

    walk(WidgetsBinding.instance.rootElement!);
    return result;
  }

  Future<bool> inject({bool first = false, int? wanted}) async {
    StatefulElement? element;
    void walk(Element e) {
      if (e.widget is LeafView) {
        element = e as StatefulElement;
      } else {
        e.visitChildren(walk);
      }
    }

    walk(WidgetsBinding.instance.rootElement!);
    if (element == null) return false;
    final dynamic view = element!.state;
    final Leaf page = view.page;
    final BookTextLayout? painter = view.text;
    if (painter == null) return false;
    final track = timing!, box = element!.renderObject! as RenderBox;
    final base = track.bases[page.section];
    final choices = <int>[];
    for (int i = 0; i < track.times.length; i++) {
      if (track.starts[i] >= base + page.end) break;
      if (track.starts[i] >= base + page.start &&
          (track.times[i] - sample).abs() > 1000)
        choices.add(i);
    }
    if (choices.isEmpty) return false;
    final measured = choices.where((i) => track.rank[i] >= 2).toList();
    final pool = measured.isEmpty ? choices : measured;
    if (wanted != null && !choices.contains(wanted)) return false;
    final i =
        wanted ??
        (first
            ? pool.first
            : pool[(pool.length * (taps.isEven ? .73 : .23)).floor()]);
    final boxes = painter.getBoxesForSelection(
      TextSelection(
        baseOffset: track.starts[i] - base,
        extentOffset: track.ends[i] - base,
      ),
    );
    if (boxes.isEmpty) return false;
    final local = boxes.first.toRect().center - Offset(0, page.top);
    if (!box.size.contains(local)) return false;
    final pos = box.localToGlobal(local);
    expected = i;
    log('tap', {
      'wanted': i,
      'verified': track.rank[i] >= 2,
      'dest': track.times[i],
      'delta': track.times[i] - sample,
    });
    for (int j = 0; j < 2; j++) {
      final pointer = 100 + 2 * taps + j;
      final binding = WidgetsBinding.instance;
      binding.handlePointerEvent(
        PointerDownEvent(
          pointer: pointer,
          position: pos,
          timeStamp: watch.elapsed,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (j == 1) secondUp = now;
      binding.handlePointerEvent(
        PointerUpEvent(
          pointer: pointer,
          position: pos,
          timeStamp: watch.elapsed,
        ),
      );
      if (j == 0) await Future<void>.delayed(const Duration(milliseconds: 75));
    }
    return true;
  }
}
