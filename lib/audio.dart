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
  double? diameter,
  bool tonalTransport = false,
  OutlinedBorder? shape,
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
        SizedBox.square(
          dimension: diameter,
          child: button(
            tooltip: tr(context, playing ? 'Pause' : 'Play'),
            style: IconButton.styleFrom(
              sizeVariant: size,
              // The medium preset's insets can leave less room than the
              // animated glyph needs, shifting its paint down and right.
              padding: EdgeInsets.zero,
              alignment: Alignment.center,
              iconSize: diameter == null ? null : diameter * .51,
              animationDuration: _motion(context, 260),
              shape:
                  shape ??
                  (tonalTransport
                      ? RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            _corner(context, playing ? 14 : 21),
                          ),
                        )
                      : playing
                      ? MaterialShapeBorder(shape: MaterialShapes.square)
                      : _scallop),
            ),
            icon: TweenAnimationBuilder<double>(
              duration: _motion(context, 220),
              curve: Curves.easeOutCubic,
              tween: Tween(end: playing ? 1.0 : 0.0),
              // Play leans right in the 48-unit Material artwork. Keep a
              // slight optical bias for the tip and recenter as it pauses.
              builder: (c, v, _) => FractionalTranslation(
                translation: Offset(-2 / 48 * (1 - v), 0),
                child: AnimatedIcon(
                  icon: AnimatedIcons.play_pause,
                  progress: AlwaysStoppedAnimation(v),
                ),
              ),
            ),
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
        ),
        // Leave the actual button mounted, tappable and labelled during the morph.
        if (showLoader)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Builder(
                  builder: (c) {
                    final cs = colors(c);
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        LoadingIndicator.contained(
                          color: cs.primary,
                          containerColor: cs.primaryContainer,
                        ),
                        Center(
                          child: Icon(
                            Icons.pause_rounded,
                            size: (diameter ?? 40) * .36,
                            color: cs.onPrimary,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  },
);

// The folded reader retains transport controls inside the book.
class _MiniTransport extends StatelessWidget {
  const _MiniTransport(
    this.s,
    this.audio, {
    required this.open,
    required this.trailing,
    this.speed,
  });
  final Session s;
  final Data audio;
  final VoidCallback open;
  final Widget trailing;
  final Widget? speed;

  @override
  Widget build(BuildContext c) {
    final id = audio.str('id');
    final book = s.byId[id];
    final paused = audio.flag('paused');
    final position = audio.number('time'), length = audio.number('duration');
    final title = audio.str(
      'title',
      book?.str('title') ?? s.reader.str('title', tr(c, 'Audiobook')),
    );
    final cs = colors(c);
    final text = Theme.of(c).textTheme;
    final elapsed = clock(position);
    return LayoutBuilder(
      builder: (c, box) {
        final large = MediaQuery.textScalerOf(c).scale(14) > 18;
        final art =
            book != null &&
            box.maxWidth >= (speed == null ? 254 : 340) &&
            (box.maxWidth >= 330 || !large);
        return Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: tr(c, 'Expand audio'),
                child: InkWell(
                  onTap: open,
                  borderRadius: BorderRadius.circular(_corner(c, 14)),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Row(
                      children: [
                        if (art) ...[
                          SizedBox(
                            width: 40,
                            height: 56,
                            child: Cover(s, book, radius: 8),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleMediumEmphasized,
                              ),
                              Row(
                                children: [
                                  Icon(
                                    book?['link'] != null
                                        ? Icons.headphones_rounded
                                        : Icons.graphic_eq_rounded,
                                    size: 15,
                                    color: cs.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      length > 0 &&
                                              !large &&
                                              box.maxWidth >=
                                                  (speed == null ? 308 : 384)
                                          ? '$elapsed / ${clock(length)}'
                                          : elapsed,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      semanticsLabel:
                                          '${tr(c, paused ? 'Paused' : 'Playing')} · $elapsed / ${length > 0 ? clock(length) : tr(c, 'Duration pending')}',
                                      style: text.labelMedium?.copyWith(
                                        color: cs.primary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (length > 0)
                                Semantics(
                                  label:
                                      tr(c, 'Playback position') +
                                      ' ' +
                                      elapsed,
                                  child: IgnorePointer(
                                    child: SizedBox(
                                      height: 14,
                                      child: Center(
                                        child: _MaterialWave(
                                          s,
                                          (position / length).clamp(0, 1),
                                          paused,
                                        ),
                                      ),
                                    ),
                                  ),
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
            const SizedBox(width: 8),
            if (speed != null) speed!,
            _playButton(s, id, paused, diameter: 50),
            trailing,
          ],
        );
      },
    );
  }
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

// A recording has timestamps and transcript segments, but no paginated book.
// The linked reader keeps the user's exact text steps, including Word and Page.
List<JumpStep> _playerSteps(Session s) {
  final jumps = ReaderJumps(s.prefs);
  final steps = [
    for (final step in jumps.steps)
      if (step.seconds != null ||
          step == JumpStep.phrase &&
              s is NativeSession &&
              s.segments.length > 1)
        step,
  ];
  return steps.isEmpty ? [jumps.fallback] : steps;
}

// The nearest pair contains the smallest time and text increments. Outer
// buttons are for larger jumps. Each half is a separate Material button.
typedef _SplitAction = Widget Function(
  JumpStep step,
  int sign,
  BorderRadius corners,
  bool wide,
);
Widget _splitTransport(
  BuildContext c,
  List<JumpStep> steps,
  Widget play,
  _SplitAction build, {
  bool preview = false,
}) {
  final times = steps.where((step) => step.seconds != null).toList();
  final text = steps.where((step) => step.unit != null).toList();
  return LayoutBuilder(
    builder: (c, box) {
      final scaler = MediaQuery.textScalerOf(c);
      // Decide from the space for each label. Large type can still
      // use the horizontal layout on a wide landscape screen.
      final cell = (box.maxWidth - (preview ? 46 : 82)) / 4;
      final stack =
          cell <
          math.max(preview ? 40 : 48, scaler.scale(preview ? 11 : 12) * 3.95);
      final wide = stack || cell > scaler.scale(12) * 3.95 + 27;
      Widget column(int sign, int slot) {
        final time = times.elementAtOrNull(slot);
        final unit = text.elementAtOrNull(slot);
        final both = time != null && unit != null;
        final r = Radius.circular(_corner(c, 14)),
            joint = Radius.circular(_corner(c, 5));
        final single = BorderRadius.all(r);
        final upper = BorderRadius.vertical(top: r, bottom: joint);
        final lower = BorderRadius.vertical(top: joint, bottom: r);
        if (!stack && !both)
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: preview ? 62 : 98),
            child: build((unit ?? time)!, sign, single, wide),
          );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 2,
          children: [
            if (time != null) build(time, sign, both ? upper : single, wide),
            if (unit != null) build(unit, sign, both ? lower : single, wide),
          ],
        );
      }

      Widget side(int sign) => Expanded(
        child: stack
            ? Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [column(sign, 0), column(sign, 1)],
              )
            : Row(
                spacing: 4,
                children: [
                  for (final index in sign < 0 ? [1, 0] : [0, 1])
                    Expanded(child: column(sign, index)),
                ],
              ),
      );
      return Row(spacing: preview ? 4 : 6, children: [side(-1), play, side(1)]);
    },
  );
}

Widget _splitLabel(
  BuildContext c,
  JumpStep step,
  int sign,
  Widget label, {
  required bool wide,
  bool preview = false,
}) {
  final icon = _jumpIcon(step, sign < 0, size: preview ? 14 : 18);
  if (!wide)
    return Column(mainAxisSize: MainAxisSize.min, children: [icon, label]);
  return Row(
    mainAxisAlignment: MainAxisAlignment.center,
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: [
      if (sign < 0) icon,
      Flexible(child: label),
      if (sign > 0) icon,
    ],
  );
}

Widget _jumpSample(
  BuildContext c,
  List<JumpStep> steps, {
  bool compact = false,
  bool player = false,
  bool along = false,
}) {
  final scheme = colors(c);
  // Keep the pivot in the same position while steps are added or removed.
  final play = Container(
    width: 34,
    height: 34,
    decoration: BoxDecoration(
      color: scheme.primary,
      borderRadius: BorderRadius.circular(_corner(c, 12)),
    ),
    child: Icon(Icons.play_arrow_rounded, size: 22, color: scheme.onPrimary),
  );
  if (steps.length > 2)
    return _splitTransport(
      c,
      steps,
      play,
      (v, sign, corners, wide) => Container(
        alignment: Alignment.center,
        constraints: const BoxConstraints(minHeight: 30),
        decoration: BoxDecoration(
          borderRadius: corners,
          color: v.unit != null
              ? scheme.primaryContainer
              : scheme.surfaceContainerHighest,
        ),
        child: DefaultTextStyle(
          style: Theme.of(c).textTheme.labelSmall!.copyWith(
            color: v.unit != null
                ? scheme.onPrimaryContainer
                : scheme.onSurface,
          ),
          child: _splitLabel(
            c,
            v,
            sign,
            Text(player && v == JumpStep.phrase ? tr(c, 'Line') : v.label(c)),
            wide: wide,
            preview: true,
          ),
        ),
      ),
      preview: true,
    );
  Widget badge(JumpStep step, bool back) => Expanded(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(_corner(c, 12)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _jumpIcon(step, back, size: 17, color: scheme.onSecondaryContainer),
            Text(
              player && step == JumpStep.phrase ? tr(c, 'Line') : step.label(c),
              textAlign: TextAlign.center,
              style: Theme.of(c).textTheme.labelSmall
                  ?.copyWith(color: scheme.onSecondaryContainer),
            ),
          ],
        ),
      ),
    ),
  );
  if (along || compact) {
    Widget side(bool back) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          for (final step in steps)
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_corner(c, 20)),
                color: scheme.secondaryContainer,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  textDirection: back ? TextDirection.ltr : TextDirection.rtl,
                  spacing: 4,
                  children: [
                    _jumpIcon(
                      step,
                      back,
                      size: 16,
                      color: scheme.onSecondaryContainer,
                    ),
                    Flexible(
                      child: Text(
                        player && step == JumpStep.phrase
                            ? tr(c, 'Line')
                            : step.label(c),
                        textAlign: TextAlign.center,
                        style: Theme.of(c).textTheme.labelSmall
                            ?.copyWith(color: scheme.onSecondaryContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    return Row(spacing: 4, children: [side(true), play, side(false)]);
  }
  return Row(
    spacing: 4,
    children: [
      for (final step in steps.reversed) badge(step, true),
      play,
      for (final step in steps) badge(step, false),
    ],
  );
}

BorderRadius _jumpCorners(
  BuildContext c, {
  required bool back,
  required bool pair,
  required bool outer,
  bool small = false,
}) {
  final r = Radius.circular(_corner(c, small ? 14 : 18));
  if (!pair) return BorderRadius.all(r);
  final joint = Radius.circular(_corner(c, 6));
  final left = outer == back;
  return BorderRadius.horizontal(
    left: left ? r : joint,
    right: left ? joint : r,
  );
}

Widget _audioJumps(
  BuildContext c,
  Session s,
  Data a,
  bool paused,
  double position,
  double duration, {
  bool illustrated = false,
}) {
  final steps = _playerSteps(s);
  final compact = steps.length == 1 && ReaderJumps(s.prefs).quiet;
  final id = a.str('id');
  double? target(JumpStep step, int sign, double at) {
    if (duration <= 0) return null;
    if (step.seconds != null) {
      final time = (at + sign * step.seconds!).clamp(0, duration).toDouble();
      return time == at ? null : time;
    }
    if (s is! NativeSession || s.sound?['id'] != id) return null;
    final list = s.segments;
    final index = floorIndex(list.length, (i) => list[i]['start'] <= at) + sign;
    if (index < 0 || index >= list.length) return null;
    final time = (list[index] as Data).number('start');
    return time >= 0 && time <= duration && (time - at) * sign > 0
        ? time
        : null;
  }

  Widget jump(
    JumpStep step,
    int sign, {
    bool stack = false,
    BorderRadius? split,
    bool wide = false,
  }) {
    final back = sign < 0;
    final name = step.unit == TextJump.phrase ? tr(c, 'Line') : step.label(c);
    final label = tr(c, back ? 'Back by' : 'Forward by') + ' ' + name;
    return Tooltip(
      message: label,
      child: _JumpButton(
        direction: sign,
        controlKey: ValueKey('audio-${step.name}-$sign'),
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius:
                split ??
                _jumpCorners(
                  c,
                  back: back,
                  pair: steps.length == 2 && !stack,
                  outer: step == steps.last,
                  small: compact,
                ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
          backgroundColor: split == null
              ? null
              : step.unit == null
              ? colors(c).surface
              : colors(c).primaryContainer,
          foregroundColor: split == null
              ? null
              : step.unit == null
              ? colors(c).primary
              : colors(c).onPrimaryContainer,
          minimumSize: Size(48, compact || split != null ? 48 : 68),
          visualDensity: VisualDensity.standard,
        ),
        onPressed: target(step, sign, position) == null
            ? null
            : () {
                final latest = s.audio.value;
                if (latest['id'] != id) return;
                final next = target(step, sign, latest.number('time'));
                if (next != null) s.send('seek', value: next);
              },
        child: split != null
            ? _splitLabel(
                c,
                step,
                sign,
                Text(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                wide: wide,
              )
            : compact
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  if (back) _jumpIcon(step, true, size: 19),
                  Flexible(
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (!back) _jumpIcon(step, false, size: 19),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _jumpIcon(step, back),
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  if (steps.length > 2)
    return _splitTransport(
      c,
      steps,
      _playButton(s, id, paused, diameter: 62, tonalTransport: !illustrated),
      (v, sign, corners, wide) => jump(v, sign, split: corners, wide: wide),
    );
  return LayoutBuilder(
    builder: (ctx, b) {
      final stack =
          steps.length == 2 &&
          (b.maxWidth < 296 || MediaQuery.textScalerOf(c).scale(1) > 1.2);
      Widget side(int sign) {
        final keys = [
          for (final step in (sign < 0 && !stack ? steps.reversed : steps))
            jump(step, sign, stack: stack),
        ];
        return Expanded(
          child: stack
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 4,
                  children: keys,
                )
              : Row(
                  spacing: 4,
                  children: [for (final k in keys) Expanded(child: k)],
                ),
        );
      }

      return Row(
        spacing: 6,
        children: [
          side(-1),
          _playButton(
            s,
            id,
            paused,
            diameter: compact ? 54 : 70,
            tonalTransport: !illustrated,
          ),
          side(1),
        ],
      );
    },
  );
}

/// Keep the hit area and focus ring stationary. An impulse on activation
/// moves just the symbol and label towards the destination. A rapid second
/// activation continues from the current spring displacement.
class _JumpButton extends StatefulWidget {
  const _JumpButton({
    required this.controlKey,
    required this.direction,
    required this.style,
    required this.onPressed,
    required this.child,
  });
  final Key controlKey;
  final int direction;
  final ButtonStyle style;
  final VoidCallback? onPressed;
  final Widget child;
  @override
  State<_JumpButton> createState() => _JumpButtonState();
}

class _JumpButtonState extends State<_JumpButton>
    with SingleTickerProviderStateMixin {
  static final spring = physics.SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 620,
    ratio: .72,
  );
  late final offset = AnimationController.unbounded(vsync: this);
  void _onJump() {
    if (!MediaQuery.disableAnimationsOf(context)) {
      final push = widget.direction * 146.0;
      offset.animateWith(
        physics.SpringSimulation(
          spring,
          offset.value,
          0,
          push + offset.velocity.clamp(-30.0, 30.0),
        ),
      );
    }
    widget.onPressed?.call();
  }

  @override
  void dispose() {
    offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FilledButton.tonal(
    key: widget.controlKey,
    style: widget.style,
    onPressed: widget.onPressed == null ? null : _onJump,
    child: MediaQuery.disableAnimationsOf(context)
        ? widget.child
        : AnimatedBuilder(
            animation: offset,
            child: widget.child,
            builder: (c, child) => Transform.translate(
              offset: Offset(offset.value.clamp(-3.0, 3.0), 0),
              child: child,
            ),
          ),
  );
}

// A document arrow means a page, a line with an arrow means a phrase.
// Neither action means "skip to the end" or "change paragraph indent".
class _TextStepIcon extends CustomPainter {
  const _TextStepIcon(this.unit, this.back, this.ink);
  final TextJump unit;
  final bool back;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    if (back) {
      canvas.translate(24, 0);
      canvas.scale(-1, 1);
    }
    final p = Paint()
      ..color = ink
      ..strokeWidth = 1.95
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (unit == TextJump.page) {
      canvas.drawPath(
        Path()
          ..moveTo(13, 21)
          ..lineTo(6, 21)
          ..quadraticBezierTo(4, 21, 4, 19)
          ..lineTo(4, 5)
          ..quadraticBezierTo(4, 3, 6, 3)
          ..lineTo(13.5, 3)
          ..lineTo(18.5, 8)
          ..lineTo(18.5, 9),
        p,
      );
      canvas.drawPath(
        Path()
          ..moveTo(13, 3)
          ..lineTo(13, 8.5)
          ..lineTo(18, 8.5),
        p,
      );
    } else if (unit == TextJump.phrase) {
      for (final y in [5.0, 10.0, 15.0, 20.0]) {
        canvas.drawLine(
          Offset(3, y),
          Offset(
            y < 10
                ? 20
                : y == 10
                ? 13
                : 7,
            y,
          ),
          p,
        );
      }
    }
    final y = unit == TextJump.word ? 12.0 : 15.5;
    canvas.drawPath(
      Path()
        ..moveTo(unit == TextJump.word ? 4 : 11, y)
        ..lineTo(21, y)
        ..moveTo(17, y - 4)
        ..lineTo(21, y)
        ..lineTo(17, y + 4),
      p,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TextStepIcon old) =>
      ink != old.ink || unit != old.unit || back != old.back;
}

Widget _jumpIcon(JumpStep step, bool back, {double size = 22, Color? color}) {
  final unit = step.unit;
  if (unit == null)
    return Transform.flip(
      flipX: !back,
      child: Icon(Icons.replay_rounded, size: size, color: color),
    );
  return Builder(
    builder: (c) => CustomPaint(
      size: Size.square(size),
      painter: _TextStepIcon(
        unit,
        back,
        color ?? IconTheme.of(c).color ?? colors(c).onSurface,
      ),
    ),
  );
}

// The audio toolbar always has three positions. User pins reserve the
// leading positions and the remaining space carries standard controls.
Widget _playerTools(
  BuildContext c,
  _Style style,
  double speed,
  _Actions actions, {
  bool showingText = false,
  bool preview = false,
}) {
  final buttons = <_Pin>{
    ...style.pins,
    _Pin.speed,
    _Pin.fine,
    _Pin.bookmarks,
  }.take(3);
  return LayoutBuilder(
    builder: (c, b) {
      final iconsOnly =
          style.compact ||
          b.maxWidth < 262 ||
          MediaQuery.textScalerOf(c).scale(14) > 18;
      Widget tool(_Pin pin) {
        final label = switch (pin) {
          _Pin.speed => '${_rateLabel(speed)} ${tr(c, 'speed')}',
          _Pin.fine => tr(c, 'Go to time'),
          _Pin.transcript => tr(c, showingText ? 'Show cover' : 'Transcript'),
          _ => tr(c, pin.label),
        };
        final description = pin == _Pin.speed ? tr(c, 'Playback speed') : label;
        final icon = Icon(
          pin == _Pin.transcript && showingText
              ? Icons.image_outlined
              : pin.icon,
          size: preview ? 17 : 21,
        );
        final key = preview ? null : ValueKey('pin-player-${pin.name}');
        if (pin == _Pin.bookmarks || iconsOnly || pin == _Pin.transcript) {
          return IconButton(
            key: key,
            tooltip: description,
            icon: icon,
            color: colors(c).primary,
            onPressed: actions[pin],
            style: IconButton.styleFrom(visualDensity: VisualDensity.standard),
          );
        }
        return Flexible(
          child: Tooltip(
            message: description,
            child: TextButton(
              key: key,
              onPressed: actions[pin],
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                minimumSize: const Size(48, 48),
                visualDensity: VisualDensity.standard,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 5,
                children: [
                  icon,
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: preview ? const TextStyle(fontSize: 11) : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [for (final p in buttons) tool(p)],
      );
    },
  );
}

Widget _seekTrack(
  BuildContext c,
  Session s,
  double position,
  double duration,
  bool running,
  ValueChanged<double> preview,
  ValueChanged<double> commit,
) {
  final active = running && !MediaQuery.disableAnimationsOf(c) && _hasWave(s);
  final scheme = colors(c);
  return SliderTheme(
    data: SliderTheme.of(c).copyWith(
      trackHeight: 7,
      thumbShape: const HandleThumbShape(),
      thumbSize: const WidgetStatePropertyAll(Size(4, 30)),
      activeTrackColor: active ? Colors.transparent : scheme.primary,
      inactiveTrackColor: active
          ? Colors.transparent
          : scheme.primary.withValues(alpha: .21),
      secondaryActiveTrackColor: Colors.transparent,
      thumbColor: scheme.primary,
      padding: const EdgeInsets.symmetric(horizontal: 7),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        if (active)
          Positioned(
            left: 7,
            right: 7,
            child: IgnorePointer(
              child: _ReaderWave(fraction: position / duration, running: true),
            ),
          ),
        Slider(
          value: position.clamp(0, duration).toDouble(),
          max: duration,
          label: clock(position),
          semanticFormatterCallback: clock,
          onChanged: preview,
          onChangeEnd: commit,
        ),
      ],
    ),
  );
}

String _elapsed(BuildContext c, double pos, ReaderJumps jumps) {
  final stamp = clock(pos);
  if (!jumps.steps.contains(JumpStep.half)) return stamp;
  final point = Localizations.localeOf(c).languageCode == 'it' ? ',' : '.';
  return '$stamp$point${(pos * 10).floor() % 10}';
}

// No persisted preference or seek. The user can read the remaining listening
// time at the chosen speed without moving the playhead.
class _EndTime extends StatefulWidget {
  const _EndTime(this.length, this.pos, this.rate);
  final double length, pos, rate;
  @override
  State<_EndTime> createState() => _EndTimeState();
}

class _EndTimeState extends State<_EndTime> {
  bool remaining = false;
  @override
  Widget build(BuildContext c) {
    final speed = widget.rate > 0 ? widget.rate : 1;
    final value = remaining
        ? '−${clock(math.max(0, widget.length - widget.pos) / speed)}'
        : clock(widget.length);
    return Tooltip(
      message: tr(c, remaining ? 'Total duration' : 'Time remaining'),
      child: InkWell(
        onTap: () => setState(() => remaining = !remaining),
        borderRadius: BorderRadius.circular(_corner(c, 15)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Align(
            widthFactor: 1,
            alignment: AlignmentDirectional.centerEnd,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: Theme.of(c).textTheme.labelMediumEmphasized?.copyWith(
                  color: remaining ? colors(c).primary : null,
                  fontFeatures: const [ui.FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Transport extends StatefulWidget {
  const Transport(
    this.s,
    this.audio, {
    super.key,
    this.linked = false,
    this.onTranscript,
    this.showingText = false,
  });
  final VoidCallback? onTranscript;
  final bool showingText;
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
    if (widget.linked) return _LinkedDock(s, a, key: ValueKey(a['id']));
    final length = a.number('duration');
    final pos = length > 0
        ? (preview ?? a.number('time')).clamp(0.0, length)
        : a.number('time');
    final paused = a.flag('paused');
    final speed = a.number('rate', 1);
    final status = a.flag('workPaused')
        ? 'Transcription paused'
        : a.str('status', 'Transcription');
    final screen = _Style(_Area.player, s);
    final illustrated = widget.showingText || screen.layout == 0;
    final tools = _playerTools(c, screen, speed, {
      _Pin.speed: () => _speedPicker(c, s, speed),
      _Pin.bookmarks: () => pages(c, s),
      _Pin.fine: () => _fineSeek(c, s),
      _Pin.transcript: widget.onTranscript,
    }, showingText: widget.showingText);
    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (a.flag('busy') || a.flag('workPaused'))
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
              if (a.flag('busy') || a.flag('workPaused'))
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
        if (illustrated) tools,
        if (length > 0) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _elapsed(c, pos.toDouble(), ReaderJumps(s.prefs)),
                  style: Theme.of(c).textTheme.labelMediumEmphasized?.copyWith(
                    color: preview != null ? colors(c).primary : null,
                  ),
                ),
                Flexible(
                  child: Tooltip(
                    message: tr(c, 'Customize jumps'),
                    child: TextButton.icon(
                      onPressed: () => _jumpPicker(c, s),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: Text(
                        tr(c, 'Jumps'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                _EndTime(length, pos.toDouble(), speed),
              ],
            ),
          ),
          _seekTrack(
            c,
            s,
            pos.toDouble(),
            length,
            !paused && preview == null,
            (v) => setState(() => preview = v),
            (v) {
              if (s.audio.value['id'] == a['id']) s.send('seek', value: v);
              setState(() => preview = null);
            },
          ),
        ] else
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.schedule, size: 18),
                const SizedBox(width: 6),
                Expanded(child: Text(tr(c, 'Duration pending'))),
                Text(clock(pos)),
              ],
            ),
          ),
        _audioJumps(
          c,
          s,
          a,
          paused,
          pos.toDouble(),
          length,
          illustrated: illustrated,
        ),
        if (!illustrated) tools,
      ],
    );
    return Card.filled(
      color: colors(c).surfaceContainer,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_radius(s) * .7),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: illustrated && !screen.paper
            ? _Engraving(colors(c).primary)
            : null,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            12,
            illustrated ? 4 : 12,
            12,
            illustrated ? 12 : 4,
          ),
          child: _resize(
            alignment: Alignment.bottomCenter,
            duration: _motion(c),
            curve: Curves.easeOutCubic,
            child: controls,
          ),
        ),
      ),
    );
  }
}

// Android PlaybackParams exposes a float. Match the menu in hundredths,
// without rounding the actual clock used to synchronize reading.
int _rateKey(double value) => (value * 100).round();
String _rateLabel(double value) {
  final speed = _rateKey(value);
  return '${speed % 100 == 0 ? speed ~/ 100 : speed / 100}×';
}

void _speedPicker(BuildContext c, Session s, double speed) {
  sheet(
    c,
    'Playback speed',
    (ctx) => [
      for (final v in const [0.75, 1.0, 1.15, 1.25, 1.5, 1.75, 2.0])
        ListTile(
          selected: _rateKey(speed) == _rateKey(v),
          trailing: Icon(
            _rateKey(speed) == _rateKey(v)
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
          ),
          title: Text(
            _rateLabel(v) + (v == 1 ? ' · ' + tr(ctx, 'Normal') : ''),
          ),
          onTap: () {
            Navigator.pop(ctx);
            s.send('speed', value: v);
          },
        ),
    ],
  );
}

void _fineSeek(BuildContext c, Session s) {
  final id = s.audio.value['id'];
  final form = GlobalKey<FormState>();
  String value = '';
  final entry = ValueNotifier<String>('');
  sheet(c, 'Go to time', (ctx) {
    final a = s.audio.value,
        length = a.number('duration'),
        time = a.number('time');
    final available = length > 0 && a['id'] == id;
    void go() {
      if (!available || form.currentState?.validate() != true) return;
      Navigator.pop(ctx);
      s.send('seek', value: parseSeekTime(value, length));
    }

    return [
      Center(
        child: Text(
          tr(ctx, 'Current time').toUpperCase(),
          style: Theme.of(ctx).textTheme.labelSmall
              ?.copyWith(color: colors(ctx).primary),
        ),
      ),
      Text(
        '${clock(time)}.${((time * 1000).floor() % 1000).toString().padLeft(3, '0')}',
        style: displayType(ctx, 34),
        textAlign: TextAlign.center,
      ),
      if (!available)
        Text(
          tr(
            ctx,
            'Seeking is unavailable until the duration is known. Your listening position is unchanged.',
          ),
        )
      else ...[
        const SizedBox(height: 12),
        eyebrow('Adjust immediately'),
        for (final sign in [-1, 1])
          Row(
            children: [
              for (final n in [5, 1, .25])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 2,
                    ),
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                      onPressed: time + sign * n < 0 || time + sign * n > length
                          ? null
                          : () => s.send('seek', value: time + sign * n),
                      child: Text(
                        '${sign < 0 ? '−' : '+'}${_seconds(ctx, n.toDouble())}',
                      ),
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 14),
        Form(
          key: form,
          child: TextFormField(
            keyboardType: TextInputType.datetime,
            textInputAction: TextInputAction.go,
            onChanged: (v) => entry.value = value = v,
            decoration: InputDecoration(
              labelText: tr(ctx, 'Go to time'),
              hintText: 'hh:mm:ss.sss',
              helperText: '00:00 – ${clock(length)}',
            ),
            validator: (v) => parseSeekTime(v ?? '', length) == null
                ? tr(ctx, 'Enter a time within this recording.')
                : null,
            onFieldSubmitted: (_) => go(),
          ),
        ),
        const SizedBox(height: 8),
      ],
      OverflowBar(
        alignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr(ctx, available ? 'Done' : 'Cancel')),
          ),
          ValueListenableBuilder(
            valueListenable: entry,
            builder: (_, v, _) => FilledButton(
              onPressed: available && parseSeekTime(v, length) != null
                  ? go
                  : null,
              child: Text(tr(ctx, 'Go')),
            ),
          ),
        ],
      ),
    ];
  }, listen: s.audio).whenComplete(entry.dispose);
}

class AudioScreen extends StatefulWidget {
  const AudioScreen(this.s, {super.key});
  final Session s;
  @override
  State<AudioScreen> createState() => _AudioScreenState();
}

class _AudioScreenState extends State<AudioScreen> {
  bool get transcript =>
      widget.s.transcriptRecording != null &&
      widget.s.transcriptRecording == widget.s.reader['id'];
  void toggleTranscript() => setState(() {
    widget.s.transcriptRecording = transcript
        ? null
        : widget.s.reader.str('id');
  });
  @override
  Widget build(BuildContext c) => _Surface(widget.s, _Area.player, _body);
  Widget _body(BuildContext c) {
    final s = widget.s;
    final style = _ScreenStyle.of(c)!;
    final b = s.byId[s.reader['id']] ?? s.reader;
    final ready = s.reader.flag('ready');
    if (ready) _showRequestedTool(c, s);
    bool hasText(Data a) =>
        a['id'] == b['id'] &&
        (a.integer('segments') > 0 || a.str('preview').isNotEmpty);
    void showText() {
      if (hasText(s.audio.value)) {
        toggleTranscript();
        return;
      }
      sheet(
        c,
        'Transcription',
        (ctx) => [
          Text(tr(ctx, 'No transcript yet')),
          tile(
            Icons.graphic_eq,
            tr(ctx, 'Transcribe on device'),
            s.audio.value.flag('busy')
                ? null
                : () {
                    Navigator.pop(ctx);
                    s.send('transcribe');
                  },
          ),
          tile(
            Icons.file_open_outlined,
            tr(ctx, 'Import word timings'),
            s.audio.value.flag('busy')
                ? null
                : () {
                    Navigator.pop(ctx);
                    _handoff(c, s, 'alignment', book: b);
                  },
          ),
        ],
        listen: s.audio,
      );
    }

    void readAlong() {
      final book = s.byId[b['link']];
      if (book == null) {
        linkBook(c, s, b);
        return;
      }
      s.send('open', id: b.str('id'));
    }

    return Scaffold(
      appBar: AppBar(
        leading: action(
          tr(c, 'Library'),
          Icons.arrow_back,
          () => s.send('close'),
        ),
        titleSpacing: 8,
        title: Text(
          tr(
            c,
            MediaQuery.sizeOf(c).width < 360 ||
                    MediaQuery.textScalerOf(c).scale(14) > 19
                ? 'Audio'
                : 'Audiobook',
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: transcript ? displayType(c, 27) : null,
        ),
        actions: [
          if (!style.pins.contains(_Pin.transcript))
            ValueListenableBuilder(
              valueListenable: s.audio,
              builder: (c, a, _) => hasText(a)
                  ? action(
                      tr(c, transcript ? 'Show cover' : 'Show transcript'),
                      transcript
                          ? Icons.image_outlined
                          : Icons.subtitles_outlined,
                      () => toggleTranscript(),
                    )
                  : const SizedBox.shrink(),
            ),
          action(
            tr(c, 'Bookmark audio'),
            Icons.bookmark_add_outlined,
            ready ? () => s.send('bookmark') : null,
          ),
          action(
            tr(c, 'Audiobook tools'),
            Icons.more_vert,
            ready
                ? () => sheet(
                    c,
                    'Audiobook tools',
                    (ctx) => [
                      group(ctx, [
                        if (!style.pins.contains(_Pin.speed))
                          tile(Icons.speed, tr(ctx, 'Playback speed'), () {
                            Navigator.pop(ctx);
                            _speedPicker(c, s, s.audio.value.number('rate', 1));
                          }),
                        if (!style.pins.contains(_Pin.bookmarks))
                          tile(
                            Icons.bookmarks_outlined,
                            tr(ctx, 'Bookmarks'),
                            () {
                              Navigator.pop(ctx);
                              pages(c, s);
                            },
                          ),
                        tile(
                          Icons.menu_book_outlined,
                          tr(
                            ctx,
                            b['link'] == null ? 'Link ebook' : 'Read along',
                          ),
                          () {
                            Navigator.pop(ctx);
                            readAlong();
                          },
                          info: s.byId[b['link']]?.str('title'),
                        ),
                        tile(
                          Icons.tune_rounded,
                          tr(ctx, 'Choose jumps'),
                          () {
                            Navigator.pop(ctx);
                            _jumpPicker(c, s);
                          },
                          info: ReaderJumps(s.prefs).steps
                              .map((step) => step.label(ctx))
                              .join(' · '),
                        ),
                        if (!style.pins.contains(_Pin.fine))
                          tile(
                            Icons.av_timer_rounded,
                            tr(ctx, 'Fine seek'),
                            () {
                              Navigator.pop(ctx);
                              _fineSeek(c, s);
                            },
                            info: s.audio.value.number('duration') <= 0
                                ? tr(ctx, 'Waiting for duration')
                                : null,
                          ),
                        tile(
                          Icons.link,
                          tr(
                            ctx,
                            b['link'] == null ? 'Link ebook' : 'Linked ebook',
                          ),
                          () async {
                            Navigator.pop(ctx);
                            await linkBook(c, s, b);
                          },
                        ),
                      ]),
                      eyebrow('Word timings'),
                      group(ctx, [
                        tile(
                          Icons.file_open_outlined,
                          tr(ctx, 'Import timing JSON'),
                          s.audio.value.flag('busy')
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  _handoff(c, s, 'alignment', book: b);
                                },
                        ),
                        tile(
                          Icons.graphic_eq,
                          tr(ctx, 'Transcribe on device'),
                          s.audio.value.flag('busy')
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  s.send('transcribe');
                                },
                        ),
                        tile(Icons.history, tr(ctx, 'Library activity'), () {
                          Navigator.pop(ctx);
                          activity(c, s);
                        }, info: tr(ctx, 'All titles and background work')),
                      ]),
                    ],
                    listen: s.audio,
                  )
                : null,
          ),
        ],
      ),
      body: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: s.audio,
          builder: (ctx, a, _) {
            if (!ready || a['id'] != b['id'])
              return const Center(child: LoadingIndicator());
            return LayoutBuilder(
              builder: (ctx, box) {
                final wide =
                    box.maxWidth >= 560 && box.maxWidth > box.maxHeight;
                final text = transcript && hasText(a);
                final body = text && a.integer('segments') > 0
                    ? Transcript(
                        s,
                        a,
                        key: ValueKey(a['id']),
                        readAlong: b['link'] == null ? null : readAlong,
                      )
                    : text
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          a.str('preview'),
                          style: const TextStyle(
                            fontFamily: 'serif',
                            fontSize: 19,
                            height: 1.55,
                          ),
                        ),
                      )
                    : _ListeningCard(s, b, a, readAlong, showText);
                final transport = SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                  child: Transport(
                    s,
                    a,
                    key: ValueKey(a['id']),
                    onTranscript: showText,
                    showingText: transcript,
                  ),
                );
                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1120 : 620),
                    child: wide
                        ? Row(
                            children: [
                              Expanded(
                                flex: box.maxWidth < 700 ? 4 : 5,
                                child: body,
                              ),
                              Expanded(
                                flex: box.maxWidth < 700 ? 6 : 5,
                                child: transport,
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              Expanded(child: body),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: box.maxHeight * .60,
                                ),
                                child: transport,
                              ),
                            ],
                          ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// The audio clock rebuilds this view often. Only animate an actual change
// of line or layout, never an ordinary tick.
String _listeningLine(Session s, Data a) {
  if (s is! NativeSession || s.sound?['id'] != a['id']) return '';
  final index = a.integer('index', -1);
  if (index < 0 || index >= s.segments.length) return '';
  final row = s.segments[index] as Data;
  if (row.number('end') > 0 && a.number('time') >= row.number('end')) return '';
  return (s.soundState['edits']?['segment-$index'] ?? row.str('text'))
      .toString()
      .trim();
}

class _ListeningCard extends StatelessWidget {
  const _ListeningCard(this.s, this.b, this.a, this.readAlong, this.showText);
  final Session s;
  final Data b, a;
  final VoidCallback readAlong, showText;

  @override
  Widget build(BuildContext c) {
    final style = _ScreenStyle.of(c)!;
    final cs = colors(c), type = Theme.of(c).textTheme;
    final linked = s.byId[b['link']];
    final line = _listeningLine(s, a);
    final full = style.layout == 0;
    final title = b.str('title');
    void toggle() => style.save(s, {'layout': full ? 1 : 0});
    Widget jacket(double height) {
      final corners = BorderRadius.circular(_corner(c, 9));
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: corners,
          boxShadow: style.paper
              ? null
              : [
                  BoxShadow(
                    color: cs.shadow.withValues(alpha: .21),
                    offset: const Offset(0, 6),
                    blurRadius: 11,
                  ),
                ],
        ),
        child: SizedBox(
          width: height * 2 / 3,
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Cover(s, b, radius: 9),
              Material(
                color: Colors.transparent,
                child: Tooltip(
                  message: tr(c, 'Switch player layout'),
                  excludeFromSemantics: true,
                  child: InkWell(
                    borderRadius: corners,
                    onTap: toggle,
                    // The expand button exposes this same action to TalkBack.
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget heading({bool centered = false, bool narrow = false}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        if (!centered) ...[
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 28),
            child: Text(
              tr(
                c,
                linked == null ? 'Audiobook' : 'Linked audio',
              ).toUpperCase(),
              style: type.labelSmall?.copyWith(
                color: cs.primary,
                letterSpacing: .9,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
        Text(
          title,
          maxLines: centered ? 2 : 3,
          overflow: TextOverflow.ellipsis,
          textAlign: centered ? TextAlign.center : TextAlign.start,
          style: displayType(
            c,
            narrow
                ? 27
                : title.length > 18
                ? 30
                : 37,
          ).copyWith(color: cs.onSurface, height: 1.04),
        ),
        if (b.str('author').isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            b.str('author'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: type.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ],
    );
    Widget lineCard() => Material(
      color: style.paper ? cs.surface : cs.primaryContainer,
      borderRadius: BorderRadius.circular(_radius(s) * .7),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: showText,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: IconTheme.merge(
            data: IconThemeData(
              color: style.paper ? cs.primary : cs.onPrimaryContainer,
              size: 21,
            ),
            child: Row(
              children: [
                const Icon(Icons.graphic_eq_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: _motion(c, 180),
                    child: Align(
                      key: ValueKey(line),
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontSize: 17,
                          height: 1.35,
                          color: style.paper
                              ? cs.onSurface
                              : cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
    Widget destination(
      IconData icon,
      String name,
      VoidCallback run, [
      String? detail,
    ]) => tile(
      icon,
      tr(c, name),
      run,
      info: detail,
      end: const Icon(Icons.chevron_right_rounded),
    );
    return LayoutBuilder(
      builder: (c, box) {
        final dense = style.compact || box.maxHeight < 432;
        final card = Material(
          color: style.paper
              ? cs.surface
              : full
              ? cs.primaryContainer
              : cs.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_radius(s) * .88),
            side: style.paper
                ? BorderSide(color: cs.outlineVariant)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            painter: style.paper ? null : _Landscape(cs.primary),
            child: Padding(
              padding: EdgeInsets.all(
                full
                    ? 20
                    : dense
                    ? 12
                    : 16,
              ),
              child: full
                  ? Center(
                      child: jacket(
                        (box.maxHeight -
                                (line.isNotEmpty && !dense ? 240 : 166))
                            .clamp(128.0, 352.0)
                            .toDouble(),
                      ),
                    )
                  : Row(
                      children: [
                        jacket(
                          box.maxWidth < 270
                              ? 85
                              : dense
                              ? 117
                              : 150,
                        ),
                        SizedBox(width: box.maxWidth < 270 ? 10 : 16),
                        Expanded(child: heading(narrow: box.maxWidth < 315)),
                      ],
                    ),
            ),
          ),
        );
        return SingleChildScrollView(
          key: PageStorageKey('player-${b['id']}-$full'),
          padding: const EdgeInsets.fromLTRB(16, 3, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Enter(
                child: Stack(
                  children: [
                    card,
                    PositionedDirectional(
                      top: 3,
                      end: 3,
                      child: IconButton(
                        tooltip: tr(c, 'Switch player layout'),
                        icon: Icon(
                          full
                              ? Icons.close_fullscreen_rounded
                              : Icons.open_in_full_rounded,
                          size: 19,
                        ),
                        color: full && !style.paper
                            ? cs.onPrimaryContainer
                            : cs.primary,
                        onPressed: toggle,
                      ),
                    ),
                  ],
                ),
              ),
              if (full) ...[
                const SizedBox(height: 12),
                heading(centered: true),
              ],
              if (line.isNotEmpty && !style.compact && (!dense || !full)) ...[
                const SizedBox(height: 10),
                lineCard(),
              ],
              if (!full) ...[
                eyebrow('Listening tools'),
                group(c, [
                  destination(
                    Icons.menu_book_outlined,
                    linked == null ? 'Link ebook' : 'Read along',
                    readAlong,
                    linked == null ? null : _positionOf(linked, c),
                  ),
                  if (s is NativeSession)
                    destination(
                      Icons.graphic_eq_rounded,
                      'Word timings',
                      () => _alignmentOptions(c, s as NativeSession),
                      tr(c, 'On this device'),
                    ),
                  if (linked != null)
                    destination(
                      Icons.link_rounded,
                      'Linked book',
                      () => details(c, s, linked),
                      '${linked.str('title')} · ${_formatOf(linked)}',
                    ),
                  if (a.integer('segments') == 0 &&
                      a.str('preview').isEmpty &&
                      !style.pins.contains(_Pin.transcript))
                    destination(
                      Icons.subtitles_outlined,
                      'Transcription',
                      showText,
                    ),
                ]),
              ],
            ],
          ),
        );
      },
    );
  }
}

class Transcript extends StatefulWidget {
  const Transcript(this.s, this.a, {super.key, this.readAlong});
  final VoidCallback? readAlong;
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
    final moved = follow && index >= 0 && old.a['index'] != index;
    final changedChunk = moved && index ~/ 32 != chunk;
    if (changedChunk) chunk = index ~/ 32;
    if (changedChunk || old.a['revision'] != widget.a['revision'])
      data = load();
    if (moved && !changedChunk) reveal();
  }

  void reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || index < 0 || !follow) return;
      final c = keys[index % 32].currentContext;
      if (c != null)
        Scrollable.ensureVisible(c, alignment: .34, duration: _motion(c, 180));
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void move(int next, bool auto) {
    if (next == chunk) {
      setState(() => follow = auto);
      // Leaving follow mode should freeze the passage under the reader's
      // eyes. Resuming follows the current line, even in the same chunk.
      if (auto) reveal();
      return;
    }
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
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          children: [
            FilterChip(
              visualDensity: VisualDensity.standard,
              label: Text(tr(c, 'Follow narration')),
              selected: follow,
              onSelected: (v) => move(v ? math.max(0, index) ~/ 32 : chunk, v),
            ),
            if (widget.readAlong != null)
              TextButton.icon(
                icon: const Icon(Icons.menu_book_outlined),
                onPressed: widget.readAlong,
                label: Text(tr(c, 'Read along')),
              ),
          ],
        ),
      ),
      Expanded(
        child: FutureBuilder<List>(
          key: ValueKey(chunk),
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
                    if (chunk > 0)
                      TextButton.icon(
                        icon: const Icon(Icons.expand_less),
                        onPressed: () => move(chunk - 1, false),
                        label: Text(tr(c, 'Earlier lines')),
                      ),
                    for (int i = 0; i < rows.length; i++)
                      segment(c, i, rows[i]),
                    if ((chunk + 1) * 32 < widget.a.integer('segments'))
                      TextButton.icon(
                        icon: const Icon(Icons.expand_more),
                        onPressed: () => move(chunk + 1, false),
                        label: Text(tr(c, 'Later lines')),
                      ),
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
    final scheme = colors(c);
    final ink = current ? scheme.onPrimaryContainer : scheme.onSurface;
    final prose = TextStyle(
      fontFamily: 'serif',
      fontSize: 18,
      color: ink,
      height: 1.43,
    );
    bool active(Data word) =>
        current && time >= word.number('start') && time < word.number('end');
    return Padding(
      key: keys[i],
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Material(
        color: current ? scheme.primaryContainer : scheme.surface,
        borderRadius: BorderRadius.circular(_radius(widget.s) * .6),
        clipBehavior: Clip.antiAlias,
        animationDuration: _motion(c, 160),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          selected: current,
          onTap: () => widget.s.send('seek', value: row['start']),
          onLongPress: () =>
              widget.s.send('editSegment', value: chunk * 32 + i),
          title: Text(
            clock(row.number('start')),
            style: Theme.of(c).textTheme.labelSmall
                ?.copyWith(color: current ? ink : scheme.primary),
          ),
          subtitle: words.isEmpty
              ? Text(row.str('text'), style: prose)
              : Wrap(
                  spacing: 4,
                  children: [
                    for (final word in words)
                      InkWell(
                        onTap: () =>
                            widget.s.send('seek', value: word['start']),
                        child: Text(
                          word.str('text'),
                          style: prose.copyWith(
                            color: active(word) ? scheme.onPrimary : ink,
                            backgroundColor: active(word)
                                ? scheme.primary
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
        ),
      ),
    );
  }
}

bool _hasWave(Session s) => s is NativeSession && Platform.isAndroid;

class _MaterialWave extends StatefulWidget {
  const _MaterialWave(
    this.session,
    this.value,
    this.paused, {
    this.circular = false,
  });
  final Session session;
  final double value;
  final bool paused, circular;
  @override
  State<_MaterialWave> createState() => _MaterialWaveState();
}

class _MaterialWaveState extends State<_MaterialWave> {
  BasicMessageChannel<Object?>? channel;
  List<Object> sent = const [];

  List<Object> get values => [
    (widget.value * 10000).round(),
    colors(context).primary.toARGB32(),
    colors(context).surfaceContainerHighest.toARGB32(),
    !widget.paused &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled,
    widget.circular,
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
    if (!_hasWave(widget.session)) {
      return widget.circular
          ? CircularProgressIndicator(value: widget.value, strokeWidth: 5)
          : LinearProgressIndicator(value: widget.value);
    }
    refresh();
    return ExcludeSemantics(
      child: SizedBox(
        height: widget.circular ? double.infinity : 20,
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
