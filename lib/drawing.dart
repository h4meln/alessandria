part of 'main.dart';

double _inkDefaultWidth(String tool) => switch (tool) {
  'pen' => 3,
  'marker' => 7,
  'eraser' => 9,
  _ => 2,
};
String _inkDefaultColor(String tool) => switch (tool) {
  'pen' => '#4874ad',
  'marker' => '#ecbc40',
  _ => '#3d8969',
};
const _quickInks = ['#3d8969', '#b64f34', '#4874ad', '#944f95', '#ecbc40'];
Color _pigment(String hex) =>
    Color(int.parse('ff${markerHex(hex).substring(1)}', radix: 16));
void _startDrawing(Session s) {
  final recent = s.prefs.str('lastInkTool');
  final preferred = _Style(
    _Area.drawing,
    s,
  ).pins.where((p) => p != _Pin.eraser).firstOrNull;
  s.send(
    'tool',
    value: const ['pencil', 'pen', 'marker'].contains(recent)
        ? recent
        : preferred?.name ?? 'pencil',
  );
}

bool _realistic(_Style style) =>
    style.raw['realistic'] as bool? ?? style.layout != 2;
double _inkTrayHeight(_Style style, double available) {
  final height = switch (style.layout) {
    0 => _realistic(style) ? (style.compact ? 170.0 : 210.0) : 158.0,
    1 => 0.0,
    2 => style.compact ? 135.0 : 150.0,
    _ => style.compact ? 190.0 : 216.0,
  };
  return math.min(height, math.max(122.0, available * .52));
}

bool _needsSplit(_Style style, Size space) =>
    style.layout == 1 && space.height < 300 ||
    style.layout == 3 && (space.width < 302 || space.height < 344);

class _InkPreferences extends StatelessWidget {
  const _InkPreferences(this.s, this.style);
  final Session s;
  final _Style style;
  @override
  Widget build(BuildContext c) => Column(
    spacing: 6,
    children: [
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 6),
        title: Text(tr(c, 'Realistic tools')),
        value: _realistic(style),
        onChanged: (v) => style.save(s, {'realistic': v}),
      ),
      if (style.layout == 1 || style.layout == 3)
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 6),
          title: Text(tr(c, 'Left-handed')),
          value: style.raw.flag('leftHanded'),
          onChanged: (v) => style.save(s, {'leftHanded': v}),
        ),
    ],
  );
}

class _InkDot extends StatelessWidget {
  const _InkDot(this.hex, {this.size = 26, this.selected = false});
  final String hex;
  final double size;
  final bool selected;
  @override
  Widget build(BuildContext c) {
    final pigment = _pigment(hex);
    final rim = IconTheme.of(c).color ?? colors(c).onSurface;
    return Container(
      width: size + 8,
      height: size + 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          width: 2,
          color: selected ? rim : Colors.transparent,
        ),
      ),
      alignment: Alignment.center,
      child: AnimatedContainer(
        duration: _motion(c, 160),
        height: size,
        width: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: pigment,
          border: Border.all(color: rim.withValues(alpha: .28), width: 1.5),
        ),
        child: selected
            ? Center(
                child: Icon(
                  Icons.circle,
                  color:
                      ThemeData.estimateBrightnessForColor(pigment) ==
                          Brightness.dark
                      ? Colors.white
                      : Colors.black87,
                  size: 7,
                ),
              )
            : null,
      ),
    );
  }
}

class _WidthRow extends StatelessWidget {
  const _WidthRow(this.s, this.width, this.color);
  final Session s;
  final double width;
  final Color color;
  @override
  Widget build(BuildContext c) {
    void write(double value) => s.send('ink', value: {'width': value.round()});
    return Row(
      children: [
        CustomPaint(
          size: const Size(32, 18),
          painter: _InkSampleStroke(color, width),
        ),
        Expanded(
          child: Semantics(
            label: tr(c, 'Stroke width'),
            child: SliderTheme(
              data: SliderTheme.of(c).copyWith(
                trackHeight: 12,
                showValueIndicator: ShowValueIndicator.never,
              ),
              child: Scrub(width, 1, 32, null, write, preview: write),
            ),
          ),
        ),
        Text('${width.round()} px', style: Theme.of(c).textTheme.labelMedium),
      ],
    );
  }
}

class _InkSampleStroke extends CustomPainter {
  const _InkSampleStroke(this.color, this.width);
  final Color color;
  final double width;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(3, 12)
      ..cubicTo(12, -5, 13, 26, size.width - 3, 5);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = color
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width.clamp(1.5, 10),
    );
  }

  @override
  bool shouldRepaint(_InkSampleStroke old) =>
      old.color != color || old.width != width;
}

void _strokeSettings(BuildContext c, Session s) {
  final id = s.reader['id'];
  sheet<void>(
    c,
    'Drawing tools',
    (ctx) {
      if (id != s.reader['id']) return const [];
      final style = _Style(_Area.drawing, s);
      final tool = s.reader.str('tool'), hex = markerHex(s.reader.str('color'));
      final erasing = tool == 'eraser';
      return [
        Text(
          tr(ctx, 'Stroke width'),
          style: Theme.of(ctx).textTheme.titleSmall,
        ),
        _WidthRow(
          s,
          s.reader.number('width', _inkDefaultWidth(tool)),
          erasing ? colors(ctx).outline : _pigment(hex),
        ),
        if (erasing)
          Text(tr(ctx, 'Eraser · Ink only'))
        else
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: _InkDot(hex),
            title: Text(tr(ctx, 'Ink color')),
            subtitle: Text(tr(ctx, markerName(hex))),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _inkPalette(ctx, s),
          ),
        const Divider(),
        Wrap(
          spacing: 8,
          children: [
            for (final e in _Area.drawing.layouts.indexed)
              ChoiceChip(
                label: Text(tr(ctx, e.$2)),
                selected: style.layout == e.$1,
                onSelected: (_) => style.save(s, {'layout': e.$1}),
              ),
          ],
        ),
        _InkPreferences(s, style),
      ];
    },
    listen: s,
    area: _Area.drawing,
  );
}

class _DrawingWorkspace extends StatelessWidget {
  const _DrawingWorkspace(this.s);
  final Session s;
  @override
  Widget build(BuildContext c) {
    final style = _ScreenStyle.of(c)!;
    final native = s is NativeSession ? s as NativeSession : null;
    final tool = s.reader.str('tool');
    final width = s.reader.number('width', _inkDefaultWidth(tool));
    final paper = s.reader.flag('text') ? _paper(c, s) : colors(c).surface;
    final onPaper =
        ThemeData.estimateBrightnessForColor(paper) == Brightness.dark
        ? const Color(0xfffaf4e5)
        : const Color(0xff21362f);
    return SafeArea(
      child: Column(
        children: [
          Material(
            color: paper,
            child: IconTheme.merge(
              data: IconThemeData(color: onPaper),
              child: SizedBox(
                height: kToolbarHeight,
                child: Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: tr(c, 'Drawing tools'),
                        child: InkWell(
                          onTap: () => _strokeSettings(c, s),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: SizedBox(
                              height: 50,
                              child: Row(
                                children: [
                                  if (tool == 'eraser')
                                    Tooltip(
                                      message: tr(c, 'Eraser · Ink only'),
                                      child: const Icon(
                                        Icons.layers_clear_outlined,
                                        size: 20,
                                      ),
                                    )
                                  else
                                    _InkDot(s.reader.str('color'), size: 14),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      tr(c, _toolName(tool)),
                                      style: TextStyle(
                                        color: onPaper,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (MediaQuery.textScalerOf(c).scale(14) <=
                                      19) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      '${width.round()} px',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: onPaper.withValues(alpha: .8),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: tr(c, 'Hide drawing tools'),
                      onPressed: () => s.send('chrome', value: false),
                      icon: const Icon(Icons.expand_more),
                    ),
                    IconButton(
                      tooltip: tr(c, 'Undo stroke'),
                      onPressed:
                          native != null && native.lastVisibleStroke == null
                          ? null
                          : () => s.send('undo'),
                      icon: const Icon(Icons.undo_rounded),
                    ),
                    IconButton(
                      tooltip: tr(c, 'Redo stroke'),
                      onPressed: native?.canRedoInk != true
                          ? null
                          : () => s.send('redo'),
                      icon: const Icon(Icons.redo_rounded),
                    ),
                    IconButton.filled(
                      tooltip: tr(c, 'Finish drawing'),
                      style: IconButton.styleFrom(
                        minimumSize: const Size(48, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(_corner(c, 16)),
                        ),
                      ),
                      onPressed: () => s.send('tool', value: 'read'),
                      icon: Icon(
                        Icons.check_rounded,
                        color: colors(c).onPrimary,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                ),
              ),
            ),
          ),
          Expanded(child: _Enter(distance: 14, child: _DrawingTray(s, style))),
        ],
      ),
    );
  }
}

class _DrawingSample extends StatelessWidget {
  const _DrawingSample(this.s, this.style);
  final Session s;
  final _Style style;
  @override
  Widget build(BuildContext c) => ExcludeSemantics(
    child: IgnorePointer(
      child: SizedBox(
        height: 174,
        child: FittedBox(
          child: SizedBox(
            width: 360,
            height: style.layout == 1 ? 340 : 216,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (style.layout != 0)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (int i = 0; i < (style.layout == 1 ? 11 : 3); i++)
                        Container(
                          width: i % 3 == 2 ? 140 : 228,
                          height: 6,
                          margin: const EdgeInsets.only(top: 18, left: 18),
                          decoration: BoxDecoration(
                            color: colors(c).outlineVariant
                                .withValues(alpha: .5),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                _DrawingTray(s, style, preview: true),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _DrawingTray extends StatefulWidget {
  const _DrawingTray(this.s, this.style, {this.preview = false});
  final Session s;
  final _Style style;
  final bool preview;
  @override
  State<_DrawingTray> createState() => _DrawingTrayState();
}

class _DrawingTrayState extends State<_DrawingTray> {
  bool folded = false;
  Session get s => widget.s;
  _Style get style => widget.style;
  bool get left => style.raw.flag('leftHanded');
  bool get real => _realistic(style);
  List<String> get tools =>
      {...style.pins, ..._Area.drawing.tools}.map((p) => p.name).toList();
  String get active => widget.preview ? tools.first : s.reader.str('tool');
  String get hex => markerHex(
    widget.preview
        ? s.prefs.str('color_$active', _inkDefaultColor(active))
        : s.reader.str('color', _inkDefaultColor(active)),
  );
  double get width => widget.preview
      ? s.prefs.number('width_$active', _inkDefaultWidth(active))
      : s.reader.number('width', _inkDefaultWidth(active));
  bool get erasing => active == 'eraser';
  ColorScheme get scheme => colors(context);
  Color get liner => style.paper
      ? scheme.surface
      : Color.alphaBlend(
          scheme.primary.withValues(alpha: .1),
          scheme.surfaceContainerLow,
        );
  Color get leather => Color.alphaBlend(
    scheme.primary.withValues(
      alpha: scheme.brightness == Brightness.dark ? .36 : .72,
    ),
    const Color(0xff0a1312),
  );
  Color get pigment => erasing ? scheme.outline : _pigment(hex);
  void settings() => _strokeSettings(context, s);
  void choose(String tool) {
    if (tool == active) {
      settings();
    } else {
      s.send('tool', value: tool);
    }
  }

  Widget button(String tool, Widget child, {BorderRadius? radius}) {
    final name = tr(context, _toolName(tool));
    return Semantics(
      selected: tool == active,
      button: true,
      child: Tooltip(
        message: name,
        child: InkWell(
          key: ValueKey('tool-$tool'),
          borderRadius: radius ?? BorderRadius.circular(_corner(context, 18)),
          onTap: () => choose(tool),
          onLongPress: () {
            if (tool != active) s.send('tool', value: tool);
            settings();
          },
          child: child,
        ),
      ),
    );
  }

  Widget instrument(String tool, {double size = 126, Color? tint}) {
    if (!real)
      return Image.asset(
        'assets/tools/ic-$tool.png',
        width: 26,
        height: 26,
        color: tint ?? scheme.onSurface,
        excludeFromSemantics: true,
      );
    final asset = 'assets/tools/instrument-$tool.png';
    return SizedBox(
      height: size,
      width: size * 44 / 126,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Transform.translate(
            offset: const Offset(2, 3),
            child: Image.asset(
              asset,
              color: Colors.black.withValues(alpha: .10),
              excludeFromSemantics: true,
            ),
          ),
          Image.asset(asset, excludeFromSemantics: true),
        ],
      ),
    );
  }

  Widget swatch({bool vertical = false, bool arrow = true}) {
    final dot = erasing
        ? Icon(Icons.layers_clear_outlined, color: scheme.onSurface)
        : _InkDot(hex);
    final items = [dot, if (arrow) const Icon(Icons.expand_more, size: 17)];
    return Tooltip(
      message: tr(context, erasing ? 'Stroke width' : 'Ink color'),
      child: InkWell(
        borderRadius: BorderRadius.circular(_corner(context, 18)),
        onTap: erasing ? settings : () => _inkPalette(context, s),
        child: Center(
          child: Flex(
            direction: vertical ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            children: items,
          ),
        ),
      ),
    );
  }

  Widget quickInk(String ink) {
    final selected = hex == ink && !erasing;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: Tooltip(
          message: tr(context, markerName(ink)),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: () {
              if (erasing) _startDrawing(s);
              s.send('ink', value: {'color': ink});
            },
            child: Center(child: _InkDot(ink, selected: selected)),
          ),
        ),
      ),
    );
  }

  Widget pencilCase(double height) {
    final pocket = height < 155 ? 56.0 : 72.0;
    final lip = height - pocket - 10;
    final radius = BorderRadius.vertical(
      top: Radius.circular(_corner(context, 12)),
      bottom: Radius.circular(_corner(context, 26)),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 4,
          right: 4,
          bottom: 13,
          height: pocket + 38,
          child: Material(
            color: liner,
            elevation: 2,
            borderRadius: BorderRadius.circular(_corner(context, 26)),
          ),
        ),
        Positioned(
          left: 8,
          right: 8,
          top: 0,
          height: lip,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final tool in tools)
                Expanded(
                  child: Builder(
                    builder: (c) {
                      final chosen = tool == active;
                      final lift = real
                          ? math.min(lip - 48, math.min(28.0, lip * .23))
                          : 7.0;
                      return Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.none,
                        children: [
                          AnimatedPositioned(
                            duration: _motion(c, 220),
                            curve: Curves.easeOutCubic,
                            left: 0,
                            right: 0,
                            top: chosen ? 0 : lift,
                            bottom: 0,
                            child: Material(
                              type: MaterialType.transparency,
                              child: button(
                                tool,
                                Stack(
                                  alignment: Alignment.topCenter,
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned.fill(
                                      top: real ? lift : 0,
                                      child: Center(
                                        child: AnimatedContainer(
                                          duration: _motion(c, 200),
                                          width: 54,
                                          decoration: BoxDecoration(
                                            color: chosen
                                                ? scheme.primaryContainer
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.vertical(
                                              top: Radius.circular(
                                                _corner(c, 26),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (real)
                                      Positioned(
                                        top: 0,
                                        child: instrument(
                                          tool,
                                          size: math.min(144, lip + 22),
                                        ),
                                      )
                                    else
                                      Center(
                                        child: instrument(
                                          tool,
                                          tint: chosen
                                              ? scheme.onPrimaryContainer
                                              : scheme.onSurface,
                                        ),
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
                ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 10,
          height: pocket,
          child: Material(
            key: const ValueKey('ink-case'),
            elevation: 4,
            color: leather,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: CustomPaint(
              foregroundPainter: _Stitching(radius),
              child: IconTheme.merge(
                data: const IconThemeData(color: Color(0xfffff8e6)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      for (final color in _quickInks) quickInk(color),
                      Tooltip(
                        message: tr(context, 'Stroke width'),
                        child: InkWell(
                          onTap: settings,
                          borderRadius: BorderRadius.circular(
                            _corner(context, 14),
                          ),
                          child: Ink(
                            width: 56,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Colors.black12,
                              borderRadius: BorderRadius.circular(
                                _corner(context, 14),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CustomPaint(
                                  size: const Size(26, 18),
                                  painter: _InkSampleStroke(
                                    Colors.white,
                                    width,
                                  ),
                                ),
                                const Icon(Icons.expand_more, size: 17),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget rail(double height) {
    final r = Radius.circular(_corner(context, 27));
    final edge = left
        ? BorderRadius.horizontal(right: r)
        : BorderRadius.horizontal(left: r);
    final track = math.min(326.0, height);
    final offset = real ? 24.0 : 0.0;
    return SizedBox(
      height: track,
      width: 60 + offset,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned.fill(
            left: left ? 0 : offset,
            right: left ? offset : 0,
            child: Material(color: liner, elevation: 5, borderRadius: edge),
          ),
          Column(
            children: [
              const SizedBox(height: 6),
              for (final tool in tools)
                Expanded(
                  child: Builder(
                    builder: (c) {
                      final chosen = tool == active;
                      final inset = real ? (chosen ? 2.0 : 26.0) : 2.0;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedPositioned(
                            duration: _motion(c, 220),
                            curve: Curves.easeOutCubic,
                            left: left ? 0 : inset,
                            right: left ? inset : 0,
                            top: 0,
                            bottom: 0,
                            child: Material(
                              type: MaterialType.transparency,
                              child: button(
                                tool,
                                Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Positioned.fill(
                                      left: left ? 6 : 8,
                                      right: left ? 8 : 6,
                                      top: 2,
                                      bottom: 2,
                                      child: AnimatedContainer(
                                        duration: _motion(c, 180),
                                        decoration: BoxDecoration(
                                          color: chosen
                                              ? scheme.primaryContainer
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            _corner(c, 19),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (real)
                                      Positioned(
                                        left: left ? null : 0,
                                        right: left ? 0 : null,
                                        child: RotatedBox(
                                          quarterTurns: left ? 1 : 3,
                                          child: instrument(tool, size: 115),
                                        ),
                                      )
                                    else
                                      instrument(
                                        tool,
                                        tint: chosen
                                            ? scheme.onPrimaryContainer
                                            : scheme.onSurface,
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
                ),
              Padding(
                padding: EdgeInsets.only(
                  left: left ? 0 : offset,
                  right: left ? offset : 0,
                ),
                child: Column(
                  children: [
                    const Divider(height: 8, indent: 7, endIndent: 7),
                    Material(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(_corner(context, 18)),
                      child: SizedBox.square(
                        dimension: 48,
                        child: swatch(arrow: false),
                      ),
                    ),
                    IconButton(
                      tooltip: tr(context, 'Switch sides'),
                      onPressed: () => style.save(s, {'leftHanded': !left}),
                      icon: const Icon(Icons.swap_horiz_rounded),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ],
      ),
    );
  }

  Widget splitControls(double height) {
    final compact = height < 141;
    final tight = MediaQuery.textScalerOf(context).scale(11) > 15;
    final corner = Radius.circular(_corner(context, 24)),
        inside = Radius.circular(_corner(context, 5));
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _WidthRow(s, width, pigment),
        ),
        SizedBox(height: compact ? 4 : 8),
        SizedBox(
          height: compact ? 58 : 70,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 3,
            children: [
              for (final (i, tool) in tools.indexed)
                Expanded(
                  child: Builder(
                    builder: (c) {
                      final chosen = tool == active;
                      final shape = BorderRadius.horizontal(
                        left: chosen || i == 0 ? corner : inside,
                        right: chosen || i == 3 ? corner : inside,
                      );
                      final tint = chosen ? scheme.onPrimary : scheme.onSurface;
                      return Material(
                        color: chosen ? scheme.primary : liner,
                        borderRadius: shape,
                        animationDuration: _motion(c, 180),
                        clipBehavior: Clip.antiAlias,
                        child: button(
                          tool,
                          Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Expanded(
                                child: ClipRect(
                                  child: Align(
                                    alignment: Alignment.topCenter,
                                    child: OverflowBox(
                                      alignment: Alignment.topCenter,
                                      maxHeight: 100,
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: instrument(
                                          tool,
                                          size: 78,
                                          tint: tint,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (!tight)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    2,
                                    0,
                                    2,
                                    7,
                                  ),
                                  child: Text(
                                    tr(c, _toolName(tool)),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: tint,
                                      fontSize: 11,
                                      fontWeight: chosen
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          radius: shape,
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(width: 1),
              Material(
                color: liner,
                borderRadius: BorderRadius.all(corner),
                child: SizedBox(width: 56, child: swatch(vertical: true)),
              ),
            ],
          ),
        ),
        SizedBox(height: compact ? 8 : 16),
      ],
    );
  }

  Widget fan(double height) {
    const hub = 72.0;
    final offset = height - 12;
    final radius = math.min(136.0, offset - hub / 2 - 26);
    final outer = Radius.circular(offset - 30);
    final corner = Radius.circular(_corner(context, 22));
    final arc = BorderRadius.only(
      topLeft: left ? corner : outer,
      topRight: left ? outer : corner,
      bottomLeft: corner,
      bottomRight: corner,
    );
    final seam = BorderRadius.circular(_corner(context, 26));
    return Stack(
      children: [
        Positioned(
          bottom: 14,
          right: left ? 2 : null,
          left: left ? null : 2,
          child: Material(
            elevation: 4,
            color: scheme.surface,
            borderRadius: BorderRadius.circular(_corner(context, 18)),
            child: SizedBox(width: 72, height: 56, child: swatch()),
          ),
        ),
        Positioned(
          bottom: 12,
          left: left ? 0 : null,
          right: left ? null : 0,
          child: SizedBox.square(
            dimension: offset,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                IgnorePointer(
                  ignoring: folded,
                  child: AnimatedScale(
                    duration: _motion(context, 260),
                    curve: Curves.easeOutCubic,
                    scale: folded ? 0 : 1,
                    alignment: left
                        ? Alignment.bottomLeft
                        : Alignment.bottomRight,
                    child: Material(
                      color: liner,
                      elevation: 4,
                      borderRadius: arc,
                      clipBehavior: Clip.antiAlias,
                      // Extend each hit target down the shaft, between the
                      // four independently accessible tool tips and the hub.
                      child: GestureDetector(
                        excludeFromSemantics: true,
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (e) {
                          final point = e.localPosition;
                          final dx =
                              (left ? point.dx : offset - point.dx) - hub / 2;
                          final dy = offset - point.dy - hub / 2;
                          final index = (math.atan2(dy, dx) * 6 / math.pi)
                              .round()
                              .clamp(0, 3);
                          choose(tools[index]);
                        },
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
                for (final (i, tool) in tools.indexed)
                  Builder(
                    builder: (c) {
                      final a = i * math.pi / 6;
                      final chosen = tool == active;
                      final d = folded ? 0.0 : radius - (chosen ? 0 : 8);
                      final x = hub / 2 + d * math.cos(a) - 24;
                      return AnimatedPositioned(
                        duration: _motion(c, 220 + i * 25),
                        curve: Curves.easeOutCubic,
                        bottom: hub / 2 + d * math.sin(a) - 24,
                        left: left ? x : null,
                        right: left ? null : x,
                        width: 48,
                        height: 48,
                        child: ExcludeSemantics(
                          excluding: folded,
                          child: IgnorePointer(
                            ignoring: folded,
                            child: AnimatedOpacity(
                              opacity: folded ? 0 : 1,
                              duration: _motion(c, 145),
                              child: Material(
                                type: MaterialType.transparency,
                                child: button(
                                  tool,
                                  Stack(
                                    alignment: Alignment.center,
                                    clipBehavior: Clip.none,
                                    children: [
                                      AnimatedContainer(
                                        duration: _motion(c, 180),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: chosen
                                              ? scheme.primaryContainer
                                              : Colors.transparent,
                                        ),
                                      ),
                                      if (real)
                                        Positioned(
                                          top: 1,
                                          child: Transform.rotate(
                                            angle:
                                                (left ? 1 : -1) *
                                                (math.pi / 2 - a),
                                            alignment: const Alignment(0, -.64),
                                            child: instrument(tool, size: 128),
                                          ),
                                        )
                                      else
                                        instrument(
                                          tool,
                                          tint: chosen
                                              ? scheme.onPrimaryContainer
                                              : scheme.onSurface,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                Positioned(
                  left: left ? 0 : null,
                  right: left ? null : 0,
                  bottom: 0,
                  child: Material(
                    elevation: 5,
                    color: leather,
                    borderRadius: seam,
                    child: CustomPaint(
                      foregroundPainter: _Stitching(seam),
                      child: SizedBox.square(
                        dimension: hub,
                        child: IconButton(
                          tooltip: tr(
                            context,
                            folded ? 'Show drawing tools' : 'Fold tools',
                          ),
                          onPressed: () => setState(() => folded = !folded),
                          icon: AnimatedRotation(
                            turns: folded ? -.125 : 0,
                            duration: _motion(context, 220),
                            child: Icon(
                              folded
                                  ? Icons.edit_outlined
                                  : Icons.close_rounded,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (c, box) {
      final layout = style.layout;
      if (layout == 1 && box.maxHeight >= 300)
        return Align(
          alignment: left ? Alignment.centerLeft : Alignment.centerRight,
          child: rail(box.maxHeight),
        );
      final fallback = !widget.preview && _needsSplit(style, box.biggest);
      final h = widget.preview
          ? (layout == 3
                ? 216.0
                : layout == 2
                ? 150.0
                : 210.0)
          : fallback
          ? 126.0
          : _inkTrayHeight(style, box.maxHeight);
      final choice = fallback ? 2 : layout;
      final paper = _paper(c, s);
      final horizontal = box.maxWidth < 340 ? 6.0 : 12.0;
      // This fade belongs to the floating controls. It paints over the last
      // lines, never participates in layout or captures strokes.
      return Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          height: h + (widget.preview ? 0 : 32),
          width: choice == 3 ? double.infinity : 410 + 2 * horizontal,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              if (choice != 3 && !widget.preview)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(_corner(c, 28)),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: choice == 0
                              ? const [0, .38, .72, 1]
                              : const [0, .24, .64, 1],
                          colors: [
                            paper.withValues(alpha: 0),
                            paper.withValues(alpha: choice == 0 ? .58 : .93),
                            paper.withValues(alpha: .95),
                            paper.withValues(alpha: .16),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: horizontal,
                right: horizontal,
                bottom: 0,
                height: h,
                child: switch (choice) {
                  0 => pencilCase(h),
                  3 => fan(h),
                  _ => splitControls(h),
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _Stitching extends CustomPainter {
  const _Stitching(this.radius);
  final BorderRadius radius;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(radius.toRRect(Offset.zero & size).deflate(6));
    final thread = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xbbf5cf94);
    for (final contour in path.computeMetrics()) {
      for (double d = 0; d < contour.length; d += 5) {
        canvas.drawPath(contour.extractPath(d, d + 2.6), thread);
      }
    }
  }

  @override
  bool shouldRepaint(_Stitching old) => old.radius != radius;
}
