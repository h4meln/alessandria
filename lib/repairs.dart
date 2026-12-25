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
  int? bestDistance;
  int extensions = 0;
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

  // Use measured words from this audio neighbourhood for the next probe.
  // An interpolated word at the exact centre can be in a different sentence.
  void heardPhrase(Narration old, Narration now) {
    final points = now.evidence;
    final radius = fullWindow ? 12000 : 8000;
    var k =
        floorIndex(
          points.length,
          (j) => now.times[points[j]] < center - radius,
        ) +
        1;
    int nearest = -1;
    for (; k < points.length; k++) {
      final i = points[k], time = now.times[i];
      if (time > center + radius) break;
      if (now.rank[i] < 3) continue;
      if (i < word && (lower == null || i > lower!.$1)) lower = (i, time);
      if (i > word && (upper == null || i < upper!.$1)) upper = (i, time);
      if (nearest < 0 || (word - i).abs() < (word - nearest).abs()) nearest = i;
    }
    if (nearest >= 0) predictFrom(old, nearest, now.times[nearest]);
  }

  void predictFrom(Narration old, int i, int heard) {
    if (i < 0 || i >= old.times.length || word >= old.times.length) return;
    final expected = old.times[i], destination = old.times[word];
    // When the beginning is unspoken, the prefix of a partially matched
    // book has a distorted pace. With a second, independent phrase farther
    // ahead, use the actual interval between the two recorded passages.
    // Only the next probe moves. Playback still needs local confirmation.
    if (buffered &&
        i - word >= 25 &&
        lower == null &&
        old.evidence.isNotEmpty) {
      final points = old.evidence;
      final after = i + math.max(160, (i - word) ~/ 2);
      final k = floorIndex(points.length, (j) => points[j] < after) + 1;
      for (int p = k; p < points.length && p < k + 32; p++) {
        final next = points[p];
        if (next - i > 6000) break;
        if (old.rank[next] < 3 ||
            !old.hasPhraseNear(old.times[next], minimumRank: 3))
          continue;
        final elapsed = old.times[next] - heard;
        if (elapsed < 60000) continue;
        final rate = elapsed / (next - i);
        if (rate >= 220 && rate <= 650) {
          projection = heard - ((i - word) * rate).round();
          return;
        }
      }
    }
    if (expected < 180000 || (destination - expected).abs() < 12000) return;
    // A narrator may omit a printed introduction. For a backwards search
    // scaling by elapsed audio spreads that omission over every word.
    // Use the unaffected tail of the book to estimate the local pace.
    final end = old.times.last;
    final pace =
        (destination < expected &&
                    heard < expected - 30000 &&
                    end - expected > 180000
                ? (end - heard) / (end - expected)
                : heard / expected)
            .clamp(.85, 1.20);
    projection = heard + ((destination - expected) * pace).round();
  }

  bool waiting = false;
  bool mergedDuringSeek = false;
  // The deadline is scheduled independently of playback ticks.

  // A new timeline incorporates the passage heard at the last probe.
  // Aim the next clip at the *word* on that timeline, even if the player
  // has already advanced or the target is several pages away.
  bool advance(Narration track, int duration) {
    waiting = false;
    if (word >= track.times.length) return false;
    attempts++;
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
    // A cold 16-second sample can contain only credits, abbreviations or
    // music. Search the adjacent 24-second windows in both directions
    // before repeating it. A probe never changes the playback position.
    if (buffered &&
        heard == null &&
        (revised - initial).abs() < 4500 &&
        !track.hasPhraseNear(center, minimumRank: 3)) {
      fullWindow = true;
      for (final step in [20000, -20000, 40000, -40000]) {
        final next = (initial + step).clamp(0, duration);
        if (!visited.contains(next ~/ 4000)) {
          center = next;
          return true;
        }
      }
      return false;
    }
    if ((revised - center).abs() >= 4500) {
      center = revised;
    } else {
      // Silence, a repeated line or a clipped end. Try overlapping audio
      // on either side once, never a speculative seek to another chapter.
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
  bool get checking => check != null || holding;

  // A passage hold owns one Android command serial. A paused callback
  // acknowledges the exact media position before any search can resume it.
  int? _heldSerial, _rollingSerial;
  bool _acknowledged = false, _coldPlay = false;
  int _passes = 0;
  int _scannedSeconds = 0;
  bool get holding => _heldSerial != null;
  bool get findingOpening => holding && _coldPlay && s.sample == 0;
  // Wait once after locating a new destination or recovering lost speech.
  // A verified double tap never takes this path. Only continuous support
  // from the paused clock counts, not a few words on a later page.
  bool buffering = false;
  Timer? _bufferDeadline;
  bool _waitedForBuffer = false, _startedBufferWait = false;
  int _bufferPasses = 0;
  int? openingBufferMs;
  bool _startWhenReady(Narration t, {int? opening}) {
    openingBufferMs = opening;
    if (compact || !canSearch) return true;
    final from = opening ?? s.sample;
    final target = (38000 * s.audio.value.number('rate', 1)).round().clamp(
      32000,
      64000,
    );
    final end = math.min(
      from + target,
      (s.sound!.number('duration') * 1000).round(),
    );
    final gap = firstGap(t, from, end, continuous: true);
    if (gap == null) return true;
    final ahead = math.max(0, gap - from);
    // A slow decoder can still be on its first clip after a minute.
    // Time alone cannot justify restarting on the last word of a phrase.
    final minimum = (target * .6).round();
    if ((_waitedForBuffer || _bufferPasses >= 3) && ahead >= minimum) {
      return true;
    }
    if (!buffering) {
      buffering = true;
      _waitedForBuffer = false;
      final owner = _heldSerial;
      // Finding the passage may consume almost the whole search budget.
      // Give prefill its own bounded wait, only once per pause.
      if (!_startedBufferWait) {
        _startedBufferWait = true;
        deadline?.cancel();
        deadline = Timer(const Duration(seconds: 145), () {
          if (_heldSerial == owner && !s.disposed) {
            fail('Could not match this passage.');
          }
        });
      }
      _bufferDeadline = Timer(const Duration(seconds: 55), () {
        if (owner != _heldSerial || !buffering || s.disposed) return;
        _waitedForBuffer = true;
        final track = s.timing;
        if (track != null) reconcileHeld(track);
      });
    }
    s.audioInfo({'bufferingSpeech': true, 'bufferSeconds': ahead ~/ 1000});
    return false;
  }

  void playBuffered() {
    final t = s.timing;
    if (!buffering ||
        _heldSerial != s.serial ||
        !s.following ||
        !s.visible ||
        !s.audio.value.flag('paused') ||
        t == null ||
        s.audio.value.flag('seeking'))
      return;
    if (openingBufferMs != null) {
      final first = _verifiedOpening(t);
      if (first < 0) {
        reconcileHeld(t);
        return;
      }
      _joinOpening(t, first);
      return;
    }
    if (!coversPosition(t, s.sample)) {
      buffering = false;
      s.audioInfo({'bufferingSpeech': false});
      return;
    }
    final i = t.at(s.sample);
    cancelCheck();
    s.showWord(t, i);
    unawaited(s.media('play'));
  }

  void bufferedClip() {
    if (buffering) _bufferPasses++;
  }

  // A user-enabled local word aligner works on a bounded audio clip.
  // Never start or resume full-book transcription to check a word.
  bool get canSearch =>
      s.linked &&
      s.visible &&
      (compact
          ? acousticCheck
          : s.prefs['autoSpeech'] != false &&
                s.sound?['transcriptionPaused'] != true &&
                s.speech.book != null &&
                s.speech.book == s.sound);

  bool supports(Narration t, int i, int ms) {
    if (!compact &&
        t.inPassage(i) &&
        i + 1 < t.times.length &&
        ms >= t.times[i] &&
        ms < t.times[i + 1])
      return true;
    if (i < 0 || i >= t.times.length || (ms - t.times[i]).abs() > 1800) {
      return false;
    }
    if (t.protectedWord(i)) return true;
    final rank = compact ? 5 : 3;
    if (!t.hasPhraseNear(ms, radius: 6000, minimumRank: rank)) return false;
    if (t.rank[i] >= rank) return true;
    // A phrase can contain a few poorly pronounced or hyphenated words.
    // Bridge only an interior gap in measured speech. This never changes
    // the confidence of the words.
    // For fast narration, an eight-word name or dialogue exchange can
    // be shorter than a six-word phrase. Require short consecutive runs
    // on BOTH sides before following through this larger word count.
    // These words remain estimates even on immediate replay.
    final limit = compact ? 7 : 9;
    int a = i, b = i;
    while (a > 0 && i - a < limit && t.rank[a] < rank) a--;
    while (b + 1 < t.times.length && b - a <= limit && t.rank[b] < rank) b++;
    if (b - a > limit ||
        t.rank[a] < rank ||
        t.rank[b] < rank ||
        ms < t.times[a] ||
        ms >= t.times[b])
      return false;
    final span = t.times[b] - t.times[a];
    if (b - a <= 7 && span <= 3200) return true;
    if (compact ||
        b - a < 7 ||
        span > 3600 ||
        span < (b - a) * 105 ||
        a < 2 ||
        b + 2 >= t.times.length)
      return false;
    return t.rank[a - 1] >= rank &&
        t.rank[a - 2] >= rank &&
        t.rank[b + 1] >= rank &&
        t.rank[b + 2] >= rank &&
        t.times[a] - t.times[a - 2] <= 1800 &&
        t.times[b + 2] - t.times[b] <= 1800;
  }

  // Four measured words in a small neighbourhood, including a consecutive
  // pair. An isolated cue in the middle of a gap is not another anchor.
  int _phraseEdge(Narration t, int i, int direction, int minimum) {
    int edge = -1, last = -1, hits = 0;
    bool pair = false, distinctive = false;
    for (
      int j = i;
      j >= 0 && j < t.times.length && (j - i).abs() <= 54;
      j += direction
    ) {
      if (t.rank[j] < minimum) continue;
      if (edge < 0 ||
          (t.times[edge] - t.times[j]).abs() > 3500 ||
          (edge - j).abs() > 7) {
        edge = j;
        hits = 0;
        pair = distinctive = false;
      }
      if (hits > 0 && (j - last).abs() == 1) pair = true;
      if (t.ends[j] - t.starts[j] >= 4) distinctive = true;
      last = j;
      if (++hits >= 4 && pair && distinctive) return edge;
    }
    return -1;
  }

  // Different recordings can bracket an omission. This is permission to
  // follow on the *existing* audio clock, never to skip to the next cue.
  // A completed acoustic probe still needs tighter brackets.
  bool _betweenPhrases(Narration t, int i, int ms, {bool tap = false}) {
    if (i < 0 ||
        i + 1 >= t.times.length ||
        ms < t.times[i] ||
        ms >= t.times[i + 1])
      return false;
    final minimum = compact ? (tap ? 9 : 5) : 3;
    if (!compact && !tap && _localTiming(t, i)) return true;
    final a = _phraseEdge(t, i, -1, minimum);
    if (a < 0 || ms - t.times[a] > (tap ? 2400 : 18000)) return false;
    final b = _phraseEdge(t, i + 1, 1, minimum);
    if (b < 0 || b - a > (tap ? 8 : 48)) return false;
    final span = t.times[b] - t.times[a];
    return span >= (b - a) * 105 &&
        span <= (tap ? 3200 : math.min(18000, 4500 + (b - a) * 750));
  }

  // A passage can contain several damaged words on the same side of a
  // gap. Use the closest measured boundaries, then look *outwards* for
  // corroboration. Requiring every adjacent word to be strong rejects
  // sparse dialogue even when the clock is well constrained on both sides.
  bool _localTiming(Narration t, int i) {
    if (i < 0 || i + 1 >= t.rank.length) return false;
    int a = i, b = i + 1;
    while (a >= 0 && t.rank[a] < 3 && i - a < 56) {
      a--;
    }
    if (a < 0 || t.rank[a] < 3) return false;
    while (b < t.rank.length && t.rank[b] < 3 && b - a < 56) {
      b++;
    }
    if (b == t.rank.length || b - a > 56 || t.rank[b] < 3) return false;
    final span = t.times[b] - t.times[a];
    // Two adjacent recognized words may be separated by one short
    // syllable. Check the surrounding pace instead of stopping on the
    // second half of a contraction. Never extend this to missing words.
    final adjacent = b == a + 1 && span > 0 && span < 105;
    if (!adjacent && span < 105 * (b - a) ||
        span > 24000 ||
        span > 3500 + (b - a) * 780 ||
        t.section(b) - t.section(a) > 1)
      return false;
    // The first cue after a longer omission can have no other cue in
    // its immediate wake. For a short interval only, let the same
    // preceding/following phrase corroborate that boundary again.
    final short = b - a <= 9 && span <= 4000;
    final reach = short ? 36 : 20;
    int count(int edge, int direction) {
      int hits = 0;
      for (
        int j = edge;
        j >= 0 && j < t.rank.length && (edge - j).abs() <= reach;
        j += direction
      ) {
        final delta = (t.times[j] - t.times[edge]).abs();
        if (delta > (short ? 20000 : 10000)) break;
        if ((adjacent || (edge - j).abs() > 20) &&
            (delta < 105 * (edge - j).abs() ||
                delta > 3500 + 780 * (edge - j).abs() ||
                (t.section(edge) - t.section(j)).abs() > 1))
          break;
        if (t.rank[j] >= 3 && ++hits == 5) break;
      }
      return hits;
    }

    final left = count(a, -1), right = count(b, 1);
    return left >= 2 && right >= 2 && left + right >= (span > 12000 ? 8 : 6);
  }

  bool coversPosition(Narration t, int ms) {
    final i = t.at(ms);
    return supports(t, i, ms) || _betweenPhrases(t, i, ms);
  }

  // Give an in-flight window time to land. Always count from a measured
  // phrase, never from the previous estimate. Scrubs, pauses and a new
  // destination cannot borrow this grace period.
  bool canFollow(Narration t, int i, int ms) {
    if (supports(t, i, ms) || _betweenPhrases(t, i, ms)) return true;
    final last = s.highlight.value;
    if (i < 0 ||
        i >= t.times.length ||
        last < 0 ||
        i < last ||
        i - last > 4 ||
        s.audio.value.flag('paused') ||
        !canSearch ||
        checking ||
        (compact ? !busy : !s.speech.updatingNear(ms)))
      return false;
    final a = _phraseEdge(t, i, -1, compact ? 5 : 3);
    if (a < 0 || a > last || i - a > 24) return false;
    final span = ms - t.times[a];
    return span >= (i - a) * 105 &&
        span <= 8000 &&
        (ms - t.times[i]).abs() <= 1800;
  }

  void hold({bool rolling = false, bool coldPlay = false}) {
    cancelCheck();
    _coldPlay = coldPlay;
    _rollingSerial = rolling ? s.serial - 1 : null;
    timer?.cancel();
    retry = null;
    _heldSerial = s.serial;
    _acknowledged = false;
    _passes = 0;
    _scannedSeconds = 0;
    s.pinned = -1;
    s.highlight.value = -1;
    s.audioInfo({
      'paused': true,
      'checkingWord': true,
      'waitingForPassage': true,
      'findingOpening': findingOpening,
      'scannedSeconds': 0,
      'matchUnavailable': !canSearch,
      'checkAttempt': 1,
    });
    s.animate();
    if (!canSearch) return;
    _watchProgress();
  }

  void _watchProgress() {
    final request = _heldSerial;
    deadline?.cancel();
    deadline = Timer(Duration(seconds: compact ? 75 : 145), () {
      if (_heldSerial == request) fail('Could not match this passage.');
    });
  }

  // Only actual forward progress extends the timeout. A blocked worker or
  // a repeated result must not keep playback in the waiting state forever.
  void scannedOpening(int seconds) {
    if (!findingOpening ||
        buffering ||
        !canSearch ||
        !s.following ||
        _heldSerial != s.serial ||
        seconds <= _scannedSeconds)
      return;
    _scannedSeconds = seconds;
    s.audioInfo({'scannedSeconds': seconds, 'matchUnavailable': false});
    _watchProgress();
  }

  void pausedClock() {
    final q = check;
    final track = s.timing;
    if (q != null && q.mergedDuringSeek && track != null) {
      reconcile(track, q);
      if (active == q) follow(q.word);
      return;
    }
    if (!holding || _heldSerial != s.serial) return;
    if (!s.audio.value.flag('paused')) {
      // A transport command from the system superseded the pause.
      cancelCheck();
      return;
    }
    if (_acknowledged) return;
    _acknowledged = true;
    if (!compact && canSearch) s.speech.prioritize(s.sample / 1000);
  }

  // The standard decoder shares Whisper with sequential transcription.
  // A stopped clock gets its own finite search, even if a rolling clip
  // has already visited this part of the recording.
  (int, double)? get heldClip {
    if (compact ||
        buffering ||
        !_acknowledged ||
        _heldSerial != s.serial ||
        !canSearch ||
        !s.following ||
        s.aligning)
      return null;
    // At zero the sequential worker already has the first window. Even
    // one duplicate urgent clip launches follow-up clips ahead of it and
    // leaves the full transcript several windows behind playback.
    if (findingOpening) return null;
    if (_passes >= 3) {
      fail('Could not match this passage.');
      return null;
    }
    final duration = s.sound!.number('duration');
    final at = s.sample / 1000;
    var center = at + const [5.0, -3.0, 15.0][_passes];
    if (at < 10) center = 12.0 + _passes * 4;
    if (duration > 24 && at > duration - 10)
      center = duration - 12 - _passes * 4;
    s.audioInfo({'checkAttempt': _passes + 1});
    return (s.serial, center.clamp(0.0, duration));
  }

  void completedClip(int? owner) {
    if (owner != null && owner == _heldSerial && owner == s.serial) _passes++;
  }

  // Locate the first hole in continuous support. Interpolated words inside
  // a short, bounded phrase stay estimates and do not consume another pass.
  int? firstGap(Narration t, int from, int until, {bool continuous = false}) {
    if (from > until || t.times.isEmpty) return null;
    bool covered(int i, int ms) =>
        supports(t, i, ms) || continuous && _betweenPhrases(t, i, ms);
    var i = t.at(from);
    if (!covered(i, from)) return from;
    for (; i < t.times.length; i++) {
      final edge = t.times[i] + 1801;
      if (edge > from &&
          edge <= until &&
          (i + 1 == t.times.length || t.times[i + 1] > edge) &&
          !covered(i, edge))
        return edge;
      if (i + 1 == t.times.length || t.times[i + 1] > until) break;
      if (!covered(i + 1, t.times[i + 1])) return t.times[i + 1];
    }
    return null;
  }

  void retryHeld() {
    final t = s.timing;
    if (!holding ||
        !_acknowledged ||
        t == null ||
        !canSearch ||
        !s.following ||
        !compact ||
        busy ||
        (timer?.isActive ?? false))
      return;
    if (findingOpening) {
      final duration = s.sound!.number('duration');
      if (_passes > 0 &&
          (duration <= 0 || 24 + (_passes - 1) * 16 >= duration)) {
        if (!s.aligning) fail('Could not match this passage.');
        return;
      }
    } else if (_passes >= 3) {
      if (!s.aligning) fail('Could not match this passage.');
      return;
    }
    s.audioInfo({'checkAttempt': _passes + 1});
    follow(math.max(0, t.at(s.sample)));
  }

  bool openingReached(int ms) {
    // A cached seek in a later chapter does not prove that the recording
    // before it is unspoken. Only join a passage the opening scan reached.
    if (ms <= 24000 || s.sound?.flag('transcriptComplete') == true) return true;
    final through = s.speech.book == s.sound
        ? s.speech.through
        : s.soundState.number('through');
    return ms <= 1000 * math.max(through, findingOpening ? _scannedSeconds : 0);
  }

  // A printed opening after unspoken front matter may have no cue at
  // zero. Only allow the first located phrase after an explicit cold play.
  int _verifiedOpening(Narration t) {
    if (!findingOpening) return -1;
    final heard = t.spokenOpening;
    if (heard >= 0 &&
        t.rank[heard] >= (compact ? 9 : 3) &&
        openingReached(t.times[heard]) &&
        coversPosition(t, t.times[heard]))
      return heard;
    final first = t.openingWord;
    if (first < 0 || t.evidence.isEmpty || t.evidence.first < first) return -1;
    final i = t.evidence.first;
    if (i - first > 8 ||
        t.times[i] > 30000 ||
        t.rank[i] < (compact ? 9 : 3) ||
        !t.hasPhraseNear(
          t.times[i],
          radius: 6000,
          minimumRank: compact ? 9 : 3,
        ))
      return -1;
    return i;
  }

  void _joinOpening(Narration t, int first) {
    cancelCheck();
    s.showWord(t, first);
    unawaited(s.media('word', t.times[first]));
  }

  // Never move the page to a prediction while the recording is stopped.
  // Mid-book playback always resumes at the actual paused position.
  void reconcileHeld(Narration t) {
    if (!_acknowledged ||
        _heldSerial != s.serial ||
        s.audio.value.flag('seeking'))
      return;
    if (!s.visible || !s.following || !s.audio.value.flag('paused')) {
      cancelCheck();
      return;
    }
    final i = t.at(s.sample);
    // A shifted word boundary alone can make the stopped timestamp look
    // valid for one tick. Avoid a burst of sound followed by another hold.
    if (!coversPosition(t, s.sample) ||
        !compact &&
            firstGap(t, s.sample, s.sample + 550, continuous: true) != null) {
      final first = _verifiedOpening(t);
      if (first >= 0) {
        // Keep the native clock and reading position parked until we have
        // continuous support ahead of the actual first spoken sentence.
        if (_startWhenReady(t, opening: t.times[first])) _joinOpening(t, first);
        return;
      }
      if (buffering) {
        buffering = false;
        openingBufferMs = null;
        _bufferDeadline?.cancel();
        s.audioInfo({'bufferingSpeech': false});
      }
      if (findingOpening && !compact && s.sound!.flag('transcriptComplete')) {
        fail('Could not match this passage.');
        return;
      }
      retryHeld();
      return;
    }
    if (!_startWhenReady(t)) return;
    cancelCheck();
    s.showWord(t, i);
    unawaited(s.media('play'));
  }

  void cancelWaiting() {
    cancelCheck();
    s.pinned = -1;
    s.following = false;
    s.highlight.value = -1;
  }

  void listenOnly() {
    cancelWaiting();
    unawaited(s.platform('media', {'action': 'play', 'serial': s.serial}));
  }

  bool needsCheck(Narration track, int i) {
    if (s.sound == null || track.protectedWord(i)) return false;
    // The same bounded interval that is safe to follow can be replayed.
    // Use its existing weighted, pause-adjusted time without promoting it.
    if (!compact &&
        (track.inPassage(i) || _betweenPhrases(track, i, track.times[i])))
      return false;
    if (!supports(track, i, track.times[i])) return true;
    if (compact) {
      // Narrow acoustic refinements inside an independently located
      // passage can seek directly. An isolated cached cue cannot.
      return !track.timedWord(i, minimumRank: 9) &&
          !(track.rank[i] >= 5 &&
              track.hasPhraseNear(
                track.times[i],
                radius: 6000,
                minimumRank: 9,
              ));
    }
    return !track.timedWord(i, minimumRank: 3);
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
    if (!canSearch) {
      s.audioInfo({
        'checkingWord': true,
        'waitingForWord': buffered,
        'matchUnavailable': true,
      });
      return;
    }
    _armSearchDeadline(q);
    s.audioInfo({
      'checkingWord': true,
      'waitingForWord': buffered,
      'checkAttempt': 1,
    });
  }

  void _armSearchDeadline(WordCheck q) {
    deadline?.cancel();
    deadline = Timer(
      Duration(seconds: q.buffered && acousticCheck ? 75 : 145),
      () {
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
      },
    );
  }

  void cancelCheck() {
    if (!checking) return;
    deadline?.cancel();
    _bufferDeadline?.cancel();
    _bufferPasses = 0;
    _waitedForBuffer = false;
    _startedBufferWait = false;
    buffering = false;
    openingBufferMs = null;
    if (holding) timer?.cancel();
    _heldSerial = _rollingSerial = null;
    _acknowledged = false;
    check = null;
    if (!s.disposed) {
      s.audioInfo({
        'checkingWord': false,
        'waitingForWord': false,
        'waitingForPassage': false,
        'findingOpening': false,
        'scannedSeconds': 0,
        'bufferingSpeech': false,
        'matchUnavailable': false,
      });
    }
  }

  void fail([String reason = 'Could not verify this word.']) {
    final held = holding || check?.buffered == true;
    cancelCheck();
    s.pinned = -1;
    if (held) {
      s.following = false;
      s.highlight.value = -1;
    }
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
    // The listener explicitly chose the estimate. Avoid an immediate
    // automatic pause or a moving highlight on an unchecked passage.
    s.following = false;
    s.highlight.value = -1;
  }

  WordCheck? get active {
    final q = check;
    if (q == null) return null;
    if (q.serial != s.serial ||
        !s.linked ||
        !s.following ||
        !s.visible ||
        !q.buffered && (!canSearch || s.audio.value.flag('paused'))) {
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
    if (q == null) return;
    if (s.audio.value.flag('seeking')) {
      // The audio locator and Android's decoder finish independently.
      // Remember only a completed merge for this exact tap.
      if (q == completed && q.waiting) q.mergedDuringSeek = true;
      return;
    }
    q.mergedDuringSeek = false;
    final target = index.times[q.word];
    final minimum = q.buffered && acousticCheck ? 9 : 3;
    if ((!q.buffered ||
            completed == q &&
                q.waiting &&
                (target - q.center).abs() <= 15000) &&
        (!compact && !needsCheck(index, q.word) ||
            index.timedWord(q.word, minimumRank: minimum) &&
                index.hasPhraseNear(target, minimumRank: minimum) &&
                supports(index, q.word, target) ||
            q.buffered && _betweenPhrases(index, q.word, target, tap: true))) {
      cancelCheck();
      if (q.buffered || (target - q.initial).abs() > 900) {
        s.pinned = q.word;
        s.pinnedAt = target;
        s.showWord(index, q.word);
        final prepare =
            q.buffered &&
            !compact &&
            canSearch &&
            firstGap(index, target, target + 38000, continuous: true) != null;
        unawaited(s.media('word', target, prepare));
        if (prepare) {
          hold();
          s.pinned = q.word;
          s.pinnedAt = target;
          s.showWord(index, q.word);
        }
        s.speech.prioritize(target / 1000);
      } else {
        s.pinned = -1;
      }
    } else if (q == completed && q.waiting) {
      if (!acousticCheck &&
          previous != null &&
          index.hasPhraseNear(q.center, minimumRank: 3)) {
        q.heardPhrase(previous, index);
      }
      advance(q, index);
    }
  }

  void advance(WordCheck q, Narration index) {
    if (q != active) return;
    if (!q.advance(index, (s.sound!.number('duration') * 1000).round())) {
      fail();
    } else {
      // On a slow CPU the first clip can consume nearly the entire timer.
      // Grant the next clip its own budget only for closer spoken evidence.
      // Neither empty probes nor a repeated phrase can keep a search alive.
      if (q.buffered && !compact && q.extensions < 2) {
        final distances = [
          if (q.lower != null) q.word - q.lower!.$1,
          if (q.upper != null) q.upper!.$1 - q.word,
        ];
        if (distances.isNotEmpty) {
          final distance = distances.reduce(math.min);
          if (q.bestDistance == null || distance < q.bestDistance!) {
            q.bestDistance = distance;
            q.extensions++;
            _armSearchDeadline(q);
          }
        }
      }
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
    if (holding) {
      final owner = _heldSerial;
      s.audioInfo({'checkAttempt': 0});
      timer = Timer(delay, () {
        if (_heldSerial != owner) return;
        retry = null;
        retryHeld();
      });
    } else if (q != null && q.buffered) {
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
        !canSearch ||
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
        !canSearch ||
        busy ||
        s.disposed ||
        !s.linked ||
        !s.following ||
        !s.visible ||
        b == null ||
        d == null ||
        track == null ||
        track.starts.isEmpty)
      return;
    final fast = compact;
    if (fast &&
        !checking &&
        ((s.readingOpening && s.sample < 164000 && track.evidence.isEmpty) ||
            s.audio.value.flag('paused')))
      return;
    if (d.pages.isEmpty) return;
    final q = fast ? active : null;
    final held = fast && holding && _acknowledged;
    if (holding && !held || q != null && q.waiting) return;
    // The opening map can arrive while a tap waits behind another clip.
    // Aim the first probe at the latest estimate, without changing audio
    // or discarding a bound established by an earlier acoustic pass.
    if (q != null && q.attempts == 0 && q.center == q.initial) {
      q.center = track.times[q.word];
    }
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
    int? bucket = held
        ? s.sample ~/ 16000
        : q == null
        ? null
        : q.center ~/ 16000;
    for (
      int i = math.max(
        fast ? math.max(0, track.openingWord) : 0,
        track.at(s.sample),
      );
      bucket == null && i < track.times.length && track.times[i] <= last;
      i++
    ) {
      final key = track.times[i] ~/ 16000;
      if (tried.contains(key)) continue;
      // A tiny hole inside a located phrase can wait. Decode the next
      // unsupported audio before spending the buffer on an old bucket.
      final missing =
          track.rank[i] < 5 &&
          (!fast || !coversPosition(track, track.times[i]));
      final auditDue = fast && track.rank[i] < 9 && key % 8 == 0 && key >= 10;
      if (missing || auditDue) {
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
        !held &&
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
    if (held) {
      if (!findingOpening && _passes >= 3) {
        retryHeld();
        return;
      }
      // Listen around the stopped clock. Rolling look-ahead would search
      // the next sentence and leave the actual gap unresolved.
      center = findingOpening
          ? 12 + _passes * 16
          : math.max(0, s.sample ~/ 1000 + const [2, -4, 15][_passes]);
      // Near file boundaries the decoder clamps a 24 s clip to the
      // same range. Search a different overlapping window on each retry.
      final duration = b.number('duration').floor();
      if (findingOpening) {
        center = math.min(center, math.max(12, duration - 12));
        bucket = center ~/ 16;
      } else if (duration > 24) {
        if (s.sample < 10000) {
          center = s.sample == 0 && track.openingWord >= 0
              ? (track.times[track.openingWord] ~/ 1000 +
                        const [6, 0, 10][_passes])
                    .clamp(12, 32)
              : 12 + _passes * 6;
        } else if (s.sample > (duration - 8) * 1000) {
          center = duration - 12 - _passes * 6;
        }
      }
      center = center.clamp(0, duration);
    }
    final locate = fast && (held || q != null || reacquire || audit);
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
        if (q != null || held) 'interactive': true,
        if (q != null && !q.fullWindow) 'shortProbe': true,
      });
      if (token != s.generation || s.sound != b || !s.linked || fast != compact)
        return;
      // A pause at the end of a phrase can coincide with a queued
      // look-ahead. Keep that result only for the same uninterrupted run.
      final finishingAhead =
          !held &&
          q == null &&
          holding &&
          requestSerial == _rollingSerial &&
          s.serial == _heldSerial &&
          (s.sample - center * 1000).abs() <= 12000;
      if (fast &&
          !finishingAhead &&
          (s.serial != requestSerial || q != active || held != holding))
        return;
      if (raw == null) {
        if (q != null || held) fail('Alignment model unavailable.');
        unavailable = true;
        return;
      }
      if (raw == '') {
        backOff(memory: fast);
        return;
      }
      if (held) {
        _passes++;
        if (findingOpening) scannedOpening(center + 12);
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
            !canSearch ||
            raw is! List ||
            raw.length < 6 ||
            q == null &&
                !findingOpening &&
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
        final pauses = cues.first.remove('pauses');
        final live = s.timing;
        if (live == null) return;
        if (locate) {
          if (cues.length < 12 ||
              (s.serial != requestSerial && !finishingAhead) ||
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
          if (locate && pauses is List) 'pauses': pauses,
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
        if (holding) {
          fail('Could not match this passage.');
        } else if (active != null) {
          fail();
        }
        backOff();
      }
    } finally {
      busy = false;
      if (token == s.generation && holding) retryHeld();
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
