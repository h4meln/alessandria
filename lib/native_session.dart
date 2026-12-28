part of 'main.dart';

class NativeSession extends Session with WidgetsBindingObserver {
  NativeSession({super.channel}) {
    WidgetsBinding.instance.addObserver(this);
  }
  late Store store;
  // A derived view over existing image records. Never rewrite a book to
  // point at an image, or discard the image's own history and notes.
  Map<String, Data> matchedJackets = {};
  late final Speech speech = Speech(this);
  late final LocalRepairs repairs = LocalRepairs(this);
  String? startupError, importJob;
  Completer<void>? importFinished;
  bool get importing => importFinished != null;
  bool cancelImport = false;
  bool alignmentInstalled = false, alignmentBusy = false;
  final confirms = <String, Completer<bool>>{};
  Data? current, sound;
  Data state = {}, soundState = {};
  int generation = 0, serial = 0;
  ReaderDocument? doc;
  Narration? timing;
  ReadingMap? _map;
  (int, int)? repeatRange;
  final readerPanelHeight = ValueNotifier<double>(0);
  final highlight = ValueNotifier<int>(-1);
  final paintRevision = ValueNotifier<int>(0);
  final elapsed = Stopwatch();
  Timer? ticker, savePage;
  bool visible = true, following = true;
  int sample = 0;
  int pinned = -1, pinnedAt = 0;
  final _pointerWindow = Stopwatch();

  // Keep the touched leaf mounted through Flutter's double-tap window.
  // The decoder and highlights within this page continue uninterrupted.
  void retainTouchedPage() {
    if (linked && repairs.busy && repairs.compact) {
      unawaited(platform('readerTouch'));
    }
    if (linked)
      _pointerWindow
        ..reset()
        ..start();
  }

  Data? selection;
  Future<void> Function(String)? editor;

  Future<dynamic> platform(String op, [Data args = const {}]) =>
      channel.invokeMethod(op, args);
  void announce() => notifyListeners();
  void notice(String message) => onPrompt?.call('notice', {'value': message});
  Future<bool> confirmAction(String title, String message, String action) =>
      _requestConfirmation(title, message, action);
  Future<bool> _requestConfirmation(
    String title,
    String message,
    String action, {
    String? preview,
    List<String>? steps,
  }) {
    final key = uniqueId(), reply = Completer<bool>();
    confirms[key] = reply;
    onPrompt?.call('confirm', {
      'title': title,
      'message': message,
      'action': action,
      'key': key,
      if (preview != null) 'preview': preview,
      if (steps != null) 'steps': steps,
    });
    return reply.future;
  }

  Future<Data> stateOf(Data b) async {
    if (sound == b) return soundState;
    if (current == b) return state;
    if (speech.book == b) return speech.data;
    return store.details(b);
  }

  void reportJob(
    String id,
    String title,
    String status,
    num? percent, {
    bool done = false,
  }) {
    jobs.value = [
      {
        'id': id,
        'title': title,
        'status': status,
        'percent': percent,
        'active': !done,
      },
      ...jobs.value.where((j) => j['id'] != id).take(39),
    ];
    if (done) saveHistory();
  }

  void saveHistory() {
    store.index['history'] = jobs.value
        .where((j) => !j.flag('active'))
        .toList();
    store.save();
  }

  @override
  void setPref(String key, dynamic value) {
    if (key == 'bookFont') {
      // A new library font supersedes previous per-title font choices.
      // A reader override made afterwards still belongs to that book.
      prefs['fontRevision'] = prefs.integer('fontRevision') + 1;
      reader.remove('readingFont');
    }
    if (key == 'automaticUpdates' || key == 'prereleases') {
      cancelUpdate();
      _lastUpdateCheck = null;
      if (key == 'prereleases' && !update.value.flag('busy')) {
        update.value = {'version': update.value['version']};
        _announcedUpdate = null;
      }
    }
    prefs[key] = value;
    if (key == 'keepScreenOn') unawaited(syncScreenAwake());
    if (key == 'compactAlignment') {
      repairs.reset();
      if (linked) unawaited(align());
    }
    changed();
    if (key == 'automaticUpdates' && value == true) unawaited(checkUpdate());
  }

  // A window flag belongs to the foreground activity, never the system timeout.
  Future<void> syncScreenAwake() async {
    if (!Platform.isAndroid || disposed) return;
    try {
      await platform('keepScreenOn', {'enabled': prefs.flag('keepScreenOn')});
    } on MissingPluginException {
      return;
    } on PlatformException {
      if (!disposed) notice('Could not keep the screen on.');
    }
  }

  Future<void> refreshPalette() async {
    try {
      final tones = (await platform('systemPalette') as List?)?.cast<int>();
      if (disposed || listEquals(tones, prefs['systemPalette'] as List?))
        return;
      if (tones == null) {
        prefs.remove('systemPalette');
      } else {
        prefs['systemPalette'] = tones.toList();
      }
      if (ready) announce();
    } on PlatformException {
      // Keep the last usable scheme if the OEM cannot supply its tones.
    } on MissingPluginException {
      return;
    }
  }

  bool requestedPermission = false, disposed = false;
  bool _pauseRequested = false;
  int _installResults = 0;
  void cancelUpdate() {
    if (update.value.flag('busy') && !_pauseRequested) {
      _pauseRequested = true;
      update.value = {
        ...update.value,
        'message': 'Pausing update…',
        'pausing': true,
      };
      unawaited(platform('cancelUpdate'));
    }
  }

  bool _confirmingUpdate = false;
  bool _updateDeferred = false;
  String? _announcedUpdate;
  // A new process should always see releases published since the last launch.
  DateTime? _lastUpdateCheck;

  // A confirmation applies only to the work the user actually saw.
  // Never stop a different book or a replacement import after an await.
  bool get _hasUpdateBlockers =>
      reading || sound != null || importing || speech.book != null;

  void _checkWhenIdle() {
    if (_updateDeferred && visible && !disposed && !_hasUpdateBlockers) {
      _updateDeferred = false;
      unawaited(checkUpdate());
    }
  }

  Future<void> checkUpdate({bool manual = false}) async {
    if (disposed || !ready || _confirmingUpdate) return;
    if (!manual) {
      final before = _installResults;
      final pending = await platform('takeUpdateResult');
      if (disposed || before != _installResults) return;
      if (pending is String && pending.isNotEmpty) {
        await receive(MethodCall('updateResult', pending));
        return;
      }
    }
    if (update.value.flag('busy') || _confirmingUpdate || !visible) return;
    _updateDeferred = false;
    final last = _lastUpdateCheck;
    final prior = update.value;
    if (!manual &&
        (prefs['automaticUpdates'] != true ||
            prior.flag('paused') ||
            last != null &&
                DateTime.now().difference(last) < const Duration(hours: 1)))
      return;
    if (!manual && _hasUpdateBlockers) {
      _updateDeferred = true;
      return;
    }

    final page = generation;
    final recording = sound;
    final transcript = speech.book;
    final importingNow = importFinished;
    final needsStop = _hasUpdateBlockers;
    bool workChanged() =>
        generation != page ||
        (sound != null && !identical(sound, recording)) ||
        (speech.book != null && !identical(speech.book, transcript)) ||
        (importing && importFinished != importingNow);
    if (needsStop) {
      if (onPrompt == null) return;
      _confirmingUpdate = true;
      try {
        final ok = await _requestConfirmation(
          'Stop for an update?',
          'We’ll check first. Only if an update is ready, Alessandria will take these steps.',
          'Stop and update',
          steps: [
            if (recording != null) 'Stop playback and save your position.',
            if (transcript != null)
              'Pause transcription and keep its progress.',
            if (importingNow != null)
              'Finish the current import item and keep completed books.',
            if (reading) 'Save and close the open book.',
          ],
        );
        if (!ok || disposed || !visible) return;
        if (workChanged()) {
          update.value = {
            ...prior,
            'message': 'Active tasks changed. Check again.',
          };
          return;
        }
      } finally {
        _confirmingUpdate = false;
      }
    }

    final version = prior.str('version');
    final results = _installResults;
    _pauseRequested = false;
    update.value = {
      'version': version,
      'busy': true,
      'message': 'Checking GitHub…',
    };
    Future<Data> request(bool download) async => Map<String, dynamic>.from(
      await platform('checkUpdate', {
        'manual': download,
        'previews': prefs['prereleases'] != false,
      }),
    );
    bool interrupted() => disposed || results != _installResults;
    try {
      // Check availability and Android permission before interrupting work.
      var response = await request(manual && !needsStop);
      if (interrupted()) return;
      if (needsStop &&
          response['available'] != null &&
          !response.flag('permission') &&
          !response.flag('paused')) {
        if (!_pauseRequested && visible && !workChanged()) {
          update.value = {
            ...update.value,
            'stage': 'saving',
            'message': 'Saving progress…',
          };
          if (importingNow != null && importFinished == importingNow) {
            cancelImport = true;
          }
          if (recording != null) await media('stop');
          if (interrupted()) return;
          if (transcript != null && identical(speech.book, transcript)) {
            await speech.stop();
          }
          if (interrupted()) return;
          if (reading && generation == page) {
            await persist();
            if (interrupted()) return;
            if (generation == page) close();
          }
          await importingNow?.future;
          if (interrupted()) return;
          await store.save();
        }
        if (interrupted()) return;
        if (_pauseRequested || !visible || _hasUpdateBlockers) {
          response = {
            'paused': true,
            'message': 'Update paused. Resume when the reader is idle.',
          };
        } else {
          update.value = {
            ...update.value,
            'stage': 'check',
            'message': 'Checking GitHub…',
          };
          response = await request(true);
        }
      }
      if (interrupted()) return;
      if (response.flag('paused')) {
        update.value = {
          ...update.value,
          ...response,
          'busy': false,
          'pausing': false,
        };
        return;
      }
      update.value = {'version': version, ...response};
      if (_pauseRequested) return;
      _lastUpdateCheck = DateTime.now();
      final available = response.str('available');
      if (!interrupted() &&
          !manual &&
          available.isNotEmpty &&
          visible &&
          !updatesOpen &&
          !_hasUpdateBlockers &&
          prefs.flag('automaticUpdates') &&
          _announcedUpdate != available &&
          update.value['available'] == available &&
          !update.value.flag('busy')) {
        _announcedUpdate = available;
        onPrompt?.call('updateAvailable', {'version': available});
      }
    } catch (e) {
      if (!interrupted()) {
        final paused =
            _pauseRequested ||
            update.value['stage'] == 'download' ||
            update.value['stage'] == 'retry';
        update.value = {
          if (paused) ...update.value,
          'version': version,
          'busy': false,
          'pausing': false,
          'message': _pauseRequested
              ? 'Update paused. Resume when the reader is idle.'
              : update.value['stage'] == 'saving'
              ? 'Could not save progress. Update stopped.'
              : e is PlatformException
              ? (e.message ?? 'Update failed').replaceFirst(
                  RegExp(r'^[\w.$]+Exception: '),
                  '',
                )
              : 'Could not check GitHub',
          'paused': paused,
        };
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    // Android briefly reports inactive while a system overlay is visible.
    // Keep an in-flight check alive until the reader actually leaves view.
    if (lifecycle == AppLifecycleState.inactive) return;
    visible = lifecycle == AppLifecycleState.resumed;
    if (!visible) repeatRange = null;
    if (!visible && repairs.checking) {
      repairs.cancelCheck();
      pinned = -1;
    }
    if (visible && ready) {
      unawaited(syncScreenAwake());
      unawaited(refreshPalette());
      final retry = requestedPermission;
      requestedPermission = false;
      unawaited(checkUpdate(manual: retry));
    }
    if (!visible && ready) {
      store.save();
      if (sound != null) media('save');
    }
    animate();
  }

  @override
  void didHaveMemoryPressure() {
    doc?.layouts.clear();
    repairs.backOff(memory: true);
    PaintingBinding.instance.imageCache.clear();
  }

  @override
  void dispose() {
    disposed = true;
    generation++;
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    savePage?.cancel();
    inkSave?.cancel();
    speech.dispose();
    repairs.reset();
    doc?.dispose();
    highlight.dispose();
    paintRevision.dispose();
    readerPanelHeight.dispose();
    super.dispose();
  }

  List get segments => soundState.items('transcript').isNotEmpty
      ? soundState.items('transcript')
      : soundState.items('continuousTranscript');
  bool get linked =>
      reader['linked'] != null && reader['linked'] == sound?['id'];
  void audioInfo([Data values = const {}]) {
    final b = sound;
    if (b == null) return;
    final rows = segments;
    final t = b.number('time');
    final index = floorIndex(rows.length, (i) => rows[i]['start'] <= t);
    audio.value = {
      ...audio.value,
      'id': b['id'],
      'title': b['title'],
      'time': t,
      'duration': b['duration'],
      'workPaused': b.flag('transcriptionPaused'),
      'busy': speech.book == b,
      'segments': rows.length,
      'index': index,
      ...values,
    };
  }

  @override
  Future<void> receive(MethodCall event) async {
    switch (event.method) {
      case 'updateProgress':
        if (!update.value.flag('busy') || _pauseRequested) return;
        final info = Map<String, dynamic>.from(event.arguments);
        final stage = info.str('stage');
        final version = info.str('available');
        final size = info.integer('size');
        final bytes = info.integer('bytes');
        final ratio = size > 0 ? (bytes / size).clamp(0.0, 1.0) : 0.0;
        final label = switch (stage) {
          'verify' => 'Verifying version $version…',
          'install' => 'Preparing installation…',
          'retry' => 'Reconnecting…',
          _ => 'Downloading $version · ${(ratio * 100).floor()}%',
        };
        update.value = {
          ...update.value,
          ...info,
          'message': label,
          'progress': ratio,
        };
      case 'updateResult':
        _installResults++;
        update.value = {
          'version': update.value['version'],
          'message': event.arguments,
        };
        notice(event.arguments.toString());
      case 'error':
        repairs.cancelCheck();
        endPlayFeedback();
        notice(event.arguments.toString());
        ticker?.cancel();
        ticker = null;
        audioInfo({'paused': true, 'starting': false});
      case 'stopWork':
        cancelImport = true;
      case 'clock':
        final m = Map<String, dynamic>.from(event.arguments);
        final b = sound;
        if (b == null || m['id'] != b['id'] || m.integer('serial') < serial)
          return;
        sample = m.integer('ms');
        b['time'] = sample / 1000;
        final duration = m.number('length') / 1000;
        if (duration > 0 && b['duration'] != duration) {
          b['duration'] = duration;
          if (linked) align();
        }
        elapsed
          ..reset()
          ..start();
        audioInfo({
          'paused': m['paused'],
          'starting': m.flag('starting'),
          'rate': m['rate'],
          'seeking': m['seeking'],
        });
        if (!m.flag('seeking')) {
          repairs.pausedClock();
          syncTime();
        }
        animate();
    }
  }

  void animate() {
    if (!visible ||
        !linked ||
        audio.value.flag('paused') ||
        audio.value.flag('seeking') ||
        timing == null) {
      ticker?.cancel();
      ticker = null;
      return;
    }
    ticker ??= Timer.periodic(
      const Duration(milliseconds: 32),
      (_) => syncTime(),
    );
  }

  void syncTime() {
    final track = timing;
    if (track == null || !linked || !following) return;
    if (repairs.holding) {
      repairs.reconcileHeld(track);
      return;
    }
    // Keep an unspoken copyright page still while the first pause map is
    // decoded. Explicit seeks and measured words always remain available.
    if (readingOpening &&
        audio.value.flag('paused') &&
        sample < 28000 &&
        pinned < 0 &&
        track.evidence.isEmpty)
      return;
    // A provisional tap must not switch to the wrong chapter while a
    // fresh probe is narrowing down the requested word.
    final q = repairs.active;
    if (q != null &&
        (q.buffered ||
            (track.times[q.word] - q.initial).abs() > 900 &&
                (q.attempts > 0 || track.hasPhraseNear(q.initial)))) {
      if (highlight.value != q.word) showWord(track, q.word);
      repairs.follow(q.word);
      return;
    }
    final extra = audio.value.flag('paused')
        ? 0
        : (elapsed.elapsedMilliseconds.clamp(0, 320) *
                  audio.value.number('rate', 1))
              .round();
    final repeat = repeatRange;
    if (repeat != null &&
        visible &&
        !audio.value.flag('paused') &&
        !audio.value.flag('seeking') &&
        !repairs.checking &&
        sample + extra >= repeat.$2) {
      unawaited(media('seek', repeat.$1, false, true));
      return;
    }
    final i = track.following(
      sample + extra,
      selected: pinned,
      selectedAt: pinnedAt,
    );
    if (audio.value.flag('seeking')) return;
    if ((!audio.value.flag('paused') || repairs.canSearch) &&
        !repairs.canFollow(track, i, sample + extra)) {
      // Losing the worker (completed or paused transcript, unavailable
      // model) must never turn linked reading into audio-only playback.
      if (!audio.value.flag('paused') && visible) {
        serial++;
        repairs.hold(rolling: true);
        unawaited(platform('media', {'action': 'pause', 'serial': serial}));
      } else {
        highlight.value = -1;
      }
      return;
    }
    if (i >= 0) repairs.follow(i);
    if (highlight.value == i) return;
    showWord(track, i);
    if (!extendedOpening &&
        openingPauses != null &&
        sample >= 36000 &&
        sample < 115000 &&
        visible &&
        !audio.value.flag('paused') &&
        sound != null &&
        speech.book == sound &&
        !sound!.flag('transcriptionPaused') &&
        (track.evidence.isEmpty ||
            track.times[track.evidence.last] < sample + 20000)) {
      extendedOpening = true;
      unawaited(extendOpening(sound!, generation));
    }
  }

  void showWord(Narration track, int i) {
    if (i >= 0 && doc!.pages.isNotEmpty) {
      final section = track.section(i),
          offset = track.starts[i] - track.bases[section];
      final page = doc!.pageAt(section, offset);
      if (page != reader['page'] &&
          !(reader['layout'] == 'spread' &&
              reader.integer('page') + 1 == page)) {
        if (reader.str('tool', 'read') != 'read') return;
        if (_pointerWindow.isRunning &&
            _pointerWindow.elapsed < kDoubleTapTimeout)
          return;
        jump(page, position: offset, automatic: true);
      }
    }
    highlight.value = i;
  }

  DateTime? _pausedAt;
  String? _pausedRecording;
  Future<void> media(
    String action, [
    num value = 0,
    bool bufferWord = false,
    bool repeating = false,
  ]) async {
    if (sound == null) return;
    final wasPlaying = !audio.value.flag('paused');
    if (action == 'pause' || action == 'toggle' && wasPlaying) {
      _pausedAt = DateTime.now();
      _pausedRecording = sound?['id'];
    } else if (action == 'play' || action == 'toggle') {
      final last = _pausedAt;
      _pausedAt = null;
      final rewind = prefs.integer('audioRewind');
      if (!linked &&
          last != null &&
          rewind > 0 &&
          _pausedRecording == sound?['id'] &&
          DateTime.now().difference(last).inSeconds >= 30) {
        final id = sound?['id'];
        await media('seek', math.max(0, sample - rewind * 1000));
        if (id != sound?['id']) return;
      }
    } else if (action == 'stop' || action == 'seek' || action == 'word') {
      _pausedAt = null;
    }
    if ([
      'seek',
      'back',
      'forward',
      'stop',
      'word',
      'pause',
      'play',
      'toggle',
    ].contains(action)) {
      if (!repeating) repeatRange = null;
      repairs.cancelCheck();
      if (action != 'word') pinned = -1;
    }
    if (['word', 'seek', 'back', 'forward', 'play'].contains(action) ||
        action == 'toggle' && audio.value.flag('paused')) {
      if (!following && action != 'word') highlight.value = -1;
      following = true;
      if (linked) current?.remove('browsingAudioId');
    }
    final index = timing;
    final start = action == 'play' || action == 'toggle' && !wasPlaying;
    final scrub = action == 'seek' && wasPlaying;
    final waitForPassage =
        (start || scrub) &&
        linked &&
        visible &&
        (index == null
            ? start && sample == 0 && doc?.flow == true
            : !repairs.coversPosition(index, scrub ? value.round() : sample));
    if (['word', 'seek'].contains(action)) {
      serial++;
      sample = value.round();
      elapsed.reset();
      sound!['time'] = sample / 1000;
      // Rewind only on an explicit audio seek. Opening a book whose
      // recording has never played must preserve the saved reading page.
      if (action == 'seek' &&
          linked &&
          current != null &&
          (sample == 0 || readingMap?.opening(sample) != null)) {
        _pointerWindow.stop();
        highlight.value = -1;
        doc?.requestedPage = null;
        if (reader.integer('page') != 0 ||
            current!.integer('pageOffset') != 0 ||
            current!.integer('page') != 0) {
          jump(0, position: 0, automatic: true);
        } else {
          announce();
        }
      }
      audioInfo({'seeking': true, if (action == 'word') 'paused': bufferWord});
      animate();
    }
    if (waitForPassage) {
      if (start) serial++;
      repairs.hold(coldPlay: start && sample == 0);
    }
    final activeSound = sound;
    await platform('media', {
      'action': waitForPassage && start ? 'pause' : action,
      'value': value.round(),
      if (bufferWord || waitForPassage && scrub) 'bufferWord': true,
      'serial': serial,
    });
    if (action == 'stop' && activeSound == sound) {
      endPlayFeedback();
      sound = null;
      soundState = {};
      audio.value = {};
      animate();
      _checkWhenIdle();
    }
  }

  void seekWord(int section, int position, {bool hideControls = true}) {
    final track = timing;
    if (track == null || !linked) return;
    final i = track.word(section, position);
    if (i < 0) return;
    _pointerWindow.stop();
    selection = null;
    pinned = i;
    pinnedAt = track.times[i];
    showWord(track, i);
    final wait = repairs.needsCheck(track, i);
    media('word', track.times[i], wait);
    repairs.beginCheck(track, i, buffered: wait);
    if (hideControls && reader.flag('chrome')) {
      reader['chrome'] = false;
      announce();
    }
    speech.prioritize(track.times[i] / 1000);
    repairs.follow(i);
  }

  bool aligning = false, again = false;
  List? openingPauses;
  bool readingOpening = false, extendedOpening = false;

  // If transcription is still behind, read just one more envelope on
  // the I/O worker. Do not retain PCM or hold up a request to seek.
  Future<void> extendOpening(Data book, int token) async {
    try {
      final src = await source(book);
      if (token != generation || !linked || sound != book || !visible) return;
      final raw = await platform('openingPauses', {'src': src, 'start': 80});
      if (raw is! String ||
          token != generation ||
          !linked ||
          sound != book ||
          openingPauses == null)
        return;
      final extra = (jsonDecode(raw) as List).where(
        (p) => p is List && p.length == 2 && p.first >= 84,
      );
      if (extra.isEmpty) return;
      openingPauses = [...openingPauses!, ...extra];
      soundState['openingPauses'] = openingPauses;
      if (sample < 164000) unawaited(align());
      await store.record(book, soundState);
    } catch (_) {
      // Playback and continuous decoding remain independent.
    }
  }

  Future<void> readOpening(Data audioBook, int token) async {
    final saved = soundState['openingPauses'];
    if (saved is List && saved.isNotEmpty) {
      openingPauses = saved;
      extendedOpening =
          saved.last is List &&
          (saved.last as List).isNotEmpty &&
          (saved.last as List).first is num &&
          (saved.last as List).first >= 84;
      return;
    }
    readingOpening = true;
    try {
      final src = await source(audioBook);
      if (token != generation) return;
      final raw = await platform('openingPauses', {'src': src});
      if (token != generation || !linked || raw is! String) return;
      final result = jsonDecode(raw);
      final list = result is List ? result : result['partial'] as List;
      if (list.isEmpty) return;
      openingPauses = list;
      align();
      if (result is! List) return;
      soundState['openingPauses'] = list;
      await store.record(audioBook, soundState);
    } catch (_) {
      // Some providers do not allow an independent extractor. Playback
      // and the continuous recognizer must still operate normally.
    } finally {
      if (token == generation && openingPauses == null) readingOpening = false;
    }
  }

  Future<void> align() async {
    if (aligning) {
      again = true;
      return;
    }
    if (!linked || doc == null || doc!.sections.isEmpty) return;
    aligning = true;
    final token = generation;
    try {
      final opening = openingPauses;
      final completed = repairs.check?.waiting == true ? repairs.check : null;
      final index = await buildNarration(
        doc!.sections.map((s) => s.text).toList(),
        (sound!.number('duration') * 1000).round(),
        segments,
        {
          ...?soundState['ebookLink'] as Data?,
          if (repairs.compact && soundState.items('compactWindows').isNotEmpty)
            'repairWindows': [
              ...?soundState['ebookLink']?['repairWindows'] as List?,
              for (final w in soundState.rows('compactWindows'))
                if (w['bookId'] == current?['id'] && w.flag('recovered')) w,
            ],
          if (opening != null) 'openingPauses': opening,
        },
        soundState.items('recognizedClips'),
      );
      if (token != generation || !linked) return;
      repairs.restore(index);
      final previous = timing;
      timing = index;
      if (repeatRange != null)
        repeatRange = readingMap?.loop(index.at(repeatRange!.$1));
      repairs.reconcile(index, completed, previous: previous);
      if (opening != null) readingOpening = false;
      if (!audio.value.flag('seeking')) {
        // A newly measured phrase takes over from an old estimated seek.
        // Keep the touched word through the seek acknowledgement.
        if (!repairs.checking &&
            pinned >= 0 &&
            sample > pinnedAt + 350 &&
            index.hasPhraseNear(sample))
          pinned = -1;
        syncTime();
        if (highlight.value >= 0) {
          repairs.follow(highlight.value);
        } else if (repairs.compact && index.openingWord >= 0) {
          repairs.follow(index.openingWord);
        }
      }
      paintRevision.value++;
      audioInfo();
      animate();
    } catch (e) {
      if (token == generation) notice('Could not align this recording. $e');
    } finally {
      aligning = false;
      if (again) {
        again = false;
        align();
      }
    }
  }

  Future<void> _chaptersFor(Data a, String src, int token) async {
    try {
      final result = await platform('audioChapters', {'src': src});
      if (token != generation || sound != a || result is! List) return;
      final rows = [for (final item in result) Map<String, dynamic>.from(item)];
      audioInfo({'chapters': rows});
    } on PlatformException {
      // A stream without random access still works as one track.
    }
  }

  Future<void> open(
    Data selected, {
    bool audioOnly = false,
    bool textOnly = false,
  }) async {
    final token = ++generation;
    final a = textOnly
        ? null
        : selected['kind'] == 'audio'
        ? selected
        : recordingsFor(this, selected).firstOrNull;
    // An explicit player launch must not detach the paired ebook or update its page.
    final b = audioOnly ? selected : byId[selected['link']] ?? selected;
    cancelUpdate();
    final linkedBook = a != null && b != a;
    clearDocument();
    reader = {
      'id': b['id'],
      'title': b['title'],
      'kind': b['kind'],
      'ready': false,
      'chrome': true,
    };
    announce();
    try {
      final details = await stateOf(b);
      final narration = a == null
          ? null
          : a == b
          ? details
          : await stateOf(a);
      if (token != generation) return;
      state = details;
      current = b;
      if (a != null) {
        if (sound?['id'] != a['id']) sleepAfter(null);
        playerRecording = linkedBook ? null : a.str('id');
        if (sound?['id'] != a['id']) transcriptRecording = null;
        sound = a;
        soundState = narration!;
        serial = 0;
        sample = (a.number('time') * 1000).round();
        audio.value = {
          'paused': true,
          'rate': a.number('narrationSpeed', 1),
          'label': a.flag('transcriptComplete') || segments.isNotEmpty
              ? 'Ready'
              : 'Waiting',
        };
        audioInfo();
        final src = await source(a);
        if (token != generation) return;
        unawaited(_chaptersFor(a, src, token));
        await platform('prepare', {
          'id': a['id'],
          'src': src,
          'time': sample,
          'title': a['title'],
          'rate': a.number('narrationSpeed', 1),
        });
      }
      if (token != generation) return;
      final loaded = b['kind'] == 'audio'
          ? null
          : await loadDocument(this, b, details);
      if (token != generation) {
        loaded?.dispose();
        return;
      }
      doc = loaded;
      b['opened'] = DateTime.now().millisecondsSinceEpoch;
      b.remove('readingHidden');
      store.index['last'] = b['id'];
      reader = {
        ...b,
        if (b.integer('fontRevision') != prefs.integer('fontRevision'))
          'readingFont': 'default',
        'tool': 'read',
        'width': 4.0,
        'color': '#b64f34',
        'ready': true,
        'chrome': true,
        'page': 0,
        'count': 0,
        if (linkedBook) 'linked': a['id'],
        'rtl': b['kind'] == 'manga' && prefs.flag('rtl'),
        'layout': b.str('readerLayout', 'width'),
        'text': loaded?.flow ?? false,
      };
      if (linkedBook) {
        following =
            !audio.value.flag('paused') ||
            b['browsingAudioId'] != a['id'] &&
                (sample > 0 ||
                    (b.integer('page') == 0 && b.integer('pageOffset') == 0));
        if (b['kind'] == 'epub' &&
            sample < 90000 &&
            !a.flag('transcriptComplete') &&
            loaded != null &&
            openingSection(loaded.sections.map((v) => v.text).toList()) !=
                null) {
          readOpening(a, token);
        }
        align();
      }
      await changed();
      if (token != generation) return;
      if (a != null &&
          prefs['autoSpeech'] != false &&
          !a.flag('transcriptionPaused') &&
          !a.flag('transcriptComplete') &&
          (a['pendingTranscription'] == 'device' ||
              linkedBook && soundState.items('transcript').isEmpty)) {
        await speech.start(a);
      }
    } catch (e) {
      if (token == generation) {
        close();
        notice('Could not open this book. $e');
      }
    }
  }

  void clearDocument() {
    _redoStrokes.clear();
    repairs.reset();
    _pointerWindow.stop();
    openingPauses = null;
    extendedOpening = false;
    readingOpening = false;
    pinned = -1;
    ticker?.cancel();
    ticker = null;
    savePage?.cancel();
    doc?.dispose();
    doc = null;
    timing = null;
    _map = null;
    repeatRange = null;
    current = null;
    state = {};
    selection = null;
    highlight.value = -1;
  }

  void close() {
    _pendingTool = null;
    generation++;
    clearDocument();
    reader = {};
    changed();
    _checkWhenIdle();
  }

  String? markOn(int page) {
    return (state['marks'] as Data).keys
        .where((k) => markPage(k) == page)
        .firstOrNull;
  }

  int markPage(String key) {
    final parts = key.split(':');
    final n = int.tryParse(parts.first) ?? 0;
    return doc?.pageAt(
          n,
          parts.length == 1 ? 0 : int.tryParse(parts.last) ?? 0,
        ) ??
        n;
  }

  // A stored section can span many leaves. Undo only a mark visible on
  // the current page or spread and restore it at the same paint depth.
  final _redoStrokes = <({int section, int index, Data stroke})>[];
  ({int section, int index, Data stroke})? get lastVisibleStroke {
    final d = doc;
    if (d == null || d.pages.isEmpty) return null;
    final page = reader.integer('page').clamp(0, d.pages.length - 1);
    final last = math.min(
      d.pages.length - 1,
      page + (reader['layout'] == 'spread' ? 1 : 0),
    );
    ({int section, int index, Data stroke})? best;
    final visited = <int>{};
    for (int i = page; i <= last; i++) {
      final section = d.pages[i].section;
      if (!visited.add(section)) continue;
      final rows = state['ink']?['$section'] as List?;
      if (rows == null) continue;
      for (int j = rows.length - 1; j >= 0; j--) {
        final row = rows[j] as Data;
        final anchor = row.items('ranges').firstOrNull;
        final offset = anchor is List && anchor.isNotEmpty
            ? anchor.first as int
            : row.integer('anchor');
        final leaf = d.pageAt(section, offset);
        if (leaf < page || leaf > last) continue;
        if (best == null ||
            row.integer('drawnAt') >= best.stroke.integer('drawnAt')) {
          best = (section: section, index: j, stroke: row);
        }
        break;
      }
    }
    return best;
  }

  bool get canRedoInk => _redoStrokes.isNotEmpty;
  void completeStroke() {
    _redoStrokes.clear();
    announce();
    unawaited(persist());
  }

  Future<void> _editStroke(bool redo) async {
    if (redo) {
      if (_redoStrokes.isEmpty) return;
      final entry = _redoStrokes.removeLast();
      final rows = state['ink']['${entry.section}'] as List;
      rows.insert(math.min(rows.length, entry.index), entry.stroke);
    } else {
      final entry = lastVisibleStroke;
      if (entry == null) return;
      (state['ink']['${entry.section}'] as List).removeAt(entry.index);
      _redoStrokes.add(entry);
    }
    paintRevision.value++;
    announce();
    await persist();
  }

  Timer? inkSave;
  void pageTap(double fraction) {
    if (reader.integer('count') > 1 && (fraction < .2 || fraction > .8)) {
      turnPage(fraction > .8);
    } else {
      send('chrome', value: !reader.flag('chrome'));
    }
  }

  void swipe(double distance, double speed) {
    if (distance.abs() >= 26 || speed.abs() > 150)
      turnPage((distance.abs() >= 26 ? distance : speed) < 0);
  }

  void turnPage(bool right) {
    if (reader['tool'] != 'read') return;
    final step = reader['layout'] == 'spread' ? 2 : 1;
    final forward = right != reader.flag('rtl');
    final d = doc;
    var from = reader.integer('page');
    if (step == 2 && !forward && from > 0 && d != null && d.measuring) {
      // The previous placeholder may contain several full spreads.
      from = d.resolve(from - 1, null, previous: true) + 1;
    }
    final target = from + (forward ? step : -step);
    if (target >= (d?.pages.length ?? reader.integer('count')) ||
        target < 0 && from == 0)
      return;
    jump(target, backwards: !forward);
  }

  void jump(
    int page, {
    int? position,
    bool? backwards,
    bool automatic = false,
    bool silent = false,
  }) {
    final d = doc;
    if (d == null || d.pages.isEmpty) return;
    final i = d.resolve(
      page.clamp(0, d.pages.length - 1),
      position,
      previous: backwards ?? page < reader.integer('page'),
    );
    if (i != reader.integer('page')) _redoStrokes.clear();
    if (reader['layout'] == 'spread' && i + 1 < d.pages.length) {
      // Resolve both leaves before drawing or turning by two pages.
      d.resolve(i + 1, null);
    }
    if (!automatic) {
      // Only a manual turn detaches the page from the audio clock. Ignore
      // outstanding playback callbacks until the new pause is acknowledged.
      repeatRange = null;
      if (linked &&
          (!audio.value.flag('paused') || audio.value.flag('starting'))) {
        serial++;
        audioInfo({'paused': true, 'starting': false});
        animate();
        unawaited(platform('media', {'action': 'pause', 'serial': serial}));
      }
      d.requestedPage = null;
      repairs.cancelCheck();
      pinned = -1;
      following = false;
      if (linked) current!['browsingAudioId'] = sound!['id'];
      highlight.value = -1;
      selection = null;
    }
    final p = d.pages[i];
    if (d.measuring &&
        (current!['page'] != p.section ||
            current!['pageOffset'] != (position ?? p.start))) {
      current!.remove('displayPosition');
      reader.remove('displayPosition');
    }
    current!.addAll({
      'page': p.section,
      'pageOffset': position ?? p.start,
      if (!d.measuring)
        'displayPosition': {'count': d.pages.length, 'index': i},
    });
    reader = {
      ...reader,
      'page': i,
      'count': d.pages.length,
      'marked': markOn(i) != null,
    };
    if (!silent) announce();
    savePage?.cancel();
    if (!d.measuring)
      savePage = Timer(const Duration(milliseconds: 380), store.save);
    if (linked && automatic) speech.buffer();
  }

  Future<void> persist() async {
    if (current != null) await store.record(current!, state);
  }

  @override
  Future<void> send(String op, {String? id, dynamic value}) async {
    await ask(op, id: id, value: value);
  }

  @override
  Future<dynamic> ask(String op, {String? id, dynamic value}) async {
    try {
      return await dispatch(op, id, value);
    } catch (e) {
      notice(e.toString());
      return false;
    }
  }

  Future<dynamic> dispatch(String op, String? id, dynamic value) async {
    final a = sound, b = current;
    switch (op) {
      case 'listeningStats':
        return platform('listeningStats');
      case 'confirm':
        confirms.remove(id)?.complete(value == true);
      case 'external':
      case 'share':
        await platform(op, {'src': value});
      case 'checkUpdate':
        await checkUpdate(manual: true);
      case 'pauseUpdate':
        cancelUpdate();
      case 'updatePermission':
        requestedPermission = true;
        await platform(op);
      case 'resumeAudio':
        final target = byId[id];
        if (target == null || target['kind'] != 'audio') return;
        final request = generation + 1;
        await open(target, audioOnly: true);
        if (request == generation &&
            sound == target &&
            reader.flag('ready') &&
            audio.value.flag('paused')) {
          await media('play');
        }
      case 'readText':
        final book = byId[id];
        if (book != null && book['kind'] != 'audio')
          await open(book, textOnly: true);
      case 'player':
        final recording = byId[id];
        if (recording != null && recording['kind'] == 'audio')
          await open(recording, audioOnly: true);
      case 'open':
        await open(byId[id]!);
      case 'close':
        close();
      case 'media':
        await media(value);
      case 'seek':
        await media('seek', value * 1000);
      case 'speed':
        a!['narrationSpeed'] = value;
        await media('speed', value * 1000);
        await store.save();
      case 'pauseWork':
        if (a == null) return;
        if (speech.book == a && !a.flag('transcriptionPaused')) {
          await speech.stop();
        } else {
          await speech.start(a);
        }
      case 'transcribe':
        if (a == null || speech.book == a) return;
        if (segments.isNotEmpty &&
            !await confirmAction(
              'Replace transcript?',
              'The current timings will stay in use until recognition finishes.',
              'Transcribe',
            ))
          return;
        await speech.start(a);
      case 'alignment':
        if (a != null) await speech.importAlignment(a);
      case 'segments':
        final start = value as int;
        return [
          for (int i = start; i < math.min(segments.length, start + 32); i++)
            if (soundState['edits']?['segment-$i'] != null)
              {
                ...segments[i] as Data,
                'text': soundState['edits']['segment-$i'],
                'words': [],
              }
            else
              segments[i],
        ];
      case 'editSegment':
        final key = 'segment-$value';
        editor = (text) async {
          soundState['edits'][key] = text;
          await store.record(a!, soundState);
          audioInfo({'revision': audio.value.integer('revision') + 1});
        };
        onPrompt?.call('edit', {
          'segment': true,
          'value': soundState['edits'][key] ?? segments[value]['text'],
        });
      case 'editPage':
        final d = doc!, section = d.pages[reader.integer('page')].section;
        final before = d.sections[section].text;
        editor = (text) async {
          if (doc != d || text == before) return;
          int begin = 0, suffix = 0;
          final limit = math.min(before.length, text.length);
          while (begin < limit && before[begin] == text[begin]) {
            begin++;
          }
          while (suffix < limit - begin &&
              before[before.length - 1 - suffix] ==
                  text[text.length - 1 - suffix]) {
            suffix++;
          }
          int shift(int n) => n <= begin
              ? n
              : n < before.length - suffix
              ? math.min(n, text.length - suffix)
              : n + text.length - before.length;
          state['edits']['$section'] = text;
          b!['pageOffset'] = shift(b.integer('pageOffset'));
          final marks = state['marks'] as Data;
          for (final k in marks.keys.toList()) {
            if (k.startsWith('$section:')) {
              final n = shift(int.parse(k.split(':').last));
              marks.remove(k);
              marks['$section:$n'] = true;
            }
          }
          for (final stroke in state['ink']['$section'] ?? []) {
            if (stroke['anchor'] is int)
              stroke['anchor'] = shift(stroke['anchor']);
            for (final k in ['ranges', 'erasedRanges']) {
              if (stroke[k] != null)
                stroke[k] = [
                  for (final pair in stroke[k])
                    [shift(pair[0]), shift(pair[1])],
                ];
            }
          }
          d.sections[section] = Section(text);
          d.revision++;
          selection = null;
          announce();
          align();
          await persist();
        };
        onPrompt?.call('edit', {'value': before});
      case 'edit':
        final commit = editor;
        editor = null;
        if (value != null) await commit?.call(value);
      case 'stopJob':
        if (id == importJob) {
          cancelImport = true;
        } else if (id == speech.book?['id']) {
          await speech.stop();
        }
      case 'dismiss':
      case 'clearJobs':
        jobs.value = jobs.value
            .where((j) => j.flag('active') || op == 'dismiss' && j['id'] != id)
            .toList();
        saveHistory();
      case 'page':
        jump(value);
      case 'turnPage':
        turnPage(value == true);
      case 'chrome':
        reader['chrome'] = value;
        announce();
      case 'layout':
        reader['layout'] = b!['readerLayout'] = value;
        announce();
        await store.save();
      case 'tool':
        reader['tool'] = value;
        if (value != 'read') {
          reader['width'] = prefs.number(
            'width_$value',
            _inkDefaultWidth(value),
          );
          reader['color'] = prefs.str('color_$value', _inkDefaultColor(value));
          prefs['lastInkTool'] = value;
        } else {
          reader['chrome'] = true;
        }
        announce();
      case 'ink':
        final changes = Map<String, dynamic>.from(value);
        reader.addAll(changes);
        for (final key in ['width', 'color']) {
          if (changes.containsKey(key))
            prefs[key + '_' + reader.str('tool')] = changes[key];
        }
        announce();
        inkSave?.cancel();
        inkSave = Timer(const Duration(milliseconds: 200), store.save);
      case 'undo':
      case 'redo':
        await _editStroke(op == 'redo');
      case 'marks':
        return (state['marks'] as Data).keys.map(markPage).toList()..sort();
      case 'bookmark':
        final audioOnly = b!['kind'] == 'audio';
        final n = audioOnly ? b.number('time').floor() : reader.integer('page');
        final key = markOn(n), p = audioOnly ? null : doc!.pages[n];
        if (key == null) {
          final mark = p == null
              ? '$n'
              : p.start == 0
              ? p.section.toString()
              : '${p.section}:${p.start}';
          state['marks'][mark] = true;
        } else {
          state['marks'].remove(key);
        }
        reader['marked'] = key == null;
        announce();
        await persist();
      case 'search':
      case 'highlights':
        return matches(op == 'highlights', value?.toString().trim() ?? '');
      case 'match':
        jump(
          doc!.pageAt(value['page'], value['start']),
          position: value['start'],
        );
        selection = value;
        paintRevision.value++;
        reader['chrome'] = false;
        announce();
      case 'previewMargin':
        if (b != null && (id == 'readingMarginX' || id == 'readingMarginY')) {
          reader[id!] = value;
          announce();
        }
      case 'resetAppearance':
        if (b == null) return;
        for (final key in [
          'readingFont',
          'readingSize',
          'readingLeading',
          'readingMarginX',
          'readingMarginY',
        ]) {
          b.remove(key);
          reader.remove(key);
        }
        announce();
        await store.save();
      case 'appearance':
        final key = switch (id) {
          'line-spacing' => 'readingLeading',
          'reading-margin-x' => 'readingMarginX',
          'reading-margin-y' => 'readingMarginY',
          _ =>
            value.toString().startsWith('text-')
                ? 'readingSize'
                : 'readingFont',
        };
        if (key == 'readingFont')
          b!['fontRevision'] = prefs.integer('fontRevision');
        reader[key] = b![key] = key == 'readingSize'
            ? (b.integer(key, 100) + (value == 'text-larger' ? 10 : -10)).clamp(
                80,
                180,
              )
            : value;
        announce();
        await store.save();
      default:
        await editCatalog(op, id, value);
    }
    return true;
  }

  int searchNumber = 0;
  Future<List<Data>> matches(bool ink, String query) async {
    final request = ++searchNumber;
    final d = doc!, hits = <Data>[];
    if (!ink && query.isEmpty) return hits;
    final pattern = RegExp(RegExp.escape(query), caseSensitive: false);
    String chapter = '';
    for (int i = 0; i < d.sections.length && (ink || hits.length < 300); i++) {
      if (d.pdfFile != null &&
          d.sections[i].text.isEmpty &&
          (!ink || state['ink']?['$i'] != null)) {
        final content = await d.pdfFile!.pages[i].loadText();
        if (d.closed || request != searchNumber) return [];
        d.sections[i] = Section(content?.fullText ?? '');
      }
      final text = d.sections[i].text;
      final previousChapter = chapter;
      final headings = d.sections[i].openings.where(
        (h) => h.start >= 0 && h.start < h.end && h.end <= text.length,
      );
      String heading(ChapterOpening h) =>
          text.substring(h.start, h.end).replaceAll(RegExp(r'\s+'), ' ').trim();
      if (headings.isNotEmpty) chapter = heading(headings.last);
      void add(int start, int end, [String? color]) {
        if (start < 0 ||
            end > text.length ||
            end <= start ||
            !ink && hits.length >= 300)
          return;
        final match = text.substring(start, end);
        if (ink && query.isNotEmpty && !pattern.hasMatch(match)) return;
        // Context is for display only. Keep the exact match and original
        // section offsets for navigation, editing and highlighting.
        int left = math.max(0, start - 28),
            right = math.min(text.length, end + 32);
        if (left > 0) {
          final boundary = text.substring(left, start).indexOf(RegExp(r'\s'));
          if (boundary >= 0) left += boundary + 1;
          if (left < start && text.codeUnitAt(left) & 0xfc00 == 0xdc00) left++;
        }
        if (right < text.length) {
          final boundary = text
              .substring(end, right)
              .lastIndexOf(RegExp(r'\s'));
          if (boundary >= 0) right = end + boundary;
          if (right > end && text.codeUnitAt(right - 1) & 0xfc00 == 0xd800)
            right--;
        }
        final opening = headings.where((h) => h.start <= start).lastOrNull;
        final label = opening == null ? previousChapter : heading(opening);
        hits.add({
          if (label.isNotEmpty) 'chapter': label,
          'page': i,
          'displayPage': d.pageAt(i, start),
          if (ink) 'color': markerHex(color),
          'start': start,
          'end': end,
          'before': (left > 0 ? '…' : '') + text.substring(left, start),
          'match': match,
          'after':
              text.substring(end, right) + (right < text.length ? '…' : ''),
        });
      }

      if (ink) {
        for (final stroke in state['ink']?['$i'] ?? []) {
          for (final range in stroke['ranges'] ?? []) {
            add(range[0], range[1], stroke['color'] as String?);
          }
        }
      } else {
        for (final m in pattern.allMatches(text)) {
          add(m.start, m.end);
          if (hits.length >= 300) break;
        }
      }
    }
    if (ink) {
      hits.sort((a, b) {
        final page = a.integer('page').compareTo(b.integer('page'));
        return page != 0
            ? page
            : a.integer('start').compareTo(b.integer('start'));
      });
    }
    return hits;
  }
}

Future<Narration> buildNarration(
  List<String> sections,
  int duration,
  List segments,
  Data link,
  List clips,
) => Isolate.run(
  () => Narration.build(sections, duration, segments, link, clips),
);
