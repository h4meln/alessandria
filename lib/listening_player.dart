part of 'main.dart';

void _audioInterval(BuildContext c, Session s) => sheet(
  c,
  _it(c, 'Salti e ripresa', 'Skip and resume'),
  (ctx) => [
    _secondsChooser(ctx, s, false),
    const SizedBox(height: 24),
    _secondsChooser(ctx, s, true),
    const SizedBox(height: 16),
  ],
  listen: s,
);

Future<T?> _audioSheet<T>(
  BuildContext c,
  WidgetBuilder content, {
  String? title,
  double inset = 24,
  Listenable? listen,
}) => showModalBottomSheet<T>(
  context: c,
  isScrollControlled: true,
  showDragHandle: false,
  useSafeArea: true,
  backgroundColor: colors(c).surfaceContainerLow,
  clipBehavior: Clip.antiAlias,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (ctx) {
    Widget body(BuildContext ctx) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        inset,
        0,
        inset,
        24 +
            MediaQuery.paddingOf(ctx).bottom +
            MediaQuery.viewInsetsOf(ctx).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Semantics(
              header: true,
              child: Text(
                title,
                style: displayType(ctx, 27).copyWith(height: 1.16),
                textAlign: TextAlign.center,
              ),
            ),
          content(ctx),
        ],
      ),
    );
    final layout = listen == null
        ? body(ctx)
        : ListenableBuilder(listenable: listen, builder: (ctx, _) => body(ctx));
    return _illustratedPanel(
      ctx,
      _Motif.voice,
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 22),
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: colors(ctx).onSurfaceVariant.withValues(alpha: .57),
                ),
              ),
            ),
          ),
          Flexible(child: layout),
        ],
      ),
    );
  },
);

String _speedText(BuildContext c, double rate) {
  final v = _rateKey(rate);
  return (v / 100)
      .toStringAsFixed(v % 10 == 0 ? 1 : 2)
      .replaceAll('.', _it(c, ',', '.'));
}

void _speedPicker(BuildContext c, Session s, double speed) {
  final id = s.audio.value['id'];
  var rate = _rateKey(speed).clamp(50, 200);
  _audioSheet(
    c,
    (ctx) => StatefulBuilder(
      builder: (c, redraw) {
        final cs = colors(c);
        void change(int v) {
          if (s.audio.value['id'] != id) return;
          redraw(() => rate = v.clamp(50, 200));
          s.send('speed', value: rate / 100);
        }

        return Column(
          children: [
            const SizedBox(height: 19),
            Semantics(
              liveRegion: true,
              child: Text(
                '${_speedText(c, rate / 100)}×',
                key: const ValueKey('rate-display'),
                style: displayType(
                  c,
                  62,
                ).copyWith(height: 1.16, color: cs.primary),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _roundStep(
                  c,
                  false,
                  rate <= 50 ? null : () => change(rate - 5),
                  tonal: true,
                  tooltip: _it(c, 'Più lento', 'Slower'),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(c).copyWith(
                      trackShape: const GappedSliderTrackShape(),
                      trackHeight: 16,
                      activeTrackColor: cs.primary,
                      inactiveTrackColor: cs.secondaryContainer,
                      thumbColor: cs.primary,
                      thumbShape: const HandleThumbShape(),
                      thumbSize: const WidgetStatePropertyAll(Size(4, 44)),
                      trackGap: 6,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      showValueIndicator: ShowValueIndicator.never,
                    ),
                    child: Slider(
                      min: .5,
                      max: 2,
                      value: rate / 100,
                      semanticFormatterCallback: (n) => '${_speedText(c, n)}×',
                      onChanged: (v) {
                        final n = (v * 20).round() * 5;
                        if (n != rate) change(n);
                      },
                    ),
                  ),
                ),
                _roundStep(
                  c,
                  true,
                  rate >= 200 ? null : () => change(rate + 5),
                  tonal: true,
                  tooltip: _it(c, 'Più veloce', 'Faster'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _presets<int>(
              c,
              [75, 100, 125, 150, 200],
              rate,
              (n) => _speedText(c, n / 100),
              change,
              speed: true,
            ),
          ],
        );
      },
    ),
    title: tr(c, 'Playback speed'),
  );
}

String _rest(BuildContext c, num pos, num duration, double rate) {
  final stamp = clock((duration - pos) / math.max(.01, rate));
  return stamp +
      _it(c, ' rimanenti', ' left') +
      (rate == 1
          ? ''
          : _it(c, ' a ', ' at ') +
                _rateLabel(rate).replaceAll('.', _it(c, ',', '.')));
}

void _timerPanel(BuildContext c, Session s) {
  var minutes = s.prefs.integer('lastMinutes', 20).clamp(1, 180);
  final id = s.audio.value['id'];
  final shapes = [
    MaterialShapes.cookie6Sided,
    MaterialShapes.sunny,
    MaterialShapes.cookie9Sided,
    MaterialShapes.softBurst,
  ];
  _audioSheet(
    c,
    (ctx) => StatefulBuilder(
      builder: (c, redraw) {
        final cs = colors(c);
        void accept(int n) {
          if (s.audio.value['id'] != id) return;
          s.setPref('lastMinutes', n);
          s.sleepAfter(Duration(minutes: n));
          Navigator.pop(ctx);
        }

        final a = s.audio.value;
        final chapters = _sections(a);
        final index = _sectionAt(chapters, a.number('time'));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 24),
            LayoutBuilder(
              builder: (c, box) {
                final side = math.min(76.0, (box.maxWidth - 18) / 4);
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final (i, n) in [5, 15, 30, 60].indexed)
                      SizedBox.square(
                        dimension: side,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            shape: MaterialShapeBorder(shape: shapes[i]),
                            padding: const EdgeInsets.all(4),
                            backgroundColor: i.isEven
                                ? cs.primaryContainer
                                : cs.tertiaryContainer,
                            foregroundColor: i.isEven
                                ? cs.onPrimaryContainer
                                : cs.onTertiaryContainer,
                          ),
                          onPressed: () => accept(n),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(height: 4),
                                Text(
                                  '$n',
                                  style: const TextStyle(
                                    fontSize: 23,
                                    height: 1.15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'min',
                                  style: TextStyle(fontSize: 12, height: 1.2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            Material(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(28),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: _it(c, 'Riduci', 'Decrease'),
                      onPressed: minutes > 1
                          ? () => redraw(() => minutes--)
                          : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Expanded(
                      child: Text(
                        '$minutes ' +
                            (minutes == 1
                                ? _it(c, 'minuto', 'minute')
                                : _it(c, 'minuti', 'minutes')),
                        textAlign: TextAlign.center,
                        style: displayType(c, 24),
                      ),
                    ),
                    IconButton(
                      tooltip: _it(c, 'Aumenta', 'Increase'),
                      onPressed: minutes < 180
                          ? () => redraw(() => minutes++)
                          : null,
                      icon: const Icon(Icons.add),
                    ),
                    SizedBox.square(
                      dimension: 54,
                      child: IconButton.filled(
                        style: IconButton.styleFrom(
                          shape: const CircleBorder(),
                        ),
                        tooltip: _it(c, 'Avvia timer', 'Start timer'),
                        icon: const Icon(Icons.check_rounded),
                        onPressed: () => accept(minutes),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (chapters.isNotEmpty) ...[
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 56),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.bedtime_outlined),
                label: Text(_it(c, 'Fine del capitolo', 'End of chapter')),
                onPressed: () {
                  if (s.audio.value['id'] != id) return;
                  s.pauseAtChapterEnd(
                    _sectionEnd(chapters, index, a.number('duration')),
                  );
                  Navigator.pop(ctx);
                },
              ),
            ],
            if (s.sleepUntil.value != null)
              TextButton(
                onPressed: () {
                  s.sleepAfter(null);
                  Navigator.pop(ctx);
                },
                child: Text(_it(c, 'Disattiva timer', 'Cancel timer')),
              ),
          ],
        );
      },
    ),
    title: _it(c, 'Timer sospensione', 'Sleep timer'),
  );
}

Widget _audioPlay(Session s, Data b, {double diameter = 52}) =>
    ValueListenableBuilder(
      valueListenable: s.audio,
      builder: (c, a, _) {
        final here = a['id'] == b['id'];
        return _playButton(
          s,
          b.str('id'),
          !here || a.flag('paused'),
          resume: !here,
          diameter: diameter,
        );
      },
    );

List<Data> _sections(Data a) {
  final list = a.rows('chapters'), total = a.number('duration');
  if (list.isEmpty || total <= 0 || list.first.number('start') != 0)
    return const [];
  double last = -1;
  for (final row in list) {
    final start = row.number('start', -1);
    if (!start.isFinite || start <= last || start >= total) return const [];
    last = start;
  }
  return list;
}

int _sectionAt(List<Data> list, double pos) =>
    math.max(0, list.lastIndexWhere((e) => e.number('start') <= pos));
double _sectionEnd(List<Data> list, int i, double total) =>
    i + 1 < list.length ? list[i + 1].number('start') : total;
String _sectionTitle(BuildContext c, List<Data> list, int i) {
  final title = list[i].str('title').trim();
  return title.isNotEmpty ? title : '${_it(c, 'Capitolo', 'Chapter')} ${i + 1}';
}

void _chapterList(
  BuildContext c,
  Session s,
  Data a,
  List<Data> list,
  int current,
) {
  final total = a.number('duration');
  final h = MediaQuery.textScalerOf(c).scale(14) > 18 ? 105.0 : 74.0;
  final controller = ScrollController(
    initialScrollOffset: math.max(0, current - 2) * h,
  );
  var query = '';
  _audioSheet(
    c,
    (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        final matches = [
          for (int i = 0; i < list.length; i++)
            if (query.isEmpty ||
                '${i + 1}' == query ||
                _sectionTitle(ctx, list, i).toLowerCase().contains(query))
              i,
        ];
        return Padding(
          padding: const EdgeInsets.only(top: 18),
          child: SizedBox(
            height: math.min(
              list.length * h,
              MediaQuery.sizeOf(ctx).height * .62,
            ),
            child: Column(
              children: [
                if (list.length > 10)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SearchBar(
                      shape: const WidgetStatePropertyAll(StadiumBorder()),
                      hintText: _it(ctx, 'Titolo o numero', 'Title or number'),
                      leading: const Icon(Icons.search_rounded),
                      onChanged: (v) {
                        refresh(() => query = v.trim().toLowerCase());
                        if (controller.hasClients)
                          controller.jumpTo(
                            query.isEmpty ? math.max(0, current - 2) * h : 0,
                          );
                      },
                    ),
                  ),
                if (matches.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      _it(
                        ctx,
                        'Nessun capitolo trovato',
                        'No matching chapters',
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    controller: controller,
                    itemCount: matches.length,
                    itemExtent: h,
                    itemBuilder: (c, row) {
                      final i = matches[row];
                      final cs = colors(c);
                      final start = list[i].number('start');
                      return Card.filled(
                        margin: const EdgeInsets.only(bottom: 2),
                        clipBehavior: Clip.antiAlias,
                        color: i == current
                            ? cs.primaryContainer
                            : cs.surfaceContainerHigh,
                        shape: RoundedRectangleBorder(
                          borderRadius: _corners(20, row, matches.length),
                        ),
                        child: InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            if (a['id'] == s.audio.value['id'])
                              s.send('seek', value: start);
                          },
                          child: Row(
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Material(
                                  shape: MaterialShapeBorder(
                                    shape: i == current
                                        ? MaterialShapes.cookie9Sided
                                        : MaterialShapes.circle,
                                  ),
                                  color: i == current
                                      ? cs.primary
                                      : cs.secondaryContainer,
                                  child: SizedBox.square(
                                    dimension: 40,
                                    child: Center(
                                      child: i == current
                                          ? Icon(
                                              Icons.graphic_eq_rounded,
                                              color: cs.onPrimary,
                                              size: 22,
                                            )
                                          : Text(
                                              '${i + 1}',
                                              style: Theme.of(c)
                                                  .textTheme
                                                  .labelLarge
                                                  ?.copyWith(
                                                    color:
                                                        cs.onSecondaryContainer,
                                                  ),
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _sectionTitle(c, list, i),
                                      style: displayType(c, 21).copyWith(
                                        color: i == current
                                            ? cs.onPrimaryContainer
                                            : cs.onSurface,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      clock(start),
                                      style: Theme.of(c).textTheme.labelMedium,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                clock(_sectionEnd(list, i, total) - start),
                                style: Theme.of(c).textTheme.labelLarge,
                              ),
                              const SizedBox(width: 16),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
    title: _it(c, 'Capitoli', 'Chapters'),
    inset: 16,
  ).whenComplete(controller.dispose);
}

Widget _bookBar(
  BuildContext c,
  List<Data> chapters,
  double pos,
  double total, {
  bool small = false,
}) {
  final cs = colors(c);
  final fraction = total > 0 ? (pos / total).clamp(0, 1).toDouble() : 0.0;
  return Semantics(
    label: _it(c, 'Avanzamento del libro', 'Book progress'),
    value: '${(fraction * 100).round()}%',
    child: ExcludeSemantics(
      child: LayoutBuilder(
        builder: (c, box) {
          final grouped =
              chapters.length > 1 && chapters.length * 6 < box.maxWidth;
          final n = grouped ? chapters.length : 1;
          final now = grouped ? _sectionAt(chapters, pos) : 0;
          return SizedBox(
            height: small ? 6 : 12,
            child: Row(
              spacing: 3,
              children: [
                for (int i = 0; i < n; i++) ...[
                  Builder(
                    builder: (c) {
                      final start = grouped ? chapters[i].number('start') : 0.0;
                      final end = grouped
                          ? _sectionEnd(chapters, i, total)
                          : total;
                      final fill = total > 0
                          ? ((pos - start) / (end - start))
                                .clamp(0, 1)
                                .toDouble()
                          : 0.0;
                      return Expanded(
                        flex: math.max(1, ((end - start) * 100).round()),
                        child: Center(
                          child: AnimatedContainer(
                            duration: _motion(c, 180),
                            height: small
                                ? 5
                                : i == now
                                ? 12
                                : 6,
                            child: LinearProgressIndicator(
                              value: fill,
                              borderRadius: BorderRadius.circular(12),
                              color: cs.primary,
                              trackGap: 0,
                              stopIndicatorRadius: 0,
                              backgroundColor: cs.primary.withValues(
                                alpha: i == now ? .26 : .17,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    ),
  );
}

Widget _sectionChooser(
  BuildContext c,
  Session s,
  Data a,
  List<Data> list,
  int i,
) {
  final cs = colors(c);
  Widget move(bool next) {
    final target = i + (next ? 1 : -1);
    return SizedBox.square(
      dimension: 54,
      child: IconButton.filledTonal(
        style: IconButton.styleFrom(
          shape: const CircleBorder(),
          backgroundColor: cs.secondaryContainer,
          foregroundColor: cs.onSecondaryContainer,
        ),
        tooltip: next
            ? _it(c, 'Capitolo successivo', 'Next chapter')
            : _it(c, 'Capitolo precedente', 'Previous chapter'),
        icon: Icon(
          next ? Icons.skip_next_rounded : Icons.skip_previous_rounded,
        ),
        onPressed: target < 0 || target >= list.length
            ? null
            : () => s.send('seek', value: list[target].number('start')),
      ),
    );
  }

  return Row(
    spacing: 8,
    children: [
      move(false),
      Expanded(
        child: FilledButton.tonal(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            minimumSize: const Size(0, 56),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            backgroundColor: cs.surface.withValues(alpha: .62),
            foregroundColor: cs.onSurface,
          ),
          onPressed: () => _chapterList(c, s, a, list, i),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_it(c, "Capitolo", "Chapter")} ${i + 1} ${_it(c, "di", "of")} ${list.length}',
                      style: Theme.of(c).textTheme.labelMediumEmphasized
                          ?.copyWith(color: cs.primary),
                    ),
                    Text(
                      _sectionTitle(c, list, i),
                      style: displayType(c, 20),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.expand_more_rounded),
            ],
          ),
        ),
      ),
      move(true),
    ],
  );
}

// The native Google Material progress indicator paints the moving part. The
// Flutter Material slider owns drag, focus, keyboard and accessibility actions.
Widget _chapterTrack(
  BuildContext c,
  Session s,
  double position,
  double duration,
  bool playing,
  ValueChanged<double> preview,
  ValueChanged<double> commit,
) {
  final cs = colors(c);
  final showWave = playing && _hasWave(s) && !MediaQuery.disableAnimationsOf(c);
  final value = position.clamp(0, duration).toDouble();
  return SliderTheme(
    data: SliderTheme.of(c).copyWith(
      trackHeight: 5,
      thumbShape: const HandleThumbShape(),
      trackShape: const GappedSliderTrackShape(),
      trackGap: 5,
      thumbSize: const WidgetStatePropertyAll(Size(5, 28)),
      activeTrackColor: showWave ? Colors.transparent : cs.primary,
      inactiveTrackColor: cs.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        if (showWave)
          Positioned(
            left: 12,
            right: 12,
            child: IgnorePointer(
              child: LayoutBuilder(
                builder: (c, box) => _MaterialWave(
                  s,
                  math.max(0, value / duration - 8 / math.max(1, box.maxWidth)),
                  false,
                  trackColor: Colors.transparent,
                ),
              ),
            ),
          ),
        Slider(
          value: value,
          max: duration,
          label: clock(value),
          semanticFormatterCallback: clock,
          onChanged: preview,
          onChangeEnd: commit,
        ),
      ],
    ),
  );
}

Widget _listeningNow(BuildContext c, Session s, Data b, Data a) {
  final pos = a.number('time', b.number('time')),
      duration = a.number('duration', b.number('duration'));
  final speed = a.number('rate', b.number('narrationSpeed', 1));
  final fraction = duration > 0 ? (pos / duration).clamp(0, 1).toDouble() : 0.0;
  final cs = colors(c), type = Theme.of(c).textTheme;
  final playing = a['id'] == b['id'] && !a.flag('paused');
  final label = type.labelMediumEmphasized?.copyWith(
    color: cs.onPrimaryContainer,
  );
  final title = b.str('title');
  final chapters = _sections(a);
  final by = b.str('author');
  final sub = chapters.isNotEmpty
      ? _sectionTitle(c, chapters, _sectionAt(chapters, pos))
      : by.isNotEmpty
      ? by
      : _formatOf(b);
  void open() => s.send('player', id: b.str('id'));
  return Card.filled(
    key: const ValueKey('listening-resume'),
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(_radius(s)),
    ),
    color: cs.primaryContainer,
    child: Ink(
      decoration: BoxDecoration(
        gradient: _plain(c)
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  cs.primaryContainer,
                  Color.lerp(cs.primaryContainer, cs.tertiaryContainer, .68)!,
                ],
              ),
      ),
      child: InkWell(
        key: const ValueKey('expand-recording'),
        onTap: open,
        onLongPress: a['id'] == b['id']
            ? () => _stopListening(c, s, b.str('id'))
            : null,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 96,
                    height: 125,
                    child: Tooltip(
                      message: tr(c, 'Details'),
                      child: InkWell(
                        key: const ValueKey('listening-details'),
                        onTap: () => details(c, s, b),
                        child: Cover(s, b, radius: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          playing
                              ? _it(c, 'In ascolto', 'Now playing')
                              : pos > 0
                              ? _it(
                                  c,
                                  'Continua ad ascoltare',
                                  'Continue listening',
                                )
                              : _it(
                                  c,
                                  'Inizia ad ascoltare',
                                  'Start listening',
                                ),
                          style: label,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          title,
                          style: displayType(c, 30).copyWith(
                            color: cs.onPrimaryContainer,
                            height: 1.08,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          sub,
                          style: type.bodyMedium?.copyWith(
                            color: cs.onPrimaryContainer,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (duration > 0) ...[
                          if (playing)
                            _MaterialWave(
                              s,
                              fraction,
                              false,
                              trackColor: cs.primary.withValues(alpha: .21),
                            )
                          else
                            _bookBar(c, chapters, pos, duration, small: true),
                          const SizedBox(height: 9),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 6,
                            runSpacing: 3,
                            children: [
                              Text(
                                '${(fraction * 100).round()}% ' +
                                    _it(c, 'del libro', 'of the book'),
                                style: label,
                              ),
                              Text(
                                clock((duration - pos) / speed) +
                                    _it(c, ' rimanenti', ' left'),
                                style: label,
                              ),
                            ],
                          ),
                        ] else
                          Text(tr(c, 'Listen'), style: type.titleMedium),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  _audioPlay(s, b, diameter: 70),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ListeningPlayer extends StatefulWidget {
  const _ListeningPlayer(
    this.s,
    this.b,
    this.a, {
    required this.onTranscript,
    super.key,
  });
  final VoidCallback onTranscript;
  final Session s;
  final Data b, a;
  @override
  State<_ListeningPlayer> createState() => _ListeningPlayerState();
}

class _ListeningPlayerState extends State<_ListeningPlayer> {
  double? preview;
  bool showLength = false, showElapsed = false, realTime = false;
  @override
  Widget build(BuildContext c) {
    final s = widget.s, b = widget.b, a = widget.a;
    final cs = colors(c);
    final total = a.number('duration'),
        pos = (preview ?? a.number('time'))
            .clamp(0.0, math.max(0.0, total))
            .toDouble();
    final rate = a.number('rate', 1), paused = a.flag('paused');
    final sections = _sections(a);
    final section = _sectionAt(sections, a.number('time'));
    final start = sections.isEmpty ? 0.0 : sections[section].number('start');
    final end = _sectionEnd(sections, section, total);
    final seconds = _skipSeconds(s);
    final style = _Style(_Area.player, s);
    final pins = <_Pin>{
      if (style.raw.items('pins').isNotEmpty) ...style.pins,
      _Pin.speed,
      _Pin.bookmarks,
      _Pin.fine,
    }.take(3);
    Widget jump(bool ahead) => SizedBox.square(
      key: ValueKey(ahead ? 'audio-forward' : 'audio-back'),
      dimension: MediaQuery.sizeOf(c).width < 340 ? 56 : 68,
      child: IconButton.filledTonal(
        tooltip:
            (ahead
                ? _it(c, 'Avanti di ', 'Forward ')
                : _it(c, 'Indietro di ', 'Back ')) +
            '$seconds s',
        style: IconButton.styleFrom(
          shapeVariant: ButtonShapeVariant.round,
          shape: const CircleBorder(),
          backgroundColor: cs.primaryContainer,
          foregroundColor: cs.onPrimaryContainer,
          padding: EdgeInsets.zero,
        ),
        onPressed: (ahead ? pos >= total : pos <= 0)
            ? null
            : () => s.send(
                'seek',
                value: (pos + (ahead ? seconds : -seconds)).clamp(0, total),
              ),
        icon: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.flip(
              flipX: ahead,
              child: const Icon(Icons.replay_rounded, size: 29),
            ),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$seconds s',
                  style: Theme.of(c).textTheme.labelMedium,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    Widget tool(
      IconData ic,
      String tip,
      VoidCallback fn, {
      bool selected = false,
    }) => ic == Icons.speed && selected && MediaQuery.sizeOf(c).width > 365
        ? Tooltip(
            message: tip,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: cs.onPrimary,
                foregroundColor: cs.primary,
                shape: const StadiumBorder(),
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: fn,
              icon: Icon(ic),
              label: Text('${_speedText(c, rate)}×'),
            ),
          )
        : IconButton(
            tooltip: tip,
            icon: Icon(ic),
            isSelected: selected,
            onPressed: fn,
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              shape: const StadiumBorder(),
              backgroundColor: selected ? cs.onPrimary : cs.primary,
              foregroundColor: selected ? cs.primary : cs.onPrimary,
            ),
          );
    Widget shortcut(_Pin pin) => KeyedSubtree(
      key: ValueKey('pin-player-${pin.name}'),
      child: switch (pin) {
        _Pin.speed => tool(
          pin.icon,
          tr(c, 'Playback speed'),
          () => _speedPicker(c, s, rate),
          selected: rate != 1,
        ),
        _Pin.transcript => tool(
          pin.icon,
          tr(c, 'Transcript'),
          widget.onTranscript,
        ),
        _Pin.bookmarks => tool(pin.icon, tr(c, 'Bookmarks'), () => pages(c, s)),
        _ => tool(pin.icon, tr(c, 'Fine seek'), () => _fineSeek(c, s)),
      },
    );
    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          b.str('title'),
          style: displayType(c, 30),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        if (b.str('author').isNotEmpty)
          Text(b.str('author'), style: Theme.of(c).textTheme.titleMedium),
        const SizedBox(height: 14),
        if (total > 0) ...[
          _bookBar(c, sections, pos, total),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 3,
            children: [
              InkWell(
                onTap: () => setState(() => showElapsed = !showElapsed),
                child: Text(
                  showElapsed
                      ? clock(pos)
                      : '${(100 * pos / total).round()}% ' +
                            _it(c, 'del libro', 'of the book'),
                  style: Theme.of(c).textTheme.labelLargeEmphasized
                      ?.copyWith(color: cs.primary),
                ),
              ),
              InkWell(
                onTap: rate == 1
                    ? null
                    : () => setState(() => realTime = !realTime),
                child: Text(
                  _rest(c, pos, total, realTime ? 1 : rate),
                  style: Theme.of(c).textTheme.labelLarge
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          if (sections.isNotEmpty) ...[
            const SizedBox(height: 16),
            _sectionChooser(c, s, a, sections, section),
          ],
          const SizedBox(height: 8),
          _chapterTrack(
            c,
            s,
            pos - start,
            end - start,
            !paused && preview == null,
            (v) => setState(() => preview = (start + v).clamp(start, end)),
            (v) {
              if (s.audio.value['id'] == a['id'])
                s.send('seek', value: start + v);
              setState(() => preview = null);
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                Text(
                  clock(pos - start),
                  style: Theme.of(c).textTheme.labelLargeEmphasized,
                ),
                Tooltip(
                  message: tr(
                    c,
                    showLength ? 'Time remaining' : 'Total duration',
                  ),
                  child: InkWell(
                    onTap: () => setState(() => showLength = !showLength),
                    child: Text(
                      showLength
                          ? clock(end - start)
                          : '−${clock((end - pos) / rate)}' +
                                (rate == 1 ? '' : ' · ${_speedText(c, rate)}×'),
                      style: Theme.of(c).textTheme.labelLarge,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(clock(a.number('time'))),
              Text(tr(c, 'Duration pending')),
            ],
          ),
        if (b['link'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: FilledButton.tonalIcon(
              icon: const Icon(Icons.menu_book_rounded),
              label: Text(_it(c, 'Leggi e ascolta', 'Read along')),
              onPressed: () => s.send('open', id: b.str('id')),
            ),
          ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            jump(false),
            _playButton(s, b.str('id'), paused, diameter: 92),
            jump(true),
          ],
        ),
        const SizedBox(height: 18),
        Semantics(
          label: tr(c, 'Listening tools'),
          container: true,
          explicitChildNodes: true,
          child: Center(
            child: Material(
              color: cs.primary,
              shape: const StadiumBorder(),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ValueListenableBuilder(
                      valueListenable: s.sleepUntil,
                      builder: (c, until, _) => tool(
                        Icons.bedtime_outlined,
                        _it(c, 'Timer sospensione', 'Sleep timer'),
                        () => _timerPanel(c, s),
                        selected: until != null,
                      ),
                    ),
                    for (final pin in pins) shortcut(pin),
                    tool(
                      Icons.tune_rounded,
                      tr(c, 'Customize jumps'),
                      () => _audioInterval(c, s),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (a.flag('busy') || a.flag('workPaused'))
          _transcriptionProgress(c, s, a),
        ValueListenableBuilder(
          valueListenable: s.sleepUntil,
          builder: (c, until, _) => until == null
              ? const SizedBox(height: 14)
              : TextButton(
                  onPressed: () => _timerPanel(c, s),
                  child: Text(
                    s.sleepBoundary != null
                        ? _it(
                            c,
                            'Pausa a fine capitolo',
                            'Pause at chapter end',
                          )
                        : _it(c, 'Pausa alle ', 'Pause at ') +
                              TimeOfDay.fromDateTime(until).format(c),
                  ),
                ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (c, box) {
        final wide = box.maxWidth > 590 && box.maxWidth > box.maxHeight;
        final compact = style.layout == 1;
        Widget cover(double h) => Center(
          child: Material(
            elevation: 4,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(_corner(c, 18)),
            child: SizedBox(
              height: h,
              width: h * .70,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Cover(s, b, radius: 10),
                  Material(
                    color: Colors.transparent,
                    child: Tooltip(
                      message: tr(c, 'Switch player layout'),
                      child: InkWell(
                        onTap: () => style.save(s, {'layout': compact ? 0 : 1}),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 10),
          child: wide
              ? Row(
                  children: [
                    Expanded(
                      child: cover(math.min(330.0, box.maxHeight * .83)),
                    ),
                    const SizedBox(width: 20),
                    Expanded(child: controls),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    cover(
                      (box.maxHeight -
                              (b['link'] != null ? 477 : 413) -
                              (sections.isNotEmpty ? 58 : 0))
                          .clamp(125.0, compact ? 326.0 : 402.0),
                    ),
                    const SizedBox(height: 18),
                    controls,
                  ],
                ),
        );
      },
    );
  }
}

int _audioStatus(Data b) => b.integer(
  'listeningState',
  b.number('time') <= 0
      ? 0
      : (_readFraction(b) ?? 0) >= 1
      ? 2
      : 1,
);

Widget _audioSummary(BuildContext c, Session s, Data b) {
  final cs = colors(c);
  final a = s.audio.value['id'] == b['id'] ? s.audio.value : b;
  final pos = a.number('time'),
      total = a.number('duration', b.number('duration'));
  final remaining = total > 0
      ? clock((total - pos) / a.number('rate', b.number('narrationSpeed', 1)))
      : _formatOf(b);
  final fraction = total > 0 ? (pos / total).clamp(0, 1) : 0.0;
  return Padding(
    padding: const EdgeInsets.fromLTRB(6, 0, 6, 20),
    child: Row(
      children: [
        SizedBox(width: 81, height: 105, child: Cover(s, b, radius: 12)),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                b.str('title'),
                style: displayType(c, 26).copyWith(height: 1.10),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                b.str('author').isEmpty ? _formatOf(b) : b.str('author'),
                style: Theme.of(c).textTheme.bodyMedium
                    ?.copyWith(color: cs.onSurfaceVariant),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              _bookBar(c, _sections(a), pos, total, small: true),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 6,
                children: [
                  Text(
                    '${(100 * fraction).round()}% ' +
                        _it(c, 'del libro', 'of the book'),
                    style: Theme.of(c).textTheme.labelMediumEmphasized
                        ?.copyWith(color: cs.primary),
                  ),
                  if (total > 0)
                    Text(remaining, style: Theme.of(c).textTheme.labelMedium),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _statusButtons(BuildContext c, Session s, Data b) {
  final cs = colors(c);
  final labels = [
    _it(c, 'Non iniziato', 'Not started'),
    _it(c, 'In corso', 'In progress'),
    _it(c, 'Completato', 'Finished'),
  ];
  final icons = [
    Icons.hourglass_empty_rounded,
    Icons.headphones_rounded,
    Icons.check_rounded,
  ];
  return LayoutBuilder(
    builder: (c, box) {
      final vertical = box.maxWidth < MediaQuery.textScalerOf(c).scale(284);
      Widget option(int i) {
        final selected = _audioStatus(b) == i;
        final (shape, tile, background, foreground) = switch (i) {
          0 => (
            MaterialShapes.cookie6Sided,
            cs.secondaryContainer,
            cs.secondary,
            cs.onSecondary,
          ),
          1 => (
            MaterialShapes.sunny,
            cs.primaryContainer,
            cs.primary,
            cs.onPrimary,
          ),
          _ => (
            MaterialShapes.softBurst,
            cs.tertiaryContainer,
            cs.tertiary,
            cs.onTertiary,
          ),
        };
        final icon = SizedBox.square(
          dimension: 52,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: AnimatedRotation(
                  duration: _motion(c, 280),
                  curve: Curves.easeOutBack,
                  turns: selected ? 1 / 12 : 0,
                  child: Material(
                    animationDuration: _motion(c, 260),
                    shape: MaterialShapeBorder(
                      shape: selected ? shape : MaterialShapes.circle,
                    ),
                    color: selected ? background : cs.surfaceContainerHighest,
                  ),
                ),
              ),
              Icon(
                icons[i],
                color: selected ? foreground : cs.onSurfaceVariant,
                size: 24,
              ),
            ],
          ),
        );
        final label = Text(
          labels[i],
          textAlign: TextAlign.center,
          style: Theme.of(c).textTheme.labelLarge?.copyWith(
            color: selected ? cs.onSurface : cs.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        );
        return Semantics(
          selected: selected,
          inMutuallyExclusiveGroup: true,
          child: Card.filled(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            color: selected ? tile : cs.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: InkWell(
              onTap: () {
                if (!selected)
                  s.send('listeningState', id: b.str('id'), value: i);
              },
              child: Padding(
                padding: EdgeInsets.symmetric(
                  vertical: vertical ? 6 : 14,
                  horizontal: 6,
                ),
                child: vertical
                    ? Row(
                        spacing: 16,
                        children: [
                          icon,
                          Expanded(child: label),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 9,
                        children: [icon, label],
                      ),
              ),
            ),
          ),
        );
      }

      return vertical
          ? Column(
              spacing: 5,
              children: [for (int i = 0; i < 3; i++) option(i)],
            )
          : IntrinsicHeight(
              child: Row(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int i = 0; i < 3; i++) Expanded(child: option(i)),
                ],
              ),
            );
    },
  );
}

Widget _audioRows(BuildContext c, List<Widget> children) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (i, row) in children.indexed)
      Card.filled(
        margin: const EdgeInsets.only(bottom: 2),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: _corners(22, i, children.length),
        ),
        color: _plain(c)
            ? colors(c).surfaceContainerHigh
            : colors(c).surface.withValues(alpha: .79),
        child: row,
      ),
  ],
);

// Each action keeps the same Material silhouette in the title and player sheets.
class _AudioActionIcon extends StatelessWidget {
  const _AudioActionIcon(this.icon);
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final cs = colors(context);
    // Salvia intentionally shares the primary and secondary container. Keep a
    // distinct secondary tone for the small action backgrounds in this palette.
    final secondary = cs.secondaryContainer == cs.primaryContainer
        ? Color.alphaBlend(cs.secondary.withValues(alpha: .17), cs.surface)
        : cs.secondaryContainer;
    final onSecondary = cs.secondaryContainer == cs.primaryContainer
        ? cs.onSurface
        : cs.onSecondaryContainer;
    final (shape, bg, fg) = switch (icon) {
      Icons.edit_outlined => (MaterialShapes.pentagon, secondary, onSecondary),
      Icons.image_outlined => (
        MaterialShapes.cookie4Sided,
        cs.primaryContainer,
        cs.onPrimaryContainer,
      ),
      Icons.bookmarks_outlined => (
        MaterialShapes.clover8Leaf,
        cs.primaryContainer,
        cs.onPrimaryContainer,
      ),
      Icons.star_rounded || Icons.star_border_rounded => (
        MaterialShapes.sunny,
        cs.tertiaryContainer,
        cs.onTertiaryContainer,
      ),
      Icons.link_rounded || Icons.menu_book_outlined => (
        MaterialShapes.flower,
        cs.tertiaryContainer,
        cs.onTertiaryContainer,
      ),
      Icons.delete_outline_rounded => (
        MaterialShapes.cookie9Sided,
        cs.errorContainer,
        cs.onErrorContainer,
      ),
      Icons.tune_rounded => (
        MaterialShapes.clover4Leaf,
        cs.tertiaryContainer,
        cs.onTertiaryContainer,
      ),
      Icons.av_timer_rounded => (
        MaterialShapes.cookie4Sided,
        secondary,
        onSecondary,
      ),
      Icons.history => (
        MaterialShapes.ghostish,
        cs.primaryContainer,
        cs.onPrimaryContainer,
      ),
      Icons.subtitles_outlined => (
        MaterialShapes.softBurst,
        cs.tertiaryContainer,
        cs.onTertiaryContainer,
      ),
      _ => (MaterialShapes.cookie6Sided, secondary, onSecondary),
    };
    return Material(
      key: ValueKey(('audio-action', icon)),
      shape: MaterialShapeBorder(shape: shape),
      color: bg,
      child: SizedBox.square(
        dimension: 44,
        child: Icon(icon, color: fg, size: 22),
      ),
    );
  }
}

Widget _audioAction(
  BuildContext c,
  IconData icon,
  String name,
  VoidCallback? fn, {
  String? info,
  Widget? end,
}) {
  final cs = colors(c);
  final destructive = icon == Icons.delete_outline_rounded;
  final leading = _AudioActionIcon(icon);
  return ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
    minTileHeight: 68,
    leading: leading,
    title: Text(
      name,
      style: Theme.of(c).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: destructive ? cs.error : cs.onSurface,
      ),
    ),
    subtitle: info == null
        ? null
        : Text(info, maxLines: 2, overflow: TextOverflow.ellipsis),
    trailing:
        end ??
        (fn == null
            ? null
            : Icon(
                Icons.chevron_right_rounded,
                color: destructive ? cs.error : cs.onSurfaceVariant,
              )),
    onTap: fn,
  );
}

void _audioDetails(BuildContext c, Session s, Data original) {
  final id = original.str('id');
  _audioSheet(
    c,
    (ctx) {
      final b = s.byId[id] ?? original;
      final book = s.byId[b['link']];
      final fav = b.flag('favorite');
      void go(String op, Data value) {
        Navigator.popUntil(ctx, (r) => r.isFirst);
        s.send(op, id: value.str('id'));
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _audioSummary(ctx, s, b),
          _statusButtons(ctx, s, b),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 56),
              shape: const StadiumBorder(),
            ),
            onPressed: () => go('resumeAudio', b),
            icon: const Icon(Icons.play_arrow_rounded, size: 28),
            label: Text(
              b.number('time') > 0
                  ? _it(ctx, 'Riprendi da ', 'Resume at ') +
                        clock(b.number('time'))
                  : tr(ctx, 'Listen'),
            ),
          ),
          if (book != null) ...[
            const SizedBox(height: 10),
            _connected(ctx, [
              (
                label: tr(ctx, 'Read'),
                icon: Icons.menu_book,
                tap: () => go('readText', book),
                selected: false,
              ),
              (
                label: _it(ctx, 'Leggi e ascolta', 'Read along'),
                icon: Icons.headphones,
                tap: () => go('open', b),
                selected: false,
              ),
            ]),
          ],
          const SizedBox(height: 16),
          _audioRows(ctx, [
            _audioAction(
              ctx,
              Icons.bookmarks_outlined,
              tr(ctx, 'Bookmarks'),
              () => _openTool(ctx, s, b, _Pin.bookmarks),
            ),
            _audioAction(
              ctx,
              fav ? Icons.star_rounded : Icons.star_border_rounded,
              tr(ctx, fav ? 'Saved' : 'Favorite'),
              () => s.send('favorite', id: id, value: !fav),
              end: Icon(fav ? Icons.check_rounded : Icons.add_rounded),
            ),
            _audioAction(
              ctx,
              Icons.edit_outlined,
              tr(ctx, 'Edit'),
              () => editBook(ctx, s, b),
            ),
            _audioAction(
              ctx,
              Icons.image_outlined,
              tr(ctx, 'Cover'),
              () => _handoff(ctx, s, 'changeCover', book: b),
            ),
            _audioAction(
              ctx,
              Icons.link_rounded,
              tr(ctx, book == null ? 'Link an ebook' : 'Linked ebook'),
              () => linkBook(ctx, s, b),
              info: book?.str('title'),
            ),
            _audioAction(
              ctx,
              Icons.description_outlined,
              tr(ctx, 'Details'),
              () => sheet(
                ctx,
                'Details',
                (z) => [
                  for (final e in metadata.entries)
                    if (b.str(e.key).isNotEmpty)
                      ListTile(
                        title: Text(e.value),
                        subtitle: Text(b.str(e.key)),
                      ),
                  if (b.items('tags').isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.sell_outlined),
                      title: Text(b.items('tags').join(', ')),
                    ),
                  ListTile(
                    title: Text(b.str('filename')),
                    subtitle: Text(
                      tr(
                        z,
                        _linkedSource(b) ? 'Original file' : 'Private copy',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 12),
          _audioRows(ctx, [
            _audioAction(
              ctx,
              Icons.delete_outline_rounded,
              tr(ctx, 'Remove from library'),
              () {
                Navigator.pop(ctx);
                s.send('remove', id: id);
              },
            ),
          ]),
        ],
      );
    },
    listen: s,
    inset: 16,
  );
}
