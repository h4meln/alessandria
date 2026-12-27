part of 'main.dart';

// Keep the full title available to accessibility services. Pan only when
// the laid-out text actually overflows, with a reading pause at both ends.
class _ReaderTitle extends StatefulWidget {
  const _ReaderTitle(this.title, {this.style});
  final String title;
  final TextStyle? style;
  @override
  State<_ReaderTitle> createState() => _ReaderTitleState();
}

class _ReaderTitleState extends State<_ReaderTitle> {
  final scroll = ScrollController(keepScrollOffset: false);
  Timer? pause;
  int revision = 0;
  bool enabled = false;

  void reset() {
    pause?.cancel();
    final id = ++revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || id != revision || !scroll.hasClients) return;
      scroll.jumpTo(0);
      if (enabled && scroll.position.maxScrollExtent > 1) move(id, true);
    });
  }

  void move(int id, bool forward) {
    pause = Timer(const Duration(milliseconds: 1800), () async {
      if (id != revision || !scroll.hasClients) return;
      final width = scroll.position.maxScrollExtent;
      if (width <= 1) return;
      await scroll.animateTo(
        forward ? width : 0,
        duration: Duration(milliseconds: math.max(700, (width * 34).round())),
        curve: Curves.linear,
      );
      if (mounted && id == revision) move(id, !forward);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate =
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (animate != enabled) {
      enabled = animate;
      reset();
    }
  }

  @override
  void didUpdateWidget(_ReaderTitle old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title || old.style != widget.style) reset();
  }

  @override
  void dispose() {
    pause?.cancel();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Tooltip(
    message: widget.title,
    excludeFromSemantics: true,
    child: NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        reset();
        return false;
      },
      child: SingleChildScrollView(
        key: const ValueKey('reader-title-scroll'),
        controller: scroll,
        primary: false,
        scrollDirection: Axis.horizontal,
        physics: enabled ? const NeverScrollableScrollPhysics() : null,
        child: Text(
          widget.title,
          style: widget.style,
          maxLines: 1,
          softWrap: false,
        ),
      ),
    ),
  );
}

class _CheckingAudio extends StatelessWidget {
  const _CheckingAudio(this.session, this.audio);
  final NativeSession session;
  final Data audio;
  @override
  Widget build(BuildContext context) {
    final attempt = audio.integer('checkAttempt');
    final waiting = audio.flag('waitingForWord');
    final passage = audio.flag('waitingForPassage');
    final buffering = audio.flag('bufferingSpeech');
    final unavailable = audio.flag('matchUnavailable');
    final opening = audio.flag('findingOpening') && !unavailable && !buffering;
    final label = unavailable
        ? 'Paused · No verified timing'
        : buffering
        ? 'Matching ahead'
        : attempt == 0
        ? 'Waiting for device resources'
        : opening
        ? 'Finding the first spoken passage…'
        : passage
        ? 'Paused · Matching audio…'
        : attempt == 1
        ? 'Checking audio…'
        : 'Finding the selected word…';
    return Material(
      color: colors(context).surfaceContainerHigh,
      elevation: 3,
      borderRadius: BorderRadius.circular(_corner(context, 24)),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: 14,
          end: 4,
          top: 4,
          bottom: 4,
        ),
        child: Row(
          children: [
            if (!unavailable && MediaQuery.sizeOf(context).width > 340)
              SizedBox.square(
                dimension: 32,
                child: Center(
                  child: buffering
                      ? const Icon(Icons.playlist_play_rounded)
                      : attempt == 0
                      ? const Icon(Icons.hourglass_empty)
                      : const Icon(Icons.manage_search_rounded),
                ),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  buffering
                      ? "${tr(context, label)} · ${audio.integer('bufferSeconds')}\u00a0s"
                      : opening && audio.integer('scannedSeconds') > 0
                      ? '${tr(context, label)} ${clock(audio.number('scannedSeconds'))}'
                      : tr(context, label),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ),
            if (buffering)
              TextButton(
                onPressed: session.repairs.playBuffered,
                child: Text(tr(context, 'Play now')),
              ),
            if (passage && !buffering)
              TextButton(
                onPressed: session.repairs.listenOnly,
                child: Text(tr(context, 'Listen only')),
              ),
            if (waiting)
              TextButton(
                onPressed: session.repairs.playEstimate,
                child: Text(tr(context, 'Play now')),
              ),
            IconButton(
              tooltip: tr(context, 'Cancel'),
              icon: const Icon(Icons.close),
              onPressed: session.repairs.cancelWaiting,
            ),
          ],
        ),
      ),
    );
  }
}

class ReaderOverlay extends StatelessWidget {
  const ReaderOverlay(this.s, {super.key});
  final Session s;
  @override
  Widget build(BuildContext context) => _Surface(
    s,
    s.reader.str('tool', 'read') == 'read' ? _readerArea(s) : _Area.drawing,
    _body,
  );
  Widget _body(BuildContext context) {
    final r = s.reader;

    final doc = s is NativeSession ? (s as NativeSession).doc : null;
    final ready = r.flag('ready') && (doc == null || doc.pages.isNotEmpty);
    if (ready) _showRequestedTool(context, s);
    final style = _ScreenStyle.of(context)!;
    final pageLabel = readerPageLabel(r, doc);
    final showing = r.flag('chrome');
    final drawing = r.str('tool', 'read') != 'read';
    if (drawing && ready && showing) return _DrawingWorkspace(s);
    final linked = r['linked'] != null;
    final paper = r.flag('text') ? _paper(context, s) : colors(context).surface;
    final onPaper =
        ThemeData.estimateBrightnessForColor(paper) == Brightness.dark
        ? const Color(0xfff6f1e6)
        : const Color(0xff242823);
    final bar = Color.alphaBlend(onPaper.withValues(alpha: .06), paper);
    final height = MediaQuery.sizeOf(context).height;
    final image = _isImage(r);
    final tools = <_Pin, VoidCallback>{
      _Pin.draw: () => _startDrawing(s),
      _Pin.bookmarks: () => pages(context, s),
      if (r.flag('text')) ...{
        _Pin.find: () => findInBook(context, s),
        _Pin.highlights: () => findInBook(context, s, highlights: true),
      },
    };
    final imageTools = <_Pin, VoidCallback>{
      _Pin.draw: tools[_Pin.draw]!,
      _Pin.pages: () => pages(context, s),
      _Pin.fit: () => _imageTools(context, s),
      _Pin.full: () => s.send('chrome', value: false),
    };
    Widget imageAction(_Pin pin) {
      final label = tr(context, pin.label);
      final key = ValueKey('pin-images-${pin.name}');
      if (style.compact)
        return Center(
          child: IconButton(
            key: key,
            tooltip: label,
            onPressed: imageTools[pin],
            icon: Icon(pin.icon),
          ),
        );
      return TextButton.icon(
        key: key,
        icon: Icon(pin.icon),
        label: Text(label, textAlign: TextAlign.center),
        onPressed: imageTools[pin],
      );
    }

    final pins = style.pins.where(tools.containsKey).toList();
    if (pins.isEmpty) pins.add(_Pin.draw);
    final rtl = r.flag('rtl');
    final page = r.integer('page'),
        count = r.integer('count', doc?.pages.length ?? 0);
    final next = page + (r['layout'] == 'spread' ? 2 : 1) < count;
    Widget turn(bool right) {
      final forward = right != rtl;
      return action(
        tr(context, forward ? 'Next page' : 'Previous page'),
        right ? Icons.chevron_right : Icons.chevron_left,
        (forward ? !next : page == 0)
            ? null
            : () => s.send('turnPage', value: right),
      );
    }

    return Stack(
      children: [
        if (ready &&
            !drawing &&
            !showing &&
            r.flag('text') &&
            r.number('readingMarginY', 36) >= 26 &&
            height > 240)
          Positioned(
            bottom: 3,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: SafeArea(
                top: false,
                child: Center(
                  child: Text(
                    pageLabel,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: s.prefs.flag('whitePage')
                          ? Colors.black54
                          : s.prefs.flag('night')
                          ? Colors.white70
                          : colors(context).onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (drawing && !showing)
          Positioned(
            left: 14,
            right: 14,
            bottom: 10,
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Flexible(
                    child: Tooltip(
                      message: tr(context, 'Show drawing tools'),
                      child: FilledButton.tonalIcon(
                        onPressed: () => s.send('chrome', value: true),
                        icon: const Icon(Icons.expand_less),
                        label: Text(tr(context, _toolName(r.str('tool')))),
                      ),
                    ),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: () => s.send('tool', value: 'read'),
                    icon: const Icon(Icons.check),
                    label: Text(tr(context, 'Done')),
                  ),
                ],
              ),
            ),
          ),
        if (ready && !drawing && !showing && image)
          PositionedDirectional(
            bottom: 12,
            start: 12,
            end: 12,
            child: SafeArea(
              child: Center(
                child: TextButton.icon(
                  onPressed: () => s.send('chrome', value: true),
                  style: TextButton.styleFrom(
                    backgroundColor: colors(context).surface,
                  ),
                  icon: const Icon(Icons.fullscreen_exit_rounded),
                  label: Text(tr(context, 'Exit full screen')),
                ),
              ),
            ),
          ),
        if (linked && !showing && s is NativeSession)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: ValueListenableBuilder(
                valueListenable: s.audio,
                builder: (context, a, _) => a.flag('checkingWord')
                    ? _CheckingAudio(s as NativeSession, a)
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        if (showing) ...[
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: _Enter(
              distance: -8,
              child: SizedBox(
                height: kToolbarHeight + MediaQuery.paddingOf(context).top,
                child: AppBar(
                  backgroundColor: paper,
                  foregroundColor: onPaper,
                  leading: action(
                    tr(context, 'Library'),
                    Icons.arrow_back,
                    () => s.send('close'),
                  ),
                  titleSpacing: 0,
                  title: _ReaderTitle(
                    r.str('title'),
                    style: r.flag('text')
                        ? TextStyle(
                            fontFamily: 'Instrument Serif',
                            fontSize: 28,
                            color: onPaper,
                          )
                        : null,
                  ),
                  actions: [
                    if (ready && r.flag('text'))
                      action(
                        tr(context, 'Appearance'),
                        Icons.text_fields_rounded,
                        () => appearance(context, s),
                      ),
                    if (ready)
                      action(
                        tr(
                          context,
                          r.flag('marked') ? 'Remove bookmark' : 'Add bookmark',
                        ),
                        r.flag('marked')
                            ? Icons.bookmark
                            : Icons.bookmark_outline,
                        () => s.send('bookmark'),
                      ),
                    if (!image || !style.pins.contains(_Pin.full))
                      action(
                        tr(context, 'Hide controls'),
                        Icons.fullscreen_rounded,
                        () => s.send('chrome', value: false),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (ready)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _Enter(
                distance: 8,
                key: ValueKey(drawing),
                child: _MeasurePanel(
                  session: s,
                  child: BottomSheet(
                    backgroundColor: paper,
                    enableDrag: false,
                    showDragHandle: false,
                    onClosing: () => s.send('chrome', value: false),
                    builder: (_) => SafeArea(
                      top: false,
                      bottom: true,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: height * .66),
                        child: SingleChildScrollView(
                          clipBehavior: Clip.hardEdge,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (linked && s is NativeSession)
                                ValueListenableBuilder(
                                  valueListenable: s.audio,
                                  builder: (context, a, _) =>
                                      a.flag('checkingWord')
                                      ? _CheckingAudio(s as NativeSession, a)
                                      : const SizedBox.shrink(),
                                ),
                              if (linked)
                                ValueListenableBuilder(
                                  valueListenable: s.audio,
                                  builder: (c, a, _) => a['id'] == r['linked']
                                      ? Transport(s, a, linked: true)
                                      : const SizedBox.shrink(),
                                ),
                              if (doc?.measuring == true)
                                Text(tr(context, 'Calculating pages')),
                              if (image)
                                Material(
                                  color: bar,
                                  borderRadius: BorderRadius.circular(
                                    _corner(context, 17),
                                  ),
                                  child: Row(
                                    children: [
                                      for (final pin in style.pins)
                                        Expanded(child: imageAction(pin)),
                                      action(
                                        'Image tools',
                                        Icons.more_horiz,
                                        () => readerMenu(context, s),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                IconButtonTheme(
                                  data: IconButtonThemeData(
                                    style: IconButton.styleFrom(
                                      foregroundColor: onPaper,
                                      disabledForegroundColor: onPaper
                                          .withValues(alpha: .38),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Align(
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: Material(
                                            color: bar,
                                            borderRadius: BorderRadius.circular(
                                              _corner(context, 16),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                turn(false),
                                                Flexible(
                                                  child: TextButton(
                                                    onPressed: () =>
                                                        pages(context, s),
                                                    style: TextButton.styleFrom(
                                                      foregroundColor: onPaper,
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 6,
                                                          ),
                                                    ),
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        pageLabel,
                                                        maxLines: 1,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                turn(true),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      for (final pin in pins)
                                        action(
                                          tr(context, switch (pin) {
                                            _Pin.draw => 'Drawing tools',
                                            _Pin.find => 'Find in book',
                                            _Pin.highlights =>
                                              'Highlighted phrases',
                                            _ => 'Pages and bookmarks',
                                          }),
                                          pin.icon,
                                          tools[pin],
                                        ),
                                      action(
                                        tr(context, 'Reading tools'),
                                        Icons.more_horiz,
                                        () => readerMenu(context, s),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

Widget _fitOptions(BuildContext c, Session s, {bool close = false}) {
  final r = s.reader;
  return _options<String>(
    c,
    {
      'width': 'Fit width',
      'page': 'Fit page',
      if (!_isImage(r)) 'spread': 'Two pages',
    },
    r.str('layout', 'width'),
    (value) {
      s.send('layout', value: value);
      if (close) Navigator.pop(c);
    },
  );
}

void _imageTools(BuildContext c, Session s) =>
    sheet(c, 'Image fit', (ctx) => [_fitOptions(ctx, s, close: true)]);
void readerMenu(BuildContext c, Session s) {
  final r = s.reader, image = _isImage(r);
  void after(BuildContext ctx, VoidCallback action) {
    Navigator.pop(ctx);
    action();
  }

  List<Widget> tools(BuildContext ctx) => [
    _Island(_it(ctx, 'Vista della pagina', 'Page view'), [
      _fitOptions(ctx, s, close: image),
    ], role: 1),
    _Island(_it(ctx, 'Lettura e note', 'Reading and notes'), [
      group(ctx, [
        tile(
          Icons.bookmarks_outlined,
          tr(ctx, image ? 'Image bookmark' : 'Pages and bookmarks'),
          () => after(ctx, () => pages(c, s)),
        ),
        if (image || !_Style(_Area.reader, s).pins.contains(_Pin.draw))
          tile(
            Icons.draw_outlined,
            tr(ctx, 'Annotate'),
            () => after(ctx, () => _startDrawing(s)),
          ),
        if (r.flag('text')) ...[
          if (!_Style(_Area.reader, s).pins.contains(_Pin.find))
            tile(
              Icons.search,
              tr(ctx, 'Find in book'),
              () => after(ctx, () => findInBook(c, s)),
            ),
          tile(
            Icons.format_color_fill_outlined,
            tr(ctx, 'Highlighted phrases'),
            () => after(ctx, () => findInBook(c, s, highlights: true)),
          ),
          tile(
            Icons.edit_note,
            tr(ctx, 'Edit section text'),
            () => after(ctx, () => s.send('editPage')),
            info: tr(ctx, 'Changes this section locally'),
          ),
        ],
      ]),
    ], role: 2),
    if (canNarrate(r)) ...[
      _Island(_it(ctx, 'Leggi e ascolta', 'Read along'), [
        group(ctx, [
          tile(
            Icons.headphones_rounded,
            tr(
              ctx,
              r['linked'] == null ? 'Link an audiobook' : 'Linked audiobook',
            ),
            () => after(ctx, () => linkRecording(c, s, s.byId[r['id']] ?? r)),
            info: s.byId[r['linked']]?.str('title'),
          ),
          if (r['linked'] != null) ...[
            tile(
              Icons.tune_rounded,
              tr(ctx, 'Customize jumps'),
              () => after(ctx, () => _jumpPicker(c, s)),
            ),
            tile(
              Icons.file_open_outlined,
              tr(ctx, 'Import word timings'),
              s.audio.value.flag('busy')
                  ? null
                  : () => after(
                      ctx,
                      () => _handoff(
                        c,
                        s,
                        'alignment',
                        book: s.byId[r['linked']],
                      ),
                    ),
            ),
            if (!s.audio.value.flag('busy'))
              tile(
                Icons.graphic_eq,
                tr(ctx, 'Transcribe on device'),
                () => after(ctx, () => s.send('transcribe')),
              ),
          ],
        ]),
      ], role: 1),
      if (r['linked'] != null)
        Padding(
          padding: const EdgeInsets.all(14),
          child: Text(
            tr(
              ctx,
              'Hold a word to repeat or highlight its phrase. Double-tap to play from there.',
            ),
          ),
        ),
    ],
    tile(Icons.tune, tr(ctx, 'Settings'), () => settings(ctx, s)),
  ];
  if (image) {
    sheet(c, 'Image tools', tools);
  } else {
    _task<void>(c, 'Reading tools', tools, listen: s, overlay: true);
  }
}

void appearance(BuildContext context, Session s) {
  _task<void>(
    context,
    'Page appearance',
    (c) {
      final r = s.reader;
      final font = r.str('readingFont', 'default'),
          size = r.integer('readingSize', 100);
      final leading = r.number('readingLeading', 1.65);
      return [
        _feature(
          c,
          s,
          Text(
            tr(c, 'A small light appeared beyond the dunes.'),
            style: TextStyle(
              height: leading,
              fontSize: size * .195,
              fontFamily: switch (font) {
                'serif' => 'serif',
                'sans' => 'DM Sans',
                _ => s.prefs.str('bookFont', 'serif'),
              },
            ),
          ),
        ),
        const SizedBox(height: 10),
        _options<String>(
          c,
          const {'default': 'Auto', 'serif': 'Serif', 'sans': 'Sans'},
          font,
          (id) => s.send('appearance', value: id),
        ),
        const SizedBox(height: 12),
        group(c, [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 4,
              children: [
                Text(tr(c, 'Text size')),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _roundStep(
                      c,
                      false,
                      size <= 80
                          ? null
                          : () => s.send('appearance', value: 'text-smaller'),
                      tonal: true,
                      tooltip: tr(c, 'Smaller'),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        '$size%',
                        style: Theme.of(c).textTheme.titleMediumEmphasized,
                      ),
                    ),
                    _roundStep(
                      c,
                      true,
                      size >= 180
                          ? null
                          : () => s.send('appearance', value: 'text-larger'),
                      tonal: true,
                      tooltip: tr(c, 'Larger'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 12),
        _Island(tr(c, 'Line spacing'), [
          _presets<double>(
            c,
            [1.4, 1.65, 1.9],
            leading,
            (n) => tr(
              c,
              n == 1.4
                  ? 'Tight'
                  : n == 1.65
                  ? 'Normal'
                  : 'Wide',
            ),
            (value) => s.send('appearance', id: 'line-spacing', value: value),
          ),
        ], role: 1),
        _Island(_it(c, 'Margini', 'Margins'), [
          eyebrow(
            '${tr(c, 'Side margins')} · ${r.integer('readingMarginX', 20)} dp',
          ),
          Scrub(
            r.number('readingMarginX', 20),
            0,
            64,
            16,
            (v) => s.send('appearance', id: 'reading-margin-x', value: v),
            preview: (v) =>
                s.send('previewMargin', id: 'readingMarginX', value: v),
          ),
          eyebrow(
            '${tr(c, 'Top and bottom margins')} · ${r.integer('readingMarginY', 36)} dp',
          ),
          Scrub(
            r.number('readingMarginY', 36),
            0,
            80,
            20,
            (v) => s.send('appearance', id: 'reading-margin-y', value: v),
            preview: (v) =>
                s.send('previewMargin', id: 'readingMarginY', value: v),
          ),
        ], role: 2),
        group(c, [
          tile(
            Icons.landscape_outlined,
            tr(c, 'Reader illustrations'),
            () => _illustrationPicker(c, s),
            info: _showDunes(s) ? 'Dune' : tr(c, 'Plain paper'),
          ),
          toggle(s, 'whitePage', tr(c, 'White reading pages')),
          toggle(s, 'night', tr(c, 'Warm night colors')),
        ]),
      ];
    },
    listen: s,
    overlay: true,
    footer: (c) => OverflowBar(
      alignment: MainAxisAlignment.end,
      spacing: 10,
      children: [
        TextButton(
          onPressed: () => s.send('resetAppearance'),
          child: Text(tr(c, 'Defaults')),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(c),
          icon: const Icon(Icons.check),
          label: Text(tr(c, 'Done')),
        ),
      ],
    ),
  );
}

class Scrub extends StatefulWidget {
  const Scrub(
    this.value,
    this.min,
    this.max,
    this.divisions,
    this.change, {
    this.preview,
    super.key,
  });
  final double value, min, max;
  final int? divisions;
  final ValueChanged<double> change;
  final ValueChanged<double>? preview;
  @override
  State<Scrub> createState() => _ScrubState();
}

class _ScrubState extends State<Scrub> {
  double? dragging;
  Timer? throttle;
  @override
  void dispose() {
    throttle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final v = (dragging ?? widget.value).clamp(widget.min, widget.max);
    return Slider(
      value: v,
      min: widget.min,
      max: widget.max,
      divisions: widget.divisions,
      label: v.round().toString(),
      onChanged: (v) {
        setState(() => dragging = v);
        if (widget.preview != null && throttle?.isActive != true) {
          throttle = Timer(const Duration(milliseconds: 90), () {
            if (mounted && dragging != null) widget.preview!(dragging!);
          });
        }
      },
      onChangeEnd: (v) {
        throttle?.cancel();
        setState(() => dragging = null);
        widget.change(v);
      },
    );
  }
}

String _toolName(String tool) => switch (tool) {
  'marker' => 'Marker',
  'pen' => 'Pen',
  'eraser' => 'Eraser',
  _ => 'Pencil',
};
void _inkPalette(BuildContext c, Session s) {
  final id = s.reader['id'];
  sheet<void>(
    c,
    'Ink color',
    (ctx) => [
      _InkSwatches(markerHex(s.reader.str('color')), (hex) {
        if (c.mounted && s.reader['id'] == id)
          s.send('ink', value: {'color': hex});
      }),
    ],
  );
}

class _InkSwatches extends StatefulWidget {
  const _InkSwatches(this.initial, this.choose);
  final String initial;
  final ValueChanged<String> choose;
  @override
  State<_InkSwatches> createState() => _InkSwatchesState();
}

class _InkSwatchesState extends State<_InkSwatches> {
  late final text = TextEditingController(text: widget.initial.substring(1));
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: text,
    builder: (c, value, _) {
      final hex = value.text.trim().toLowerCase().replaceFirst(
        RegExp(r'^#'),
        '',
      );
      final valid = RegExp(r'^[0-9a-f]{6}$').hasMatch(hex);
      final ink = valid
          ? Color(int.parse('ff$hex', radix: 16))
          : colors(c).outline;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final color in _markerNames.keys)
                Builder(
                  builder: (c) {
                    final paint = Color(
                      int.parse('ff${color.substring(1)}', radix: 16),
                    );
                    final chosen = color == '#$hex';
                    return IconButton.filled(
                      tooltip: tr(c, markerName(color)),
                      isSelected: chosen,
                      style: IconButton.styleFrom(
                        shape: MaterialShapeBorder(
                          shape: chosen
                              ? MaterialShapes.cookie9Sided
                              : MaterialShapes.circle,
                        ),
                        fixedSize: const Size.square(50),
                        backgroundColor: paint,
                        side: BorderSide(
                          color: colors(c).outline,
                          width: chosen ? 2 : 1,
                        ),
                      ),
                      onPressed: () {
                        widget.choose(color);
                        Navigator.pop(c);
                      },
                      icon: chosen
                          ? Icon(
                              Icons.check,
                              color: paint.computeLuminance() > .18
                                  ? Colors.black
                                  : Colors.white,
                            )
                          : const SizedBox.square(dimension: 24),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (valid)
            ListTile(
              leading: Icon(Icons.gesture, color: ink, size: 36),
              title: Text(tr(c, markerName('#$hex'))),
            ),
          TextField(
            controller: text,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onChanged: (v) {
              final code = v.trim().toLowerCase().replaceFirst(
                RegExp(r'^#'),
                '',
              );
              if (RegExp(r'^[0-9a-f]{6}$').hasMatch(code))
                widget.choose('#$code');
            },
            onSubmitted: (_) {
              if (valid) Navigator.pop(c);
            },
            decoration: InputDecoration(
              labelText: tr(c, 'Custom hex color'),
              prefixText: '#',
              helperText: tr(c, 'Six digits, for example B64F34'),
              errorText: valid ? null : tr(c, 'Enter six hexadecimal digits.'),
            ),
          ),
        ],
      );
    },
  );
}

String readerPageLabel(Data r, ReaderDocument? doc) {
  final i = r.integer('page');
  final count = r.integer('count', doc?.pages.length ?? 0);
  if (count < 1) return '—';
  if (doc?.measuring == true) {
    final number = doc!.pageNumber(i);
    final saved = r['displayPosition'];
    if (number == null &&
        saved is Data &&
        saved.integer('count') > 0 &&
        saved.integer('index', -1) >= 0) {
      return (saved.integer('index') + 1).toString() +
          ' / ' +
          saved.integer('count').toString();
    }
    return number == null ? '≈${i + 1}' : '$number';
  }
  return '${i + 1} / $count';
}

Future<void> pages(BuildContext c, Session s) async {
  final r = s.reader;
  final audio = r['kind'] == 'audio', image = _isImage(r);
  if (!r.flag('ready')) return;
  final marks = await s.list('marks');
  if (!c.mounted || r['id'] != s.reader['id']) return;
  final native = s is NativeSession ? s : null;
  final doc = native?.doc;
  if (doc?.measuring == true) doc!.prioritizeCount = true;
  final form = GlobalKey<FormState>();
  String value = '';
  try {
    await sheet(
      c,
      audio
          ? 'Audio bookmarks'
          : image
          ? 'Image bookmark'
          : 'Go to page',
      (ctx) {
        // A dismissing sheet can rebuild after the book was closed or replaced.
        if (s.reader['id'] != r['id'] ||
            !s.reader.flag('ready') ||
            (native != null && native.doc != doc))
          return const <Widget>[];
        final count = s.reader.integer('count', doc?.pages.length ?? 0);
        final pending = doc?.measuring == true;
        final current = native == null
            ? marks
            : ((native.state['marks'] as Data? ?? const <String, dynamic>{})
                  .keys
                  .map(native.markPage)
                  .toList()
                ..sort());
        void jump(int p) {
          if (pending && !audio) {
            doc!.requestedPage = p;
          } else {
            s.send(audio ? 'seek' : 'page', value: p);
          }
          Navigator.popUntil(ctx, (route) => route.isFirst);
        }

        void submit() {
          if (form.currentState?.validate() == true) jump(int.parse(value) - 1);
        }

        final position = audio
            ? s.audio.value.number('time').floor()
            : s.reader.integer('page');
        final marked = current.contains(position);
        return [
          if (!audio && !image) ...[
            Text(
              '${tr(ctx, 'Current page')} · ${readerPageLabel(s.reader, doc)}',
              style: displayType(ctx, 26),
            ),
            const SizedBox(height: 18),
            Form(
              key: form,
              child: TextFormField(
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.go,
                decoration: InputDecoration(
                  labelText: tr(ctx, 'Page'),
                  helperMaxLines: 3,
                  errorMaxLines: 3,
                  helperText: pending
                      ? tr(ctx, 'Calculating page count…')
                      : tr(
                          ctx,
                          'Enter a page from 1 to {count}.',
                        ).replaceFirst('{count}', '$count'),
                ),
                onChanged: (v) => value = v.trim(),
                onFieldSubmitted: (_) => submit(),
                validator: (_) {
                  final i = int.tryParse(value);
                  return i == null || i < 1 || (!pending && i > count)
                      ? (pending
                            ? tr(ctx, 'Enter a positive page number.')
                            : tr(
                                ctx,
                                'Choose a whole number from 1 to {count}.',
                              ).replaceFirst('{count}', '$count'))
                      : null;
                },
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: submit,
              icon: const Icon(Icons.arrow_forward),
              label: Text(tr(ctx, 'Go to page')),
            ),
            const SizedBox(height: 20),
            Text(tr(ctx, 'Bookmarks'), style: displayType(ctx, 24)),
            const SizedBox(height: 10),
          ],
          if (image)
            bookTile(
              ctx,
              s,
              s.byId[r['id']] ?? r,
              () => Navigator.pop(ctx),
              subtitle: tr(ctx, 'Single image'),
            ),
          if (!image && current.isEmpty) Text(tr(ctx, 'No bookmarks yet.')),
          FilledButton.tonalIcon(
            icon: Icon(
              marked
                  ? Icons.bookmark_remove_outlined
                  : Icons.bookmark_add_outlined,
            ),
            label: Text(
              marked
                  ? tr(ctx, 'Remove bookmark')
                  : audio
                  ? '${tr(ctx, 'Bookmark')} ${clock(position)}'
                  : image
                  ? tr(ctx, 'Bookmark image')
                  : tr(ctx, 'Save this page'),
            ),
            onPressed: !audio && count < 1
                ? null
                : () {
                    s.send('bookmark');
                    Navigator.pop(ctx);
                  },
          ),
          if (!image && !pending)
            _audioRows(ctx, [
              for (final m in current)
                _audioAction(
                  ctx,
                  Icons.bookmark_border,
                  audio ? clock(m) : '${tr(ctx, 'Page')} ${m + 1}',
                  () => jump(m),
                ),
            ]),
        ];
      },
      listen: audio ? Listenable.merge([s, s.audio]) : s,
    );
  } finally {
    doc?.prioritizeCount = false;
  }
}

const _markerNames = {
  '#b64f34': 'Red',
  '#ecbc40': 'Gold',
  '#ffcd42': 'Yellow',
  '#89b35d': 'Light green',
  '#3d8969': 'Green',
  '#4874ad': 'Blue',
  '#944f95': 'Purple',
  '#e6799a': 'Pink',
  '#181818': 'Black',
  '#eeeeee': 'White',
};

String markerHex(String? raw) {
  final value = (raw ?? '').trim().toLowerCase().replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-f]{6}$').hasMatch(value)) return '#ffcd42';
  return '#$value';
}

String markerName(String color) => _markerNames[color] ?? color.toUpperCase();

Widget _markerDot(BuildContext c, String color) => Container(
  width: 13,
  height: 13,
  decoration: BoxDecoration(
    shape: BoxShape.circle,
    color: Color(0xff000000 | int.parse(color.substring(1), radix: 16)),
    border: Border.all(color: colors(c).outline),
  ),
);

void findInBook(BuildContext c, Session s, {bool highlights = false}) {
  String term = '';
  List<Data>? hits;
  String? selected;
  final counts = <String, int>{};
  int serial = 0;
  Widget panel(BuildContext ctx) => StatefulBuilder(
    builder: (c, set) {
      void search(String value) async {
        final request = ++serial;
        if (!highlights && value.trim().isEmpty) {
          set(() => hits = null);
          return;
        }
        final result = await s.list(
          highlights ? 'highlights' : 'search',
          value,
        );
        if (!c.mounted || request != serial) return;
        if (highlights) {
          counts.clear();
          for (final m in result.cast<Data>()) {
            final color = markerHex(m['color'] as String?);
            counts[color] = (counts[color] ?? 0) + 1;
          }
        }
        set(() => hits = result.cast<Data>());
      }

      if (highlights && serial == 0) search('');
      final visible = selected == null
          ? hits
          : hits
                ?.where((m) => markerHex(m['color'] as String?) == selected)
                .toList();
      final doc = s is NativeSession ? s.doc : null;
      String location(Data m) {
        final index = m.integer('displayPage');
        final number = doc == null ? index + 1 : doc.pageNumber(index);
        final page = number == null
            ? '${_it(c, 'Sezione', 'Section')} ${m.integer('page') + 1}'
            : '${tr(c, 'Page')} $number';
        final chapter = m.str('chapter');
        return chapter.isEmpty ? page : '$chapter · $page';
      }

      final keyboard = MediaQuery.viewInsetsOf(c).bottom;
      // Keep the search field anchored while the IME animates. Only the
      // results area shrinks. Short windows use the field as the toolbar.
      final height = MediaQuery.sizeOf(c).height;
      final landscapeInput = !highlights && height < 420;
      final compactResults = !highlights && height - keyboard < 320;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!landscapeInput)
              _sheetHeading(
                c,
                highlights ? 'Highlighted phrases' : 'Find in book',
                fullPage: !highlights,
                short:
                    height < 520 || MediaQuery.textScalerOf(c).scale(20) > 32,
              ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  landscapeInput ? 4 + MediaQuery.paddingOf(c).top : 12,
                  16,
                  MediaQuery.paddingOf(c).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!highlights)
                      SearchBar(
                        shape: const WidgetStatePropertyAll(StadiumBorder()),
                        backgroundColor: WidgetStatePropertyAll(
                          colors(c).primaryContainer,
                        ),
                        elevation: const WidgetStatePropertyAll(0),
                        autoFocus: true,
                        leading: landscapeInput
                            ? BackButton(onPressed: () => Navigator.pop(ctx))
                            : null,
                        textInputAction: TextInputAction.search,
                        onChanged: (v) {
                          term = v;
                          serial++;
                          if (hits != null) set(() => hits = null);
                        },
                        onSubmitted: search,
                        hintText: tr(c, 'Word or phrase'),
                        trailing: [
                          if (keyboard > 0)
                            action(
                              tr(c, 'Hide keyboard'),
                              Icons.keyboard_hide,
                              () => FocusScope.of(c).unfocus(),
                            ),
                          action(
                            tr(c, 'Search'),
                            Icons.search,
                            () => search(term),
                          ),
                        ],
                      ),
                    if (highlights && counts.isNotEmpty)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(c).height * .29,
                        ),
                        child: SingleChildScrollView(
                          child: Wrap(
                            children: [
                              for (final color in <String?>[
                                null,
                                ...counts.keys,
                              ])
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 8,
                                  ),
                                  child: FilterChip(
                                    visualDensity: VisualDensity.standard,
                                    showCheckmark: true,
                                    selected: selected == color,
                                    avatar: color == null
                                        ? null
                                        : _markerDot(c, color),
                                    label: Text(
                                      color == null
                                          ? tr(c, 'All')
                                          : '${tr(c, markerName(color))} · ${counts[color]}',
                                    ),
                                    onSelected: (on) =>
                                        set(() => selected = on ? color : null),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (!compactResults && visible != null)
                      Row(
                        children: [
                          Expanded(
                            child: eyebrow(
                              '${visible.length} ${tr(c, visible.length == 1 ? 'result' : 'results')}',
                            ),
                          ),
                          if (selected != null)
                            TextButton(
                              onPressed: () => set(() => selected = null),
                              child: Text(tr(c, 'Show all')),
                            ),
                        ],
                      ),
                    if (!compactResults &&
                        (visible?.isEmpty == true ||
                            visible == null && !highlights))
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: _emptyPanel(
                                c,
                                s,
                                icon: highlights
                                    ? Icons.format_color_text_rounded
                                    : visible == null
                                    ? Icons.search_rounded
                                    : Icons.search_off_rounded,
                                title: highlights
                                    ? tr(c, 'No highlighted passages yet.')
                                    : visible == null
                                    ? null
                                    : '${tr(c, 'No matches for')} “$term”',
                                hint: tr(
                                  c,
                                  highlights
                                      ? 'Select text on a page to highlight it.'
                                      : visible == null
                                      ? 'Enter a word or phrase to find a passage.'
                                      : 'Try a shorter phrase.',
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: LayoutBuilder(
                          builder: (c, box) {
                            final columns =
                                highlights &&
                                    selected == null &&
                                    box.maxWidth >=
                                        320 *
                                            MediaQuery.textScalerOf(c).scale(1)
                                ? 2
                                : 1;
                            Widget result(int i) {
                              final m = visible![i];
                              final color = markerHex(m['color'] as String?);
                              return Card.filled(
                                margin: const EdgeInsets.only(bottom: 3),
                                clipBehavior: Clip.antiAlias,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    _corner(c, columns == 2 ? 16 : 10),
                                  ),
                                ),
                                child: InkWell(
                                  onTap: () {
                                    s.send('match', value: m);
                                    Navigator.popUntil(
                                      ctx,
                                      (route) => route.isFirst,
                                    );
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Row(
                                          children: [
                                            if (highlights) ...[
                                              _markerDot(c, color),
                                              const SizedBox(width: 6),
                                            ],
                                            Expanded(
                                              child: Text(
                                                "${location(m)} · ${highlights ? tr(c, markerName(color)) : '${_it(c, 'Risultato', 'Match')} ${i + 1}'}",
                                                style: Theme.of(c)
                                                    .textTheme
                                                    .labelMedium
                                                    ?.copyWith(
                                                      color: colors(c).primary,
                                                    ),
                                              ),
                                            ),
                                            const Icon(
                                              Icons.chevron_right,
                                              size: 18,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 5),
                                        Text.rich(
                                          TextSpan(
                                            children: [
                                              TextSpan(text: m.str('before')),
                                              TextSpan(
                                                text: m.str('match'),
                                                style: TextStyle(
                                                  color: colors(c).primary,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              TextSpan(text: m.str('after')),
                                            ],
                                          ),
                                          maxLines: highlights ? null : 2,
                                          overflow: highlights
                                              ? null
                                              : TextOverflow.ellipsis,
                                          style: highlights
                                              ? Theme.of(c).textTheme.bodyMedium
                                              : Theme.of(c).textTheme.bodyLarge
                                                    ?.copyWith(
                                                      fontFamily:
                                                          'Instrument Serif',
                                                    ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }

                            return ListView.builder(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              key: ValueKey((selected, term)),
                              itemCount:
                                  ((visible?.length ?? 0) + columns - 1) ~/
                                  columns,
                              itemBuilder: (context, i) => columns == 1
                                  ? result(i)
                                  : IntrinsicHeight(
                                      child: Row(
                                        spacing: 6,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(child: result(i * 2)),
                                          Expanded(
                                            child: i * 2 + 1 < visible!.length
                                                ? result(i * 2 + 1)
                                                : const SizedBox.shrink(),
                                          ),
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
            ),
          ],
        ),
      );
    },
  );

  if (highlights) {
    showModalBottomSheet<void>(
      context: c,
      showDragHandle: false,
      clipBehavior: Clip.antiAlias,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _illustratedPanel(ctx, _Motif.pages, panel(ctx)),
    );
    return;
  }

  // A full-height bottom sheet would sweep a light surface up behind the
  // keyboard. Fade a stationary page, retaining the reader's local theme.
  final nav = Navigator.of(c);
  final themes = InheritedTheme.capture(from: c, to: nav.context);
  final surface = colors(c).surface;
  nav.push<void>(
    PageRouteBuilder<void>(
      transitionDuration: _motion(c, 160),
      reverseTransitionDuration: _motion(c, 120),
      pageBuilder: (_, _, _) => themes.wrap(
        Material(
          key: const ValueKey('book-search'),
          color: surface,
          child: SafeArea(
            top: false,
            bottom: false,
            child: Builder(builder: panel),
          ),
        ),
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}
