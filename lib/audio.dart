part of 'main.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer(this.s, {super.key});
  final Session s;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: s.audio,
    builder: (c, a, _) {
      if (a.isEmpty) return const SizedBox.shrink();
      return Material(
        color: colors(c).secondaryContainer,
        child: SafeArea(
          top: false,
          child: ListTile(
            leading: action(
              a.flag('paused') ? 'Play' : 'Pause',
              a.flag('paused') ? Icons.play_arrow : Icons.pause,
              () => s.send('media', value: 'toggle'),
            ),
            title: Text(
              a.str('title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(clock(a.number('time'))),
            trailing: action(
              'Stop playback',
              Icons.close,
              () => s.send('media', value: 'stop'),
            ),
            onTap: () => s.send('open', id: a.str('id')),
          ),
        ),
      );
    },
  );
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
                  status.contains('·')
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
        Row(
          children: [
            Text(clock(pos), style: Theme.of(c).textTheme.labelSmall),
            Expanded(
              child: Slider(
                value: pos.toDouble(),
                max: math.max(1.0, length),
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
            Text(clock(length), style: Theme.of(c).textTheme.labelSmall),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            PopupMenuButton<double>(
              tooltip: 'Playback speed',
              initialValue: speed,
              onSelected: (rate) => s.send('speed', value: rate),
              itemBuilder: (_) => [
                for (final rate in const <double>[
                  .75,
                  1,
                  1.15,
                  1.25,
                  1.5,
                  1.75,
                  2,
                ])
                  PopupMenuItem(value: rate, child: Text('$rate×')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 4,
                ),
                child: Text('$speed×'),
              ),
            ),
            action(
              'Back 15 seconds',
              Icons.fast_rewind_rounded,
              () => s.send('media', value: 'back'),
            ),
            IconButton.filled(
              tooltip: paused ? 'Play' : 'Pause',
              iconSize: linked ? 30 : 42,
              icon: Icon(
                paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              ),
              onPressed: () => s.send('media', value: 'toggle'),
            ),
            action(
              'Forward 15 seconds',
              Icons.fast_forward_rounded,
              () => s.send('media', value: 'forward'),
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
                      style: serif(34),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      for (final delta in [-5, -1, -.25, .25, 1, 5])
                        TextButton(
                          onPressed: () => s.send(
                            'seek',
                            value: (s.audio.value.number('time') + delta).clamp(
                              0,
                              length,
                            ),
                          ),
                          child: Text((delta > 0 ? '+' : '') + '$delta s'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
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
        title: Text(b.str('title'), style: serif(24)),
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
              return const Center(child: CircularProgressIndicator());
            return Column(
              children: [
                Expanded(
                  child: a.integer('segments') > 0
                      ? Transcript(s, a, key: ValueKey(a['id']))
                      : a.str('preview').isNotEmpty
                      ? SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Text(a.str('preview'), style: serif(26)),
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
          FilterChip(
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
              return const Center(child: CircularProgressIndicator());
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
                  GestureDetector(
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
