part of 'main.dart';

void _phraseActions(BuildContext context, _LeafState view, int offset) {
  final s = view.s, map = view.s.readingMap;
  final section = view.page.section;
  if (map == null || offset < 0) return;
  final t = map.track;
  final word = t.word(section, offset);
  final phrase = map.phrase(word);
  if (phrase == null || t.section(word) != section) return;
  final start = t.starts[phrase.first] - t.bases[section],
      end = t.ends[phrase.last] - t.bases[section];
  if (start < 0 || end > view.section.text.length) return;
  final text = view.section.text.substring(start, end);
  final owner = s.generation;
  sheet(context, 'Phrase', (c) {
    void choose(VoidCallback run) {
      Navigator.pop(c);
      if (s.generation == owner && s.doc == map.doc && s.linked) run();
    }

    return [
      Text(
        text,
        maxLines: 5,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontFamily: 'serif', fontSize: 19, height: 1.45),
      ),
      if (t.rank[word] < 2)
        Text(
          tr(c, 'Estimated timing'),
          style: const TextStyle(
            decoration: TextDecoration.underline,
            decorationStyle: TextDecorationStyle.dotted,
          ),
        ),
      const SizedBox(height: 12),
      ListTile(
        leading: const Icon(Icons.play_arrow_rounded),
        title: Text(tr(c, 'Play from this word')),
        onTap: () =>
            choose(() => s.seekWord(section, offset, hideControls: false)),
      ),
      ListTile(
        leading: const Icon(Icons.repeat_one_rounded),
        title: Text(tr(c, 'Repeat phrase')),
        enabled: map.loop(word) != null,
        onTap: () => choose(() => s.repeatPhrase(word)),
      ),
      ListTile(
        leading: const Icon(Icons.highlight_rounded),
        title: Text(tr(c, 'Highlight phrase')),
        onTap: () => choose(() {
          final ink = s.state['ink'] as Data;
          final strokes = ink.putIfAbsent(section.toString(), () => []) as List;
          strokes.add(<String, dynamic>{
            'anchor': start,
            'tool': 'marker',
            'color': s.prefs.str('color_marker', '#ffcd42'),
            'points': [],
            'ranges': [
              [start, end],
            ],
          });
          s.paintRevision.value++;
          unawaited(s.persist());
        }),
      ),
    ];
  });
}

String _seconds(BuildContext c, double v) {
  if (v == 60) return '1 min';
  final value = v == v.round() ? v.toInt().toString() : v.toString();
  return (Localizations.localeOf(c).languageCode == 'it'
          ? value.replaceAll('.', ',')
          : value) +
      ' s';
}

void _jumpPicker(BuildContext context, Session s) {
  final jumps = ReaderJumps(s.prefs);
  var explainMinimum = false;
  _task<void>(
    context,
    'Choose jumps',
    (ctx) => [
      StatefulBuilder(
        builder: (c, rebuild) {
          void change(VoidCallback apply) {
            rebuild(() {
              explainMinimum = false;
              apply();
            });
            s.setPref('readerJumps', jumps.toJson());
          }

          Widget title(String name) => Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 4),
            child: Text(
              '${tr(c, name)}   ${jumps.steps.where((v) => (v.seconds != null) == (name == "Time")).length} / 2',
              style: Theme.of(c).textTheme.titleSmall?.copyWith(
                color: colors(c).primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
          final palette = _ReaderPalette.of(c);
          Widget chip(JumpStep v, {bool first = false, bool last = false}) {
            final selected = jumps.steps.contains(v);
            return FilterChip(
              visualDensity: VisualDensity.standard,
              // Reserve equal space in either state so checking a step never
              // pushes its neighbors to another row.
              showCheckmark: false,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadiusDirectional.horizontal(
                  start: Radius.circular(first || selected ? 32 : 8),
                  end: Radius.circular(last || selected ? 32 : 8),
                ),
              ),
              labelPadding: const EdgeInsets.symmetric(horizontal: 1),
              label: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.max,
                children: [
                  if (selected) ...[
                    Icon(Icons.check_rounded, size: 16, color: palette.ink),
                    const SizedBox(width: 4),
                  ] else
                    const SizedBox(width: 10),
                  Flexible(child: Text(v.label(c))),
                  if (!selected) const SizedBox(width: 10),
                ],
              ),
              selected: selected,
              onSelected: !jumps.canToggle(v)
                  ? null
                  : (_) {
                      if (selected && !jumps.precision) {
                        rebuild(() => explainMinimum = true);
                        return;
                      }
                      change(() => jumps.toggle(v));
                    },
              labelStyle: TextStyle(
                color: selected ? palette.ink : null,
                fontWeight: FontWeight.w600,
              ),
              color: WidgetStateProperty.resolveWith(
                (states) =>
                    states.contains(WidgetState.selected) ? palette.tone : null,
              ),
            );
          }

          return Theme(
            data: Theme.of(c),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _JumpPreview(jumps, palette),
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  // Size for the longest localized hint, including large text.
                  child: Stack(
                    children: [
                      for (final (message, visible) in [
                        (
                          'Choose another step before removing this one.',
                          explainMinimum,
                        ),
                        (
                          'Choose up to two time steps and two text steps.',
                          !explainMinimum,
                        ),
                      ])
                        Visibility(
                          visible: visible,
                          maintainSize: true,
                          maintainAnimation: true,
                          maintainState: true,
                          child: Text(tr(c, message)),
                        ),
                    ],
                  ),
                ),
                title('Time'),
                for (final group in [
                  JumpStep.values.where((v) => v.seconds != null).take(4),
                  JumpStep.values.where((v) => v.seconds != null).skip(4),
                ])
                  Row(
                    spacing: 2,
                    children: [
                      for (final v in group)
                        Expanded(
                          child: chip(
                            v,
                            first: v == group.first,
                            last: v == group.last,
                          ),
                        ),
                    ],
                  ),
                title('Text'),
                Row(
                  spacing: 2,
                  children: [
                    for (final v in JumpStep.values)
                      if (v.unit != null)
                        Expanded(
                          child: chip(
                            v,
                            first: v == JumpStep.word,
                            last: v == JumpStep.page,
                          ),
                        ),
                  ],
                ),
                const SizedBox(height: 10),
                Material(
                  color: colors(c).surfaceContainer,
                  borderRadius: BorderRadius.circular(_corner(c, 20)),
                  clipBehavior: Clip.antiAlias,
                  child: SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 3,
                    ),
                    title: Text(tr(c, 'Compact mode')),
                    subtitle: Text(
                      tr(c, 'When one step is selected, use a single row.'),
                    ),
                    value: jumps.compact,
                    onChanged: (v) => change(() => jumps.compact = v),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    c,
                    s.reader['kind'] == 'audio'
                        ? 'The player uses timed transcript lines for Phrase. Word and Page require Read along. Without matching text, the player uses a time step.'
                        : 'Words need verified timings. Dotted underlines indicate estimates.',
                  ),
                  style: Theme.of(c).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(c),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(tr(c, 'Done')),
                ),
              ],
            ),
          );
        },
      ),
    ],
    overlay: true,
  );
}

void _linkedTranscript(BuildContext context, Session s) {
  final id = s.reader['linked'];
  sheet(context, 'Transcription', (c) {
    final a = s.audio.value;
    if (id != a['id']) return const [SizedBox.shrink()];
    final native = s is NativeSession ? s : null;
    final map = native?.readingMap, word = native?.spokenWord ?? -1;
    final loop = map?.loop(word);
    final busy = a.flag('busy'), paused = a.flag('workPaused');
    return [
      if (a.integer('segments') > 0)
        SizedBox(
          height: MediaQuery.sizeOf(c).height * .44,
          child: Transcript(s, a, key: ValueKey(id)),
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(
            a.str('preview').isNotEmpty
                ? a.str('preview')
                : tr(c, 'No transcript yet'),
          ),
        ),
      if (native != null && loop != null)
        FilledButton.tonalIcon(
          onPressed: () {
            Navigator.pop(c);
            native.repeatPhrase(word);
          },
          icon: const Icon(Icons.repeat_one_rounded),
          label: Text(tr(c, 'Repeat phrase')),
        ),
      if (busy || paused)
        ListTile(
          leading: Icon(
            paused ? Icons.play_circle_outline : Icons.pause_circle_outline,
          ),
          title: Text(
            tr(c, paused ? 'Resume transcription' : 'Pause transcription'),
          ),
          subtitle: Text(tr(c, a.str('status', a.str('label')))),
          onTap: () => s.send('pauseWork'),
        )
      else if (a.integer('segments') == 0)
        ListTile(
          leading: const Icon(Icons.graphic_eq),
          title: Text(tr(c, 'Transcribe on device')),
          onTap: () {
            Navigator.pop(c);
            s.send('transcribe');
          },
        ),
    ];
  }, listen: s.audio);
}

class _JumpPreview extends StatelessWidget {
  const _JumpPreview(this.jumps, this.palette);
  final ReaderJumps jumps;
  final _ReaderPalette palette;
  @override
  Widget build(BuildContext c) {
    final title = jumps.split
        ? 'Split controls'
        : jumps.precision
        ? 'Precision'
        : jumps.quiet
        ? 'Quiet dock'
        : 'Standard controls';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: 40 + MediaQuery.textScalerOf(c).scale(22),
          ),
          child: Center(
            child: ExcludeSemantics(
              child: AnimatedSwitcher(
                duration: _motion(c, 200),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: KeyedSubtree(
                  key: ValueKey(jumps.steps.map((v) => v.name).join() + title),
                  child: _jumpSample(c, jumps.steps, compact: jumps.quiet),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          tr(c, title),
          style: Theme.of(c).textTheme.labelLarge
              ?.copyWith(color: palette.accent),
        ),
      ],
    );
  }
}

class _LinkedDock extends StatefulWidget {
  const _LinkedDock(this.session, this.audio, {super.key});
  final Session session;
  final Data audio;
  @override
  State<_LinkedDock> createState() => _LinkedDockState();
}

class _LinkedDockState extends State<_LinkedDock> {
  Session get s => widget.session;
  NativeSession? get native => s is NativeSession ? s as NativeSession : null;
  Data get a => widget.audio;
  double? preview;
  double get duration => a.number('duration');
  double get time => preview ?? a.number('time');
  bool get paused => a.flag('paused');
  late bool folded;
  late _Style screen;
  int? lastLayout;
  void fold() {
    setState(() => folded = !folded);
    if (!screen.raw.containsKey('layout'))
      s.setPref('readerDockFolded', folded);
  }

  @override
  Widget build(BuildContext context) {
    final style = _ScreenStyle.of(context) ?? _Style(_Area.reader, s);
    screen = style;
    if (style.layout != lastLayout) {
      folded = style.layout != 1;
      lastLayout = style.layout;
    }
    final along = style.layout == 2;
    final choices = ReaderJumps(s.prefs);
    final palette = _ReaderPalette.of(context);
    return Theme(
      data: Theme.of(context),
      child: Builder(
        builder: (c) {
          final id = a.str('id');
          Widget play(double size) => _playButton(
            s,
            id,
            paused,
            diameter: size,
            tonalTransport: !folded,
            size: size >= 76
                ? ButtonSizeVariant.large
                : ButtonSizeVariant.medium,
          );
          final map = native?.readingMap;
          final status = choices.hasText && map == null
              ? 'Text jumps need word timings.'
              : map?.doc.measuring == true &&
                    choices.steps.contains(JumpStep.page)
              ? 'Page jumps are available after pagination.'
              : null;
          final viewport = MediaQuery.sizeOf(c);
          final landscape = viewport.height < 520 && viewport.width >= 560;
          final content = folded && along
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr(c, 'Read along') + ' · ' + clock(time),
                            style: Theme.of(c).textTheme.titleSmall,
                          ),
                        ),
                        action(
                          tr(c, 'Fine seek'),
                          Icons.av_timer_rounded,
                          () => _fineSeek(c, s),
                        ),
                        action(tr(c, 'Expand audio'), Icons.expand_less, fold),
                      ],
                    ),
                    _buttons(c, choices, map, play, palette, along: true),
                    if (map != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 16,
                          children: [
                            for (final estimated in [false, true])
                              Text(
                                tr(c, estimated ? 'Estimated' : 'Verified'),
                                style: Theme.of(c).textTheme.labelSmall
                                    ?.copyWith(
                                      decoration: TextDecoration.underline,
                                      decorationStyle: estimated
                                          ? TextDecorationStyle.dotted
                                          : TextDecorationStyle.solid,
                                    ),
                              ),
                          ],
                        ),
                      ),
                    if (duration > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: LinearProgressIndicator(
                          value: (time / duration).clamp(0, 1),
                        ),
                      ),
                  ],
                )
              : folded
              ? _MiniTransport(
                  s,
                  a,
                  open: fold,
                  speed: style.compact
                      ? action(
                          tr(c, 'Fine seek'),
                          Icons.av_timer_rounded,
                          () => _fineSeek(c, s),
                        )
                      : _rate(c),
                  trailing: action(
                    tr(c, 'Expand audio'),
                    Icons.expand_less,
                    fold,
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (landscape)
                      Row(
                        children: [
                          Expanded(child: _timeline(c, choices)),
                          SizedBox(
                            width: MediaQuery.textScalerOf(c).scale(14) > 21
                                ? 254
                                : 230,
                            child: _head(c, choices),
                          ),
                        ],
                      )
                    else
                      _timeline(c, choices),
                    if (!landscape) const SizedBox(height: 4),
                    _buttons(c, choices, map, play, palette),
                    if (!landscape) _head(c, choices),
                    if (status != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          tr(c, status),
                          textAlign: TextAlign.center,
                          style: Theme.of(c).textTheme.bodySmall,
                        ),
                      ),
                    if (a.flag('busy') || a.flag('workPaused'))
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              a.flag('workPaused')
                                  ? tr(c, 'Transcription paused')
                                  : tr(c, a.str('status', a.str('label'))),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          action(
                            tr(
                              c,
                              a.flag('workPaused')
                                  ? 'Resume transcription'
                                  : 'Pause transcription',
                            ),
                            a.flag('workPaused')
                                ? Icons.play_circle_outline
                                : Icons.pause_circle_outline,
                            () => s.send('pauseWork'),
                          ),
                        ],
                      ),
                  ],
                );
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (native?.repeatRange != null)
                TextButton.icon(
                  onPressed: native!.endRepeat,
                  icon: const Icon(Icons.repeat_one_rounded),
                  label: Text(tr(c, 'End repeat')),
                )
              else if (map != null && !native!.following)
                _rejoin(c, map),
              Card.filled(
                margin: EdgeInsets.symmetric(vertical: landscape ? 1 : 5),
                color: style.paper ? colors(context).surface : palette.panel,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    _radius(s) * (folded ? .64 : .74),
                  ),
                ),
                child: CustomPaint(
                  painter: style.paper
                      ? null
                      : _ListeningSky(palette.accent, folded),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      10,
                      folded ? 8 : 2,
                      10,
                      folded ? 10 : 4,
                    ),
                    child: _resize(
                      duration: _motion(c, 300),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.bottomCenter,
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(folded),
                        duration: _motion(c, 280),
                        tween: Tween(begin: 0, end: 1),
                        curve: folded
                            ? Curves.easeOut
                            : const Interval(.35, 1, curve: Curves.easeOut),
                        builder: (c, amount, child) =>
                            Opacity(opacity: amount, child: child),
                        child: DefaultTextStyle.merge(
                          style: TextStyle(color: palette.ink),
                          child: content,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _rejoin(BuildContext c, ReadingMap map) {
    final n = native!;
    final i = map.firstWord(s.reader.integer('page'));
    return OverflowBar(
      alignment: MainAxisAlignment.spaceEvenly,
      overflowAlignment: OverflowBarAlignment.center,
      children: [
        FilledButton.tonalIcon(
          onPressed: n.spokenWord < 0 ? null : n.followAudio,
          icon: const Icon(Icons.headphones_rounded, size: 18),
          label: Text(tr(c, 'Follow narration')),
        ),
        TextButton.icon(
          onPressed: i == null
              ? null
              : () {
                  final t = n.timing;
                  if (t != map.track) return;
                  final section = t!.section(i);
                  n.seekWord(
                    section,
                    t.starts[i] - t.bases[section],
                    hideControls: false,
                  );
                },
          icon: const Icon(Icons.play_arrow_rounded, size: 18),
          label: Text(tr(c, 'Play from this passage')),
        ),
      ],
    );
  }

  Widget _rate(BuildContext c) {
    final v = a.number('rate', 1);
    return Tooltip(
      message: tr(c, 'Playback speed'),
      child: TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 3),
        ),
        onPressed: () => _speedPicker(c, s, v),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors(c).surface,
            borderRadius: BorderRadius.circular(_corner(c, 11)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _rateLabel(v),
                maxLines: 1,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _head(BuildContext c, ReaderJumps jumps) => LayoutBuilder(
    builder: (ctx, bounds) {
      final small =
          bounds.maxWidth < 298 || MediaQuery.textScalerOf(c).scale(14) > 17;
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (small)
            action(
              tr(c, 'Transcript'),
              Icons.subtitles_outlined,
              () => _linkedTranscript(c, s),
            )
          else
            Expanded(
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: AlignmentDirectional.centerStart,
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => _linkedTranscript(c, s),
                icon: const Icon(Icons.subtitles_outlined),
                label: Text(
                  tr(c, 'Transcript'),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ),
          if (small) Flexible(child: _rate(c)) else _rate(c),
          if (small || jumps.quiet)
            action(
              tr(c, 'Customize jumps'),
              Icons.tune_rounded,
              () => _jumpPicker(c, s),
            )
          else
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(48, 48),
              ),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: Text(tr(c, 'Jumps')),
              onPressed: () => _jumpPicker(c, s),
            ),
          action(tr(c, 'Collapse audio'), Icons.expand_more_rounded, fold),
        ],
      );
    },
  );

  // Reveal the destination without committing the seek until release. Use
  // only the active book's offsets and never sample text from another section.
  ({String label, bool estimated})? _scrubLabel(ReadingMap? map) {
    final at = preview;
    if (at == null || map == null) return null;
    final t = map.track;
    final i = t.at((at * 1000).round());
    if (i < 0 || i >= t.times.length) return null;
    final section = t.section(i);
    if (section < 0 || section >= map.doc.sections.length) return null;
    final text = map.doc.sections[section].text;
    final start = t.starts[i] - t.bases[section];
    final end = t.ends[i] - t.bases[section];
    if (start < 0 || start >= end || end > text.length) return null;
    return (label: text.substring(start, end), estimated: t.rank[i] < 2);
  }

  Widget _timeline(BuildContext c, ReaderJumps jumps) {
    final available = duration > 0;
    final pos = available ? time.clamp(0.0, duration).toDouble() : time;
    final n = native, word = n?.spokenWord ?? -1;
    final sample = _scrubLabel(n?.readingMap);
    final estimated = word >= 0 && n!.timing!.rank[word] < 2;
    final dotted = sample?.estimated ?? estimated;
    final cs = colors(c);
    final label = Theme.of(c).textTheme.labelMediumEmphasized?.copyWith(
      color: preview == null ? cs.onSurface : cs.primary,
      fontFeatures: const [ui.FontFeature.tabularFigures()],
    );
    final elapsed = Tooltip(
      message: tr(c, 'Fine seek'),
      child: InkWell(
        onTap: () => _fineSeek(c, s),
        borderRadius: BorderRadius.circular(_corner(c, 12)),
        child: Container(
          alignment: AlignmentDirectional.centerStart,
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_elapsed(c, pos, jumps), maxLines: 1, style: label),
          ),
        ),
      ),
    );
    final end = available
        ? _EndTime(duration, pos, a.number('rate', 1))
        : Text(tr(c, 'Duration pending'), style: label);
    final track = available
        ? _seekTrack(
            c,
            s,
            pos,
            duration,
            !paused && preview == null,
            (v) => setState(() => preview = v),
            (v) {
              if (a['id'] == s.audio.value['id']) s.send('seek', value: v);
              setState(() => preview = null);
            },
          )
        : null;
    final status =
        sample?.label ??
        tr(
          c,
          estimated
              ? 'Estimated timing'
              : paused
              ? 'Paused'
              : 'Playing',
        );
    final statusStyle = Theme.of(c).textTheme.labelMedium?.copyWith(
      color: cs.primary,
      decoration: dotted ? TextDecoration.underline : TextDecoration.none,
      decorationStyle: dotted
          ? TextDecorationStyle.dotted
          : TextDecorationStyle.solid,
    );
    return LayoutBuilder(
      builder: (c, box) {
        // A genuinely smaller transport for a single step, except when the
        // full-width track is needed for an estimate or a very long timestamp.
        final inline =
            (jumps.quiet ||
                screen.compact ||
                MediaQuery.sizeOf(c).height < 520) &&
            !estimated &&
            track != null &&
            box.maxWidth >=
                (MediaQuery.textScalerOf(c).scale(14) > 17 ? 310 : 282) &&
            duration < 36000;
        if (inline)
          return Row(
            children: [
              elapsed,
              Expanded(child: track),
              end,
            ],
          );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Row(
                children: [
                  Flexible(flex: 3, fit: FlexFit.tight, child: elapsed),
                  Flexible(
                    flex: 4,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (box.maxWidth > 300 &&
                            MediaQuery.textScalerOf(c).scale(14) < 21) ...[
                          Icon(
                            dotted
                                ? Icons.schedule_rounded
                                : sample != null
                                ? Icons.menu_book_outlined
                                : paused
                                ? Icons.headphones_rounded
                                : Icons.graphic_eq_rounded,
                            color: cs.primary,
                            size: 16,
                          ),
                          const SizedBox(width: 5),
                        ],
                        Flexible(
                          child: Semantics(
                            label: dotted ? tr(c, 'Estimated timing') : null,
                            child: Text(
                              status,
                              key: ValueKey(
                                sample == null ? 'audio-state' : 'scrub-word',
                              ),
                              style: statusStyle,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    flex: 3,
                    fit: FlexFit.tight,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: end,
                    ),
                  ),
                ],
              ),
            ),
            if (track != null) track,
          ],
        );
      },
    );
  }

  Widget _buttons(
    BuildContext c,
    ReaderJumps j,
    ReadingMap? map,
    Widget Function(double) play,
    _ReaderPalette p, {
    bool along = false,
  }) {
    // If timings are missing keep an explicit time fallback reachable.
    final steps = map == null && j.steps.every((e) => e.unit != null)
        ? [j.fallback]
        : j.steps;
    final current = native?.spokenWord ?? -1;
    final available = duration > 0;
    final scale = MediaQuery.textScalerOf(c).scale(14) / 14;
    Widget step(
      int sign, {
      double? seconds,
      TextJump? unit,
      bool narrow = false,
      bool arrowOnly = false,
      BorderRadius? split,
      bool wide = false,
    }) {
      final back = sign < 0;
      final isTime = seconds != null;
      final point = isTime
          ? null
          : map?.target(current, unit!, sign, clockMs: native?.sample);
      final pos = isTime
          ? (time + sign * seconds)
                .clamp(0.0, math.max(0.0, duration))
                .toDouble()
          : null;
      final enabled =
          available &&
          (isTime ? pos != time : point != null && point.ms <= duration * 1000);
      final label = isTime ? _seconds(c, seconds) : tr(c, unit!.label);
      final approximate = point?.estimated == true;
      final tooltip =
          tr(c, back ? 'Back by' : 'Forward by') +
          ' ' +
          label +
          (approximate ? ' · ' + tr(c, 'Estimated timing') : '');
      final kind = JumpStep.values.firstWhere(
        (step) => isTime ? step.seconds == seconds : step.unit == unit,
      );
      final icon = _jumpIcon(
        kind,
        back,
        size: arrowOnly
            ? 24
            : narrow
            ? 18
            : 20,
      );
      final text = Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: narrow ? 12 : 14,
          fontWeight: FontWeight.w700,
          decoration: approximate ? TextDecoration.underline : null,
          decorationStyle: approximate ? TextDecorationStyle.dotted : null,
        ),
      );

      return Tooltip(
        message: tooltip,
        child: Semantics(
          label: tooltip,
          excludeSemantics: false,
          child: _JumpButton(
            direction: sign,
            controlKey: ValueKey('linked-${kind.name}-$sign'),
            onPressed: !enabled
                ? null
                : () {
                    final latest = s.audio.value;
                    if (latest['id'] != a['id'] || preview != null) return;
                    if (isTime) {
                      final now = latest.number('time');
                      final target = (now + sign * seconds)
                          .clamp(0.0, duration)
                          .toDouble();
                      if (target != now) s.send('seek', value: target);
                    } else if (point != null) {
                      final n = native!;
                      final currentTarget = n.readingMap?.target(
                        n.spokenWord,
                        unit!,
                        sign,
                        clockMs: n.sample,
                      );
                      if (currentTarget != null &&
                          currentTarget.ms <= duration * 1000)
                        n.jumpAudio(currentTarget);
                    }
                  },
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius:
                    split ??
                    _jumpCorners(
                      c,
                      back: back,
                      pair: narrow,
                      outer: isTime
                          ? steps.last.seconds == seconds
                          : steps.last.unit == unit,
                      small: arrowOnly,
                    ),
              ),
              foregroundColor: isTime
                  ? (split == null ? p.ink : colors(c).primary)
                  : colors(c).onPrimaryContainer,
              backgroundColor: isTime
                  ? (split == null ? p.tone : colors(c).surface)
                  : colors(c).primaryContainer,
              minimumSize: Size(48, arrowOnly || split != null ? 48 : 68),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
            ),
            child: ExcludeSemantics(
              child: split != null
                  ? _splitLabel(c, kind, sign, text, wide: wide)
                  : arrowOnly
                  ? along || j.quiet
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            textDirection: sign < 0
                                ? TextDirection.ltr
                                : TextDirection.rtl,
                            children: [
                              icon,
                              const SizedBox(width: 4),
                              Flexible(child: text),
                            ],
                          )
                        : icon
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [icon, const SizedBox(height: 4), text],
                    ),
            ),
          ),
        ),
      );
    }

    if (steps.length > 2)
      return _splitTransport(
        c,
        steps,
        play(62),
        (v, sign, corners, wide) => step(
          sign,
          seconds: v.seconds,
          unit: v.unit,
          split: corners,
          wide: wide,
          narrow: true,
        ),
      );
    Widget control(int sign, JumpStep v, {bool narrow = false}) =>
        step(sign, seconds: v.seconds, unit: v.unit, narrow: narrow);
    return LayoutBuilder(
      builder: (ctx, b) {
        final width = b.maxWidth;
        final largeText = scale > 1.28;
        if (along) {
          Widget side(int sign) => Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final v in steps)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: SizedBox(
                      width: double.infinity,
                      child: step(
                        sign,
                        seconds: v.seconds,
                        unit: v.unit,
                        arrowOnly: true,
                      ),
                    ),
                  ),
              ],
            ),
          );
          return Row(spacing: 8, children: [side(-1), play(56), side(1)]);
        }
        if (j.quiet) {
          final chosen = steps.single;
          Widget arrow(int sign) => Expanded(
            child: step(
              sign,
              seconds: chosen.seconds,
              unit: chosen.unit,
              arrowOnly: true,
            ),
          );
          return Row(spacing: 6, children: [arrow(-1), play(54), arrow(1)]);
        }
        final pair = steps.length == 2;
        final stack =
            pair && (width < 278 || largeText || width < 320 && scale > 1.04);
        Widget side(int sign) {
          if (!pair) return Expanded(child: control(sign, steps.single));
          if (stack) {
            return Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  control(sign, steps.first),
                  const SizedBox(height: 4),
                  control(sign, steps.last),
                ],
              ),
            );
          }
          return Expanded(
            child: Row(
              children: [
                Expanded(
                  child: control(
                    sign,
                    sign < 0 ? steps.last : steps.first,
                    narrow: true,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: control(
                    sign,
                    sign < 0 ? steps.first : steps.last,
                    narrow: true,
                  ),
                ),
              ],
            ),
          );
        }

        return Row(
          children: [
            side(-1),
            const SizedBox(width: 5),
            play(math.min(72, width * .215)),
            const SizedBox(width: 5),
            side(1),
          ],
        );
      },
    );
  }
}

// Use the moving wave while playing and a straight track while paused.
class _ReaderWave extends StatefulWidget {
  const _ReaderWave({required this.fraction, required this.running});
  final double fraction;
  final bool running;
  @override
  State<_ReaderWave> createState() => _ReaderWaveState();
}

class _ReaderWaveState extends State<_ReaderWave>
    with SingleTickerProviderStateMixin {
  late final phase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  );

  void updateMotion() {
    if (widget.running && !phase.isAnimating) phase.repeat();
    if (!widget.running && phase.isAnimating) phase.stop();
  }

  @override
  void initState() {
    super.initState();
    updateMotion();
  }

  @override
  void didUpdateWidget(_ReaderWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.running != widget.running) updateMotion();
  }

  @override
  void dispose() {
    phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size(double.infinity, 24),
      painter: _WavePainter(
        widget.fraction,
        colors(context).primary,
        colors(context).surfaceContainerHighest,
        phase,
      ),
    ),
  );
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.fraction, this.active, this.rest, this.phase)
    : super(repaint: phase);
  final Animation<double> phase;
  final double fraction;
  final Color active, rest;
  @override
  void paint(Canvas canvas, Size size) {
    final x = fraction * size.width, y = size.height / 2;
    final pen = Paint()
      ..color = rest
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (x + 9 < size.width)
      canvas.drawLine(Offset(x + 9, y), Offset(size.width, y), pen);
    final path = Path()..moveTo(0, y);
    for (double dx = 1; dx < x - 8; dx++) {
      final amplitude = math.min(5.5, math.min(dx, x - 8 - dx));
      path.lineTo(
        dx,
        y + amplitude * math.sin(dx * math.pi / 13 - phase.value * 2 * math.pi),
      );
    }
    canvas.drawPath(path, pen..color = active);
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.fraction != fraction || old.active != active || old.rest != rest;
}

// The art is behind the timeline, never above the text or the seek handle.
class _ListeningSky extends CustomPainter {
  const _ListeningSky(this.ink, this.folded);
  final Color ink;
  final bool folded;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = math.min(size.height, folded ? 84.0 : 100.0);
    final box = Rect.fromLTWH(0, 0, w, h);
    canvas.save();
    canvas.clipRect(box);
    final p = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [ink.withValues(alpha: .078), ink.withValues(alpha: 0)],
      ).createShader(box);
    canvas.drawRect(box, p);
    p.shader = null;
    Path contour(double d) {
      return Path()
        ..moveTo(-1, h * .28 + d)
        ..cubicTo(
          w * .18,
          h * .19 + d,
          w * .25,
          h * .79 - d,
          w * .48,
          h * .5 + d * .34,
        )
        ..cubicTo(w * .69, h * .32 + d, w * .78, d - 10, w, h * .36 + d * 1.12);
    }

    // Clip the disc and its rings at the far ridge, even on translucent surfaces.
    canvas.save();
    canvas.clipPath(
      contour(0)
        ..lineTo(w, -1)
        ..lineTo(-1, -1)
        ..close(),
    );
    final sun = Offset(w * .73, h * .28);
    final r = h * .15;
    for (final scale in [1.0, 1.3, 1.58]) {
      canvas.drawCircle(
        sun,
        r * scale,
        p
          ..strokeWidth = .74
          ..style = scale == 1 ? PaintingStyle.fill : PaintingStyle.stroke
          ..color = ink.withValues(alpha: .09),
      );
    }
    canvas.restore();
    for (int k = 0; k < 8; k++) {
      final d = k * 2.7;
      final ridge = contour(d);
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = .74
        ..color = ink.withValues(alpha: .11 - k * .008);
      canvas.drawPath(ridge, p);
    }
    _star(canvas, Offset(w * .29, 14), 3, ink.withValues(alpha: .48));
    _star(canvas, Offset(w * .32, 26), 1.8, ink.withValues(alpha: .32));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ListeningSky old) =>
      ink != old.ink || folded != old.folded;
}

class _Engraving extends CustomPainter {
  const _Engraving(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()
      ..color = color.withValues(alpha: .09)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (int i = 0; i < 11; i++) {
      final w = size.width, x = i * 3.0;
      canvas.drawPath(
        Path()
          ..moveTo(w * .29 + x, -3)
          ..cubicTo(w * .46, 9 + x, w * .62, 27 + x, w * .81, 13 + x)
          ..quadraticBezierTo(w * .94, 4 + x, w, 17 + x * 1.6),
        brush,
      );
    }
  }

  @override
  bool shouldRepaint(_Engraving old) => color != old.color;
}
