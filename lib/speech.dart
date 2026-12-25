part of 'main.dart';

class Speech {
  Speech(this.s);
  final NativeSession s;
  Data? book;
  Data data = {};
  Timer? timer;
  final elapsed = Stopwatch();
  int cursor = 0, epoch = 0;
  bool polling = false;
  Future<void>? stopping;
  double through = 0;
  String? clip;
  double? priority;
  int? heldOwner;
  bool checkingWord = false;
  final recentGaps = <int>{};
  final _ahead = <(String, double)>[];
  bool _redirect = false;
  final queued = <double>[];
  final attempted = <int>{};
  double lead = 7;
  double? requested;
  int? queuedAt;
  bool updatingNear(int ms) =>
      clip != null &&
      !_redirect &&
      priority != null &&
      (priority! * 1000 - ms).abs() <= 12000;

  void dispose() {
    timer?.cancel();
    epoch++;
  }

  Future<dynamic> call(String action, Data b, [Data args = const {}]) =>
      s.platform('speech', {'action': action, 'id': b['id'], ...args});
  Future<void> start(Data b) async {
    s.cancelUpdate();
    if (stopping != null) await stopping;
    if (book != null) {
      if (book != b) s.notice('Pause the current transcription first.');
      return;
    }
    final token = ++epoch;
    final details = await s.stateOf(b);
    if (token != epoch) return;
    book = b;
    elapsed
      ..reset()
      ..start();
    data = details;
    cursor = 0;
    through = data.number('through');
    queued.clear();
    _ahead.clear();
    _redirect = false;
    attempted.clear();
    recentGaps.clear();
    heldOwner = null;
    checkingWord = false;
    lead = 7;
    requested = null;
    queuedAt = null;
    try {
      final src = await s.source(b);
      if (token != epoch) return;
      final lang = s.byId[b['link']]
          ?.str('language')
          .toLowerCase()
          .split(RegExp('[-_]'))
          .first;
      final language =
          const {
            'it',
            'fr',
            'en',
            'de',
            'es',
            'hi',
            'pt',
            'nl',
            'ru',
            'ja',
            'zh',
            'ko',
            'pl',
          }.contains(lang)
          ? lang
          : '';
      if (await call('start', b, {
            'src': src,
            'language': language,
            'center': s.sound == b ? b.number('time') : 0.0,
          }) !=
          true)
        throw StateError('Speech engine busy. Try again shortly.');
      b['transcriptionPaused'] = false;
      b['pendingTranscription'] = 'device';
      await s.store.save();
      if (token != epoch) return;
      update('Starting transcription', null);
      timer = Timer.periodic(const Duration(milliseconds: 540), (_) => poll());
      await poll();
    } catch (e) {
      if (token == epoch)
        finish('Could not start transcription. $e', error: true);
    }
  }

  void update(String status, num? progress, {bool done = false}) {
    final b = book!;
    s.reportJob(b.str('id'), b.str('title'), status, progress, done: done);
    if (s.sound == b) {
      final preview = data.items('continuousTranscript');
      s.audioInfo({
        'status': status,
        'percent': progress,
        'label': progress == null
            ? ''
            : progress <= 0
            ? clock(elapsed.elapsedMilliseconds / 1000)
            : progress < 1
            ? progress < .1
                  ? '<0.1%'
                  : progress.toStringAsFixed(1) + '%'
            : '${progress.floor()}%',
        'busy': !done,
        'revision': s.segments.length,
        if (preview.isNotEmpty) 'preview': preview.last['text'],
      });
    }
  }

  void finish(String status, {bool error = false}) {
    if (book == null) return;
    dispose();
    update(
      status,
      error || book!.flag('transcriptionPaused') ? null : 100,
      done: true,
    );
    if (error) s.notice(status);
    book = null;
    data = {};
    clip = null;
    priority = null;
    s._checkWhenIdle();
  }

  Future<void> stop() =>
      stopping ??= _stop().whenComplete(() => stopping = null);
  Future<void> _stop() async {
    final b = book;
    if (b == null) return;
    dispose();
    b['transcriptionPaused'] = true;
    update('Pausing transcription', null);
    await call('cancel', b);
    await s.store.record(b, data);
    await s.store.save();
    finish('Transcription paused');
  }

  void prioritize(double time) {
    if (book == null || book != s.sound) return;
    queued.clear();
    recentGaps.clear();
    _redirect =
        clip != null &&
        priority != null &&
        (priority! < time - 12 ||
            priority! > time + 50 ||
            s.repairs.active != null);
    requested = time > through + 2 ? time + 6 : null;
    if (requested != null) queued.add(requested!);
    buffer();
  }

  void buffer() {
    if (book == null || book != s.sound || !s.linked || s.timing == null)
      return;
    final opening = s.repairs.openingBufferMs;
    final t = opening == null ? book!.number('time') : opening / 1000;
    final length = book!.number('duration');
    final index = s.timing!, d = s.doc!;
    if (d.pages.isEmpty || length <= 0) return;
    final p =
        s.reader.integer('page') + (s.reader['layout'] == 'spread' ? 4 : 3);
    double until = t + 120;
    if (p < d.pages.length) {
      final next = d.pages[p], offset = index.bases[next.section] + next.start;
      final i = floorIndex(
        index.starts.length,
        (i) => index.starts[i] <= offset,
      );
      if (i >= 0) until = (index.times[i] / 1000).clamp(t + 65, t + 150);
    }
    queued.removeWhere((x) => x < t - 12 || x > until + 12 || x < through);
    if (!s.repairs.compact &&
        s.following &&
        (s.visible || !s.audio.value.flag('paused'))) {
      // Plan against the actual word clock. A slow previous request must
      // never project the next clip past an unverified sentence.
      queued.clear();
      if (s.repairs.checking && !s.repairs.buffering) return;
      var cursor = (t * 1000).round();
      final end = (math.min(length, until) * 1000).round();
      while (cursor < end && queued.length < 5) {
        final gap = s.repairs.firstGap(index, cursor, end, continuous: true);
        if (gap == null) break;
        // The sequential decoder already owns the next window. Queuing
        // urgent copies of it on the shared CPU starves subsequent windows.
        // Still repair gaps behind it and prioritize seeks out of range.
        if (through >= 12 &&
            t < through &&
            (s.repairs.buffering || t + 12 < through) &&
            gap >= (through - 6) * 1000)
          break;
        // A 24 s clip starts six seconds before the hole. Overlap the
        // next one by eight seconds, or five on a slow decoder so more
        // of the shared worker's time goes to speech we haven't heard.
        final center = math.min(length, gap / 1000 + 6);
        if (!recentGaps.contains(center ~/ 4)) {
          queued.add(center);
        } else if (queued.isEmpty && gap < (t + 16) * 1000) {
          // A clipped word at the edge needs another context. Do not
          // keep skipping the same hole until the listener reaches it.
          final retry = math.max(0.0, center - 7);
          if (!recentGaps.contains(retry ~/ 4)) queued.add(retry);
        }
        cursor = gap + (lead >= 18 ? 19000 : 16000);
      }
      return;
    }
    // Continuous decoding owns its immediate frontier. Reserve the shared
    // model for short gaps only when the listener is well ahead.
    if (t < through + 8) return;
    final ahead = s.audio.value.flag('paused') ? 7.0 : lead;
    for (
      double center = math.min(t + ahead, until - 1);
      center < math.min(length + 7, until);
      center += 20
    ) {
      if (queued.length >= 5) break;
      if (!attempted.contains(center ~/ 16) &&
          !queued.any((v) => (v - center).abs() < 15))
        queued.add(center);
    }
  }

  void retainPassage(Data b) {
    final old = data.items('recognizedClips');
    final t = s.timing, doc = s.doc;
    if (old.length < 48 ||
        s.sound != b ||
        !s.linked ||
        doc == null ||
        t == null ||
        t.times.isEmpty ||
        b['link'] != s.current?['id'])
      return;
    final clip = old.first;
    if (clip is! Map || clip['center'] is! num) return;
    final center = ((clip['center'] as num) * 1000).round();
    final row = t.packPassage(center, (i) {
      final section = t.section(i);
      return doc.sections[section].text.substring(
        t.starts[i] - t.bases[section],
        t.ends[i] - t.bases[section],
      );
    });
    if (row == null) return;
    final link = data['ebookLink'] ??= <String, dynamic>{'bookId': b['link']};
    if (link['bookId'] != b['link']) return;
    final archive = link['passageTimings'] ??= <String, dynamic>{};
    // At most one small entry per eight seconds of audio, bounded even
    // for a multi-volume recording and repeated corrections.
    final key = (center ~/ 8000).toString();
    archive.remove(key);
    archive[key] = row;
    if (archive.length > 4096) archive.remove(archive.keys.first);
  }

  Future<void> refill(Data b, int token) async {
    // A word check is fixed to a printed destination. Moving the clip
    // ahead with the playhead makes it miss that destination forever.
    final q = s.sound == b && !s.repairs.acousticCheck
        ? s.repairs.active
        : null;
    final standard = s.sound == b && s.linked && !s.repairs.compact;
    // Let a window around the next sentence finish before replacing it
    // with three probes of a gap we may already be able to bridge.
    final finishing =
        clip != null &&
        heldOwner == null &&
        !_redirect &&
        priority != null &&
        priority! >= s.sample / 1000 - 8 &&
        priority! <= s.sample / 1000 + 21;
    final held = standard && s.repairs.holding && !finishing
        ? s.repairs.heldClip
        : null;
    final word = q != null && !q.waiting;
    final short = word && !q.fullWindow;
    final target = word ? q.center / 1000 : held?.$2;
    // Leave the short-clip worker free while the acoustic locator is
    // preparing an explicit tap. The sequential transcript keeps running.
    if (s.repairs.acousticCheck &&
        (s.repairs.check?.buffered == true || s.repairs.holding) &&
        s.sound == b)
      return;
    if (clip != null &&
        standard &&
        (_redirect ||
            (_ahead.isNotEmpty &&
                target != null &&
                (priority! - target).abs() > 9))) {
      _redirect = false;
      await call('drop', b, {'clip': clip});
      if (token != epoch) return;
      clip = null;
      priority = null;
      _ahead.clear();
      heldOwner = null;
      return;
    }
    if (clip != null) {
      final key = clip!;
      final time = b.number('time');
      final wanted = target ?? requested;
      final current =
          wanted ?? time + (s.audio.value.flag('paused') ? 6 : lead);
      if (priority != null &&
          _ahead.isEmpty &&
          (target != null
              ? (priority! - target).abs() > 3 ||
                    checkingWord != short ||
                    heldOwner != held?.$1
              : !standard &&
                    (wanted != null && (priority! - wanted).abs() > 10 ||
                        priority! < time - 6 ||
                        priority! > time + lead + 16) &&
                    b.number('time') > through + 8)) {
        if (await call('retarget', b, {
                  'clip': key,
                  'center': current,
                  if (short) 'checkWord': true,
                  if (target != null) 'urgent': true,
                }) ==
                true &&
            token == epoch) {
          attempted.remove(priority! ~/ 16);
          recentGaps.remove(priority! ~/ 4);
          priority = current;
          heldOwner = held?.$1;
          checkingWord = short;
          attempted.add(current ~/ 16);
          requested = null;
        }
      }
      final result = await call('result', b, {'clip': key});
      if (token != epoch || result == null || result == '') return;
      await call('release', b, {'clip': key});
      if (token != epoch) return;
      final r = jsonDecode(result) as Data;
      if (queuedAt != null) {
        final latency = (elapsed.elapsedMilliseconds - queuedAt!) / 1000;
        lead = (latency * s.audio.value.number('rate', 1) + 4).clamp(7.0, 56.0);
      }
      final checked =
          q != null &&
          q == s.repairs.active &&
          target != null &&
          priority != null &&
          (priority! - target).abs() <= 3;
      s.repairs.completedClip(heldOwner);
      if (standard && heldOwner == null && !checked) s.repairs.bufferedClip();
      heldOwner = null;
      checkingWord = false;
      if (r.items('segments').isNotEmpty) {
        if (checked) q.waiting = true;
        if (standard) retainPassage(b);
        data['recognizedClips'] = [
          ...data.items('recognizedClips').reversed.take(47).toList().reversed,
          {
            'center': priority,
            'segments': r['segments'],
            if (r['pauses'] is List) 'pauses': r['pauses'],
          },
        ];
        if (s.sound == b) await s.align();
        // The native checkpoint only contains sequential segments.
        // Preserve the rolling repairs across process death as well.
        try {
          await s.store.record(b, data);
        } on FileSystemException {
          s.notice(
            'The latest word timings could not be saved. Check free space.',
          );
        }
        if (token != epoch) return;
      }
      if (_ahead.isEmpty) {
        clip = null;
        _redirect = false;
      } else {
        final next = _ahead.removeAt(0);
        clip = next.$1;
        priority = next.$2;
        queuedAt = elapsed.elapsedMilliseconds;
      }
      if (checked && r.items('segments').isEmpty && s.timing != null) {
        s.repairs.advance(q, s.timing!);
      }
      // A merge may have resumed playback, revealed another gap or been
      // superseded by a new tap. Recompute the request from current state.
      if (standard || checked) return;
    }
    if (q != null && (q != s.repairs.active || q.waiting)) return;
    if (standard &&
        target == null &&
        (s.repairs.checking && !s.repairs.buffering ||
            s.aligning ||
            !s.following ||
            s.audio.value.flag('paused') &&
                (!s.visible || requested == null && !s.repairs.buffering)))
      return;
    if (target == null && s.sound == b && s.repairs.covers(s.sample)) return;
    buffer();
    while (!standard &&
        queued.isNotEmpty &&
        attempted.contains(queued.first ~/ 16)) {
      queued.removeAt(0);
    }
    if (target == null && queued.isEmpty) return;
    final center = target ?? queued.first, key = uniqueId();
    if (await call('clip', b, {
              'clip': key,
              'center': center,
              if (short) 'checkWord': true,
              if (target != null ||
                  standard &&
                      center <= b.number('time') + math.max(55.0, lead + 24))
                'urgent': true,
            }) ==
            true &&
        token == epoch) {
      heldOwner = held?.$1;
      checkingWord = short;
      if (standard && target == null) {
        recentGaps.add(center ~/ 4);
        if (recentGaps.length > 32) recentGaps.remove(recentGaps.first);
      }
      attempted.add(center ~/ 16);
      if (attempted.length > 96) attempted.remove(attempted.first);
      queuedAt = elapsed.elapsedMilliseconds;
      requested = null;
      queued.remove(center);
      clip = key;
      priority = center;
      if (standard && target == null && !_redirect) {
        // Reserve two adjacent windows before Dart starts merging the
        // first one. Each job only owns timings, never another model.
        var after = key, previous = center;
        for (final next in queued.take(2).toList()) {
          if (_redirect ||
              next - previous < 12 ||
              next > b.number('time') + 115)
            break;
          final id = uniqueId();
          if (await call('append', b, {
                    'after': after,
                    'clip': id,
                    'center': next,
                  }) !=
                  true ||
              token != epoch)
            break;
          _ahead.add((id, next));
          recentGaps.add(next ~/ 4);
          if (recentGaps.length > 32) recentGaps.remove(recentGaps.first);
          previous = next;
          after = id;
        }
      }
    }
  }

  Future<void> poll() async {
    final b = book, token = epoch;
    if (polling || b == null) return;
    polling = true;
    try {
      final raw = await call('poll', b, {'cursor': cursor}) as String;
      if (epoch != token) return;
      final result = await decodeJob(raw);
      if (epoch != token) return;
      if (result['state'] == 'done') {
        final rows = result.items('segments');
        if (rows.isEmpty) throw const FormatException('No speech detected.');
        data['transcript'] = rows;
        data.remove('continuousTranscript');
        data.remove('through');
        b['transcriptComplete'] = true;
        b.remove('pendingTranscription');
        await s.store.record(b, data);
        await s.store.save();
        await call('done', b);
        if (epoch != token) return;
        if (s.sound == b) s.align();
        finish('Transcript ready');
        return;
      }
      if (result['state'] != 'running') {
        await call('discard', b);
        if (epoch == token) {
          b['transcriptionPaused'] = true;
          await s.store.save();
          finish(result.str('message', 'Transcription stopped'), error: true);
        }
        return;
      }
      through = result.number('through');
      if (s.sound == b && !s.repairs.compact) {
        s.repairs.scannedOpening(through.floor());
      }
      // On a slow device the first 12 s can still be decoding when playback
      // reaches the next paragraph. Aim the first automatic clip ahead of it.
      if (through == 0 &&
          clip == null &&
          requested == null &&
          s.sound == b &&
          !s.audio.value.flag('paused')) {
        lead = (elapsed.elapsedMilliseconds / 1000 * 1.6).clamp(7.0, 44.0);
      }
      if (result.items('preview').isNotEmpty) {
        final items =
            data.putIfAbsent('continuousTranscript', () => []) as List;
        // A resumed job replays its saved segments in multiple batches.
        // Overwrite by cursor while keeping later evidence visible.
        final incoming = result.items('preview');
        final start = cursor.clamp(0, items.length);
        items.replaceRange(
          start,
          math.min<int>(items.length, start + incoming.length),
          incoming,
        );
        cursor = result.integer('cursor');
        data['through'] = through;
        if (s.sound == b && !result.flag('more')) s.align();
      }
      final duration = b.number('duration');
      final percent = math
          .max(
            result.number('progress'),
            duration > 0 ? 100 * through / duration : 0.0,
          )
          .clamp(0, 99.9);
      final paused = await call('paused', b);
      if (token != epoch) return;
      update(paused == true ? 'Waiting for power' : 'Transcribing', percent);
      if (paused != true) await refill(b, token);
    } catch (e) {
      if (token == epoch) finish(e.toString(), error: true);
    } finally {
      polling = false;
    }
  }

  Future<void> importAlignment(Data b) async {
    if (book == b) {
      s.notice('Pause transcription before importing timings.');
      return;
    }
    final item = (await s.pick('*/*')).firstOrNull;
    if (item == null) return;
    final name = uniqueId() + '.alignment';
    await s.platform('copy', {'src': item['uri'], 'id': name});
    final file = s.store.file(name);
    try {
      final payload = await importPayload(file.path);
      if (s.sound != b) return;
      if (payload is Data) {
        if (!s.linked || s.doc == null)
          throw const FormatException('Link this audiobook to an ebook first.');
        final verified = checkCues(
          payload,
          s.doc!.sections.map((s) => s.text).join('\n\n'),
        );
        final details = await s.stateOf(b);
        final link = details['ebookLink'] as Data;
        final windows = link.items('repairWindows');
        link['repairWindows'] = [
          ...windows,
          {'cues': verified, 'ctc': true, 'refined': true},
        ];
        try {
          await s.store.record(b, details);
        } catch (_) {
          link['repairWindows'] = windows;
          rethrow;
        }
        s.align();
        s.notice('Word timings imported.');
        return;
      }
      final rows = payload as List<Data>;
      if (rows.isEmpty) throw const FormatException('No timestamps found.');
      if (s.sound != b ||
          s.segments.isNotEmpty &&
              !await s.confirmAction(
                'Replace transcript?',
                'Replace the current transcript with the selected timings?',
                'Import',
              ))
        return;
      final details = await s.stateOf(b);
      details['transcript'] = rows;
      b['transcriptComplete'] = true;
      b.remove('pendingTranscription');
      await s.store.record(b, details);
      await s.store.save();
      s.audioInfo({'revision': s.audio.value.integer('revision') + 1});
      s.align();
    } finally {
      if (await file.exists()) await file.delete();
    }
  }
}

Future<Data> decodeJob(String raw) async => raw.length < 65536
    ? jsonDecode(raw) as Data
    : await Isolate.run(() => jsonDecode(raw) as Data);
Future<List<Data>> parseAlignment(String file) async =>
    await importPayload(file) as List<Data>;
Future<Object> importPayload(String file) => Isolate.run(() {
  final input = jsonDecode(File(file).readAsStringSync());
  if (input is Data && input['format'] == 'alessandria-ctc-v1') return input;

  final rows = input is List
      ? input
      : input['paragraphs'] is List
      ? [for (final p in input['paragraphs']) ...(p['phrases'] ?? [])]
      : input['segments'] ?? input['words'] ?? input['fragments'] ?? [];
  final result = <Data>[];
  double? seconds(dynamic value) {
    final t = double.tryParse(value.toString());
    return t != null && t.isFinite && t >= 0 ? t : null;
  }

  for (final row in rows) {
    if (row is! Map) continue;
    final words = <Data>[];
    for (final word in row['words'] ?? (row['word'] != null ? [row] : [])) {
      final a = seconds(word['start']), b = seconds(word['end']);
      final text = (word['text'] ?? word['word'] ?? '').toString().trim();
      if (a == null || b == null || b <= a || text.isEmpty) continue;
      words.add({
        'text': text,
        'start': a,
        'end': b,
        if (word['estimated'] == true) 'estimated': true,
      });
    }
    words.sort((a, b) => a.number('start').compareTo(b.number('start')));
    final start = seconds(
      row['start'] ?? row['begin'] ?? words.firstOrNull?['start'],
    );
    final end = seconds(row['end'] ?? words.lastOrNull?['end']);
    if (start == null || end == null || end <= start) continue;
    final text =
        (row['text'] ??
                row['lines']?.join(' ') ??
                words.map((w) => w['text']).join(' '))
            .toString()
            .trim();
    if (text.isEmpty) continue;
    result.add({'start': start, 'end': end, 'text': text, 'words': words});
  }
  return result..sort((a, b) => a.number('start').compareTo(b.number('start')));
});

List<Data> checkCues(Data payload, String text) {
  final ref = payload.str('reference'), cues = payload.rows('cues');
  if (ref.trim().isEmpty ||
      ref.length > 20000 ||
      cues.length < 5 ||
      cues.length > 2000)
    throw const FormatException('Expected an aligned ebook excerpt.');
  final offset = text.indexOf(ref);
  if (offset < 0 || text.indexOf(ref, offset + 1) >= 0)
    throw const FormatException(
      'The excerpt must occur exactly once in this book.',
    );
  int last = 0;
  double time = 0;
  final verified = <Data>[];
  for (final cue in cues) {
    final a = cue.integer('offset', -1),
        b = cue.integer('endOffset', -1),
        confidence = cue.number('confidence');
    if (cue['offset'] is! int ||
        cue['endOffset'] is! int ||
        a < last ||
        b <= a ||
        b > ref.length ||
        cue.number('start', -1) < time ||
        cue.number('end') <= cue.number('start') ||
        confidence < .42 ||
        confidence > 1)
      throw const FormatException('Invalid or uncertain timing.');
    final word = ref.substring(a, b);
    if (wordExpression.firstMatch(word)?[0] != word)
      throw const FormatException('A timing must match a word.');
    last = b;
    time = cue.number('end');
    verified.add({
      ...cue,
      'offset': a + offset,
      'endOffset': b + offset,
      'word': word,
    });
  }
  return verified;
}
