part of 'main.dart';

// The optional Italian model was installed separately by the older reader.
// Decode only a bounded window, never on a seek's critical path.
class LocalRepairs {
  LocalRepairs(this.s);
  final NativeSession s;
  Timer? timer;
  bool busy = false, unavailable = false;
  final tried = <int>{};
  DateTime? retry;

  void reset() {
    timer?.cancel();
    tried.clear();
    unavailable = false;
    retry = null;
  }

  void backOff() {
    timer?.cancel();
    retry = DateTime.now().add(const Duration(minutes: 2));
  }

  void follow(int word) {
    final track = s.timing, b = s.sound;
    if (unavailable ||
        busy ||
        (timer?.isActive ?? false) ||
        !s.visible ||
        !s.linked ||
        track == null ||
        b == null ||
        b.flag('transcriptionPaused') ||
        s.prefs['autoSpeech'] == false ||
        !s.following ||
        word < 0 ||
        word >= track.times.length ||
        (retry?.isAfter(DateTime.now()) ?? false))
      return;
    if (s.current?.str('language').toLowerCase().split(RegExp('[-_]')).first !=
        'it')
      return;
    final token = s.generation;
    timer = Timer(const Duration(milliseconds: 500), () => _repair(token));
  }

  Future<void> _repair(int token) async {
    final track = s.timing, b = s.sound, d = s.doc;
    if (token != s.generation ||
        s.prefs['autoSpeech'] == false ||
        busy ||
        s.disposed ||
        !s.linked ||
        !s.following ||
        !s.visible ||
        b == null ||
        d == null ||
        b.flag('transcriptionPaused') ||
        track == null ||
        track.starts.isEmpty)
      return;
    final limit = math.min(d.pages.length - 1, s.reader.integer('page') + 3);
    if (limit < 0) return;
    final edge = d.pages[limit],
        offset = track.bases[edge.section] + edge.start;
    final last = math.max(
      s.sample + 25000,
      math.min(
        s.sample + 90000,
        track.times[math.max(
          0,
          floorIndex(track.starts.length, (i) => track.starts[i] <= offset),
        )],
      ),
    );
    int? bucket;
    for (
      int i = math.max(0, track.at(s.sample));
      i < track.times.length && track.times[i] <= last;
      i++
    ) {
      final key = track.times[i] ~/ 16000;
      if (track.rank[i] < 5 && !tried.contains(key)) {
        bucket = key;
        break;
      }
    }
    if (bucket == null) return;
    final center = bucket * 16 + 8;
    final start = math.max(0, track.at((center - 9) * 1000));
    final end = math.min(start + 95, track.at((center + 9) * 1000));
    if (end - start < 5) return;
    final section = track.section(start), finish = track.section(end);
    final base = track.starts[start];
    final reference = [
      for (int j = section; j <= finish; j++)
        d.sections[j].text.substring(
          j == section ? base - track.bases[j] : 0,
          j == finish ? track.ends[end] - track.bases[j] : null,
        ),
    ].join('\n\n');
    if (reference.length > 1600) return;
    busy = true;
    try {
      final src = await s.source(b);
      if (token != s.generation || s.sound != b) return;
      final raw = await s.speech.call('ctc', b, {
        'center': center,
        'src': src,
        'reference': reference,
      });
      if (token != s.generation || s.sound != b || !s.linked) return;
      if (raw == null) {
        unavailable = true;
        return;
      }
      if (raw == '') {
        backOff();
        return;
      }
      tried.add(bucket);
      if (tried.length > 40) tried.remove(tried.first);
      final result = await decodeJob(raw);
      if (token != s.generation ||
          s.sound != b ||
          result['reference'] != reference)
        return;
      final verified = corroboratedCues(reference, base, result);
      // When prediction has drifted, recover from the unconstrained
      // audio decode. Keep only the short timed words, never model logits.
      final heard = [
        for (final h in result.rows('heard').take(128))
          if (h.number('confidence') >= .8 &&
              h.number('end') > h.number('start') &&
              (h.number('start') - center).abs() <= 12.5 &&
              h.str('word').isNotEmpty)
            {'word': h['word'], 'start': h['start'], 'end': h['end']},
      ];
      if (verified.isEmpty && heard.length < 6) return;
      if (!s.linked ||
          !s.following ||
          s.sound != b ||
          token != s.generation ||
          (s.sample / 1000 - center).abs() > 105)
        return;
      final link = s.soundState.putIfAbsent(
        'ebookLink',
        () => <String, dynamic>{'bookId': s.current!['id']},
      ) as Data;
      final saved = link.items('repairWindows');
      final recent = saved
          .where((w) => w['rolling'] == true && w['bucket'] != bucket)
          .toList();
      link['repairWindows'] = [
        ...saved.where((w) => w['rolling'] != true),
        ...recent.skip(math.max(0, recent.length - 47)),
        {
          'ctc': true,
          'rolling': true,
          'bucket': bucket,
          'cues': verified,
          if (heard.length >= 6) 'decodedWords': heard,
        },
      ];
      unawaited(s.align());
      await s.store.record(b, s.soundState);
    } catch (_) {
      if (token == s.generation) backOff();
    } finally {
      busy = false;
    }
  }
}

// A forced reading of a printed word is insufficient. Require matching
// independently decoded words, in order, as in the original acoustic pass.
List<Data> corroboratedCues(String reference, int base, Data result) {
  String key(String word) => word.toLowerCase().replaceAll(RegExp("['’-]"), '');
  final heard = result.rows('heard'), matches = <Data>[];
  int cursor = 0, last = 0;
  for (final c in result.rows('cues')) {
    final i = c.integer('offset', -1), j = c.integer('endOffset', -1);
    if (i < last ||
        j <= i ||
        j > reference.length ||
        c.number('confidence') < .7)
      continue;
    final word = reference.substring(i, j);
    for (int k = cursor; k < heard.length; k++) {
      final h = heard[k];
      if (h.number('start') > c.number('start') + .45) break;
      if (h.number('confidence') < .8 ||
          h.number('end') <= h.number('start') ||
          (h.number('start') - c.number('start')).abs() > .45 ||
          key(h.str('word')) != key(word))
        continue;
      if (matches.isNotEmpty &&
          (i - last > 200 || h.number('start') <= matches.last.number('start')))
        return [];
      matches.add({
        'word': word,
        'offset': i + base,
        'endOffset': j + base,
        'start': h['start'],
        'end': h['end'],
        'confidence': h['confidence'],
        'acousticRefined': true,
      });
      cursor = k + 1;
      last = j;
      break;
    }
  }
  if (matches.length < 6 ||
      matches
              .map((c) => key(c.str('word')))
              .where((w) => w.length >= 4)
              .toSet()
              .length <
          3)
    return [];
  return matches;
}
