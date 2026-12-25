part of 'main.dart';

enum TextJump {
  word('Word'),
  phrase('Phrase'),
  page('Page');

  const TextJump(this.label);
  final String label;
}

// Stable preference keys are the time in seconds or the text unit name.
// The order also determines which of two controls sits closest to Play.
enum JumpStep {
  word.text(TextJump.word),
  half.time(.5),
  second.time(1),
  phrase.text(TextJump.phrase),
  five.time(5),
  ten.time(10),
  fifteen.time(15),
  thirty.time(30),
  minute.time(60),
  page.text(TextJump.page);

  const JumpStep.text(this.unit) : seconds = null;
  const JumpStep.time(this.seconds) : unit = null;
  final TextJump? unit;
  final double? seconds;
  Object get key => unit?.name ?? seconds!;
  String label(BuildContext c) =>
      unit == null ? _seconds(c, seconds!) : tr(c, unit!.label);
}

class ReaderJumps {
  ReaderJumps(Data prefs) {
    final raw = prefs['readerJumps'];
    if (raw == null) {
      steps = [JumpStep.phrase, JumpStep.fifteen];
      return;
    }
    if (raw is! Map) return;
    compact = raw['compact'] == true;
    final oldUnits = raw['units'];
    final savedTime = JumpStep.values
        .where((v) => v.seconds != null && v.seconds == raw['seconds'])
        .firstOrNull;
    fallback = savedTime ?? JumpStep.fifteen;
    final saved =
        raw['steps'] ??
        (compact &&
                raw['byTime'] == true &&
                oldUnits is List &&
                oldUnits.length == 1
            ? [fallback.key]
            : oldUnits);
    if (saved is List) {
      final valid = <JumpStep>[];
      for (final step in JumpStep.values) {
        if (saved.contains(step.key) && _hasSpace(valid, step)) valid.add(step);
      }
      if (valid.isNotEmpty) steps = valid;
    }
  }

  List<JumpStep> steps = [JumpStep.phrase];
  JumpStep fallback = JumpStep.fifteen;
  bool compact = false;
  bool get precision => steps.length >= 2;
  bool get split => steps.length > 2;
  bool get quiet => !precision && compact;
  bool get hasText => steps.any((v) => v.unit != null);

  static bool _hasSpace(List<JumpStep> selected, JumpStep step) =>
      selected
          .where((v) => (v.seconds != null) == (step.seconds != null))
          .length <
      2;
  bool canToggle(JumpStep step) =>
      steps.contains(step) || _hasSpace(steps, step);
  bool toggle(JumpStep step) {
    if (!canToggle(step) || (!precision && steps.first == step)) return false;
    if (!steps.remove(step)) {
      steps.add(step);
      if (step.seconds != null) fallback = step;
    } else if (step == fallback) {
      fallback = steps.where((v) => v.seconds != null).firstOrNull ?? fallback;
    }
    steps.sort((a, b) => a.index.compareTo(b.index));
    return true;
  }

  Data toJson() => {
    'steps': [for (final step in steps) step.key],
    'compact': compact,
    'seconds': fallback.seconds,
  };
}

typedef JumpPoint = ({int word, int ms, bool estimated});
typedef PhraseBounds = ({int first, int last});

/// Offsets in Narration are global UTF-16 offsets. Page and annotation
/// positions are relative to the original, unmodified section.
class ReadingMap {
  ReadingMap(this.doc, this.track, {this.openingReached});
  final ReaderDocument doc;
  final Narration track;
  final bool Function(int ms)? openingReached;
  static final _stop = RegExp(r'[!?…。！？\n\r]');
  static final _abbr = RegExp(
    r'^(?:sig|sigg|dott|prof|avv|mr|mrs|ms|dr|st|es|ecc|etc)$',
    caseSensitive: false,
  );
  int get count => track.times.length;
  int page(int i) {
    final section = track.section(i);
    return doc.pageAt(section, track.starts[i] - track.bases[section]);
  }

  int? firstWord(int page) {
    if (page < 0 || page >= doc.pages.length) return null;
    final leaf = doc.pages[page];
    if (leaf.section >= track.bases.length) return null;
    final base = track.bases[leaf.section];
    final i = floorIndex(count, (k) => track.starts[k] < base + leaf.start) + 1;
    if (i >= count ||
        track.section(i) != leaf.section ||
        leaf.end > leaf.start && track.starts[i] >= base + leaf.end)
      return null;
    return i;
  }

  bool _begins(int i) {
    if (i == 0) return true;
    final section = track.section(i);
    if (track.section(i - 1) != section) return true;
    final base = track.bases[section], text = doc.sections[section].text;
    final from = track.ends[i - 1] - base, to = track.starts[i] - base;
    if (from < 0 || to > text.length || from >= to) return false;
    var gap = text.substring(from, to);
    if (gap.contains('\n')) {
      // The unmodified source retains hard wraps for annotation offsets.
      // A line joined in the reader is also joined for phrase navigation.
      final blocks = doc.sections[section].paragraphs;
      final j = floorIndex(blocks.length, (j) => blocks[j].start <= from);
      if (j >= 0 && blocks[j].reflow && to < blocks[j].end)
        gap = gap.replaceAll('\n', ' ');
    }
    if (_stop.hasMatch(gap)) return true;
    if (!gap.contains('.')) return false;
    final previous = text.substring(track.starts[i - 1] - base, from);
    if (gap == '.' &&
        RegExp(r'^\d+$').hasMatch(previous) &&
        to < text.length &&
        RegExp(r'\d').hasMatch(text[to]))
      return false;
    return !_abbr.hasMatch(previous);
  }

  // Compute one phrase lazily. Avoid walking an entire unpunctuated
  // document in a repaint or allocating a second copy of the book text.
  PhraseBounds? _last;
  PhraseBounds? phrase(int i) {
    if (i < 0 || i >= count) return null;
    final old = _last;
    if (old != null && i >= old.first && i <= old.last) return old;
    int a = i, b = i;
    while (a > 0 && !_begins(a)) {
      if (i - a >= 256) return null;
      a--;
    }
    while (b + 1 < count && !_begins(b + 1)) {
      if (b - a >= 256) return null;
      b++;
    }
    return _last = (first: a, last: b);
  }

  JumpPoint? point(int? i) {
    if (i == null || i < 0 || i >= count || track.times[i] < 0) return null;
    return (word: i, ms: track.times[i], estimated: track.rank[i] < 2);
  }

  // A silent introduction has no current word. Only offer the measured
  // opening cue, never promote an interpolated word to verified status.
  JumpPoint? opening(int ms) {
    if (count == 0 || ms < 0) return null;
    final heard = track.spokenOpening;
    final first =
        heard >= 0 &&
            (openingReached?.call(track.times[heard]) ??
                track.times[heard] <= 24000)
        ? heard
        : track.openingWord;
    final i =
        first > 0 &&
            first < count &&
            (track.evidence.isEmpty || track.evidence.first >= first)
        ? first
        : 0;
    final cue = point(i);
    return cue != null && !cue.estimated && ms < cue.ms ? cue : null;
  }

  JumpPoint? target(int current, TextJump unit, int direction, {int? clockMs}) {
    if (current == -1 && direction == 1 && clockMs != null) {
      final cue = opening(clockMs);
      if (cue == null) return null;
      if (unit != TextJump.page) return cue;
      if (doc.measuring || doc.pages.length < 2) return null;
      if (page(cue.word) > 0) return cue;
      final next = point(firstWord(1));
      return next != null && next.ms > clockMs ? next : null;
    }
    if (current < 0 || current >= count || direction.abs() != 1) return null;
    int? to;
    switch (unit) {
      case TextJump.word:
        to = current + direction;
        if (track.rank[current] < 2 ||
            to < 0 ||
            to >= count ||
            track.rank[to] < 2)
          return null;
      case TextJump.phrase:
        final span = phrase(current);
        if (span == null) return null;
        to = direction > 0 ? span.last + 1 : phrase(span.first - 1)?.first;
      case TextJump.page:
        if (doc.measuring || doc.pages.isEmpty) return null;
        to = firstWord(page(current) + direction);
    }
    final result = point(to);
    if (result == null || (result.ms - track.times[current]) * direction <= 0)
      return null;
    return result;
  }

  (int, int)? loop(int i) {
    final span = phrase(i);
    if (span == null) return null;
    final a = point(span.first), b = point(span.last + 1);
    if (a == null ||
        b == null ||
        a.estimated ||
        b.estimated ||
        b.ms - a.ms < 300)
      return null;
    return (a.ms, b.ms);
  }
}

extension ReadingJumps on NativeSession {
  ReadingMap? get readingMap {
    final d = doc, t = timing;
    if (!linked ||
        t == null ||
        d == null ||
        t.times.isEmpty ||
        d.sections.length != t.bases.length)
      return null;
    if (_map?.track != t || _map?.doc != d)
      _map = ReadingMap(d, t, openingReached: repairs.openingReached);
    return _map;
  }

  int get spokenWord {
    final t = timing;
    if (t == null) return -1;
    final word = highlight.value;
    if (following && word >= 0 && word < t.times.length) return word;
    return t.following(sample, selected: pinned, selectedAt: pinnedAt);
  }

  void followAudio() {
    final t = timing, i = spokenWord;
    if (t == null || i < 0 || !linked) return;
    _pointerWindow.stop();
    following = true;
    current?.remove('browsingAudioId');
    showWord(t, i);
    announce();
  }

  // A text step is a seek. Unlike double tapping a word it neither starts
  // paused playback nor dismisses the controls.
  void jumpAudio(JumpPoint point) {
    final map = readingMap;
    if (map == null || map.point(point.word) != point) return;
    _pointerWindow.stop();
    selection = null;
    unawaited(media('seek', point.ms));
    pinned = point.word;
    pinnedAt = point.ms;
    showWord(map.track, point.word);
    announce();
  }

  void repeatPhrase(int word) {
    final span = readingMap?.loop(word);
    if (span == null || !linked) return;
    final i = readingMap!.phrase(word)!.first;
    final section = timing!.section(i);
    seekWord(
      section,
      timing!.starts[i] - timing!.bases[section],
      hideControls: false,
    );
    repeatRange = span;
    announce();
  }

  void endRepeat() {
    repeatRange = null;
    announce();
  }
}
