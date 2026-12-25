import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

typedef Row = Map<String, dynamic>;
final wordExpression = RegExp(
  r"[\p{L}\p{N}\p{M}]+(?:['’-][\p{L}\p{N}\p{M}]+)*",
  unicode: true,
);
final _fold = RegExp(r"[àáâäèéêëìíîïòóôöùúûü'’\-\u0300-\u036f]");
String _key(String s) => s.toLowerCase().replaceAllMapped(_fold, (m) {
  const accents = 'àáâäèéêëìíîïòóôöùúûü';
  final i = accents.indexOf(m[0]!);
  return i < 0 ? '' : 'aeiou'[i ~/ 4];
});

// Long-form EPUBs can place illustrated plates, legal notices and a
// dedication in front of chapter one. Require several separate short
// leaves and a clear change in length before looking for a spoken break.
int? openingSection(List<String> sections) {
  if (sections.length < 4) return null;
  int plates = 0, short = 0, words = 0;
  for (int i = 0; i < math.min(14, sections.length); i++) {
    final size = wordExpression.allMatches(sections[i]).take(200).length;
    if (size >= 200) {
      return plates >= 2 && short >= 3 && words >= 60 && words <= 350
          ? i
          : null;
    }
    if (size > 100) return null;
    if (size == 0) {
      plates++;
    } else {
      // Reflowable illustrations are represented by a text placeholder.
      // Count them just like the original standalone front plates.
      plates += '\uFFFC'.allMatches(sections[i]).length;
      short++;
      words += size;
    }
  }
  return null;
}

int _ms(dynamic v) => v is num ? (v * 1000).round() : 0;

int floorIndex(int n, bool Function(int) fits) {
  int lo = 0, hi = n;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (fits(mid)) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  return lo - 1;
}

typedef _PausePoint = ({
  int word,
  int wallMs,
  int speechMs,
  int predictedMs,
  double score,
  int parent,
});

// The playback path keeps only packed offsets and timestamps. Recognition
// and string matching run off the UI isolate and never block a seek.
class Narration {
  Narration(this.bases, this.starts, this.ends, this.times, this.rank);
  final Int32List bases, starts, ends, times;
  final Uint8List rank;
  int at(int ms) => floorIndex(times.length, (i) => times[i] <= ms);
  int openingWord = -1;
  // First independently located sequence in the recording. Unlike the
  // pause-based openingWord it can be thousands of words into the book.
  int spokenOpening = -1;
  Int32List evidence = Int32List(0);

  // One bit per printed word, only when we have a local passage match.
  // This validates the interval. Individual estimates keep their low rank.
  Uint8List? _passages;
  bool inPassage(int i) {
    final bits = _passages;
    return bits != null &&
        i >= 0 &&
        i < times.length &&
        bits[i >> 3] & (1 << (i & 7)) != 0;
  }

  // Some linked files are excerpts. A short silent tail must not scroll
  // through an entire remaining book. Keep manual seeks as local anchors
  // until a measured cue takes over.
  int following(int ms, {int selected = -1, int selectedAt = 0}) {
    if (selected >= 0 &&
        selected < times.length &&
        ms >= selectedAt - 40 &&
        ms < selectedAt + 100)
      return selected;
    // On a slow device, the opening pause map can arrive after a seek
    // into the credits. Once the spoken chapter has started, that old
    // estimate must not drag every following word back into the credits.
    if (selected >= 0 &&
        selected < openingWord &&
        rank[selected] < 2 &&
        selectedAt >= times[openingWord] &&
        ms >= selectedAt + 350) {
      selected = -1;
    }
    if (selected < 0 &&
        spokenOpening >= 0 &&
        ms < times[spokenOpening] &&
        (evidence.isEmpty || ms < times[evidence.first]))
      return -1;
    if (selected < 0 &&
        openingWord >= 0 &&
        ms < times[openingWord] &&
        (evidence.isEmpty || evidence.first >= openingWord))
      return -1;
    var i = at(ms);
    if (i >= 0 && rank[i] >= 2) return i;
    final k = floorIndex(evidence.length, (j) => times[evidence[j]] <= ms);
    int origin = k < 0 ? 0 : evidence[k], start = k < 0 ? 0 : times[origin];
    if (selected >= 0 &&
        selected < times.length &&
        ms >= selectedAt &&
        selectedAt >= start) {
      origin = selected;
      start = selectedAt;
      // Rebuilding after a recognition result can move the estimated
      // timeline by seconds. Advance from the touched word using its new
      // relative durations until the real playback clock reaches a cue.
      if (rank[selected] < 2 && times[selected] != selectedAt) {
        i = at(times[selected] + ms - selectedAt);
        if (k + 1 < evidence.length && evidence[k + 1] > selected) {
          i = math.min(i, evidence[k + 1] - 1);
        }
      }
    }
    if (i < 0) return -1;
    if (openingWord > origin && ms >= times[openingWord]) {
      origin = openingWord;
      start = times[origin];
    }
    if (i < origin) return origin;
    if ((i - origin) * 105 > ms - start) return origin + (ms - start) ~/ 340;
    return i;
  }

  int section(int i) => floorIndex(bases.length, (j) => bases[j] <= starts[i]);
  int word(int section, int position) {
    final offset = bases[section] + position;
    var i = floorIndex(starts.length, (i) => starts[i] <= offset);
    if (i < 0 ||
        offset >= ends[i] &&
            i + 1 < starts.length &&
            starts[i + 1] - offset <= offset - ends[i])
      i++;
    return i < starts.length && offset >= starts[i] - 1 && offset <= ends[i]
        ? i
        : -1;
  }

  bool hasEvidenceNear(int center, int radius) {
    final prior = floorIndex(
      evidence.length,
      (j) => times[evidence[j]] <= center + radius,
    );
    return prior >= 0 && times[evidence[prior]] >= center - radius;
  }

  // A single weak clip token must never suppress recovery of an entire page.
  bool hasPhraseNear(int ms, {int radius = 12000, int minimumRank = 2}) {
    int count = 0;
    for (
      int k = floorIndex(
        evidence.length,
        (j) => times[evidence[j]] <= ms + radius,
      );
      k >= 0 && times[evidence[k]] >= ms - radius;
      k--
    ) {
      if (rank[evidence[k]] >= minimumRank && ++count >= 6) return true;
    }
    return false;
  }

  // A tap on an already measured word or a tiny gap bracketed by the
  // same phrase needs no extra round trip through the recognizer.
  bool timedWord(int i, {int minimumRank = 2}) {
    if (i < 0 || i >= times.length) return false;
    // Older imports carry machine-generated passage anchors. Keep those
    // stable during local refinements, but require a real located phrase
    // when the caller asks for acoustic confirmation.
    bool measured(int j) =>
        rank[j] >= minimumRank ||
        (minimumRank < 9 && _fixedOffsets.contains(starts[j]));
    if (measured(i)) return true;
    int a = i, b = i;
    while (a > 0 && i - a < 3 && !measured(a)) a--;
    while (b + 1 < times.length && b - i < 3 && !measured(b)) b++;
    return measured(a) && measured(b) && times[b] - times[a] <= 1800;
  }

  bool protectedWord(int i) => rank[i] == 10;

  // When a rolling clip leaves the small ASR cache, retain only the word
  // clocks it actually contributed. Store ordinal and millisecond deltas,
  // never surrounding text or interpolated highlights.
  Row? packPassage(int center, String Function(int i) spelling) {
    final points = <int>[];
    for (int i = math.max(0, at(center - 12000)); i < rank.length; i++) {
      if (times[i] > center + 12000) break;
      if (times[i] >= center - 12000 && rank[i] == 3) points.add(i);
    }
    if (points.length < 6 || points.last - points.first > 160) return null;
    final bytes = ByteData(points.length * 3);
    for (int j = 0; j < points.length; j++) {
      final i = points[j];
      bytes.setUint8(j * 3, i - points.first);
      bytes.setUint16(j * 3 + 1, times[i] - times[points.first]);
    }
    return {
      'first': points.first,
      'time': times[points.first],
      'offset': starts[points.first],
      'signature': _signature(points.first, points.last, spelling),
      'points': base64Encode(bytes.buffer.asUint8List()),
    };
  }

  static int _signature(int first, int last, String Function(int) spelling) {
    int value = 17;
    for (int i = first; i <= last; i++) {
      for (final unit in spelling(i).codeUnits) {
        value = (value * 31 + unit) & 0x7fffffff;
      }
      value = (value * 31 + 32) & 0x7fffffff;
    }
    return value;
  }

  final _fixedOffsets = <int>{};

  // Apply just the matched interval. A late acoustic result must not
  // redistribute time over the rest of the book, or move a manual anchor.
  bool refine(List cues, String Function(int i) wordAt, int duration) {
    if (cues.length < 6 || cues.length > 136 || times.isEmpty) return false;
    final points = <int, int>{};
    int previous = -1, prevTime = -1;
    for (final c in cues) {
      if (c is! Map || c['offset'] is! int || c['start'] is! num) return false;
      final offset = c['offset'] as int;
      final i = floorIndex(starts.length, (j) => starts[j] <= offset);
      final ms = _ms(c['start']);
      if (i <= previous ||
          starts[i] != offset ||
          wordAt(i) != c['word'] ||
          ms <= prevTime ||
          ms > duration ||
          (times[i] - ms).abs() > 12000)
        return false;
      previous = i;
      prevTime = ms;
      points[i] = ms;
    }
    int left = points.keys.first, right = points.keys.last;
    if (right - left > 135) return false;
    // Allow room for displacement at either end. Changes taper to zero
    // over a few words. Reject any crossing of a stronger clock.
    bool locked(int i) => rank[i] >= 5 || _fixedOffsets.contains(starts[i]);
    final a = points[left]!, b = points[right]!;
    if (left > 0) {
      do {
        left--;
      } while (left > 0 &&
          !locked(left) &&
          times[left] > a - 700 &&
          points.keys.first - left < 24);
      if (times[left] >= a) return false;
      points[left] = times[left];
    }
    if (right + 1 < times.length) {
      do {
        right++;
      } while (right + 1 < times.length &&
          !locked(right) &&
          times[right] < b + 700 &&
          right - previous < 24);
      if (times[right] <= b) return false;
      points[right] = times[right];
    }
    final fresh = <int>{};
    var last = -1;
    for (int i = left; i <= right; i++) {
      if (locked(i)) {
        points[i] = times[i];
      } else if (points.containsKey(i) &&
          i >= points.keys.first &&
          i <= previous) {
        fresh.add(i);
      }
      final t = points[i];
      if (t == null) continue;
      if (t <= last) return false;
      last = t;
    }
    if (fresh.isEmpty) return false;
    int start = left;
    for (int i = left + 1; i <= right; i++) {
      if (!points.containsKey(i)) continue;
      final from = points[start]!,
          to = points[i]!,
          span = times[i] - times[start];
      for (int k = start + 1; k < i; k++) {
        final t =
            from +
            (to - from) *
                (span > 0 ? times[k] - times[start] : k - start) ~/
                (span > 0 ? span : i - start);
        if (rank[k] >= 2 && (times[k] - t).abs() > 100) rank[k] = 1;
        times[k] = t;
      }
      times[start] = from;
      start = i;
    }
    times[right] = points[right]!;
    for (final i in fresh) {
      rank[i] = 5;
    }
    final lo = floorIndex(evidence.length, (j) => evidence[j] < left) + 1;
    final hi = floorIndex(evidence.length, (j) => evidence[j] <= right) + 1;
    final middle = [
      for (int i = left; i <= right; i++)
        if (rank[i] >= 2) i,
    ];
    final updated = Int32List(evidence.length - hi + lo + middle.length)
      ..setRange(0, lo, evidence)
      ..setAll(lo, middle);
    updated.setRange(lo + middle.length, updated.length, evidence, hi);
    evidence = updated;
    return true;
  }

  static Narration build(
    List<String> sections,
    int duration,
    List segments,
    Row link,
    List clips,
  ) {
    final bases = Int32List(sections.length);
    for (int i = 1; i < bases.length; i++) {
      bases[i] = bases[i - 1] + sections[i - 1].length + 2;
    }
    final text = sections.join('\n\n');
    final count = wordExpression.allMatches(text).length;
    final index = Narration(
      bases,
      Int32List(count),
      Int32List(count),
      Int32List(count),
      Uint8List(count),
    );
    if (count == 0) return index;
    final starts = index.starts,
        ends = index.ends,
        times = index.times,
        rank = index.rank;
    // A cold open can precede the first spoken words by many seconds.
    // Avoid building a dictionary until there is text to locate.
    final hasWords =
        segments.isNotEmpty ||
        clips.isNotEmpty ||
        [
          'repairWindows',
          'sampledTranscript',
          'spokenWordCorrections',
        ].any((name) => link[name] is List && (link[name] as List).isNotEmpty);
    final keys = Uint32List(hasWords ? count : 0);
    final heads = <int, int>{};
    final previous = Int32List(count);
    int n = 0;
    for (final m in wordExpression.allMatches(text)) {
      starts[n] = m.start;
      ends[n] = m.end;
      if (hasWords) {
        final k = keys[n] = _key(m[0]!).hashCode;
        previous[n] = heads[k] ?? -1;
        heads[k] = n;
      }
      n++;
    }
    final releases = Int32List(count);
    final alternatives = <int, (int, int)>{};
    void record(int i, int t, int priority, [int end = 0]) {
      if (i < 0 || i >= count || t < 0) return;
      if (rank[i] >= priority) {
        // Overlapping clips can disagree by one syllable. Keep one
        // alternative onset for an otherwise reversed pair of words.
        if (priority == 3 &&
            rank[i] == 3 &&
            t > times[i] &&
            t - times[i] <= 450) {
          alternatives[i] = (t, end);
        }
        return;
      }
      rank[i] = priority;
      times[i] = t;
      releases[i] = end > t && end - t <= 3000 ? end : 0;
    }

    final sequential = <int>[];
    final fixedAnchors = index._fixedOffsets;
    // Keep an immutable comparison clock only for words that get replaced.
    // A previous repair must not validate the next one.
    final original = <int, (int, int)>{};
    int startAt(int i) => original[i]?.$1 ?? times[i];
    int endAt(int i) => original[i]?.$2 ?? math.max(times[i], releases[i]);
    // Saved offsets refer to the text of the edition used for recognition.
    // Recover a moved passage only if several independent words agree on
    // one translation. Do not edit the saved data or guess on a repeated line.
    final relocations = <int, int?>{};
    final targets = <int>{
      for (final name in ['spokenWordCorrections', 'omissions'])
        for (final item in link[name] ?? const [])
          if (item['offset'] is int) item['offset'] as int,
    };
    int displacement(List cues) {
      if (cues.length < 3) return 0;
      final samples = <(int, int)>[];
      final seen = <int>{};
      int intact = 0;
      for (final c in cues) {
        if (c is! Map || c['offset'] is! int || c['estimated'] == true)
          continue;
        final name = _key((c['word'] ?? c['text'] ?? '').toString().trim());
        if (name.length < 4 || !seen.add(name.hashCode)) continue;
        final old = c['offset'] as int;
        final key = name.hashCode;
        final pos = floorIndex(count, (j) => starts[j] <= old);
        if (pos >= 0 && starts[pos] == old && keys[pos] == key) intact++;
        samples.add((old, key));
        if (samples.length == 16) break;
      }
      if (samples.length < 3 || intact * 2 >= samples.length) return 0;
      final votes = <int, int>{};
      for (final (old, key) in samples) {
        int visited = 0;
        for (int p = heads[key] ?? -1; p >= 0; p = previous[p]) {
          if (++visited > 512) break;
          final shift = starts[p] - old;
          if (shift.abs() > 32768) continue;
          votes[shift] = (votes[shift] ?? 0) + 1;
        }
      }
      int best = 0, second = 0, shift = 0;
      for (final entry in votes.entries) {
        if (entry.value > best) {
          second = best;
          best = entry.value;
          shift = entry.key;
        } else if (entry.value > second) {
          second = entry.value;
        }
      }
      if (best < 3 || best * 2 <= samples.length || second * 4 >= best * 3)
        return 0;
      return shift;
    }

    void cue(Map c, int priority, [int shift = 0, bool located = false]) {
      if (c['offset'] is! num || c['start'] is! num) return;
      int off = (c['offset'] as num).toInt() + shift;
      final i = floorIndex(count, (j) => starts[j] <= off);
      if (i < 0 || ends[i] <= off || (shift != 0 && starts[i] != off)) return;
      // A fresh, independently located passage can disprove the saved
      // transcript. Ordinary repairs must still pass the neighbourhood test.
      if (!located && priority != 10 && sequential.length >= 3) {
        final at = floorIndex(sequential.length, (j) => sequential[j] < i) + 1;
        final start = _ms(c['start']);
        final end = math.max(start, _ms(c['end']));
        if (at >= 3 && end < startAt(sequential[at - 3]) - 4000 ||
            at + 2 < sequential.length &&
                start > endAt(sequential[at + 2]) + 4000)
          return;
      }
      final token = wordExpression.firstMatch(
        (c['word'] ?? c['text'] ?? '').toString(),
      );
      if (token != null &&
          (starts[i] != off ||
              keys[i] != _key(token[0]!).hashCode ||
              _key(text.substring(starts[i], ends[i])) != _key(token[0]!)))
        return;
      if (shift != 0 && token == null) return;
      if (sequential.isNotEmpty && rank[i] == 4 && priority > 4) {
        original[i] = (times[i], math.max(times[i], releases[i]));
      }
      record(
        i,
        _ms(c['start']),
        c['estimated'] == true ? 1 : priority,
        _ms(c['end']),
      );
    }

    final priorityRuns = <List<int>>[];
    final passages = <(int, int, int, int)>[];
    // Full-book timestamps can contain hundreds of thousands of words.
    // Keep only the length of the local run until the merge is complete.
    Uint8List? transcriptRuns;
    void align(
      List rows, {
      int strength = 4,
      int origin = 0,
      bool acoustic = false,
      List<int>? priorityRun,
    }) {
      final decoded = <(int, int, int)>[];
      // Never join unrelated windows. A pause or misheard proper name
      // between two runs in the same clip can still be followed, even
      // where there is no individual timestamp to seek to.
      int runStart = -1, runTime = -1, runToken = 0, token = 0;
      int left = -1, leftTime = 0, leftToken = 0, lastToken = -1;
      final nearby = <(int, int, int)>[];
      void remember(int a, int from, int b, int to) {
        if (strength == 4) {
          if (a < 0 ||
              b <= a ||
              b - a > 14 ||
              rank[a] != 4 ||
              rank[b] != 4 ||
              times[a] != from ||
              times[b] != to)
            return;
          final runs = transcriptRuns ??= Uint8List(count);
          if (runs[a] < b - a) runs[a] = b - a;
        } else {
          passages.add((a, from, b, to));
        }
      }

      // A damaged token in either boundary phrase need not break the
      // passage. Require three timed hits including an adjacent pair
      // and a distinctive word on each side, all in this same clip.
      bool phrase(int k) {
        final (a, start, first) = nearby[k];
        final (b, _, middle) = nearby[k + 1];
        final (c, finish, last) = nearby[k + 2];
        return c - a <= 5 &&
            last - first <= 5 &&
            finish - start <= 3400 &&
            (b == a + 1 && middle == first + 1 ||
                c == b + 1 && last == middle + 1) &&
            (ends[a] - starts[a] >= 5 ||
                ends[b] - starts[b] >= 5 ||
                ends[c] - starts[c] >= 5);
      }

      // Use surrounding words to reattach after omissions, prefaces and
      // recognition errors. Common words alone never relocate the cursor.
      int cursor = -1, lastTime = 0;
      // The book transcript streams. A short probe can use both sides of
      // a repeated line, including the following decoder segments.
      final tokens = <(int, int, int, int, String)>[];
      final probe = priorityRun != null || acoustic;
      int? passageOffset;
      bool ambiguous = false;
      void locateProbe() {
        // Vote for book ordinal minus spoken ordinal. A recognition error
        // can shift later groups by a couple of words. Each group votes
        // only once per candidate, even inside a repeated refrain.
        final votes = <int, Set<int>>{};
        for (int j = 0; j + 2 < math.min(tokens.length, 96); j++) {
          if (tokens[j + 2].$2 - tokens[j].$2 > 2800) continue;
          int seed = j;
          for (int k = j + 1; k <= j + 2; k++) {
            if (tokens[k].$5.length > tokens[seed].$5.length) seed = k;
          }
          if (tokens[seed].$5.length < 4) continue;
          final hits = <int>[];
          int visits = 0;
          for (int p = heads[tokens[seed].$1] ?? -1; p >= 0; p = previous[p]) {
            if (++visits > 256 || hits.length > 12) break;
            final start = p - seed + j;
            if (start >= 0 &&
                start + 2 < count &&
                keys[start] == tokens[j].$1 &&
                keys[start + 1] == tokens[j + 1].$1 &&
                keys[start + 2] == tokens[j + 2].$1) {
              hits.add(p - seed);
            }
          }
          if (visits > 256 || hits.length > 12) continue;
          for (final hit in hits) {
            for (int d = hit - 2; d <= hit + 2; d++) {
              (votes[d] ??= <int>{}).add(j);
            }
          }
        }
        int best = 0;
        for (final entry in votes.entries) {
          final v = entry.value;
          if (v.length < 3 || v.last - v.first < 5 || v.length <= best)
            continue;
          best = v.length;
          passageOffset = entry.key;
        }
        if (passageOffset == null) return;
        // Prefer the centre of an equally supported cluster. A true tie
        // elsewhere needs another recording, never a guess by page number.
        final first = passageOffset!;
        int last = first;
        for (final entry in votes.entries) {
          if (entry.value.length != best) continue;
          if ((entry.key - first).abs() > 5) {
            ambiguous = true;
            return;
          }
          last = math.max(last, entry.key);
          passageOffset = math.min(passageOffset!, entry.key);
        }
        passageOffset = (passageOffset! + last) ~/ 2;
      }

      // Keep at most three unmatched tokens. Word boundaries can move
      // between the audio and the book even when the phrase is the same.
      final missed = <(String, int, int)>[];
      void checkBoundary(int next, int time) {
        if (missed.isEmpty ||
            cursor < 0 ||
            next <= cursor ||
            next - cursor > 6 ||
            time - lastTime > 4200)
          return;
        String spoken = '';
        for (int j = missed.length - 1; j >= 0; j--) {
          final part = missed[j];
          if (part.$2 <= lastTime ||
              time - part.$2 > 2600 ||
              part.$3 > time + 80)
            break;
          spoken = part.$1 + spoken;
          if (spoken.length < 6 || spoken.length > 44) continue;
          String printed = '';
          for (int i = next - 1; i >= math.max(cursor, next - 3); i--) {
            printed = _key(text.substring(starts[i], ends[i])) + printed;
            // In Italian speech an elided article and a verb can be
            // decoded as two words with the article's vowel restored.
            // Accept only an explicit apostrophe in the print edition,
            // a matching stem, and the complete following word. The
            // caller also checks two exact neighbours after the gap.
            if (i == next - 1 && j == missed.length - 2) {
              final written = text.substring(starts[i], ends[i]);
              final mark = written.indexOf(RegExp("['’]"));
              if (mark > 0) {
                final stem = _key(written.substring(0, mark));
                final tail = _key(written.substring(mark + 1));
                if (const {
                      'l',
                      'dell',
                      'all',
                      'nell',
                      'dall',
                      'sull',
                    }.contains(stem) &&
                    tail.length >= 4 &&
                    'aeiou'.contains(tail[0]) &&
                    (part.$1 == '${stem}a' || part.$1 == '${stem}o') &&
                    missed.last.$1 == tail &&
                    missed.last.$2 > part.$2 &&
                    missed.last.$2 - part.$3 <= 180) {
                  record(i, part.$2, 3, missed.last.$3);
                  return;
                }
              }
            }
            if (printed.length > spoken.length) break;
            if (printed.length != spoken.length) continue;
            // Accept a single internal spelling difference only in a
            // long phrase with matching edges and a changed word break.
            if (spoken != printed) {
              if (spoken.length < 12 ||
                  spoken[0] != printed[0] ||
                  spoken[spoken.length - 1] != printed[printed.length - 1] ||
                  (i == next - 1 && j == missed.length - 1))
                continue;
              int errors = 0;
              for (int k = 0; k < spoken.length && errors < 2; k++) {
                if (spoken.codeUnitAt(k) != printed.codeUnitAt(k)) errors++;
              }
              if (errors != 1) continue;
            }
            // Only the start of the group was heard. Never invent
            // internal word cues, even on an exact character match.
            record(i, part.$2, 3, i == next - 1 ? missed.last.$3 : 0);
            return;
          }
        }
      }

      for (int ri = 0; ri <= rows.length; ri++) {
        if (ri < rows.length) {
          final row = rows[ri];
          if (row is! Map) continue;
          final words = row['words'] as List?;
          final parts = words == null || words.isEmpty ? [row] : words;
          for (final word in parts) {
            final matches = wordExpression
                .allMatches((word['text'] ?? word['word'] ?? '').toString())
                .toList();
            if ((word['start'] ?? row['start']) is! num) continue;
            final t = origin + _ms(word['start'] ?? row['start']),
                end = origin + _ms(word['end'] ?? row['end']);
            for (int j = 0; j < matches.length; j++) {
              final spelling = _key(matches[j][0]!);
              tokens.add((
                spelling.hashCode,
                t + math.max(0, end - t) * j ~/ matches.length,
                word == row ||
                        word['estimated'] == true ||
                        word['start'] == null ||
                        matches.length != 1
                    ? 1
                    : strength,
                matches.length == 1 ? end : 0,
                spelling,
              ));
            }
          }
        }
        if (probe && token == 0) {
          if (ri < rows.length && tokens.length < 96) continue;
          locateProbe();
          if (ambiguous) return;
        }
        final ready = ri == rows.length
            ? tokens.length
            : math.max(0, tokens.length - 6);
        for (int j = 0; j < ready; j++) {
          final (key, t, priority, end, spelling) = tokens[j];
          token++;
          // A split in a long word can lose a doubled consonant. Match
          // only inside the current phrase and require both full pieces.
          // Keep the observed onset of the first token, never the second.
          if (missed.isNotEmpty &&
              priority >= 3 &&
              spelling.length >= 4 &&
              end > t &&
              cursor >= 0 &&
              t - lastTime < 2200) {
            final piece = missed.last;
            if (piece.$1.length >= 4 &&
                piece.$2 > lastTime &&
                t >= piece.$2 &&
                (t - piece.$3).abs() <= 180) {
              final joined = piece.$1 + spelling;
              if (joined.length >= 11 && joined.length <= 40) {
                for (int p = cursor; p < math.min(count, cursor + 3); p++) {
                  final printed = _key(text.substring(starts[p], ends[p]));
                  if (printed.length != joined.length + 1) continue;
                  int at = 0;
                  while (at < joined.length && joined[at] == printed[at]) {
                    at++;
                  }
                  if (at < 2 ||
                      at >= joined.length ||
                      printed[at] != printed[at - 1] ||
                      !'bcdfghjklmnpqrstvwxyz'.contains(printed[at]) ||
                      printed.substring(at + 1) != joined.substring(at))
                    continue;
                  record(p, piece.$2, 3, end);
                  missed.clear();
                  cursor = p + 1;
                  lastTime = t;
                  break;
                }
                if (missed.isEmpty) continue;
              }
            }
          }
          // A title, publisher credit or recognition error is not evidence
          // for a jump across chapters. Anchor each clip near the audio
          // clock, then follow its accepted words in reading order.
          final projected = duration > 0 ? t * count ~/ duration : t ~/ 370;
          final gap = math.max(0, t - lastTime);
          final located = cursor < 0 && passageOffset != null;
          final target = cursor < 0
              ? located
                    ? passageOffset! + token - 1
                    : math.min(projected, t ~/ 130)
              : math.min(count - 1, cursor + (gap > 6000 ? gap ~/ 400 : 0));
          final span = cursor < 0
              ? math.max(1200, target ~/ 6)
              : math.max(128, math.max(0, t - lastTime) ~/ 120 + 64);
          final lo = cursor < 0
              ? math.max(0, target - (located ? 5 : span))
              : cursor;
          final hi = math.min(
            count - 1,
            // The absolute cap limits guesses before a phrase has been
            // located. After a confirmed jump follow its local neighbourhood.
            located
                ? target + 5
                : cursor < 0
                ? math.min(t ~/ 110 + 1400, target + span)
                : target + span,
          );
          int best = -1, score = 0, dist = count + 1;
          bool tied = false;
          void consider(int pos) {
            if (pos < lo || pos > hi || keys[pos] != key) return;
            int v = 1;
            int run = 1;
            for (
              int h = 1;
              h <= 6 && j + h < tokens.length && pos + h < count;
              h++
            ) {
              if (tokens[j + h].$2 - tokens[j + h - 1].$2 > 3500) break;
              if (keys[pos + h] == tokens[j + h].$1) {
                v++;
                if (run == h) run++;
              }
            }
            final d = (pos - target).abs();
            final adjacent = cursor >= 0 && d <= 3 && t - lastTime <= 3500;
            // A lone article after an omitted passage cannot anchor a jump.
            if (adjacent &&
                d > 0 &&
                v == 1 &&
                ends[pos] - starts[pos] <= 3 &&
                (previous[pos] != -1 || heads[key] != pos))
              return;
            if (!adjacent) {
              if (d <= 16) {
                if (run < 2 &&
                    !(v >= 3 || previous[pos] == -1 && heads[key] == pos))
                  return;
              } else if (d <= 160) {
                if (run < 3 && !(run >= 2 && v >= 4)) return;
              } else if (run < 4 && !(run >= 3 && v >= 5))
                return;
            }
            v += run;
            if (adjacent) v += 4;
            if (v == score &&
                pos != best &&
                cursor < 0 &&
                d > 16 &&
                dist > 16 &&
                (pos - best).abs() > 12)
              tied = true;
            if (v > score || v == score && d < dist) {
              if (v > score || d <= 16) tied = false;
              best = pos;
              score = v;
              dist = d;
            }
          }

          if (cursor >= 0) {
            for (int h = 0; h < 12; h++) {
              consider(cursor + h);
            }
          }
          if (score < 8) {
            // Frequent words may occur thousands of times. Searching from
            // the end of the book alone misses their early occurrences.
            if (hi - lo < 3000) {
              for (int p = lo; p <= hi; p++) {
                if (keys[p] == key) consider(p);
              }
            } else {
              for (int p = heads[key] ?? -1; p >= lo; p = previous[p]) {
                if (p <= hi) consider(p);
              }
            }
          }
          // Recover after an unspoken chapter or a long jump where the
          // book-wide rate is wrong. A unique ordered phrase is required.
          if (!located &&
              (best < 0 || (cursor < 0 && score < 10)) &&
              j + 4 < tokens.length &&
              tokens[j + 4].$2 - t <= 5500 &&
              (cursor < 0 || gap > 1200 || best < 0)) {
            int rare = 0;
            for (int h = 1; h < 5; h++) {
              if (tokens[j + h].$1 != key &&
                  heads.containsKey(tokens[j + h].$1)) {
                rare = h;
                if (previous[heads[tokens[j + h].$1]!] < 0) break;
              }
            }
            int found = -1, visits = 0;
            for (
              int q = heads[tokens[j + rare].$1] ?? -1;
              q >= 0;
              q = previous[q]
            ) {
              if (++visits > 512) {
                found = -1;
                break;
              }
              final pos = q - rare;
              if (pos < 0 || pos + 4 >= count) continue;
              int h = 0;
              while (h < 5 && keys[pos + h] == tokens[j + h].$1) {
                h++;
              }
              if (h != 5) continue;
              if (found >= 0) {
                found = -1;
                break;
              }
              found = pos;
            }
            if (found >= 0 && found >= cursor && rare != 0) {
              best = found;
              tied = false;
            }
          }
          if (best < 0 || tied) {
            if (acoustic ||
                tied ||
                priority < 3 ||
                end <= t ||
                cursor < 0 ||
                spelling.length > 44) {
              missed.clear();
            } else {
              if (missed.length == 3) missed.removeAt(0);
              missed.add((spelling, t, end));
            }
            continue;
          }
          if (missed.isNotEmpty) {
            if (priority >= 3 &&
                j + 1 < tokens.length &&
                best + 1 < count &&
                tokens[j + 1].$1 == keys[best + 1] &&
                tokens[j + 1].$3 >= 3 &&
                tokens[j + 1].$2 - t < 1800) {
              checkBoundary(best, t);
            }
            missed.clear();
          }
          if (acoustic) {
            if (priority != 1 && end > t) decoded.add((best, t, end));
          } else {
            if (priorityRun != null &&
                priority == 3 &&
                rank[best] < priority &&
                t <= 164000 &&
                best < 1400)
              priorityRun.add(best);
            record(best, t, priority, end);
            if ((priority == 4 || priorityRun != null && priority == 3) &&
                end > t) {
              if (nearby.isNotEmpty &&
                  (best <= nearby.last.$1 || t <= nearby.last.$2)) {
                nearby.clear();
              }
              if (nearby.length == 6) nearby.removeAt(0);
              nearby.add((best, t, token));
              if (nearby.length == 6) {
                final (a, from, first) = nearby[2];
                final (b, to, last) = nearby[3];
                final words = b - a;
                if (words >= 2 &&
                    words <= 11 &&
                    to - from >= 110 * words &&
                    to - from <= 4000 &&
                    (last - first - words).abs() <= 3 &&
                    phrase(0) &&
                    phrase(3)) {
                  remember(a, from, b, to);
                }
              }
              if (lastToken != token - 1 ||
                  best != cursor ||
                  t <= lastTime ||
                  t - lastTime > 1700) {
                runStart = best;
                runTime = t;
                runToken = token;
              }
              lastToken = token;
              if (best - runStart >= 2 && ends[best] - starts[runStart] >= 10) {
                // Store consecutive runs as well as the gaps between them.
                // A pause can move the estimated onset inside a matched run.
                if (best - runStart == 2) {
                  remember(runStart, runTime, best, t);
                } else {
                  remember(best - 1, lastTime, best, t);
                }
                final words = runStart - left;
                final span = runTime - leftTime;
                if (left >= 0 &&
                    words >= 1 &&
                    words <= 14 &&
                    span >= words * 100 &&
                    span <= 6000 &&
                    (runToken - leftToken - words).abs() <= 3) {
                  remember(left, leftTime, runStart, runTime);
                }
                left = best;
                leftTime = t;
                leftToken = token;
              }
            }
          }
          cursor = best + 1;
          lastTime = t;
        }
        if (ready > 0) tokens.removeRange(0, ready);
      }
      // A free decode can locate a different passage when the predicted
      // page fed to the forced aligner was wrong. Require independent
      // support from a compact, ordered run before accepting any of it.
      if (!acoustic || decoded.length < 6) return;
      final distinctive = <int>{};
      int longest = 0, run = 0, last = -1, lastMs = -1;
      for (final (i, t, _) in decoded) {
        if (t <= lastMs ||
            last >= 0 && (starts[i] - ends[last] > 200 || t - lastMs > 5000))
          return;
        if (ends[i] - starts[i] >= 4) distinctive.add(keys[i]);
        run = i == last + 1 ? run + 1 : 1;
        longest = math.max(longest, run);
        last = i;
        lastMs = t;
      }
      if (distinctive.length < 3 || longest < 4) return;
      // A repeated refrain is ambiguous even if the estimated page
      // happens to put us near its first occurrence.
      final seed = decoded
          .map((w) => w.$1)
          .reduce((a, b) => ends[a] - starts[a] >= ends[b] - starts[b] ? a : b);
      int visits = 0;
      for (int q = heads[keys[seed]]!; q >= 0; q = previous[q]) {
        if (++visits > 512) return;
        final delta = q - seed;
        if (delta == 0 ||
            decoded.first.$1 + delta < 0 ||
            decoded.last.$1 + delta >= count)
          continue;
        if (decoded.every((w) => keys[w.$1 + delta] == keys[w.$1])) return;
      }
      for (final (i, t, end) in decoded) {
        cue({
          'word': text.substring(starts[i], ends[i]),
          'offset': starts[i],
          'start': t / 1000,
          'end': end / 1000,
        }, 7);
      }
    }

    align(segments);
    final windows = link['repairWindows'] as List? ?? const [];
    // Prior releases persisted file and playback clocks together. A stale
    // repair must not remove a whole phrase freshly decoded on the source
    // clock. Compare to three neighbours, never one isolated ASR word.
    if (windows.isNotEmpty) {
      for (int i = 0; i < count; i++) {
        if (rank[i] >= 4) sequential.add(i);
      }
    }
    final shifts = List<int>.filled(windows.length, 0);
    for (int w = 0; w < windows.length; w++) {
      final list = windows[w]['cues'] as List? ?? const [];
      final shift = shifts[w] = displacement(list);
      if (shift == 0) continue;
      for (final c in list) {
        final off = c['offset'];
        if (off is int && targets.contains(off))
          relocations.update(
            off,
            (old) => old == shift ? shift : null,
            ifAbsent: () => shift,
          );
      }
    }
    for (final c in link['spokenWordCorrections'] ?? []) {
      cue(c, 10, relocations[c['offset']] ?? 0);
    }
    // Older releases stored multiple overlapping repairs, oldest first.
    // Keep playback-clock, acoustic and manual corrections ahead of file
    // extraction and give a fresh correction priority within its class.

    final conflicts = <(int, int)>[];
    for (int w = windows.length - 1; w >= 0; w--) {
      final window = windows[w];
      final heard = window['decodedWords'];
      if (window['ctc'] == true &&
          heard is List &&
          heard.length >= 6 &&
          heard.length <= 128) {
        align(
          [
            {'words': heard},
          ],
          strength: 7,
          acoustic: true,
        );
      }
      final located =
          window['audioLocated'] == true &&
          window['recovered'] == true &&
          (window['cues'] as List).length >= 12;
      final shiftsMs = <int>[];
      int firstHit = count, lastHit = -1;
      for (final c in window['cues'] ?? []) {
        cue(
          c,
          window['fillOnly'] == true
              ? 2
              : located || window['located'] == true
              ? 9
              : window['ctc'] == true
              ? (c['acousticRefined'] == true ? 8 : 7)
              : window['live'] == true
              ? 6
              : 5,
          shifts[w],
          located,
        );
        if (!located || c['offset'] is! int || c['start'] is! num) continue;
        final off = (c['offset'] as int) + shifts[w];
        final i = floorIndex(count, (j) => starts[j] <= off);
        final old = original[i];
        if (old == null ||
            starts[i] != off ||
            rank[i] != 9 ||
            times[i] != _ms(c['start']))
          continue;
        firstHit = math.min(firstHit, i);
        lastHit = math.max(lastHit, i);
        shiftsMs.add(times[i] - old.$1);
      }
      // A stale transcript resumes as soon as its timestamps overtake
      // the new clock. Sorting alone can squeeze a page into a fraction
      // of a second. Only mask a local stretch if multiple independent
      // words contradict that clock in the same direction.
      if (shiftsMs.length >= 6) {
        shiftsMs.sort();
        final delta = shiftsMs[shiftsMs.length ~/ 2];
        if (delta.abs() > 4000 &&
            shiftsMs.where((v) => v * delta.sign > 3000).length >= 6) {
          final margin = (delta.abs() ~/ 120).clamp(128, 1024);
          conflicts.add((
            math.max(0, firstHit - margin),
            math.min(count - 1, lastHit + margin),
          ));
        }
      }
    }
    for (final p in link['passages'] ?? []) {
      final passage = p['text'] as String?;
      if (passage == null || passage.isEmpty) continue;
      int start = p['offset'] ?? -1;
      if (start < 0 ||
          start > text.length ||
          !text.startsWith(passage, start)) {
        start = text.indexOf(passage);
        if (start < 0 || text.indexOf(passage, start + 1) >= 0) continue;
      }
      final first = floorIndex(count, (i) => starts[i] < start) + 1;
      record(first, _ms(p['start']), 1);
      for (final a in p['anchors'] ?? []) {
        if (a is List && a.length >= 2 && a.first is int) {
          fixedAnchors.add(start + (a.first as int));
          cue({
            'offset': start + a.first,
            'start': a[1],
            if (a.length >= 3) 'end': a[2],
          }, 4);
        }
      }
    }

    if (link['sampledTranscript'] is List) {
      align(link['sampledTranscript'], strength: 3);
    }
    for (final clip in clips.reversed) {
      if (clip is! Map) continue;
      final cached = clip['result'];
      final run = <int>[];
      priorityRuns.add(run);
      if (clip['segments'] is List) {
        align(clip['segments'], strength: 3, priorityRun: run);
      } else if (cached is Map && cached['segments'] is List) {
        align(
          cached['segments'],
          strength: 3,
          priorityRun: run,
          origin: _ms(clip['origin']),
        );
      }
    }
    // Load the compact archive last. Fresh clips, full transcription and
    // user corrections always take precedence. Ignore stale EPUB offsets.
    final saved = link['passageTimings'];
    if (saved is Map) {
      for (final row in saved.values.toList().reversed) {
        if (row is! Map ||
            row['points'] is! String ||
            row['first'] is! int ||
            row['time'] is! int)
          continue;
        final first = row['first'] as int, time = row['time'] as int;
        if (first < 0 ||
            first >= count ||
            starts[first] != row['offset'] ||
            time < 0 ||
            (row['points'] as String).length > 644)
          continue;
        try {
          final bytes = ByteData.sublistView(base64Decode(row['points']));
          final size = bytes.lengthInBytes;
          if (size < 18 || size % 3 != 0) continue;
          final last = first + bytes.getUint8(size - 3);
          if (last >= count ||
              last - first > 160 ||
              _signature(
                    first,
                    last,
                    (i) => text.substring(starts[i], ends[i]),
                  ) !=
                  row['signature'])
            continue;
          bool valid = true;
          for (int p = 0; p < size; p += 3) {
            final i = first + bytes.getUint8(p);
            final delta = bytes.getUint16(p + 1);
            if (i > last ||
                delta > 24000 ||
                duration > 0 && time + delta > duration ||
                rank[i] >= 3 && (time + delta - times[i]).abs() > 900 ||
                (p == 0
                    ? i != first || delta != 0
                    : bytes.getUint8(p) <= bytes.getUint8(p - 3) ||
                          delta <= bytes.getUint16(p - 2))) {
              valid = false;
              break;
            }
          }
          if (!valid) continue;
          for (int p = 0; p < size; p += 3) {
            final i = first + bytes.getUint8(p);
            if (rank[i] < 3) record(i, time + bytes.getUint16(p + 1), 3);
          }
        } on FormatException {
          continue;
        }
      }
    }
    // Audio editions often skip printed front matter. The long quiet
    // break after multiple short spoken credits is a provisional marker
    // only. Real phrase matches, repairs or user timings take precedence.
    int spokenStart = -1;
    final opening = link['openingPauses'] as List?;
    if (opening != null && duration > 600000 && count > 2000) {
      final section = openingSection(sections);
      if (section != null) {
        final first = floorIndex(count, (j) => starts[j] < bases[section]) + 1;
        int breaks = 0;
        for (final pair in opening) {
          if (pair is! List || pair.length != 2) continue;
          final start = _ms(pair.first), end = _ms(pair.last);
          if (start >= 7000 &&
              end < 27800 &&
              end - start >= 1800 &&
              breaks >= 2 &&
              end < first * duration / count * .8) {
            // Later pauses in the chapter must not move this marker.
            spokenStart = first;
            if (!rank.skip(first).take(16).any((r) => r >= 2)) {
              record(first, end, 1);
            }
            break;
          }
          if (end - start >= 450) breaks++;
        }
      }
    }
    // Keep source data intact. Rebuild the uncertain stretch as estimates
    // until rolling speech checks supply a better clock.
    for (final (first, last) in conflicts) {
      for (int i = first; i <= last; i++) {
        if (rank[i] < 9) rank[i] = 0;
      }
    }
    // Enforce chronological order, dropping weaker outliers first. Fill
    // unmapped regions proportionally while keeping their confidence zero.
    int prev = -1;
    final accepted = Int32List(count);
    int size = 0;
    for (int i = 0; i < count; i++) {
      if (rank[i] == 0) continue;
      if (duration > 0 && times[i] > duration) {
        rank[i] = 0;
        continue;
      }
      if (size > 0 && rank[i] == 3 && times[accepted[size - 1]] >= times[i]) {
        final other = alternatives[i];
        if (other != null &&
            other.$1 > times[accepted[size - 1]] &&
            (duration <= 0 || other.$1 <= duration) &&
            (i + 1 == count || rank[i + 1] < 3 || other.$1 < times[i + 1])) {
          times[i] = other.$1;
          releases[i] = other.$2;
        }
      }
      while (size > 0 &&
          times[accepted[size - 1]] >= times[i] &&
          rank[accepted[size - 1]] < rank[i]) {
        rank[accepted[--size]] = 0;
      }
      if (size > 0 && times[accepted[size - 1]] >= times[i]) {
        rank[i] = 0;
        continue;
      }
      accepted[size++] = i;
    }
    // A decoder can put a pair of words on the wrong side of an entire
    // sentence. Chronological order alone accepts e.g. twelve words in
    // 600 ms. Find corroborating phrases on both sides before withdrawing
    // sparse decoder cues. Never edit the transcript, manual or acoustic
    // timings. The ordinary pause-aware interpolation below fills the hole.
    bool protectedCue(int i) =>
        rank[i] >= 5 || fixedAnchors.contains(starts[i]);
    int stableEdge(int k, int step) {
      final origin = accepted[k];
      for (; k >= 0 && k < size; k += step) {
        final edge = accepted[k];
        if ((edge - origin).abs() > 36) break;
        if (protectedCue(edge)) return k;
        if (rank[edge] < 3) continue;
        int hits = 1;
        for (int p = k + step; p >= 0 && p < size; p += step) {
          final j = accepted[p], gap = (j - edge).abs();
          final delta = (times[j] - times[edge]).abs();
          if (gap > 10 || delta > 5500) break;
          if (rank[j] >= 3 && ++hits >= 4 && delta >= 150 * gap) return k;
        }
      }
      return -1;
    }

    // The full decoder, priority clips and older captured windows can
    // cover the same silence. Apply each interval once on the source clock.
    final pauses = <(int, int)>[];
    void collect(dynamic pairs, [int origin = 0]) {
      if (pairs is! List) return;
      for (final pair in pairs) {
        if (pair is! List ||
            pair.length != 2 ||
            pair.first is! num ||
            pair.last is! num)
          continue;
        final a = origin + _ms(pair.first), b = origin + _ms(pair.last);
        if (a >= 0 && b - a >= 250 && (duration <= 0 || b <= duration))
          pauses.add((a, b));
      }
    }

    collect(opening);
    for (final source in [segments, windows, clips]) {
      for (final window in source) {
        if (window is! Map) continue;
        collect(window['pauses']);
        final cached = window['result'];
        if (cached is Map && window['origin'] is num)
          collect(cached['pauses'], _ms(window['origin']));
      }
    }
    pauses.sort((a, b) => a.$1.compareTo(b.$1));

    // A genuine dramatic pause cannot compensate for a burst of words.
    // Overlapping clips describe the same silence on the source clock.
    int speechBetween(int start, int end) {
      int speech = end - start;
      final first = floorIndex(pauses.length, (p) => pauses[p].$1 <= start);
      for (int p = math.max(0, first); p < pauses.length; p++) {
        final (a, b) = pauses[p];
        if (a >= end) break;
        if (b <= start) continue;
        speech -= math.min(end, b) - math.max(start, a);
        start = b;
        if (start >= end) break;
      }
      return speech;
    }

    // A decoder window can identify the right words but spend almost
    // none of its clock on a sentence, then stretch a few tokens over the
    // missing seconds. Neither half alone is proof of bad timestamps.
    // Look for both errors between two independently timed phrases.
    final retimed = <(int, int)>[];
    // Longer gaps need acoustic support as well as a plausible overall pace.
    final awaitingPauses = <int, int>{};
    bool steady(int k, int step) {
      final edge = accepted[k];
      int last = edge;
      bool distinctive = false;
      for (int n = 0; n < 4; n++, k += step) {
        if (k < 0 || k >= size) return false;
        final j = accepted[k];
        if (rank[j] < 3 ||
            (j - last).abs() > 1 ||
            (times[j] - times[last]).abs() > 1500)
          return false;
        if (ends[j] - starts[j] >= 4) distinctive = true;
        last = j;
      }
      final dt = (times[last] - times[edge]).abs();
      return distinctive && dt >= 125 * (last - edge).abs() && dt <= 3800;
    }

    bool removed = false;
    for (int k = 1; k < size; k++) {
      final a = accepted[k - 1], b = accepted[k];
      final words = b - a;
      if (words < 6 ||
          words > 96 ||
          rank[a] != 4 ||
          rank[b] != 4 ||
          times[b] - times[a] >= (words > 48 ? 180 : 105) * words)
        continue;
      int l = k - 1;
      while (l >= 0 && a - accepted[l] <= 24 && !steady(l, -1)) l--;
      if (l < 0 || a - accepted[l] > 24) continue;
      final left = accepted[l];
      int r = -1;
      for (int j = k + 1; j < size; j++) {
        final here = accepted[j], prior = accepted[j - 1];
        if (here - left > 100 || times[here] - times[left] > 35000) break;
        // A new stretch of well-paced speech separates independent
        // incidents. Do not reach through it to a later long pause.
        if (j >= k + 8 &&
            prior - accepted[j - 8] == 7 &&
            steady(j - 8, 1) &&
            steady(j - 1, -1))
          break;
        final gap = here - prior;
        if (times[here] - times[prior] < 1850 + 450 * gap ||
            speechBetween(times[prior], times[here]) < 900 + 350 * gap)
          continue;
        int next = j;
        while (next < size && accepted[next] - here <= 12 && !steady(next, 1)) {
          next++;
        }
        if (next < size && accepted[next] - here <= 12) {
          r = next;
          break;
        }
      }
      if (r < 0) continue;
      final right = accepted[r], span = times[right] - times[left];
      if (span < 205 * (right - left) ||
          span > 650 * (right - left) ||
          span > 35000 ||
          index.section(right) - index.section(left) > 1)
        continue;
      bool blocked = false;
      for (int j = l; j <= r; j++) {
        if (protectedCue(accepted[j])) blocked = true;
      }
      if (blocked ||
          targets.any((saved) {
            final offset = saved + (relocations[saved] ?? 0);
            return offset >= starts[left] && offset < ends[right];
          }))
        continue;
      for (int j = l + 1; j < r; j++) {
        rank[accepted[j]] = 0;
      }
      retimed.add((left, right));
      if (right - left > 56 || span > 24000) awaitingPauses[left] = right;
      removed = true;
      k = r;
    }
    for (int k = 1; k < size; k++) {
      final a = accepted[k - 1], b = accepted[k];
      if (rank[a] == 0 ||
          rank[b] == 0 ||
          b - a < 5 ||
          b - a > 48 ||
          times[b] - times[a] >= 105 * (b - a))
        continue;
      final l = stableEdge(k - 1, -1), r = stableEdge(k, 1);
      if (l < 0 || r < 0 || r - l <= 1) continue;
      final left = accepted[l], right = accepted[r];
      final gap = right - left, span = times[right] - times[left];
      if (gap > 56 ||
          span < gap * 175 ||
          span > 24000 ||
          span > 3500 + gap * 780 ||
          index.section(right) - index.section(left) > 1)
        continue;
      for (int j = l + 1; j < r; j++) {
        rank[accepted[j]] = 0;
        removed = true;
      }
      k = r;
    }
    if (removed) {
      int kept = 0;
      for (int j = 0; j < size; j++) {
        if (rank[accepted[j]] != 0) accepted[kept++] = accepted[j];
      }
      size = kept;
    }
    // Reuse the temporary lookup storage for the old reader's speech
    // weights. Only the packed timeline survives this background build.
    final weights = previous;
    final vowels = RegExp(
      r'[aeiouyàèéìòóùáíúäëïöüαεηιουωаеёиоуыэюя]+',
      caseSensitive: false,
    );
    final stop = RegExp(r'[.!?…\n]'), comma = RegExp(r'[,;:]');
    final paragraph = RegExp(r'\n\s*\n');
    var total = 0;
    for (int i = 0; i < count; i++) {
      final word = text.substring(starts[i], ends[i]);
      final gap = text.substring(
        ends[i],
        i + 1 < count ? starts[i + 1] : text.length,
      );
      final syllables = vowels.allMatches(word).length;
      final pause = stop.hasMatch(gap)
          ? 65
          : comma.hasMatch(gap)
          ? 28
          : 0;
      total +=
          56 +
          27 *
              math.min<int>(
                7,
                syllables > 0 ? syllables : (word.length + 2) ~/ 3,
              ) +
          (9 * math.min(18, word.length) ~/ 2) +
          pause +
          (paragraph.hasMatch(gap) ? 90 : 0);
      weights[i] = total;
    }
    int units(int i) => i <= 0 ? 0 : weights[i - 1];
    // A clip may match the right text but stretch the last few seconds of
    // speech over long pauses. Check its pace independently of its own
    // anchors. Only the opening has a separate, continuous silence map.
    if (spokenStart >= 0 &&
        opening != null &&
        rank[spokenStart] == 1 &&
        opening.length >= 8 &&
        priorityRuns.any((run) => run.length >= 6)) {
      final limit = math.min(count, spokenStart + 1024);
      final start = times[spokenStart];
      final origin = units(spokenStart);
      final span = math.max(1, total - origin);
      final reference = Narration(
        bases,
        starts,
        ends,
        Int32List(limit),
        Uint8List(limit),
      );
      reference.rank[spokenStart] = 1;
      for (int i = spokenStart; i < limit; i++) {
        reference.times[i] =
            start + (duration - start) * (units(i) - origin) ~/ span;
      }
      final through = reference._applyOpening(
        text,
        spokenStart,
        opening,
        weights,
      );
      for (final run in priorityRuns) {
        reference._checkClip(run, index, through);
      }
      int kept = 0;
      for (int j = 0; j < size; j++) {
        final i = accepted[j];
        if (rank[i] > 0) accepted[kept++] = i;
      }
      size = kept;
    }
    for (int j = 0; j <= size; j++) {
      final next = j == size ? count : accepted[j];
      final a = prev < 0 ? 0 : times[prev], first = math.max(0, prev);
      final b = next < count
          ? times[next]
          : duration > a
          ? duration
          : a + (count - first) * 380;
      // Honour the measured end of a word. When there is room, leave
      // the full spoken interval attached before estimating the next one.
      final release = prev >= 0 ? releases[prev] : 0;
      final knownEnd = release > a && b - release >= 75 * (next - prev - 1);
      final from = knownEnd ? prev + 1 : first;
      final start = knownEnd ? release : a;
      final origin = units(from);
      final span = math.max(1, units(next) - origin);
      for (int i = prev + 1; i < next; i++) {
        times[i] = start + (b - start) * (units(i) - origin) ~/ span;
      }
      prev = next;
    }
    if (spokenStart >= 0 && opening != null) {
      index._applyOpening(text, spokenStart, opening, weights);
    }
    // Require measured endpoints after conflict resolution. A subsequent
    // adjustment for silence can lower the timing rank without changing
    // the words heard on both sides of the pause.
    passages.removeWhere((p) => rank[p.$1] < 3 || rank[p.$3] < 3);
    final runs = transcriptRuns;
    if (runs != null) {
      for (int i = 0; i < runs.length; i++) {
        if (runs[i] != 0 && (rank[i] != 4 || rank[i + runs[i]] != 4)) {
          runs[i] = 0;
        }
      }
    }
    // Recognition and timing confidence are separate. A silence can
    // lower the ranks of words the decoder heard in the right order.
    // Keep only the 64 opening candidates and their lookahead.
    final acousticOpening = windows.any(
      (w) => w['audioLocated'] == true && w['recovered'] == true,
    );
    bool measured(int i) =>
        rank[i] == 3 || rank[i] == 4 || acousticOpening && rank[i] == 9;
    final heard = <int, int>{};
    for (int j = 0; j < size && heard.length < 76; j++) {
      final i = accepted[j];
      if (measured(i)) heard[i] = times[i];
    }
    bool locked(int i) => rank[i] >= 5 || fixedAnchors.contains(starts[i]);
    int repair = 0;
    for (int p = 0; p < pauses.length; p++) {
      var (start, end) = pauses[p];
      while (p + 1 < pauses.length && pauses[p + 1].$1 <= end) {
        end = math.max(end, pauses[++p].$2);
      }
      // In a rebuilt window, snapping to each silence separately can
      // choose the wrong sentence break and move the ending anchor. Fit
      // the entire sequence below before allowing uninterrupted follow.
      while (repair < retimed.length && times[retimed[repair].$2] < start) {
        repair++;
      }
      if (repair < retimed.length) {
        final (left, right) = retimed[repair];
        if (awaitingPauses.containsKey(left) &&
            times[left] <= start &&
            times[right] >= end)
          continue;
      }
      final i = floorIndex(count, (i) => times[i] <= start);
      // A single missing word after a sentence break can be interpolated
      // before the silence even starts. Align that estimate with the
      // return of speech between two acoustic cues. Never promote its rank.
      if (i > 0 &&
          i + 1 < count &&
          rank[i] < 2 &&
          !locked(i) &&
          rank[i - 1] >= 5 &&
          rank[i + 1] >= 5 &&
          end - start >= 400 &&
          start - times[i] <= 450 &&
          times[i + 1] - end >= 100 &&
          times[i + 1] - end <= 800 &&
          stop.hasMatch(text.substring(ends[i - 1], starts[i])) &&
          !stop.hasMatch(text.substring(ends[i], starts[i + 1]))) {
        times[i] = end;
        continue;
      }
      if (i < 0 || i + 1 >= count || times[i + 1] >= end) continue;
      int next = floorIndex(count, (j) => times[j] < end) + 1;
      if (next >= count || next - i > 24) continue;
      // Word timestamps from a decoder can fall in the middle of
      // silence. Prefer a nearby phrase break. Do not shift a confirmed
      // alignment, a manual anchor or a passage imported by the user.
      int resume = i + 1;
      bool blocked = false;
      int best = 1 << 30;
      for (int j = i + 1; j <= next; j++) {
        if (j < next && locked(j)) blocked = true;
        final gap = text.substring(ends[j - 1], starts[j]);
        final cost =
            (times[j] - ((start + end) ~/ 2)).abs() -
            (gap.contains('\n')
                ? 1400
                : stop.hasMatch(gap)
                ? 800
                : comma.hasMatch(gap)
                ? 320
                : 0);
        if ((j == i + 1 || stop.hasMatch(gap) || comma.hasMatch(gap)) &&
            cost < best &&
            times[j] <= end + 150) {
          best = cost;
          resume = j;
        }
      }
      if (blocked || locked(resume)) continue;
      if (resume > i + 1) {
        int left = i;
        while (left > 0 &&
            start - times[left] < 180 * (resume - left) &&
            !locked(left) &&
            i - left < 6 &&
            (p == 0 || times[left - 1] >= pauses[p - 1].$2)) {
          left--;
        }
        if (start - times[left] < (resume - left) * 75) continue;
        final length = units(resume) - units(left);
        for (int j = left + 1; j < resume; j++) {
          final t =
              times[left] +
              (start - times[left]) * (units(j) - units(left)) ~/ length;
          if (rank[j] >= 2 && (times[j] - t).abs() > 100) rank[j] = 1;
          times[j] = t;
        }
      }
      while (next < count - 1 &&
          !locked(next) &&
          next - resume < 8 &&
          times[next] - end < 200 * (next - resume) &&
          (p + 1 == pauses.length || times[next + 1] <= pauses[p + 1].$1)) {
        next++;
      }
      if (next <= resume || times[next] <= end) continue;
      final span = times[next] - end;
      final origin = units(resume);
      final length = units(next) - origin;
      for (int j = resume; j < next; j++) {
        final t = end + span * (units(j) - origin) ~/ length;
        if (rank[j] >= 2 && (times[j] - t).abs() > 100) rank[j] = 1;
        times[j] = t;
      }
    }
    int merged = 0;
    for (final (start, end) in pauses) {
      if (merged > 0 && start <= pauses[merged - 1].$2) {
        final earlier = pauses[merged - 1];
        pauses[merged - 1] = (earlier.$1, math.max(end, earlier.$2));
      } else {
        pauses[merged++] = (start, end);
      }
    }
    pauses.length = merged;
    // Later in the book only refine bounded runs of estimates between
    // known words. Walk the two sorted sequences once, including clips
    // captured out of order or more than once.
    int cursor = 0;
    for (int j = 1; j < size && cursor < merged; j++) {
      final left = accepted[j - 1], right = accepted[j];
      if (rank[left] < 2 ||
          rank[right] < 2 ||
          right - left < 5 ||
          right - left > 1024 ||
          times[right] - times[left] > 164000 ||
          (spokenStart >= 0 && times[left] < 164000))
        continue;
      while (cursor < merged && pauses[cursor].$1 < times[left]) cursor++;
      final first = cursor;
      while (cursor < merged && pauses[cursor].$2 < times[right]) cursor++;
      if (cursor - first >= 3) {
        final recovering = awaitingPauses[left] == right;
        final matched = index._refinePauses(
          text,
          left,
          pauses.sublist(first, cursor),
          weights,
          recovering: recovering,
        );
        if (recovering && matched) awaitingPauses.remove(left);
      }
    }
    // An omission must still refer to the identical printed word and
    // must not replace newly recognized evidence.
    for (final item in link['omissions'] ?? const []) {
      final saved = item['offset'];
      if (saved is! int || item['endOffset'] is! int) continue;
      final shift = relocations[saved] ?? 0;
      final offset = saved + shift;
      final i = floorIndex(count, (j) => starts[j] <= offset);
      if (i >= 0 &&
          i + 1 < count &&
          starts[i] == offset &&
          ends[i] == item['endOffset'] + shift &&
          rank[i] < 2 &&
          text.substring(offset, ends[i]) == item['word']) {
        times[i] = times[i + 1];
      }
    }
    void markPassage(int left, int right, {int limit = 6000}) {
      if (times[right] <= times[left] || times[right] - times[left] > limit)
        return;
      final bits = index._passages ??= Uint8List((count + 7) >> 3);
      for (int i = left; i < right; i++) {
        bits[i >> 3] |= 1 << (i & 7);
      }
    }

    for (final (left, right) in retimed) {
      if (!awaitingPauses.containsKey(left) &&
          rank[left] >= 2 &&
          rank[right] >= 2)
        markPassage(left, right, limit: 35000);
    }
    if (runs != null) {
      for (int i = 0; i < runs.length; i++) {
        if (runs[i] != 0) markPassage(i, i + runs[i]);
      }
    }
    for (final (left, from, right, to) in passages) {
      // A newer merge or a manual correction can invalidate either end.
      if (rank[left] == 0 ||
          rank[right] == 0 ||
          (times[left] - from).abs() > 700 ||
          (times[right] - to).abs() > 700)
        continue;
      markPassage(left, right);
    }
    index.evidence = Int32List.fromList([
      for (int j = 0; j < size; j++)
        if (rank[accepted[j]] >= 2) accepted[j],
    ]);
    // An isolated name in the credits, estimated text or a repeated refrain
    // cannot authorize skipping ahead. Verify an ordered, distinctive run
    // against the whole book while the word index is still available.
    if (hasWords && heard.length >= 8) {
      for (final first in heard.keys.take(64)) {
        if (!measured(first)) continue;
        final hits = <int>[], distinct = <int>{};
        int seed = first, run = 0, longest = 0;
        for (int j = first; j < count && j < first + 12; j++) {
          if (!heard.containsKey(j)) {
            run = 0;
            continue;
          }
          if (hits.isNotEmpty &&
              (heard[j]! <= heard[hits.last]! ||
                  heard[j]! - heard[hits.last]! > 2200))
            break;
          if (ends[j] - starts[j] >= 4) distinct.add(keys[j]);
          if (ends[j] - starts[j] > ends[seed] - starts[seed]) seed = j;
          hits.add(j);
          longest = math.max(longest, ++run);
        }
        if (hits.length < 8 ||
            longest < 4 ||
            distinct.length < 3 ||
            heard[hits.last]! - heard[first]! < 105 * (hits.last - first))
          continue;
        var unique = true;
        int visits = 0;
        // The occurrence list has been reused for interpolation weights.
        // Only scan the packed keys for this single candidate.
        for (
          int k = keys.indexOf(keys[seed]);
          k >= 0;
          k = keys.indexOf(keys[seed], k + 1)
        ) {
          final shift = k - seed;
          if (shift == 0 || first + shift < 0 || hits.last + shift >= count)
            continue;
          if (++visits > 512 || hits.every((i) => keys[i + shift] == keys[i])) {
            unique = false;
            break;
          }
        }
        if (!unique) break;
        // Follow across the pause only between still-measured endpoints.
        // The interior words keep their lower ranks and dotted underline.
        final last = hits.lastWhere(measured);
        if (last - first >= 7 && hits.any((i) => rank[i] == 1)) {
          markPassage(first, last);
        }
        // Missed names can split a sentence. Once a unique run locates it,
        // include earlier measured phrases of that same sentence. Never
        // promote guesses, isolated credits or a previous paragraph.
        var opening = first, next = first;
        final boundary = RegExp(r'[.!?…]|\n\s*\n');
        final earlier = <int>[];
        for (int j = first - 1; j >= 0 && first - j <= 36; j--) {
          if (boundary.hasMatch(text.substring(ends[j], starts[j + 1]))) break;
          if (!measured(j)) continue;
          final span = times[next] - times[j];
          if (span < 65 * (next - j) ||
              span > 5500 ||
              next - j > 12 ||
              times[first] - times[j] > 16000)
            break;
          earlier.removeWhere((i) => i - j >= 8);
          earlier.add(j);
          if (earlier.length >= 3 &&
              earlier.any((i) => ends[i] - starts[i] >= 4) &&
              times[first] - times[j] >= 105 * (first - j)) {
            opening = j;
          }
          next = j;
        }
        index.spokenOpening = opening;
        break;
      }
    }
    return index;
  }

  // Match sentence and stanza boundaries to nearby sustained silences.
  // This is a timing estimate, never a new recognized word. Redistribute
  // only the interval since the last anchor and taper into the next cue.
  void _matchPauses(String text, int first, List pauses) {
    final breaks = <(int, int)>[];
    for (final pair in pauses) {
      if (pair is! List || pair.length != 2) continue;
      final a = _ms(pair.first), b = _ms(pair.last);
      if (b - a >= 650 && a >= times[first]) breaks.add((a, b));
    }
    if (breaks.length < 3) return;
    final terminal = RegExp(r'[.!?…:]');
    int origin = first, offset = 0;
    void adjust(int last, int shift) {
      final span = times[last] - times[origin];
      if (span <= 0) return;
      for (int k = origin + 1; k < last; k++) {
        times[k] +=
            offset + ((shift - offset) * (times[k] - times[origin]) ~/ span);
      }
      times[origin] += offset;
      origin = last;
      offset = shift;
    }

    for (int i = first + 1; i < times.length; i++) {
      if (rank[i] > 0 ||
          times[i] > breaks.last.$2 + 180000 ||
          i == times.length - 1) {
        adjust(i, 0);
        if (times[i] >= breaks.last.$2) break;
        continue;
      }
      final gap = text.substring(ends[i - 1], starts[i]);
      final paragraph = gap.contains('\n');
      if (!paragraph && !terminal.hasMatch(gap)) continue;
      final prediction = times[i] + offset;
      final tolerance = math.min(2800, (times[i] - times[origin]) * .50);
      int? best;
      double cost = double.infinity;
      for (final (start, end) in breaks) {
        final delta = (end - prediction).abs();
        if (start <= times[origin] + offset || delta > tolerance) continue;
        final penalty =
            delta - (end - start).clamp(0, 2000) * (paragraph ? .95 : .32);
        if (penalty < cost) {
          best = end;
          cost = penalty;
        }
      }
      if (best == null) continue;
      int next = i + 1;
      while (next < times.length - 1 &&
          rank[next] == 0 &&
          times[next] - times[i] < 10000)
        next++;
      if (times[next] <= best + 70 * (next - i)) continue;
      adjust(i, best - times[i]);
    }
  }

  // Three close onsets establish agreement. Require three consecutive
  // outliers on the same side of the estimate before discarding a drifted
  // run. A uniformly shifted edition or one odd syllable is inconclusive.
  void _checkClip(List<int> run, Narration target, int through) {
    int confirmed = 0, direction = 0, outside = 0, start = 0;
    for (int j = 0; j < run.length; j++) {
      final i = run[j];
      if (i <= openingWord ||
          i >= times.length ||
          times[i] > through ||
          target.rank[i] != 3)
        continue;
      final delta = target.times[i] - times[i];
      if (delta.abs() < 700) {
        confirmed++;
        direction = outside = 0;
        continue;
      }
      if (confirmed < 3) continue;
      if (direction != delta.sign) {
        start = j;
        direction = delta.sign;
        outside = 0;
      }
      if (delta.abs() < 1500) {
        outside = 0;
      } else if (++outside >= 3) {
        for (int k = start; k <= j; k++) {
          final pos = run[k];
          if (pos < times.length &&
              pos > openingWord &&
              target.rank[pos] == 3 &&
              (target.times[pos] - times[pos]) * direction >= 700) {
            target.rank[pos] = 0;
          }
        }
        start = j + 1;
      }
    }
  }

  int _applyOpening(
    String text,
    int spokenStart,
    List opening,
    Int32List weights,
  ) {
    _paceOpening(spokenStart, opening);
    _matchPauses(text, spokenStart, opening);
    final breaks = <(int, int)>[];
    for (final pair in opening) {
      if (pair is! List || pair.length != 2) continue;
      final a = _ms(pair.first), b = _ms(pair.last);
      if (a >= times[spokenStart] &&
          b - a >= 250 &&
          b <= 164000 &&
          (breaks.isEmpty || a >= breaks.last.$2)) {
        breaks.add((a, b));
      }
    }
    openingWord = spokenStart;
    _refinePauses(text, spokenStart, breaks, weights);
    return breaks.length < 3 ? 0 : breaks.last.$2;
  }

  // Match a sequence of printed boundaries to recorded silences. A
  // locally plausible pause can be the wrong one for the next sentence.
  // Compare intervals on a clock that excludes silence. Only change
  // estimates between anchors, never the evidence used to build them.
  bool _refinePauses(
    String text,
    int first,
    List<(int, int)> breaks,
    Int32List weights, {
    bool recovering = false,
  }) {
    if (breaks.length < 3) return false;
    bool matched = false;
    final limit = breaks.last.$2;
    int voice(int t) {
      int removed = 0;
      for (final (start, end) in breaks) {
        if (t <= start) break;
        removed += math.min(t, end) - start;
      }
      return t - removed;
    }

    int wall(int t) {
      for (final (start, end) in breaks) {
        if (t < start) break;
        t += end - start;
      }
      return t;
    }

    final strong = RegExp(r'[.!?…:]'), weak = RegExp(r'[,;]');
    int from = first;
    while (from < times.length - 1 && times[from] < limit) {
      int to = from + 1;
      while (to < times.length - 1 &&
          rank[to] == 0 &&
          (recovering || times[to] < limit + 8000) &&
          to - from < 1024)
        to++;
      if (to - from >= 5) {
        // Cache both clocks so predecessor comparisons are constant time.
        final startVoice = voice(times[from]);
        final originWeight = from == 0 ? 0 : weights[from - 1];
        final rate =
            (voice(times[to]) - startVoice) / (weights[to - 1] - originWeight);
        final points = <_PausePoint>[
          (
            word: from,
            wallMs: times[from],
            speechMs: startVoice,
            predictedMs: startVoice,
            score: 0.0,
            parent: -1,
          ),
        ];
        int best = 0;
        for (int i = from + 1; i < to && times[i] < limit + 1500; i++) {
          final gap = text.substring(ends[i - 1], starts[i]);
          final level = gap.contains('\n')
              ? 3
              : strong.hasMatch(gap)
              ? 2
              : weak.hasMatch(gap)
              ? 1
              : 0;
          if (level == 0) continue;
          for (final (a, b) in breaks) {
            final distance = (b - times[i]).abs();
            if (a <= times[from] ||
                b >= times[to] ||
                distance > (level == 1 ? 1850 : 4400) ||
                b - a < (recovering || level == 1 ? 300 : 400) ||
                (level == 1 && b - a > 1250))
              continue;
            final bonus = level == 1
                ? 1.1
                : level == 2
                ? 2.2
                : 3.2;
            // The rough clock can drift during a run of short sentences.
            // Cap its influence so consistent phrase lengths can recover.
            final reward =
                bonus +
                math.min(1.0, (b - a) / 1200) * (level - 1) -
                math.min(distance, 1200) / 2400;
            final end = voice(b),
                prediction =
                    startVoice +
                    ((weights[i - 1] - originWeight) * rate).round();
            double score = double.negativeInfinity;
            int parent = -1;
            // Bound work even in verse with very short lines.
            for (
              int j = points.length - 1;
              j >= math.max(0, points.length - 64);
              j--
            ) {
              final earlier = points[j], pos = earlier.word;
              if (pos >= i || earlier.wallMs >= a) continue;
              final duration = end - earlier.speechMs;
              final expected = prediction - earlier.predictedMs;
              if (duration < (i - pos) * 105 || expected <= 0) continue;
              final deviation =
                  (duration - expected).abs() / (155 + .12 * expected);
              final candidate =
                  earlier.score + reward - deviation * deviation * 0.68;
              if (candidate > score) {
                score = candidate;
                parent = j;
              }
            }
            if (parent >= 0 && score > 0) {
              if (score > points[best].score) best = points.length;
              points.add((
                word: i,
                wallMs: b,
                speechMs: end,
                predictedMs: prediction,
                score: score,
                parent: parent,
              ));
            }
          }
        }
        // Two compatible breaks are required. Beyond the last supported
        // break leave the original estimate alone, except for continuity
        // when the matched onset is later than the next word.
        if (best > 0 && points[best].parent > 0) {
          if (from == first &&
              voice(times[to]) - startVoice >= (to - from) * 150)
            matched = true;
          int right = points[best].word, end = points[best].wallMs;
          if (end > times[right]) {
            int after = right + 1;
            while (after < to && times[after] < end + 3000) after++;
            final span = times[after] - times[right];
            if (span > 0) {
              for (int j = right + 1; j < after; j++) {
                times[j] =
                    end +
                    (times[j] - times[right]) * (times[after] - end) ~/ span;
              }
            }
          }
          times[right] = end;
          for (int k = points[best].parent; k >= 0; k = points[k].parent) {
            final left = points[k].word, start = points[k].wallMs;
            final span = voice(end) - voice(start);
            final origin = left == 0 ? 0 : weights[left - 1],
                units = weights[right - 1] - origin;
            if (span <= 0) {
              for (int i = left + 1; i < right; i++) times[i] = end;
            } else if (units > 0) {
              final t = voice(start);
              for (int i = left + 1; i < right; i++) {
                times[i] = wall(t + span * (weights[i - 1] - origin) ~/ units)
                    .clamp(start, end);
              }
            }
            times[left] = start;
            right = left;
            end = start;
          }
        }
      }
      from = to;
    }
    return matched;
  }

  // The narration can pause for several seconds between a part title,
  // a chapter heading and the opening paragraph. Use the actual gaps
  // while interpolating. Never advance an estimate through a known cue.
  void _paceOpening(int first, List pauses) {
    if (rank[first] == 0) return;
    final quiet = <(int, int)>[];
    for (final pair in pauses) {
      if (pair is! List || pair.length != 2) continue;
      final a = _ms(pair.first), b = _ms(pair.last);
      if (b <= times[first] || b - a < 250 || b > 164000) continue;
      quiet.add((a, b));
    }
    if (quiet.isEmpty) return;
    final limit = math.max(84000, quiet.last.$2);
    // Learn the proportion of speech from the opening minute, excluding
    // spoken credits. Keep earlier estimates stable as later clips arrive.
    final silence = quiet
        .where((p) => p.$1 >= times[first] && p.$2 <= 84000)
        .fold<int>(0, (sum, p) => sum + p.$2 - p.$1);
    final speechRatio = (1 - silence / math.max(1, 84000 - times[first])).clamp(
      .75,
      .9,
    );
    int pos = 0, original = times[first], time = original;
    for (int i = first + 1; i < times.length; i++) {
      final old = times[i];
      if (rank[i] > 0) {
        original = time = old;
        if (time >= limit) break;
        continue;
      }
      if (time >= limit) {
        // Blend back into the global clock up to the next real anchor.
        int next = i;
        while (next < times.length - 1 &&
            rank[next] == 0 &&
            times[next] - original < 180000)
          next++;
        final span = times[next] - original;
        if (span > 0) {
          for (int k = i; k < next; k++) {
            times[k] =
                time + (times[k] - original) * (times[next] - time) ~/ span;
          }
        }
        break;
      }
      // The book-wide rate already includes ordinary breaths. Account for
      // them once, then insert measured pauses at their acoustic positions.
      final ratio = time < 84000 ? .82 : speechRatio;
      int next = time + ((old - original) * ratio).round();
      while (pos < quiet.length && quiet[pos].$1 <= next) {
        final (a, b) = quiet[pos++];
        next += math.max(0, b - math.max(a, time));
      }
      int stop = i + 1;
      while (stop < times.length &&
          rank[stop] == 0 &&
          times[stop] <= next + 1500)
        stop++;
      if (stop < times.length && rank[stop] > 0) {
        next = math.min(
          next,
          times[stop] - math.min(80 * (stop - i), (times[stop] - time) ~/ 2),
        );
      }
      original = old;
      times[i] = time = next;
    }
  }
}
