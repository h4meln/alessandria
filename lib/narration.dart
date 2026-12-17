import 'dart:math' as math;
import 'dart:typed_data';

typedef Row = Map<String, dynamic>;
final wordExpression = RegExp(
  r"[\p{L}\p{N}\p{M}]+(?:['’-][\p{L}\p{N}\p{M}]+)*",
  unicode: true,
);
String _key(String s) => s.toLowerCase().replaceAll('’', "'");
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

// The playback path keeps only packed offsets and timestamps. Recognition
// and string matching run off the UI isolate and never block a seek.
class Narration {
  Narration(this.bases, this.starts, this.ends, this.times, this.rank);
  final Int32List bases, starts, ends, times;
  final Uint8List rank;
  int at(int ms) => floorIndex(times.length, (i) => times[i] <= ms);
  Int32List evidence = Int32List(0);

  // Some linked files are excerpts. A short silent tail must not scroll
  // through an entire remaining book. Keep manual seeks as local anchors
  // until a measured cue takes over.
  int following(int ms, {int selected = -1, int selectedAt = 0}) {
    if (selected >= 0 &&
        selected < times.length &&
        ms >= selectedAt - 40 &&
        ms < selectedAt + 100)
      return selected;
    final i = at(ms);
    if (i < 0 || rank[i] >= 2) return i;
    final k = floorIndex(evidence.length, (j) => times[evidence[j]] <= ms);
    int origin = k < 0 ? 0 : evidence[k], start = k < 0 ? 0 : times[origin];
    if (selected >= 0 &&
        selected < times.length &&
        ms >= selectedAt &&
        selectedAt >= start) {
      origin = selected;
      start = selectedAt;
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
    final keys = Uint32List(count);
    final heads = <int, int>{};
    final previous = Int32List(count);
    int n = 0;
    for (final m in wordExpression.allMatches(text)) {
      starts[n] = m.start;
      ends[n] = m.end;
      final k = keys[n] = _key(m[0]!).hashCode;
      previous[n] = heads[k] ?? -1;
      heads[k] = n++;
    }
    void record(int i, int t, int priority) {
      if (i < 0 || i >= count || t < 0 || rank[i] >= priority) return;
      rank[i] = priority;
      times[i] = t;
    }

    void cue(Map c, int priority) {
      if (c['offset'] is! num || c['start'] is! num) return;
      int off = (c['offset'] as num).toInt();
      final i = floorIndex(count, (j) => starts[j] <= off);
      if (i < 0 || ends[i] <= off) return;
      final token = wordExpression.firstMatch(
        (c['word'] ?? c['text'] ?? '').toString(),
      );
      if (token != null && keys[i] != _key(token[0]!).hashCode) return;
      record(i, _ms(c['start']), c['estimated'] == true ? 1 : priority);
    }

    for (final c in link['spokenWordCorrections'] ?? []) {
      cue(c, 6);
    }
    for (final window in link['repairWindows'] ?? []) {
      for (final c in window['cues'] ?? []) {
        cue(c, 5);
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
          cue({'offset': start + a.first, 'start': a[1]}, 4);
        }
      }
    }

    void align(List rows) {
      // Use surrounding words to reattach after omissions, prefaces and
      // recognition errors. Common words alone never relocate the cursor.
      int cursor = -1;
      for (final row in rows) {
        if (row is! Map || row['start'] is! num) continue;
        final words = row['words'] as List?;
        final parts = words == null || words.isEmpty ? [row] : words;
        final tokens = <(int, int, int)>[];
        for (final word in parts) {
          final matches = wordExpression
              .allMatches((word['text'] ?? word['word'] ?? '').toString())
              .toList();
          final t = _ms(word['start'] ?? row['start']),
              end = _ms(word['end'] ?? row['end']);
          for (int j = 0; j < matches.length; j++) {
            tokens.add((
              _key(matches[j][0]!).hashCode,
              t + math.max(0, end - t) * j ~/ matches.length,
              word == row ||
                      word['estimated'] == true ||
                      word['start'] == null ||
                      j != 0
                  ? 1
                  : 3,
            ));
          }
        }
        for (int j = 0; j < tokens.length; j++) {
          final (key, t, priority) = tokens[j];
          final target = cursor < 0
              ? t * count ~/ math.max(1, duration)
              : cursor;
          int best = -1, score = 0, dist = count + 1;
          void consider(int pos) {
            if (pos < 0 || pos >= count || keys[pos] != key) return;
            int v = 1;
            for (
              int h = 1;
              h <= 4 && j + h < tokens.length && pos + h < count;
              h++
            ) {
              if (keys[pos + h] == tokens[j + h].$1) v++;
            }
            final d = (pos - target).abs();
            if (cursor >= 0 && pos >= target && d <= 3) v += 2;
            if (v > score || v == score && d < dist) {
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
          if (score < 3) {
            int seen = 0;
            for (
              int p = heads[key] ?? -1;
              p >= 0 && seen++ < 384;
              p = previous[p]
            ) {
              if (cursor < 0 || p >= cursor) consider(p);
            }
          }
          if (best < 0 ||
              score < 2 && (previous[best] != -1 || heads[key] != best))
            continue;
          if (cursor >= 0 && dist > 48 && score < 3) continue;
          record(best, t, priority);
          cursor = best + 1;
        }
      }
    }

    align(segments);
    for (final clip in clips) {
      if (clip is Map && clip['segments'] is List) align(clip['segments']);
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
    for (int j = 0; j <= size; j++) {
      final next = j == size ? count : accepted[j];
      final a = prev < 0 ? 0 : times[prev], first = math.max(0, prev);
      final b = next < count
          ? times[next]
          : duration > a
          ? duration
          : a + (count - first) * 380;
      for (int i = prev + 1; i < next; i++) {
        times[i] = a + (b - a) * (i - first) ~/ (next - first);
      }
      prev = next;
    }
    index.evidence = Int32List.fromList([
      for (int j = 0; j < size; j++)
        if (rank[accepted[j]] >= 2) accepted[j],
    ]);
    return index;
  }
}
