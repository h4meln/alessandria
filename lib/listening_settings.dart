part of 'main.dart';

// Material counterparts of Voice's SettingsIsland, LibrarySection and AppearanceSection.
// Colors, type, icons, radius, saved preferences and preview images come from Alessandria.
String _it(BuildContext c, String italian, String english) =>
    Localizations.localeOf(c).languageCode == 'it' ? italian : english;

class _Island extends StatelessWidget {
  const _Island(this.title, this.children, {this.role = 0});
  final String title;
  final List<Widget> children;
  final int role;
  @override
  Widget build(BuildContext c) {
    final cs = colors(c);
    final (bg, fg) = switch (role) {
      1 => (cs.primaryContainer, cs.onPrimaryContainer),
      2 => (cs.tertiaryContainer, cs.onTertiaryContainer),
      3 => (cs.secondaryContainer, cs.onSecondaryContainer),
      _ => (cs.surfaceContainerLow, cs.onSurface),
    };
    final paper = _plain(c);
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 12),
      color: paper ? cs.surfaceContainerLow : bg,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Text(
                  title,
                  style: displayType(
                    c,
                    25,
                  ).copyWith(color: paper ? cs.onSurface : fg),
                ),
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

Widget _iconSeal(BuildContext c, IconData icon, {int role = 0}) {
  final cs = colors(c);
  final (bg, fg, shape) = switch (role) {
    1 => (
      cs.primary,
      cs.onPrimary,
      icon == Icons.contrast
          ? MaterialShapes.cookie12Sided
          : MaterialShapes.flower,
    ),
    2 => (
      cs.tertiary,
      cs.onTertiary,
      icon == Icons.folder_outlined
          ? MaterialShapes.cookie6Sided
          : MaterialShapes.cookie9Sided,
    ),
    _ => (cs.secondary, cs.onSecondary, MaterialShapes.cookie4Sided),
  };
  return Material(
    shape: MaterialShapeBorder(shape: shape),
    color: bg,
    child: SizedBox.square(
      dimension: 44,
      child: Icon(icon, color: fg, size: 22),
    ),
  );
}

Widget _islandLink(
  BuildContext c,
  IconData icon,
  String name,
  VoidCallback press, {
  String? value,
  int role = 0,
}) => ListTile(
  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
  leading: _iconSeal(c, icon, role: role),
  title: Text(name, style: Theme.of(c).textTheme.titleMediumEmphasized),
  subtitle: value == null || value.isEmpty ? null : Text(value),
  trailing: const Icon(Icons.chevron_right),
  onTap: press,
);

Widget _islandToggle(
  BuildContext c,
  Session s,
  String key,
  IconData icon,
  String name, {
  String? hint,
  int role = 0,
}) => SwitchListTile(
  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
  secondary: _iconSeal(c, icon, role: role),
  title: Text(name, style: Theme.of(c).textTheme.titleMediumEmphasized),
  subtitle: hint == null ? null : Text(hint),
  value: s.prefs.flag(key),
  onChanged: (v) => s.setPref(key, v),
);

Widget _islandLabel(BuildContext c, String text) => Padding(
  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
  child: Text(text, style: Theme.of(c).textTheme.labelLargeEmphasized),
);

Widget _previewChoice(
  BuildContext c,
  String label,
  Widget graphic,
  bool selected,
  VoidCallback press, {
  bool portrait = false,
}) {
  final cs = colors(c);
  final tone = portrait ? cs.primary : cs.tertiary;
  return Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Semantics(
          label: label,
          button: true,
          selected: selected,
          inMutuallyExclusiveGroup: true,
          child: ExcludeSemantics(
            child: InkWell(
              onTap: press,
              borderRadius: BorderRadius.circular(_corner(c, 19)),
              child: Column(
                children: [
                  AspectRatio(
                    aspectRatio: portrait ? .76 : .99,
                    child: Card.outlined(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      color: cs.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(_corner(c, 18)),
                        side: BorderSide(
                          width: selected ? 3 : 1,
                          color: selected ? tone : cs.outlineVariant,
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          graphic,
                          if (selected)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: CircleAvatar(
                                radius: 12,
                                backgroundColor: tone,
                                foregroundColor: portrait
                                    ? cs.onPrimary
                                    : cs.onTertiary,
                                child: const Icon(Icons.check, size: 17),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: Theme.of(c).textTheme.labelLarge,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _previewLibrary(BuildContext c, String layout) {
  final cs = colors(c);
  final ink = [
    cs.primary,
    cs.tertiary,
    cs.secondary,
    cs.primaryContainer,
    cs.tertiaryContainer,
    cs.secondaryContainer,
  ];
  Widget block(double w, double h, Color color, [double r = 4]) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(r),
    ),
  );
  Widget spine(int i, bool deep) {
    final h = [52.0, 66.0, 60.0, 54.0, 62.0][i];
    return Transform(
      alignment: Alignment.bottomCenter,
      transform: Matrix4.identity()
        ..setEntry(3, 2, .002)
        ..rotateY(deep ? -.54 : 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            width: deep ? 12 : 15,
            height: h,
            decoration: BoxDecoration(
              color: ink[i % 3],
              borderRadius: BorderRadius.circular(3),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: block(9, 2, cs.surface),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: block(6, 5, cs.surface, 2),
                ),
              ],
            ),
          ),
          if (deep)
            Transform(
              alignment: Alignment.bottomLeft,
              transform: Matrix4.skewY(-.33),
              child: block(10, h, ink[3 + i % 3], 2),
            ),
        ],
      ),
    );
  }

  Widget layoutGraphic() {
    final deep = layout == 'Full 3D';
    if (layout == 'List')
      return Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (int i = 0; i < 4; i++)
            Row(
              children: [
                block(15, 15, ink[i]),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    block([57, 46, 54, 49][i].toDouble(), 4, cs.onSurface),
                    const SizedBox(height: 3),
                    block([26, 38, 33, 45][i].toDouble(), 3, ink[i % 3]),
                  ],
                ),
              ],
            ),
        ],
      );
    if (layout == 'Covers')
      return Wrap(
        spacing: 7,
        runSpacing: 7,
        alignment: WrapAlignment.center,
        children: [
          for (int i = 0; i < 6; i++)
            Column(
              children: [
                block(22, 25, ink[i]),
                const SizedBox(height: 4),
                block(18, 3, cs.outline),
              ],
            ),
        ],
      );
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [for (int i = 0; i < (deep ? 4 : 5); i++) spine(i, deep)],
        ),
        block(96, deep ? 7 : 4, cs.outline, 2),
      ],
    );
  }

  return FittedBox(
    child: SizedBox(
      width: 116,
      height: 104,
      child: Center(
        child: SizedBox(width: 88, height: 74, child: layoutGraphic()),
      ),
    ),
  );
}

Widget _previewTheme(BuildContext c, Session s, String mode) {
  final light = themeFor(s.prefs, false).colorScheme,
      dark = themeFor(s.prefs, true).colorScheme;
  Widget preview(ColorScheme cs) {
    Widget block(double w, double h, Color color) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(h < 10 ? 4 : 10),
      ),
    );
    return ColoredBox(
      color: cs.surface,
      child: FittedBox(
        child: SizedBox(
          width: 100,
          height: 132,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              block(53, 58, cs.primaryContainer),
              const SizedBox(height: 7),
              block(52, 5, cs.onSurface),
              const SizedBox(height: 4),
              block(36, 4, cs.outline),
              const SizedBox(height: 4),
              block(76, 4, cs.secondaryContainer),
              const SizedBox(height: 7),
              Material(
                shape: _scallop,
                color: cs.primary,
                child: SizedBox.square(
                  dimension: 24,
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: cs.onPrimary,
                    size: 16,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  if (mode != 'System') return preview(mode == 'Dark' ? dark : light);
  return Stack(
    fit: StackFit.expand,
    children: [
      preview(light),
      ClipPath(clipper: const _NightHalf(), child: preview(dark)),
    ],
  );
}

class _NightHalf extends CustomClipper<Path> {
  const _NightHalf();
  @override
  Path getClip(Size size) => Path()
    ..moveTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();
  @override
  bool shouldReclip(_NightHalf oldClipper) => false;
}

Widget _libraryIsland(BuildContext c, Session s) {
  final mode = s.prefs.str('shelfMode', 'Shelves');
  final folders = s.library
      .rows('folders')
      .where((f) => f['id'] != '')
      .map((f) => f.str('name', f.str('title')).split('/').last)
      .where((e) => e.isNotEmpty)
      .toList();
  return _Island(_it(c, 'Libreria', 'Library'), [
    ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: _iconSeal(c, Icons.folder_outlined, role: 2),
      title: Text(
        tr(c, 'Folders and tags'),
        style: Theme.of(c).textTheme.titleMediumEmphasized,
      ),
      subtitle: folders.isEmpty
          ? Text(_it(c, 'Collega una cartella', 'Connect a folder'))
          : Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final name in folders.take(2))
                  Container(
                    margin: const EdgeInsets.only(top: 5),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: colors(c).onTertiaryContainer
                          .withValues(alpha: .09),
                    ),
                    child: Text(
                      name,
                      style: Theme.of(c).textTheme.labelMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => organize(c, s),
    ),
    _islandToggle(
      c,
      s,
      'audioFirst',
      Icons.headphones_rounded,
      _it(c, 'Apri su Audio', 'Start in Audio'),
      role: 2,
      hint: _it(
        c,
        'Mostra gli audiolibri all’avvio.',
        'Show audiobooks at startup.',
      ),
    ),
    const SizedBox(height: 14),
    LayoutBuilder(
      builder: (c, box) {
        final across =
            box.maxWidth >= 320 && MediaQuery.textScalerOf(c).scale(14) <= 17
            ? 4
            : 2;
        final modes = ['Shelves', 'Full 3D', 'Covers', 'List'];
        return Column(
          spacing: 10,
          children: [
            for (int j = 0; j < 4; j += across)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final v in modes.skip(j).take(across))
                    _previewChoice(
                      c,
                      tr(c, v),
                      _previewLibrary(c, v),
                      mode == v,
                      () => s.setPref('shelfMode', v),
                    ),
                ],
              ),
          ],
        );
      },
    ),
  ], role: 2);
}

Widget _appearanceIsland(BuildContext c, Session s) {
  final mode = s.prefs.str('brightness', 'System');
  return _Island(_it(c, 'Aspetto', 'Appearance'), [
    Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Text(
        _it(c, "Tema", "Theme"),
        style: Theme.of(c).textTheme.labelLargeEmphasized,
      ),
    ),
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final value in ['System', 'Light', 'Dark'])
          _previewChoice(
            c,
            tr(c, value),
            _previewTheme(c, s, value),
            value == mode || value == 'Dark' && mode == 'OLED',
            () => s.setPref('brightness', value),
            portrait: true,
          ),
      ],
    ),
  ], role: 1);
}

Widget _colourIsland(BuildContext c, Session s) {
  final mode = s.prefs.str('brightness', 'System');
  return _Island(_it(c, 'Schema colori', 'Color scheme'), [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 10,
        children: [
          for (final name in [
            ...palettes.keys,
            if (s.prefs.items('systemPalette').length == 5) 'System colors',
            'Custom color',
          ])
            _swatch(c, s, name),
        ],
      ),
    ),
    _islandLabel(c, _paletteName(c, s)),
    SwitchListTile(
      secondary: _iconSeal(c, Icons.contrast, role: 1),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      title: Text(
        _it(c, 'Nero puro', 'Pure black'),
        style: Theme.of(c).textTheme.titleMediumEmphasized,
      ),
      subtitle: Text(
        _it(
          c,
          'Usa il nero assoluto sugli schermi OLED con il tema scuro.',
          'Use the OLED dark theme',
        ),
      ),
      value: mode == 'OLED',
      onChanged: (v) => s.setPref('brightness', v ? 'OLED' : 'Dark'),
    ),
    const SizedBox(height: 12),
    _islandLink(
      c,
      Icons.palette_outlined,
      tr(c, 'Themes'),
      () => themes(c, s),
      role: 1,
      value:
          tr(c, 'Contrast') +
          ' · ' +
          tr(c, s.prefs.str('contrast', 'Standard')),
    ),
    _islandLink(
      c,
      Icons.dashboard_customize_outlined,
      tr(c, 'Customize'),
      () => customize(c, s),
      role: 1,
      value: _it(
        c,
        'Scorciatoie, densità e illustrazioni',
        'Shortcuts, density and illustrations',
      ),
    ),
  ], role: 1);
}

// The audio-only interval is independent of page and phrase shortcuts in the reader.
int _skipSeconds(Session s) => s.prefs
    .integer(
      'audioSkip',
      ReaderJumps(s.prefs).fallback.seconds!.round().clamp(1, 60),
    )
    .clamp(1, 120);
Widget _roundStep(
  BuildContext c,
  bool plus,
  VoidCallback? tap, {
  bool tonal = false,
  String? tooltip,
}) {
  final cs = colors(c);
  return IconButton.filled(
    tooltip:
        tooltip ??
        (plus ? _it(c, 'Aumenta', 'Increase') : _it(c, 'Riduci', 'Decrease')),
    onPressed: tap,
    style: IconButton.styleFrom(
      shape: const CircleBorder(),
      shapeVariant: ButtonShapeVariant.round,
      padding: EdgeInsets.zero,
      minimumSize: const Size.square(40),
      fixedSize: const Size.square(40),
      backgroundColor: tonal ? cs.secondaryContainer : cs.secondary,
      foregroundColor: tonal ? cs.onSecondaryContainer : cs.onSecondary,
    ),
    icon: Icon(plus ? Icons.add : Icons.remove),
  );
}

// Material connected toggles. Only the outside ends and the selected option are fully rounded.
Widget _presets<T>(
  BuildContext c,
  List<T> options,
  T selected,
  String Function(T) label,
  ValueChanged<T> change, {
  bool speed = false,
}) {
  final cs = colors(c);
  return LayoutBuilder(
    builder: (c, box) {
      final wide =
          box.maxWidth / options.length >=
          MediaQuery.textScalerOf(c).scale(speed ? 43 : 35);
      final columns = wide
          ? options.length
          : (box.maxWidth / MediaQuery.textScalerOf(c).scale(64)).floor().clamp(
              1,
              options.length,
            );
      return Wrap(
        alignment: WrapAlignment.center,
        spacing: 2,
        runSpacing: 2,
        children: [
          for (final (i, value) in options.indexed)
            SizedBox(
              width: (box.maxWidth - 2 * (columns - 1)) / columns - .02,
              child: Semantics(
                selected: selected == value,
                inMutuallyExclusiveGroup: true,
                child: FilledButton.tonal(
                  isSelected: selected == value,
                  style: ButtonStyle(
                    shape: WidgetStateProperty.resolveWith((states) {
                      final pressed = states.contains(WidgetState.pressed);
                      final r = Radius.circular(pressed ? 12 : 8);
                      const end = Radius.circular(48);
                      return RoundedRectangleBorder(
                        borderRadius: BorderRadiusDirectional.horizontal(
                          start: i % columns == 0 || value == selected
                              ? end
                              : r,
                          end:
                              i % columns == columns - 1 ||
                                  i == options.length - 1 ||
                                  value == selected
                              ? end
                              : r,
                        ),
                      );
                    }),
                    minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 2),
                    ),
                    backgroundColor: WidgetStatePropertyAll(
                      value == selected
                          ? (speed ? cs.primary : cs.secondary)
                          : speed
                          ? cs.secondaryContainer
                          : cs.surfaceBright,
                    ),
                    foregroundColor: WidgetStatePropertyAll(
                      value == selected
                          ? (speed ? cs.onPrimary : cs.onSecondary)
                          : speed
                          ? cs.onSecondaryContainer
                          : cs.onSurface,
                    ),
                  ),
                  onPressed: () => change(value),
                  child: Text(
                    label(value),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: value == 0 ? 11 : 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

// Voice, ListeningSection.RewindIllustration. The playhead moves independently from the pause point.
class _RewindPreview extends StatefulWidget {
  const _RewindPreview(this.seconds, this.limit);
  final int seconds, limit;
  @override
  State<_RewindPreview> createState() => _RewindState();
}

class _RewindState extends State<_RewindPreview>
    with SingleTickerProviderStateMixin {
  // Move briefly on entry and after a new interval. Do not keep a ticker
  // running for the whole settings page while the preview is offscreen.
  late final clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3334),
  );
  bool enabled = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (animate == enabled) return;
    enabled = animate;
    if (animate) {
      clock.forward(from: 0);
    } else {
      clock.stop();
    }
  }

  @override
  void didUpdateWidget(_RewindPreview old) {
    super.didUpdateWidget(old);
    if (enabled && old.seconds != widget.seconds) clock.forward(from: 0);
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(widget.seconds),
    curve: Curves.easeOutBack,
    duration: _motion(context, 520),
    tween: Tween(begin: 0, end: widget.seconds / widget.limit),
    builder: (c, amount, _) => CustomPaint(
      key: const ValueKey("rewind-illustration"),
      size: Size.infinite,
      painter: _RewindArt(
        colors(c),
        clock,
        amount,
        Directionality.of(c) == TextDirection.rtl,
      ),
    ),
  );
}

class _RewindArt extends CustomPainter {
  _RewindArt(this.cs, this.clock, this.amount, this.rtl)
    : super(repaint: clock);
  final ColorScheme cs;
  final Animation<double> clock;
  final double amount;
  final bool rtl;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, y = size.height * .72;
    final pause = .82 * w, x = pause - amount * w * .60, distance = pause - x;
    canvas.save();
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;
    canvas.drawLine(
      Offset(4, y),
      Offset(w - 4, y),
      p..color = cs.secondary.withValues(alpha: .25),
    );
    final wave = Path()..moveTo(4, y);
    for (double u = 4; u < x;) {
      u = math.min(x, u + 1);
      wave.lineTo(
        u,
        y + 2.5 * math.sin(2 * math.pi * (u / 16 + 2 * clock.value)),
      );
    }
    canvas.drawPath(wave, p..color = cs.secondary);
    canvas.drawCircle(
      Offset(pause, y),
      5,
      p
        ..strokeWidth = 2
        ..color = cs.onSecondaryContainer.withValues(alpha: .52),
    );
    if (distance > 6) {
      final arc = Path()
        ..moveTo(pause, y - 8)
        ..quadraticBezierTo(
          (pause + x) * .5,
          y - 8 - math.min(distance * .35, size.height * .6),
          x + 3,
          y - 10,
        );
      p.color = cs.tertiary;
      for (final m in arc.computeMetrics()) {
        for (double f = 0; f < m.length; f += 8) {
          canvas.drawPath(m.extractPath(f, math.min(f + 4, m.length)), p);
        }
      }
    }
    canvas.drawCircle(
      Offset(x, y),
      7,
      p
        ..style = PaintingStyle.fill
        ..color = cs.primary,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RewindArt old) =>
      amount != old.amount || old.cs != cs || rtl != old.rtl;
}

Widget _secondsChooser(BuildContext c, Session s, bool rewind) {
  final v = rewind ? s.prefs.integer('audioRewind', 0) : _skipSeconds(s),
      min = rewind ? 0 : 1,
      max = rewind ? 30 : 120;
  final cs = colors(c), type = Theme.of(c).textTheme;
  void choose(int n) => s.setPref(rewind ? 'audioRewind' : 'audioSkip', n);
  Widget arrow(bool ahead) => Material(
    color: cs.secondary,
    shape: const StadiumBorder(),
    child: SizedBox(
      width: 46,
      height: 32,
      child: Transform.flip(
        flipX: ahead,
        child: Icon(Icons.replay_rounded, size: 21, color: cs.onSecondary),
      ),
    ),
  );
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          rewind
              ? _it(c, 'Riavvolgimento automatico', 'Auto rewind')
              : _it(c, 'Durata del salto', 'Skip interval'),
          style: type.titleMediumEmphasized,
        ),
        const SizedBox(height: 3),
        Text(
          rewind
              ? _it(
                  c,
                  'Torna un po’ indietro quando riprendi dopo una pausa di almeno 30 secondi.',
                  'Go back a little after a pause of at least 30 seconds.',
                )
              : _it(
                  c,
                  'Di quanto avanzano o tornano indietro i pulsanti del lettore.',
                  'How far the playback buttons skip forward or back.',
                ),
          style: type.bodyMedium?.copyWith(
            height: 1.42,
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            _roundStep(c, false, v > min ? () => choose(v - 1) : null),
            Expanded(
              child: Column(
                children: [
                  ExcludeSemantics(
                    child: SizedBox(
                      height: 38,
                      child: rewind
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: _RewindPreview(v, max),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 6,
                                children: [
                                  arrow(false),
                                  Material(
                                    shape: _scallop,
                                    color: cs.primary,
                                    child: SizedBox.square(
                                      dimension: 36,
                                      child: Icon(
                                        Icons.play_arrow_rounded,
                                        color: cs.onPrimary,
                                        size: 21,
                                      ),
                                    ),
                                  ),
                                  arrow(true),
                                ],
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      v == 0
                          ? _it(c, 'Disattivato', 'Off')
                          : v == 1
                          ? _it(c, '1 secondo', '1 second')
                          : '$v ' + _it(c, 'secondi', 'seconds'),
                      textAlign: TextAlign.center,
                      style: displayType(c, 24).copyWith(color: cs.onSurface),
                    ),
                  ),
                ],
              ),
            ),
            _roundStep(c, true, v < max ? () => choose(v + 1) : null),
          ],
        ),
        const SizedBox(height: 12),
        _presets<int>(
          c,
          rewind ? [0, 2, 5, 10, 20] : [10, 15, 20, 30, 60],
          v,
          (n) => n == 0 ? _it(c, 'No', 'Off') : '$n',
          choose,
        ),
      ],
    ),
  );
}

Widget _listenIsland(BuildContext c, Session s) =>
    _Island(_it(c, 'Ascolto', 'Listening'), [
      _secondsChooser(c, s, false),
      const SizedBox(height: 30),
      _secondsChooser(c, s, true),
      const SizedBox(height: 14),
      _islandLink(
        c,
        Icons.tune_rounded,
        tr(c, 'Choose jumps'),
        () => _jumpPicker(c, s),
        value: _it(c, 'Lettura con audio', 'Read along'),
      ),
    ], role: 3);

List<Widget> _settingsContent(BuildContext c, Session s) => [
  _libraryIsland(c, s),
  _appearanceIsland(c, s),
  _colourIsland(c, s),
  _listenIsland(c, s),
  _Island(_it(c, 'Lettura e fumetti', 'Reading and comics'), [
    _islandLink(
      c,
      Icons.text_fields,
      tr(c, 'Reading font'),
      () => _font(c, s),
      role: 2,
    ),
    _islandToggle(
      c,
      s,
      'keepScreenOn',
      Icons.wb_sunny_outlined,
      tr(c, 'Keep screen on'),
      hint: tr(c, 'While Alessandria is open. Uses more battery.'),
      role: 2,
    ),
    _islandToggle(
      c,
      s,
      'resume',
      Icons.history,
      tr(c, 'Open last book at launch'),
      role: 2,
    ),
    _islandToggle(
      c,
      s,
      'whitePage',
      Icons.light_mode_outlined,
      tr(c, 'White reading pages'),
      role: 2,
    ),
    _islandToggle(
      c,
      s,
      'night',
      Icons.nightlight_outlined,
      tr(c, 'Warm night colors'),
      role: 2,
    ),
    _islandToggle(
      c,
      s,
      'rtl',
      Icons.menu_book,
      tr(c, 'Read manga right to left'),
      role: 2,
    ),
    _islandToggle(
      c,
      s,
      'stylus',
      Icons.draw_outlined,
      tr(c, 'Draw with stylus only'),
      role: 2,
    ),
  ], role: 2),
  _Island(tr(c, 'App'), [
    _islandLink(
      c,
      Icons.translate,
      tr(c, 'Language'),
      () => languages(c, s),
      value: _languages[s.prefs['locale']]?.$1 ?? _deviceLanguage(c),
    ),
    _islandLink(
      c,
      Icons.storage_rounded,
      tr(c, 'Data and storage'),
      () => _data(c, s),
    ),
    _islandLink(
      c,
      Icons.system_update_rounded,
      tr(c, 'Updates'),
      () => _updates(c, s),
      value: 'Alessandria ' + s.update.value.str('version'),
    ),
  ]),
  _Island(_it(c, 'Aiuto e feedback', 'Help and feedback'), [
    Row(
      children: [
        for (final (icon, label, tap) in <(IconData, String, VoidCallback)>[
          (Icons.info_outline, tr(c, 'About'), () => _about(c, s)),
          (Icons.forum_outlined, tr(c, 'Contact'), () => _contact(c, s)),
        ])
          Expanded(
            child: Card.filled(
              color: colors(c).surface,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: tap,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _iconSeal(c, icon, role: 1),
                      const SizedBox(height: 14),
                      Text(
                        label,
                        style: Theme.of(c).textTheme.labelLargeEmphasized,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  ], role: 1),
  Center(child: _appArt()),
  const SizedBox(height: 8),
  Center(child: Text('Alessandria ' + s.update.value.str('version'))),
];
