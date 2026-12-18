part of 'main.dart';

// Use the selected offline model on a bounded window, off the seek path.
// The older Italian model remains available when compact mode is off.
// The audio clock and the reader's destination are separate until a phrase
// confirms them. A seek or a page turn invalidates the entire search.
class WordCheck {
  WordCheck(this.word, this.initial, this.serial, {this.buffered = false})
    : center = initial;
  final bool buffered;
  (int, int)? lower, upper;
  final visited = <int>{};
  final int word, initial, serial;
  int center, attempts = 0;
  bool fullWindow = false;
  int? projection;

  // Use the measured local reading rate to extrapolate over a short
  // unmatched gap. This only chooses where to listen next. It never sets
  // the playback clock or upgrades an estimated timestamp.
  void predict(Narration old, List<Data> cues) {
    final mid = cues[cues.length ~/ 2];
    final i = floorIndex(
      old.starts.length,
      (i) => old.starts[i] <= mid.integer('offset'),
    );
    if (i < 0 || old.starts[i] != mid['offset']) return;
    // As in 0.4.153, keep the closest independently heard word on each
    // side. Do not lose these bounds when a new transcript batch arrives.
    for (final c in cues) {
      final j = floorIndex(
        old.starts.length,
        (j) => old.starts[j] <= c.integer('offset'),
      );
      if (j < 0 || old.starts[j] != c['offset']) continue;
      final t = (c.number('start') * 1000).round();
      if (j < word && (lower == null || lower!.$1 < j)) lower = (j, t);
      if (j > word && (upper == null || upper!.$1 > j)) upper = (j, t);
    }
    predictFrom(old, i, (mid.number('start') * 1000).round());
  }

  void predictFrom(Narration old, int i, int heard) {
    if (i < 0 || i >= old.times.length || word >= old.times.length) return;
    final expected = old.times[i], destination = old.times[word];
    if (expected < 180000 || (destination - expected).abs() < 12000) return;
    final pace = (heard / expected).clamp(.85, 1.20);
    projection = heard + ((destination - expected) * pace).round();
  }

  bool waiting = false;
  // The deadline is scheduled independently of playback ticks.

  // A new timeline incorporates the passage heard at the last probe.
  // Aim the next clip at the *word* on that timeline, even if the player
  // has already advanced or the target is several pages away.
  bool advance(Narration track, int duration) {
    waiting = false;
    if (++attempts >= 5 || word >= track.times.length) return false;
    visited.add(center ~/ 4000);
    var revised = projection ?? track.times[word];
    final left = lower, right = upper;
    final heard = left ?? right;
    // Once the spoken passage is located, the surrounding transcript may
    // be on the wrong clock. Avoid walking back to its stale estimates
    // when an intervening window contains silence or uncertain speech.
    if (buffered && heard != null && (left == null || right == null)) {
      final distance = word - heard.$1;
      final remaining = revised - heard.$2;
      if (projection == null && (center - heard.$2).abs() >= 9000) {
        revised = center + distance.sign * 10000;
      } else if (remaining * distance.sign < distance.abs() * 180 ||
          remaining.abs() > distance.abs() * 750) {
        final msPerWord = (heard.$2 / math.max(1, heard.$1)).clamp(290, 520);
        revised = heard.$2 + (distance * msPerWord).round();
      }
    }
    if (left != null && right != null && right.$2 > left.$2) {
      final gap = track.starts[right.$1] - track.starts[left.$1];
      revised =
          left.$2 +
          (right.$2 - left.$2) *
              (track.starts[word] - track.starts[left.$1]) ~/
              gap;
    } else if (left != null && revised <= left.$2 ||
        right != null && revised >= right.$2) {
      final edge = left ?? right!;
      revised = edge.$2 + (word - edge.$1) * 370;
    }
    projection = null;
    fullWindow =
        (revised - center).abs() < 12000 ||
        attempts >= 2 ||
        (buffered && heard != null && (word - heard.$1).abs() < 250);
    if ((revised - center).abs() >= 4500) {
      center = revised;
    } else {
      // Silence, a repeated line or a clipped end. Try overlapping audio
      // on either side once, never a speculative seek to another chapter.
      if (attempts >= 3 && !track.hasPhraseNear(center)) return false;
      center = revised + (attempts.isOdd ? 8000 : -8000);
    }
    center = center.clamp(0, duration);
    if (visited.contains(center ~/ 4000)) {
      for (final step in [8000, -8000, 16000, -16000]) {
        final next = (revised + step).clamp(0, duration);
        if (!visited.contains(next ~/ 4000)) {
          center = next;
          return true;
        }
      }
      return false;
    }
    return true;
  }
}

class LocalRepairs {
  LocalRepairs(this.s);
  final NativeSession s;
  Timer? timer;
  bool busy = false, unavailable = false;
  final tried = <int>{};
  bool get compact => s.prefs.flag('compactAlignment');
  DateTime? retry;

  WordCheck? check;
  bool get acousticCheck => compact && !unavailable;
  bool get checking => check != null;

  bool needsCheck(Narration track, int i) {
    final b = s.sound;
    if (b == null ||
        b.flag('transcriptionPaused') ||
        s.prefs['autoSpeech'] == false ||
        (!acousticCheck && s.speech.book != b) ||
        track.protectedWord(i))
      return false;
    if (acousticCheck) return !track.timedWord(i, minimumRank: 9);
    return !track.timedWord(i, minimumRank: 5) &&
        !track.hasPhraseNear(track.times[i], radius: 3500);
  }

  Timer? deadline;
  void beginCheck(Narration track, int i, {bool buffered = false}) {
    cancelCheck();
    if (!needsCheck(track, i)) return;
    timer?.cancel();
    retry = null;
    final q = check = WordCheck(
      i,
      track.times[i],
      s.serial,
      buffered: buffered,
    );
    deadline = Timer(Duration(seconds: buffered ? 75 : 145), () {
      if (q != check) return;
      if (q.buffered && q.waiting) {
        // The clip already covers the word. Let the in-flight merge
        // finish once, even on a large book under memory pressure.
        deadline = Timer(const Duration(seconds: 10), () {
          if (q == check) fail();
        });
      } else {
        fail();
      }
    });
    s.audioInfo({
      'checkingWord': true,
      'waitingForWord': buffered,
      'checkAttempt': 1,
    });
  }

  void cancelCheck() {
    if (check == null) return;
    deadline?.cancel();
    check = null;
    if (!s.disposed)
      s.audioInfo({'checkingWord': false, 'waitingForWord': false});
  }

  void fail([String reason = 'Could not verify this word.']) {
    final held = check?.buffered == true;
    cancelCheck();
    s.pinned = -1;
    if (held) s.following = false;
    if (!s.disposed) s.notice(reason);
  }

  void playEstimate() {
    final q = active;
    if (q == null) return;
    cancelCheck();
    final index = s.timing!;
    s.pinned = q.word;
    s.pinnedAt = index.times[q.word];
    unawaited(s.media('word', s.pinnedAt));
  }

  WordCheck? get active {
    final q = check;
    if (q == null) return null;
    if (q.serial != s.serial ||
        !s.linked ||
        !s.following ||
        !s.visible ||
        s.sound!.flag('transcriptionPaused') ||
        s.prefs['autoSpeech'] == false ||
        !q.buffered && s.audio.value.flag('paused')) {
      cancelCheck();
      s.pinned = -1;
      return null;
    }
    return q;
  }

  // Called on the new clock before allowing an unrelated passage to
  // take the highlight. Only move playback if the requested phrase was
  // actually found. Never steal the next gesture, pause or manual seek.
  void reconcile(Narration index, WordCheck? completed, {Narration? previous}) {
    final q = active;
    if (q == null || s.audio.value.flag('seeking')) return;
    final target = index.times[q.word];
    final minimum = q.buffered ? 9 : 3;
    if ((!q.buffered ||
            completed == q &&
                q.waiting &&
                (target - q.center).abs() <= 15000) &&
        index.timedWord(q.word, minimumRank: minimum) &&
        index.hasPhraseNear(target, minimumRank: minimum)) {
      cancelCheck();
      if (q.buffered || (target - q.initial).abs() > 900) {
        s.pinned = q.word;
        s.pinnedAt = target;
        s.showWord(index, q.word);
        unawaited(s.media('word', target));
        s.speech.prioritize(target / 1000);
      } else {
        s.pinned = -1;
      }
    } else if (q == completed && q.waiting) {
      if (!acousticCheck &&
          previous != null &&
          index.hasPhraseNear(q.center, minimumRank: 3)) {
        final heard = index.at(q.center);
        if (heard >= 0) q.predictFrom(previous, heard, index.times[heard]);
      }
      advance(q, index);
    }
  }

  void advance(WordCheck q, Narration index) {
    if (q != active) return;
    if (!q.advance(index, (s.sound!.number('duration') * 1000).round())) {
      fail();
    } else {
      s.audioInfo({'checkAttempt': q.attempts + 1});
    }
  }

  // Keep the passage that established the clock. A later narrow
  // refinement of the same bucket must not delete its own reference.
  static List keepWindows(List saved, Data next) {
    final recent =
        saved
            .where(
              (w) =>
                  w['bookId'] == next['bookId'] &&
                  (w['bucket'] != next['bucket'] ||
                      (w['recovered'] == true) != next.flag('recovered')),
            )
            .toList()
          ..add(next);
    while (recent.length > 32) {
      final n = recent.where((w) => w['recovered'] == true).length;
      final victim = n > 8
          ? 0
          : recent.indexWhere((w) => w['recovered'] != true);
      recent.removeAt(victim);
    }
    return recent;
  }

  void reset() {
    cancelCheck();
    timer?.cancel();
    tried.clear();
    unavailable = false;
    retry = null;
  }

  void backOff({bool memory = false}) {
    timer?.cancel();
    final delay = memory && compact
        ? const Duration(seconds: 8)
        : const Duration(minutes: 2);
    retry = DateTime.now().add(delay);
    // A buffered seek has no advancing playback ticker to trigger a retry.
    // Wake this request explicitly, only if it still owns the player.
    final q = check;
    if (q != null && q.buffered) {
      s.audioInfo({'checkAttempt': 0});
      timer = Timer(delay, () {
        if (q != active) return;
        retry = null;
        follow(q.word);
      });
    }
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
    timer = Timer(
      Duration(milliseconds: checking ? 130 : 500),
      () => _repair(token),
    );
  }

  // A 24-second recovery window needs to cover the playhead *after*
  // processing, even at the trailing edge of a 16-second bucket. Keep
  // at least two seconds behind the player and avoid the end of the file.
  static int recoveryCenter(int middle, int position, double rate, int end) {
    final lead = (10 * rate).round().clamp(0, 10);
    final ahead = math.min(end - 12, position ~/ 1000 + lead);
    return math.max(middle, ahead);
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
    if (fast &&
        !checking &&
        ((s.readingOpening && s.sample < 164000) ||
            s.audio.value.flag('paused')))
      return;
    if (d.pages.isEmpty) return;
    final q = fast ? active : null;
    if (q != null && q.waiting) return;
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
    int? bucket = q == null ? null : q.center ~/ 16000;
    for (
      int i = math.max(
        fast ? math.max(0, track.openingWord) : 0,
        track.at(s.sample),
      );
      bucket == null && i < track.times.length && track.times[i] <= last;
      i++
    ) {
      final key = track.times[i] ~/ 16000;
      if ((track.rank[i] < 5 || fast && track.rank[i] < 9 && key % 8 == 0) &&
          !tried.contains(key)) {
        bucket = key;
        break;
      }
    }
    if (bucket == null) return;
    var center = q != null ? (q.center / 1000).round() : bucket * 16 + 8;
    // A cold seek far into a long recording may miss by thousands of
    // words. Check a tap independently of its provisional playback pin.
    final reacquire =
        fast &&
        q == null &&
        center >= 60 &&
        !track.hasPhraseNear(center * 1000, radius: 18000, minimumRank: 5);
    if (reacquire) {
      center = recoveryCenter(
        center,
        s.sample,
        s.audio.value.number('rate', 1),
        b.number('duration').floor(),
      );
    }
    // Recheck long uninterrupted playback against the free acoustic
    // decode periodically, even if a narrow match appears plausible.
    final audit =
        fast &&
        q == null &&
        center >= 164 &&
        bucket % 8 == 0 &&
        !track.hasPhraseNear(center * 1000, radius: 5000, minimumRank: 9);
    final locate = fast && (q != null || reacquire || audit);
    if (q != null) s.audioInfo({'checkAttempt': q.attempts + 1});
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
    if (reference.length > (locate ? 65536 : 1600)) {
      if (q != null) fail();
      return;
    }
    busy = true;
    try {
      final src = await s.source(b);
      if (token != s.generation || s.sound != b) return;
      final raw = await s.speech.call(fast ? 'compact' : 'ctc', b, {
        'center': center,
        'src': src,
        'reference': reference,
        if (locate) 'locate': true,
        if (q != null) 'interactive': true,
        if (q != null && !q.fullWindow) 'shortProbe': true,
      });
      if (token != s.generation || s.sound != b || !s.linked || fast != compact)
        return;
      if (fast && (s.serial != requestSerial || q != active)) return;
      if (raw == null) {
        if (q != null) fail('Alignment model unavailable.');
        unavailable = true;
        return;
      }
      if (raw == '') {
        backOff(memory: fast);
        return;
      }
      if (q != null && (raw is! List || raw.length < 12)) {
        advance(q, s.timing ?? track);
        return;
      }
      if (q == null) tried.add(bucket);
      if (tried.length > 40) tried.remove(tried.first);
      if (fast) {
        if (!compact ||
            !s.following ||
            !s.visible ||
            b.flag('transcriptionPaused') ||
            s.prefs['autoSpeech'] == false ||
            raw is! List ||
            raw.length < 6 ||
            q == null && (s.sample / 1000 - center).abs() > 105)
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
              reacquire &&
                  !audit &&
                  live.hasPhraseNear(
                    center * 1000,
                    radius: 18000,
                    minimumRank: 5,
                  ))
            return;
        } else if (!_apply(live, cues)) {
          return;
        }
        final saved = s.soundState.items('compactWindows');
        s.soundState['compactWindows'] = keepWindows(saved, {
          'bookId': s.current!['id'],
          'bucket': bucket,
          'cues': cues,
          if (locate) ...{'recovered': true, 'audioLocated': true},
        });
        if (locate) {
          if (q != null) {
            q.predict(live, cues);
            final offset = live.starts[q.word];
            if (offset < cues.first.integer('offset') ||
                offset > cues.last.integer('offset')) {
              // No hit yet. Keep the newly located passage for the final
              // merge, without rebuilding a whole novel for each probe.
              advance(q, live);
              return;
            }
            q.waiting = true;
          }
          await s.align();
          if (token != s.generation || s.disposed || s.sound != b || !s.linked)
            return;
        } else if (!s.audio.value.flag('seeking')) {
          if (s.pinned >= 0 &&
              s.sample > s.pinnedAt + 350 &&
              live.hasPhraseNear(s.sample))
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
      if (token == s.generation && s.serial == requestSerial) {
        if (active != null) fail();
        backOff();
      }
    } finally {
      busy = false;
      if (token == s.generation && active != null && s.highlight.value >= 0)
        follow(s.highlight.value);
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
