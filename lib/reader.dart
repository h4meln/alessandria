part of 'main.dart';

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
    final label = unavailable
        ? 'Paused · No verified timing'
        : buffering
        ? 'Matching ahead'
        : attempt == 0
        ? 'Waiting for device resources'
        : passage
        ? 'Paused · Matching audio…'
        : attempt == 1
        ? 'Checking audio…'
        : 'Finding the selected word…';
    return Material(
      color: colors(context).surfaceContainerHigh,
      elevation: 3,
      borderRadius: BorderRadius.circular(24),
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
                      ? "${tr(context, label)} · ${audio.integer('bufferSeconds')} s"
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
  Widget build(BuildContext context) {
    final r = s.reader;
    final ready = r.flag('ready');
    final doc = s is NativeSession ? (s as NativeSession).doc : null;
    final pageLabel = readerPageLabel(r, doc);
    final showing = r.flag('chrome');
    final drawing = r.str('tool', 'read') != 'read';
    final linked = r['linked'] != null;
    final bar = colors(context).surfaceContainer;
    final height = MediaQuery.sizeOf(context).height;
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
          PositionedDirectional(
            top: 4,
            end: 4,
            child: SafeArea(
              child: IconButton.filledTonal(
                tooltip: tr(context, 'Show drawing tools'),
                icon: const Icon(Icons.keyboard_arrow_up_rounded),
                onPressed: () => s.send('chrome', value: true),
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
            child: SizedBox(
              height: kToolbarHeight + MediaQuery.paddingOf(context).top,
              child: AppBar(
                backgroundColor: bar,
                leading: action(
                  'Library',
                  Icons.arrow_back,
                  () => s.send('close'),
                ),
                titleSpacing: 0,
                title: Text(
                  r.str('title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                actions: [
                  if (ready && r.flag('text'))
                    action(
                      'Appearance',
                      Icons.text_fields_rounded,
                      () => appearance(context, s),
                    ),
                  if (ready)
                    action(
                      r.flag('marked') ? 'Remove bookmark' : 'Add bookmark',
                      r.flag('marked')
                          ? Icons.bookmark
                          : Icons.bookmark_outline,
                      () => s.send('bookmark'),
                    ),
                  action(
                    'Hide controls',
                    Icons.keyboard_arrow_down_rounded,
                    () => s.send('chrome', value: false),
                  ),
                ],
              ),
            ),
          ),
          if (ready)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: BottomSheet(
                backgroundColor: drawing ? Colors.transparent : bar,
                elevation: drawing ? 0 : null,
                clipBehavior: drawing ? Clip.none : null,
                enableDrag: false,
                showDragHandle: false,
                onClosing: () => s.send('chrome', value: false),
                builder: (_) => SafeArea(
                  top: false,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: height * .66),
                    child: SingleChildScrollView(
                      clipBehavior: drawing && height > 360
                          ? Clip.none
                          : Clip.hardEdge,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      child: drawing
                          ? inkControls(context, s)
                          : Column(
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
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                    action(
                                      'Previous page',
                                      Icons.chevron_left,
                                      () => s.send('turnPage', value: false),
                                    ),
                                    Flexible(
                                      child: TextButton(
                                        onPressed: () => pages(context, s),
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(pageLabel, maxLines: 1),
                                        ),
                                      ),
                                    ),
                                    action(
                                      'Next page',
                                      Icons.chevron_right,
                                      () => s.send('turnPage', value: true),
                                    ),
                                    if (r.flag('text'))
                                      action(
                                        'Find in book',
                                        Icons.search,
                                        () => findInBook(context, s),
                                      ),
                                    action(
                                      'Drawing tools',
                                      Icons.draw_outlined,
                                      () => s.send('tool', value: 'pen'),
                                    ),
                                    action(
                                      'Reading tools',
                                      Icons.more_horiz,
                                      () => readerMenu(context, s),
                                    ),
                                  ],
                                ),
                              ],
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

void readerMenu(BuildContext c, Session s) {
  final r = s.reader;
  sheet(
    c,
    'Reading tools',
    (ctx) => [
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final (id, title) in const [
            ('width', 'Fit width'),
            ('page', 'Fit page'),
            ('spread', 'Two pages'),
          ])
            _choice(
              label: Text(title),
              selected: r.str('layout', 'width') == id,
              onSelected: (_) {
                s.send('layout', value: id);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
      const SizedBox(height: 12),
      group(ctx, [
        tile(
          Icons.bookmarks_outlined,
          'Bookmarks and pages',
          () => pages(ctx, s),
        ),
        if (r.flag('text')) ...[
          tile(
            Icons.format_color_fill_outlined,
            tr(ctx, 'Highlighted phrases'),
            () => findInBook(ctx, s, highlights: true),
          ),
          tile(Icons.edit_note, 'Edit page text', () {
            Navigator.pop(ctx);
            s.send('editPage');
          }),
        ],
        if (canNarrate(r))
          tile(
            Icons.headphones_rounded,
            r['linked'] == null ? 'Link an audiobook' : 'Linked audiobook',
            () => linkRecording(ctx, s, s.byId[r['id']] ?? r),
            info: s.byId[r['linked']]?.str('title'),
          ),
        if (r['linked'] != null) ...[
          tile(Icons.file_open_outlined, 'Import word timings', () {
            Navigator.pop(ctx);
            s.send('alignment');
          }),
          if (!s.audio.value.flag('busy'))
            tile(Icons.graphic_eq, 'Transcribe on device', () {
              Navigator.pop(ctx);
              s.send('transcribe');
            }),
          const Padding(
            padding: EdgeInsets.all(14),
            child: Text(
              'Double-tap a word to play from there. Tap once to show or hide controls.',
            ),
          ),
        ],
        tile(Icons.tune, 'Settings', () => settings(ctx, s)),
      ]),
    ],
  );
}

void appearance(BuildContext context, Session s) {
  sheet(context, 'Page appearance', (c) {
    final r = s.reader;
    final font = r.str('readingFont', 'default');
    final size = r.integer('readingSize', 100);
    return [
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final (id, title) in const [
            ('default', 'Auto'),
            ('serif', 'Serif'),
            ('sans', 'Sans'),
          ])
            _choice(
              label: Text(title),
              selected: font == id,
              onSelected: (_) => s.send('appearance', value: id),
            ),
        ],
      ),
      const SizedBox(height: 12),
      group(c, [
        ListTile(
          title: const Text('Text size'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              action(
                'Smaller',
                Icons.remove,
                size <= 80
                    ? null
                    : () => s.send('appearance', value: 'text-smaller'),
              ),
              Text('$size%'),
              action(
                'Larger',
                Icons.add,
                size >= 150
                    ? null
                    : () => s.send('appearance', value: 'text-larger'),
              ),
            ],
          ),
        ),
        toggle(s, 'whitePage', 'White reading pages'),
        toggle(s, 'night', 'Warm night colors'),
      ]),
      eyebrow('Line spacing'),
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final (value, title) in const [
            (1.4, 'Tight'),
            (1.65, 'Normal'),
            (1.9, 'Wide'),
          ])
            _choice(
              label: Text(title),
              selected: r.number('readingLeading', 1.65) == value,
              onSelected: (_) =>
                  s.send('appearance', id: 'line-spacing', value: value),
            ),
        ],
      ),
      eyebrow('Side margins'),
      Scrub(
        r.number('readingMarginX', 20),
        0,
        64,
        16,
        (v) => s.send('appearance', id: 'reading-margin-x', value: v),
        preview: (v) => s.send('previewMargin', id: 'readingMarginX', value: v),
      ),
      eyebrow('Top and bottom margins'),
      Scrub(
        r.number('readingMarginY', 36),
        0,
        80,
        20,
        (v) => s.send('appearance', id: 'reading-margin-y', value: v),
        preview: (v) => s.send('previewMargin', id: 'readingMarginY', value: v),
      ),
    ];
  }, listen: s);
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

class _InkTool extends StatelessWidget {
  const _InkTool(this.tool, this.selected, this.choose);
  final String tool;
  final bool selected;
  final VoidCallback choose;

  @override
  Widget build(BuildContext context) {
    final scheme = colors(context);
    final height = selected ? 82.0 : 60.0;
    Widget image({Color? color}) => Image.asset(
      'assets/tools/$tool.png',
      width: 34,
      height: height,
      cacheHeight: 246,
      color: color,
      excludeFromSemantics: true,
    );
    return IconButton(
      tooltip: tool,
      isSelected: selected,
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(48, 120),
        overlayColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
      ),
      onPressed: choose,
      icon: SizedBox(
        width: 48,
        height: 120,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            // The mask extends the same material above the rim, following
            // the actual transparent tool silhouette. No animated fill.
            if (selected)
              Positioned(
                top: 8,
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.dilate(radiusX: 6, radiusY: 6),
                  child: image(color: scheme.surfaceContainer),
                ),
              ),
            Positioned(
              top: selected ? 8 : 46,
              child: KeyedSubtree(key: ValueKey('tool-$tool'), child: image()),
            ),
            if (selected)
              Positioned(
                bottom: 8,
                child: Container(
                  width: 28,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Widget inkControls(BuildContext c, Session s) {
  final r = s.reader;
  return Stack(
    children: [
      Positioned.fill(
        top: 36,
        child: Material(
          key: const ValueKey('ink-case'),
          color: colors(c).surfaceContainer,
          borderRadius: BorderRadius.circular(28),
        ),
      ),
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final tool in const ['pen', 'pencil', 'marker', 'eraser'])
                Expanded(
                  child: _InkTool(
                    tool,
                    r['tool'] == tool,
                    () => s.send('tool', value: tool),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 36),
                child: action('Undo stroke', Icons.undo, () => s.send('undo')),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 36),
                child: action(
                  'Finish drawing',
                  Icons.check,
                  () => s.send('tool', value: 'read'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 8),
            child: Row(
              children: [
                action(
                  'Ink color',
                  Icons.palette_outlined,
                  () => sheet(
                    c,
                    'Ink color',
                    (ctx) => [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final color in [
                            'b64f34',
                            'ecbc40',
                            '89b35d',
                            '3d8969',
                            '4874ad',
                            '944f95',
                            'e6799a',
                            '181818',
                            'eeeeee',
                          ])
                            IconButton.filled(
                              isSelected: r['color'] == '#' + color,
                              tooltip: tr(ctx, markerName('#' + color)),
                              style: IconButton.styleFrom(
                                shapeVariant: ButtonShapeVariant.round,
                                side: BorderSide(
                                  color: colors(ctx).outline,
                                  width: 1.5,
                                ),
                                backgroundColor: Color(
                                  int.parse('ff' + color, radix: 16),
                                ),
                              ),
                              onPressed: () {
                                s.send('ink', value: {'color': '#' + color});
                                Navigator.pop(ctx);
                              },
                              icon: const SizedBox.square(dimension: 24),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        initialValue: r.str('color').replaceAll('#', ''),
                        decoration: const InputDecoration(
                          labelText: 'Custom color',
                          prefixText: '#',
                        ),
                        onFieldSubmitted: (v) {
                          if (RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(v)) {
                            s.send('ink', value: {'color': '#' + v});
                            Navigator.pop(ctx);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Scrub(
                    r.number('width', 4),
                    2,
                    32,
                    30,
                    (v) => s.send('ink', value: {'width': v}),
                  ),
                ),
                Text(r.integer('width').toString() + ' px'),
                action(
                  tr(c, 'Hide drawing tools'),
                  Icons.keyboard_arrow_down_rounded,
                  () => s.send('chrome', value: false),
                ),
              ],
            ),
          ),
        ],
      ),
    ],
  );
}

String readerPageLabel(Data r, ReaderDocument? doc) {
  final i = r.integer('page');
  final count = r.integer('count', doc?.pages.length ?? 0);
  if (count < 1) return '—';
  if (doc?.measuring == true) {
    final number = doc!.pageNumber(i);
    return number == null ? '≈${i + 1}' : '$number';
  }
  return '${i + 1} / $count';
}

Future<void> pages(BuildContext c, Session s) async {
  final marks = await s.list('marks');
  if (!c.mounted) return;
  final audio = s.reader['kind'] == 'audio';
  final native = s is NativeSession ? s : null;
  final doc = native?.doc;
  if (doc != null && doc.measuring) doc.prioritizeCount = true;
  try {
    await sheet(c, audio ? 'Audio bookmarks' : 'Go to page', (ctx) {
      final count = s.reader.integer('count', doc?.pages.length ?? 0);
      void jump(int p) {
        if (audio) {
          s.send('seek', value: p);
        } else {
          s.send('page', value: p);
        }
        Navigator.popUntil(ctx, (route) => route.isFirst);
      }

      final pending = doc?.measuring == true;
      final currentMarks = native != null && !audio
          ? ((native.state['marks'] as Data).keys.map(native.markPage).toList()
              ..sort())
          : marks;
      return [
        if (!audio) ...[
          Text(
            readerPageLabel(s.reader, doc),
            style: Theme.of(ctx).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          TextFormField(
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.go,
            decoration: InputDecoration(
              labelText: tr(ctx, 'Page'),
              floatingLabelBehavior: FloatingLabelBehavior.always,
              hintText: tr(ctx, 'Enter page number'),
            ),
            onFieldSubmitted: (v) {
              final p = int.tryParse(v);
              if (p == null || p < 1) return;
              if (doc?.measuring == true) {
                doc!.requestedPage = p - 1;
                Navigator.pop(ctx);
              } else if (p <= count) {
                jump(p - 1);
              }
            },
          ),
          eyebrow('Bookmarks'),
        ],
        if (currentMarks.isEmpty) const Text('No bookmarks yet.'),
        if (!pending)
          for (final m in currentMarks)
            tile(
              Icons.bookmark_border,
              audio ? clock(m) : 'Page ' + (m + 1).toString(),
              () => jump(m),
            ),
      ];
    }, listen: s);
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
  showModalBottomSheet(
    context: c,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (c, set) {
        void search(String value) async {
          final request = ++serial;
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
        return Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            0,
            18,
            MediaQuery.viewInsetsOf(c).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr(c, highlights ? 'Highlighted phrases' : 'Find in book'),
                style: displayType(c, 32),
              ),
              const SizedBox(height: 12),
              if (!highlights)
                SearchBar(
                  autoFocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => term = v,
                  onSubmitted: search,
                  hintText: 'Word or phrase',
                  trailing: [
                    action('Search', Icons.search, () => search(term)),
                  ],
                ),
              if (highlights && counts.isNotEmpty)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final color in <String?>[null, ...counts.keys])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: FilterChip(
                            showCheckmark: false,
                            selected: selected == color,
                            avatar: color == null ? null : _markerDot(c, color),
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
              if (visible != null)
                eyebrow('${visible.length} ${tr(c, 'results')}'),
              Expanded(
                child: ListView.builder(
                  key: ValueKey(selected),
                  itemCount: visible?.length ?? 0,
                  itemBuilder: (context, i) {
                    final m = visible![i];
                    final color = markerHex(m['color'] as String?);
                    return ListTile(
                      title: Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            "${tr(c, 'Page')} ${m.integer('displayPage') + 1}",
                          ),
                          if (highlights)
                            DecoratedBox(
                              decoration: ShapeDecoration(
                                color: colors(c).surfaceContainerHighest,
                                shape: const StadiumBorder(),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _markerDot(c, color),
                                    const SizedBox(width: 6),
                                    Text(
                                      tr(c, markerName(color)),
                                      style: Theme.of(c).textTheme.labelMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Text.rich(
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
                      ),
                      onTap: () {
                        s.send('match', value: m);
                        Navigator.popUntil(ctx, (route) => route.isFirst);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
