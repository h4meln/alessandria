part of 'main.dart';

// The second shape in Material's contained loading sequence.
final _scallop = MaterialShapeBorder(shape: MaterialShapes.cookie9Sided);

Widget _playButton(
  Session s,
  String id,
  bool paused, {
  ButtonSizeVariant size = ButtonSizeVariant.medium,
  bool resume = false,
  bool tonal = false,
}) => ValueListenableBuilder(
  valueListenable: s.playFeedback,
  builder: (context, feedback, _) {
    final starting =
        s.audio.value['id'] == id && s.audio.value.flag('starting');
    final playing = !paused || starting;
    final motion = !MediaQuery.disableAnimationsOf(context);
    final showLoader = motion && (starting || feedback == id);
    final button = tonal ? IconButton.filledTonal : IconButton.filled;
    return Stack(
      alignment: Alignment.center,
      children: [
        button(
          tooltip: playing ? 'Pause' : 'Play',
          style: IconButton.styleFrom(sizeVariant: size, shape: _scallop),
          icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
          onPressed: () {
            if (playing) {
              s.endPlayFeedback();
            } else if (motion) {
              s.beginPlayFeedback(id);
            }
            if (resume) {
              s.send('resumeAudio', id: id);
            } else {
              s.send('media', value: 'toggle');
            }
          },
        ),
        // Leave the actual button mounted, tappable and labelled during the morph.
        if (showLoader)
          const Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(child: LoadingIndicator.contained()),
            ),
          ),
      ],
    );
  },
);

class MiniPlayer extends StatelessWidget {
  const MiniPlayer(this.s, {super.key});
  final Session s;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: s.audio,
    builder: (c, a, _) {
      if (a.isEmpty) return const SizedBox.shrink();
      final book = s.byId[a['id']],
          length = a.number('duration'),
          position = a.number('time');
      final scheme = colors(c);
      return BottomAppBar(
        padding: EdgeInsets.zero,
        color: scheme.surfaceContainerHigh,
        elevation: 0,
        child: InkWell(
          onTap: () => s.send('open', id: a.str('id')),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                if (book != null) ...[
                  SizedBox(
                    width: 42,
                    height: 58,
                    child: Cover(s, book, radius: 10),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.str('title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(c).textTheme.titleSmallEmphasized,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          clock(position),
                          if (length > 0) clock(length),
                        ].join(' / '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(c).textTheme.labelSmall
                            ?.copyWith(color: scheme.primary),
                      ),
                      const SizedBox(height: 7),
                      if (length > 0)
                        Semantics(
                          label: 'Playback position ' + clock(position),
                          child: _PlaybackWave(
                            s,
                            (position / length).clamp(0, 1),
                            a.flag('paused'),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _playButton(s, a.str('id'), a.flag('paused')),
                action(
                  'Stop playback',
                  Icons.close,
                  () => s.send('media', value: 'stop'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

// Accept a playback clock or seconds. Preserve millisecond precision for
// returning to an exact cue in a long recording.
double? parseSeekTime(String value, double duration) {
  final fields = value.trim().replaceAll(',', '.').split(':');
  if (fields.length > 3 ||
      !RegExp(r'^\d+(?:\.\d{1,3})?$').hasMatch(fields.last))
    return null;
  final seconds = double.tryParse(fields.last);
  if (seconds == null ||
      !seconds.isFinite ||
      fields.length > 1 && seconds >= 60)
    return null;
  double total = 0;
  for (int i = 0; i < fields.length - 1; i++) {
    if (!RegExp(r'^\d+$').hasMatch(fields[i])) return null;
    final n = int.tryParse(fields[i]);
    if (n == null || i > 0 && n >= 60) return null;
    total = total * 60 + n;
  }
  total = total * 60 + seconds;
  return total <= duration ? total : null;
}

class Transport extends StatefulWidget {
  const Transport(this.s, this.audio, {super.key, this.linked = false});
  final Session s;
  final Data audio;
  final bool linked;
  @override
  State<Transport> createState() => _TransportState();
}

class _TransportState extends State<Transport> {
  double? preview;
  Session get s => widget.s;
  @override
  Widget build(BuildContext c) {
    final a = widget.audio;
    final length = a.number('duration');
    final pos = (preview ?? a.number('time')).clamp(0.0, math.max(1.0, length));
    final paused = a.flag('paused');
    final speed = a.number('rate', 1);
    final linked = widget.linked;
    final status = a.flag('workPaused')
        ? 'Transcription paused'
        : a.str('status', 'Transcription');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (linked || a.flag('busy'))
          Row(
            children: [
              const SizedBox(width: 12),
              Icon(Icons.graphic_eq, size: 18, color: colors(c).primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  status.contains('·') || a.str('label').isEmpty
                      ? status
                      : status + ' · ' + a.str('label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (linked && (a.flag('busy') || a.flag('workPaused')))
                action(
                  a.flag('workPaused')
                      ? 'Resume transcription'
                      : 'Pause transcription',
                  a.flag('workPaused')
                      ? Icons.play_circle_outline
                      : Icons.pause_circle_outline,
                  () => s.send('pauseWork'),
                ),
            ],
          ),
        Stack(
          alignment: Alignment.center,
          children: [
            if (_hasWave(s))
              Positioned(
                left: 20,
                right: 20,
                child: IgnorePointer(
                  child: _PlaybackWave(
                    s,
                    (pos / math.max(1.0, length)).clamp(0.0, 1.0),
                    paused || preview != null,
                  ),
                ),
              ),
            SliderTheme(
              data: _hasWave(s)
                  ? SliderTheme.of(c).copyWith(
                      // Keep the Material 3 handle, semantics and tap target.
                      // The Google wavy progress indicator supplies the track.
                      trackHeight: 8,
                      thumbShape: const HandleThumbShape(),
                      thumbSize: const WidgetStatePropertyAll(Size(4, 44)),
                      activeTrackColor: Colors.transparent,
                      inactiveTrackColor: Colors.transparent,
                      secondaryActiveTrackColor: Colors.transparent,
                      thumbColor: colors(c).primary,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                    )
                  : SliderTheme.of(c),
              child: Slider(
                value: pos.toDouble(),
                max: math.max(1.0, length),
                label: clock(pos),
                semanticFormatterCallback: clock,
                onChanged: length <= 0
                    ? null
                    : (v) => setState(() => preview = v),
                onChangeEnd: (v) {
                  s.send('seek', value: v);
                  setState(() => preview = null);
                },
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(clock(pos), style: Theme.of(c).textTheme.labelMedium),
              Text(clock(length), style: Theme.of(c).textTheme.labelMedium),
            ],
          ),
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 304;
            final size = compact
                ? ButtonSizeVariant.medium
                : ButtonSizeVariant.large;
            // Leave the two skip icons outside the central button's hit area.
            final inset = compact ? 28.0 : 48.0;
            final width = compact ? 160.0 : 208.0;
            ButtonStyle skipStyle(bool back) => IconButton.styleFrom(
              iconButtonWidth: IconButtonWidthVariant.wide,
              padding: EdgeInsetsDirectional.only(
                start: back ? 0 : inset,
                end: back ? inset : 0,
              ),
              sizeVariant: compact
                  ? ButtonSizeVariant.small
                  : ButtonSizeVariant.medium,
            );
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Flexible(
                  child: MenuAnchor(
                    menuChildren: [
                      for (final rate in const <double>[
                        .75,
                        1,
                        1.15,
                        1.25,
                        1.5,
                        1.75,
                        2,
                      ])
                        Semantics(
                          selected: rate == speed,
                          child: MenuItemButton(
                            style: MenuItemButton.styleFrom(
                              backgroundColor: rate == speed
                                  ? colors(c).secondaryContainer
                                  : null,
                              foregroundColor: rate == speed
                                  ? colors(c).onSecondaryContainer
                                  : null,
                            ),
                            onPressed: () => s.send('speed', value: rate),
                            child: Text('$rate×'),
                          ),
                        ),
                    ],
                    builder: (_, controller, _) => Tooltip(
                      message: 'Playback speed',
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                        onPressed: () => controller.isOpen
                            ? controller.close()
                            : controller.open(),
                        child: FittedBox(child: Text('$speed×')),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: width,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Row(
                        children: [
                          for (final back in [true, false])
                            Expanded(
                              child: IconButton.filledTonal(
                                tooltip: back
                                    ? 'Back 15 seconds'
                                    : 'Forward 15 seconds',
                                style: skipStyle(back),
                                icon: Icon(
                                  back
                                      ? Icons.fast_rewind_rounded
                                      : Icons.fast_forward_rounded,
                                ),
                                onPressed: () => s.send(
                                  'media',
                                  value: back ? 'back' : 'forward',
                                ),
                              ),
                            ),
                        ],
                      ),
                      _playButton(s, a.str('id'), paused, size: size),
                    ],
                  ),
                ),
                action(
                  'Fine seek',
                  Icons.more_time,
                  () => sheet(
                    c,
                    'Fine seek',
                    (ctx) => [
                      ValueListenableBuilder(
                        valueListenable: s.audio,
                        builder: (c, now, _) => Text(
                          clock(now.number('time')),
                          style: displayType(c, 34),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      TextFormField(
                        keyboardType: TextInputType.datetime,
                        textInputAction: TextInputAction.go,
                        decoration: InputDecoration(
                          labelText: tr(ctx, 'Fine seek'),
                          hintText: 'hh:mm:ss.sss',
                          prefixIcon: const Icon(Icons.schedule),
                        ),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        validator: (v) =>
                            v == null ||
                                v.isEmpty ||
                                parseSeekTime(v, length) != null
                            ? null
                            : '00:00 – ${clock(length)}',
                        onFieldSubmitted: (v) {
                          final t = parseSeekTime(v, length);
                          if (t == null) return;
                          Navigator.pop(ctx);
                          s.send('seek', value: t);
                        },
                      ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          for (final delta in [-5, -1, -.25, .25, 1, 5])
                            TextButton(
                              onPressed: () => s.send(
                                'seek',
                                value: (s.audio.value.number('time') + delta)
                                    .clamp(0, length),
                              ),
                              child: Text((delta > 0 ? '+' : '') + '$delta s'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class AudioScreen extends StatelessWidget {
  const AudioScreen(this.s, {super.key});
  final Session s;
  @override
  Widget build(BuildContext c) {
    final b = s.byId[s.reader['id']] ?? s.reader;
    return Scaffold(
      appBar: AppBar(
        leading: action('Library', Icons.arrow_back, () => s.send('close')),
        title: Text(b.str('title'), style: displayType(c, 24)),
        actions: [
          action(
            'Bookmark audio',
            Icons.bookmark_add_outlined,
            () => s.send('bookmark'),
          ),
          action(
            'Audiobook tools',
            Icons.more_vert,
            () => sheet(
              c,
              'Audiobook',
              (ctx) => [
                group(ctx, [
                  tile(Icons.bookmark_border, 'Bookmarks', () => pages(ctx, s)),
                  tile(Icons.link, 'Link ebook', () async {
                    Navigator.pop(ctx);
                    await linkBook(c, s, b);
                  }),
                  tile(
                    Icons.file_open_outlined,
                    'Import timing JSON',
                    s.audio.value.flag('busy')
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            s.send('alignment');
                          },
                  ),
                  tile(
                    Icons.graphic_eq,
                    'Transcribe on device',
                    s.audio.value.flag('busy')
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            s.send('transcribe');
                          },
                  ),
                  tile(Icons.history, 'Activity', () => activity(ctx, s)),
                ]),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: s.audio,
          builder: (ctx, a, _) {
            if (a['id'] != b['id'])
              return const Center(child: LoadingIndicator());
            return Column(
              children: [
                Expanded(
                  child: a.integer('segments') > 0
                      ? Transcript(s, a, key: ValueKey(a['id']))
                      : a.str('preview').isNotEmpty
                      ? SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            a.str('preview'),
                            style: displayType(c, 26),
                          ),
                        )
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: AspectRatio(
                              aspectRatio: .72,
                              child: Cover(s, b),
                            ),
                          ),
                        ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(c).height * .62,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Transport(s, a),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class Transcript extends StatefulWidget {
  const Transcript(this.s, this.a, {super.key});
  final Session s;
  final Data a;
  @override
  State<Transcript> createState() => _TranscriptState();
}

class _TranscriptState extends State<Transcript> {
  int get index => widget.a.integer('index', -1);
  late int chunk = math.max(0, index) ~/ 32;
  late Future<List> data = load();
  bool follow = true;
  final scroll = ScrollController();
  final keys = List.generate(32, (_) => GlobalKey());
  Future<List> load() => widget.s.list('segments', chunk * 32);
  @override
  void didUpdateWidget(Transcript old) {
    super.didUpdateWidget(old);
    if (old.a['revision'] != widget.a['revision']) data = load();
    if (follow && index >= 0 && old.a['index'] != index) {
      if (index ~/ 32 != chunk) {
        chunk = index ~/ 32;
        data = load();
      }
      reveal();
    }
  }

  void reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || index < 0 || !follow) return;
      final c = keys[index % 32].currentContext;
      if (c != null)
        Scrollable.ensureVisible(
          c,
          alignment: .34,
          duration: const Duration(milliseconds: 180),
        );
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void move(int next, bool auto) {
    setState(() {
      chunk = next;
      follow = auto;
      data = load();
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext c) => Column(
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          action(
            'Earlier lines',
            Icons.chevron_left,
            chunk == 0 ? null : () => move(chunk - 1, false),
          ),
          _choice(
            label: const Text('Follow narration'),
            selected: follow,
            onSelected: (v) => move(v ? math.max(0, index) ~/ 32 : chunk, v),
          ),
          action(
            'Later lines',
            Icons.chevron_right,
            (chunk + 1) * 32 >= widget.a.integer('segments')
                ? null
                : () => move(chunk + 1, false),
          ),
        ],
      ),
      Expanded(
        child: FutureBuilder<List>(
          future: data,
          builder: (c, snapshot) {
            if (!snapshot.hasData)
              return const Center(child: LoadingIndicator());
            final rows = snapshot.data!.cast<Data>();
            if (follow && index >= 0 && keys[index % 32].currentContext == null)
              reveal();
            return NotificationListener<ScrollStartNotification>(
              onNotification: (n) {
                if (n.dragDetails != null && follow)
                  setState(() => follow = false);
                return false;
              },
              child: SingleChildScrollView(
                controller: scroll,
                child: Column(
                  children: [
                    for (int i = 0; i < rows.length; i++)
                      segment(c, i, rows[i]),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
  Widget segment(BuildContext c, int i, Data row) {
    final current = chunk * 32 + i == index;
    final words = row.rows('words');
    final time = widget.a.number('time');
    return ListTile(
      key: keys[i],
      selected: current,
      selectedTileColor: colors(c).surfaceContainer,
      onTap: () => widget.s.send('seek', value: row['start']),
      onLongPress: () => widget.s.send('editSegment', value: chunk * 32 + i),
      subtitle: Text(clock(row.number('start'))),
      title: words.isEmpty
          ? Text(row.str('text'))
          : Wrap(
              spacing: 4,
              children: [
                for (final word in words)
                  InkWell(
                    onTap: () => widget.s.send('seek', value: word['start']),
                    child: Text(
                      word.str('text'),
                      style: TextStyle(
                        backgroundColor:
                            current &&
                                time >= word.number('start') &&
                                time < word.number('end')
                            ? colors(c).primaryContainer
                            : null,
                        decoration: word.flag('estimated')
                            ? TextDecoration.underline
                            : null,
                        decorationStyle: TextDecorationStyle.dotted,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

bool _hasWave(Session s) => s is NativeSession && Platform.isAndroid;

class _PlaybackWave extends StatefulWidget {
  const _PlaybackWave(this.session, this.value, this.paused);
  final Session session;
  final double value;
  final bool paused;
  @override
  State<_PlaybackWave> createState() => _PlaybackWaveState();
}

class _PlaybackWaveState extends State<_PlaybackWave> {
  BasicMessageChannel<Object?>? channel;
  List<Object> sent = const [];

  List<Object> get values => [
    (widget.value * 10000).round(),
    colors(context).primary.toARGB32(),
    colors(context).surfaceContainerHighest.toARGB32(),
    !widget.paused &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled,
  ];

  void refresh() {
    final current = values;
    if (channel != null && !listEquals(sent, current)) {
      sent = current;
      channel!.send(current);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasWave(widget.session))
      return LinearProgressIndicator(value: widget.value);
    refresh();
    return ExcludeSemantics(
      child: SizedBox(
        height: 20,
        width: double.infinity,
        child: AndroidView(
          viewType: 'alessandria/wave',
          creationParamsCodec: const StandardMessageCodec(),
          creationParams: values,
          onPlatformViewCreated: (id) {
            if (!mounted) return;
            channel = BasicMessageChannel<Object?>(
              'alessandria/wave/$id',
              const StandardMessageCodec(),
            );
            refresh();
          },
        ),
      ),
    );
  }
}
