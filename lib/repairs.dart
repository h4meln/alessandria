part of 'main.dart';

// Use the selected offline model on a bounded window, off the seek path.
// The older Italian model remains available when compact mode is off.
class LocalRepairs {
  LocalRepairs(this.s);
  final NativeSession s;
  Timer? timer;
  bool busy = false, unavailable = false;
  final tried = <int>{};
  bool get compact => s.prefs.flag('compactAlignment');
  DateTime? retry;

  void reset() {
    timer?.cancel();
    tried.clear();
    unavailable = false;
    retry = null;
  }

  void backOff({bool memory = false}) {
    timer?.cancel();
    retry = DateTime.now().add(
      memory && compact
          ? const Duration(seconds: 8)
          : const Duration(minutes: 2),
    );
  }

  bool _apply(Narration track, List cues) {
    final d = s.doc;
    if (d == null) return false;
    return track.refine(cues, (i) {
      final section = track.section(i);
      return d.sections[section].text.substring(
        track.starts[i] - track.bases[section],
        track.ends[i] - track.bases[section],
      );
    }, (s.sound!.number('duration') * 1000).round());
  }

  void restore(Narration track) {
    if (!compact || s.current == null || s.sound == null) return;
    for (final window in s.soundState.rows('compactWindows').reversed) {
      if (window['bookId'] == s.current!['id'] && !window.flag('recovered'))
        _apply(track, window.items('cues'));
    }
  }

  // Avoid making Whisper repeat audio already covered by acoustic evidence.
  bool covers(int ms) {
    final track = s.timing;
    if (!compact || track == null || !s.linked || unavailable) return false;
    final start = math.max(0, track.at(ms));
    final stop = math.min(track.times.length, track.at(ms + 12000) + 1);
    var strong = 0;
    for (int i = start; i < stop; i++) {
      if (track.rank[i] >= 5) strong++;
    }
    return strong >= 6 && strong * 3 >= 2 * (stop - start);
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
    if (!compact &&
        s.current?.str('language').toLowerCase().split(RegExp('[-_]')).first !=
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
    final fast = compact;
    if (fast && (s.readingOpening || s.audio.value.flag('paused'))) return;
    if (d.pages.isEmpty) return;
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
      int i = math.max(
        fast ? math.max(0, track.openingWord) : 0,
        track.at(s.sample),
      );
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
    // A cold seek far into a long recording may miss by thousands of
    // words. Locate a unique passage only without a nearby anchor or pin.
    final locate =
        fast &&
        center >= 164 &&
        s.pinned < 0 &&
        !track.hasEvidenceNear(center * 1000, 36000);
    final requestSerial = s.serial;
    final projected = track.at(center * 1000);
    final start = locate
        ? math.max(0, projected - 4096)
        : fast
        ? math.max(
            math.max(0, track.openingWord),
            track.at((center - 15) * 1000) - 8,
          )
        : math.max(0, track.at((center - 9) * 1000));
    final end = locate
        ? math.min(track.starts.length - 1, projected + 4096)
        : fast
        ? math.min(
            track.starts.length - 1,
            math.min(start + 135, track.at((center + 15) * 1000) + 8),
          )
        : math.min(start + 95, track.at((center + 9) * 1000));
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
    if (reference.length > (locate ? 65536 : 1600)) return;
    busy = true;
    try {
      final src = await s.source(b);
      if (token != s.generation || s.sound != b) return;
      final raw = await s.speech.call(fast ? 'compact' : 'ctc', b, {
        'center': center,
        'src': src,
        'reference': reference,
        if (locate) 'locate': true,
      });
      if (token != s.generation || s.sound != b || !s.linked || fast != compact)
        return;
      if (raw == null) {
        unavailable = true;
        return;
      }
      if (raw == '') {
        backOff(memory: fast);
        return;
      }
      tried.add(bucket);
      if (tried.length > 40) tried.remove(tried.first);
      if (fast) {
        if (!compact ||
            !s.following ||
            !s.visible ||
            b.flag('transcriptionPaused') ||
            s.prefs['autoSpeech'] == false ||
            raw is! List ||
            raw.length < 6 ||
            (s.sample / 1000 - center).abs() > 105)
          return;
        final cues = <Data>[];
        for (final item in raw) {
          final c = Map<String, dynamic>.from(item);
          final offset = c.integer('offset', -1);
          if (offset < 0 || !reference.startsWith(c.str('word'), offset))
            return;
          cues.add({...c, 'offset': offset + base});
        }
        final live = s.timing;
        if (live == null) return;
        if (locate) {
          if (cues.length < 12 ||
              s.serial != requestSerial ||
              s.pinned >= 0 ||
              live.hasEvidenceNear(center * 1000, 36000))
            return;
        } else if (!_apply(live, cues)) {
          return;
        }
        final saved = s.soundState.items('compactWindows');
        final recent = saved.where((w) => w['bucket'] != bucket).toList();
        s.soundState['compactWindows'] = [
          ...recent.skip(math.max(0, recent.length - 31)),
          {
            'bookId': s.current!['id'],
            'bucket': bucket,
            'cues': cues,
            if (locate) 'recovered': true,
          },
        ];
        if (locate) {
          await s.align();
          if (token != s.generation || s.disposed || s.sound != b || !s.linked)
            return;
        } else if (!s.audio.value.flag('seeking')) {
          if (s.pinned >= 0 &&
              s.sample > s.pinnedAt + 350 &&
              live.evidence.isNotEmpty &&
              live.times[live.evidence.last] >= s.pinnedAt)
            s.pinned = -1;
          s.syncTime();
        }
        s.paintRevision.value++;
        await s.store.record(b, s.soundState);
        return;
      }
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
