part of 'main.dart';

// Use the same spatial rhythm for navigation, disclosure and selection.
// No controller here owns a reader, a playback clock or a document.
Duration _motion(BuildContext context, [int ms = 260]) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

// A zero-duration AnimatedSize can notify a parent during layout. Bypass
// the size animation altogether for reduced motion and synchronous changes.
Widget _resize({
  required Duration duration,
  required Widget child,
  AlignmentGeometry alignment = Alignment.center,
  Curve curve = Curves.easeOutCubic,
}) => duration == Duration.zero
    ? child
    : AnimatedSize(
        duration: duration,
        alignment: alignment,
        curve: curve,
        child: child,
      );

class _Enter extends StatelessWidget {
  const _Enter({required this.child, super.key, this.distance = 12});
  final Widget child;
  final double distance;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    duration: _motion(context, 320),
    curve: Curves.easeOutCubic,
    tween: Tween(begin: 0, end: 1),
    child: child,
    builder: (_, v, content) => Opacity(
      opacity: v,
      child: Transform.translate(
        offset: Offset(0, distance * (1 - v)),
        child: content,
      ),
    ),
  );
}

double _radius(Session s) =>
    s.prefs.number('radius', 30).clamp(0, 48).toDouble();

// The themed card shape also animates when the corner slider changes.
double _corner(BuildContext c, double normal) {
  final shape = Theme.of(c).cardTheme.shape;
  return shape is RoundedRectangleBorder
      ? normal * shape.borderRadius.resolve(Directionality.of(c)).topLeft.x / 30
      : normal;
}

enum _Motif { shelf, voice, pages, horizon }

_Motif? _sheetMotif(String title) => switch (title) {
  'Show in library' ||
  'Library layout' ||
  'Sort library' ||
  'History' ||
  'Activity' ||
  'Library activity' ||
  'Add to library' ||
  'Create tag' ||
  'Edit tag' => _Motif.shelf,
  'Link an audiobook' ||
  'Playback speed' ||
  'Audiobook tools' ||
  'Go to time' ||
  'Fine seek' ||
  'Linked audiobook' ||
  'Transcription' => _Motif.voice,
  'Find in book' ||
  'Highlighted phrases' ||
  'Book note' ||
  'Image fit' ||
  'Reading font' ||
  'Go to page' ||
  'Image tools' ||
  'Reader illustrations' ||
  'Linked ebook' ||
  'Card corners' ||
  'Compare layouts' => _Motif.pages,
  'Ink color' ||
  'Custom color' ||
  'Privacy' ||
  'Share app link' ||
  'More actions' => _Motif.horizon,
  _ => null,
};

// Full-bleed header. The bottom sheet clips the top corners once. The
// native drag gesture still works from the handle, title and illustration.
Widget _sheetHeading(
  BuildContext c,
  String text, {
  bool short = false,
  bool fullPage = false,
}) {
  final motif = _plain(c) ? null : _sheetMotif(text);
  final cs = colors(c);
  final illustrated = motif != null;
  final ink = fullPage && illustrated ? cs.onPrimaryContainer : cs.onSurface;
  final dense = short || _dense(c);
  final artwork = illustrated && !short && fullPage;
  final top = fullPage ? MediaQuery.paddingOf(c).top : 0.0;
  return Material(
    key: const ValueKey('sheet-masthead'),
    color: artwork ? cs.primaryContainer : Colors.transparent,
    child: CustomPaint(
      painter: artwork
          ? _Panorama(
              cs.primary,
              cs.onPrimaryContainer,
              motif,
              Directionality.of(c) == TextDirection.rtl,
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!short && !fullPage)
            Padding(
              padding: EdgeInsets.only(
                top: dense ? 10 : 14,
                bottom: dense ? 3 : 6,
              ),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(_corner(c, 20)),
                  ),
                  color: ink.withValues(alpha: .5),
                ),
                child: const SizedBox(width: 32, height: 4),
              ),
            ),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              20,
              top +
                  (short
                      ? 2
                      : fullPage
                      ? 12
                      : 4),
              12,
              artwork ? (dense ? 19 : 31) : 6,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      tr(c, text),
                      style: illustrated
                          ? displayType(
                              c,
                              dense ? 29 : 34,
                            ).copyWith(color: ink, height: 1.08)
                          : Theme.of(c).textTheme.titleLargeEmphasized,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: MaterialLocalizations.of(c).closeButtonTooltip,
                  icon: const Icon(Icons.close_rounded, size: 22),
                  style: IconButton.styleFrom(
                    visualDensity: VisualDensity.standard,
                    backgroundColor: illustrated
                        ? cs.surface.withValues(alpha: .85)
                        : null,
                    foregroundColor: illustrated ? cs.onSurface : ink,
                  ),
                  onPressed: () => Navigator.maybePop(c),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

// Measure translated headings at the user's font size. An ordinary title
// keeps the standard toolbar, with an extra line only when it needs one.
AppBar _pageBar(BuildContext c, String label) {
  final type = Theme.of(c).textTheme;
  final screen = MediaQuery.sizeOf(c);
  final padding = MediaQuery.paddingOf(c);
  final width = math.max(1.0, screen.width - padding.horizontal - 56 - 32);
  final scaler = MediaQuery.textScalerOf(c);
  TextStyle selected = displayType(c, 30);
  double height = 0;
  bool fits() {
    final text = TextPainter(
      text: TextSpan(text: label, style: selected),
      textDirection: Directionality.of(c),
      textScaler: scaler,
      locale: Localizations.localeOf(c),
      maxLines: 2,
    )..layout(maxWidth: width);
    height = text.height.ceilToDouble();
    final result = !text.didExceedMaxLines && height < screen.height * .28;
    text.dispose();
    return result;
  }

  if (!fits()) {
    selected =
        type.titleMediumEmphasized ??
        type.titleMedium ??
        const TextStyle(fontSize: 16);
    fits();
  }
  return AppBar(
    backgroundColor: Colors.transparent,
    scrolledUnderElevation: 0,
    centerTitle: false,
    titleSpacing: 16,
    toolbarHeight: math.max(kToolbarHeight, height + 12),
    title: Text(
      label,
      style: selected,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

// Full pages keep the title and commit action available when the IME is open.
Future<T?> _task<T>(
  BuildContext context,
  String title,
  List<Widget> Function(BuildContext) contents, {
  Listenable? listen,
  Widget Function(BuildContext)? footer,
  bool overlay = false,
  _Area? area,
}) {
  final scope = area ?? _ScreenStyle.of(context)?.area;
  final inherited = InheritedTheme.capture(
    from: context,
    to: Navigator.of(context).context,
  );
  Widget build(BuildContext route) {
    Widget page(BuildContext c) => _screenPaper(
      c,
      Scaffold(
        backgroundColor: Colors.transparent,
        appBar: _pageBar(c, tr(c, title)),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: contents(c),
                      ),
                    ),
                  ),
                  if (footer != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                      child: footer(c),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Widget themed() => listen is Session
        ? _Surface(listen, scope, page)
        : inherited.wrap(Builder(builder: page));
    return listen == null
        ? themed()
        : ListenableBuilder(listenable: listen, builder: (c, _) => themed());
  }

  // Full-screen reader tasks must not push, translate or repaginate the canvas.
  if (overlay)
    return showGeneralDialog<T>(
      context: context,
      transitionDuration: _motion(context),
      barrierColor: Colors.transparent,
      pageBuilder: (c, _, _) => build(c),
      // Fade the page to paper before introducing new text. A direct
      // crossfade would superimpose the jump labels and the chapter.
      transitionBuilder: (c, animation, _, child) => Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(
            opacity: animation.drive(
              CurveTween(curve: const Interval(0, .3, curve: Curves.easeOut)),
            ),
            child: ColoredBox(color: colors(c).surface),
          ),
          FadeTransition(
            opacity: animation.drive(
              CurveTween(curve: const Interval(.3, 1, curve: Curves.easeOut)),
            ),
            child: SlideTransition(
              position: Tween(begin: const Offset(0, .035), end: Offset.zero)
                  .animate(
                    animation.drive(CurveTween(curve: Curves.easeOutCubic)),
                  ),
              child: child,
            ),
          ),
        ],
      ),
    );
  return Navigator.push<T>(context, MaterialPageRoute<T>(builder: build));
}

// Individual Material buttons retain their own ink, focus, selection and semantics.
Widget _connected(
  BuildContext c,
  List<({String label, IconData? icon, VoidCallback? tap, bool selected})>
  items, {
  bool primaryFirst = false,
  bool pillSelection = false,
  Widget Function(int, Widget)? wrapButton,
}) => LayoutBuilder(
  builder: (context, box) {
    final gap = pillSelection ? 3.0 : 2.0;
    final unit =
        (box.maxWidth - gap * (items.length - 1)) /
        (2 * items.length + (primaryFirst ? 1 : 0));
    final scaler = MediaQuery.textScalerOf(c);
    // Keep an entire translated word on one line. Narrow rows can carry
    // icons above their labels before we need full-width stacked buttons.
    bool stacked = false, verticalIcon = false;
    for (final (i, item) in items.indexed) {
      final label = TextPainter(
        text: TextSpan(
          text: item.label,
          style: Theme.of(c).textTheme.labelLarge,
        ),
        textDirection: Directionality.of(c),
        textScaler: scaler,
      )..layout();
      final room = unit * (primaryFirst && i == 0 ? 3 : 2) - 14;
      if (room < math.max(49, label.width) || scaler.scale(14) > 19)
        stacked = true;
      if (label.width + 22 > room) verticalIcon = true;
      label.dispose();
    }
    verticalIcon = verticalIcon && !stacked;
    Widget button(int i) {
      final item = items[i],
          selected = item.selected,
          primary = primaryFirst && i == 0;
      final shape = WidgetStateProperty.resolveWith<OutlinedBorder>((states) {
        final pressed = states.contains(WidgetState.pressed);
        if (pillSelection && (items.length == 1 || selected) && !pressed)
          return const StadiumBorder();
        final inner = Radius.circular(_corner(c, pressed ? 12 : 6)),
            outer = pillSelection && !pressed
                ? const Radius.circular(24)
                : Radius.circular(_corner(c, pressed ? 12 : 17));
        if (selected && !pressed)
          return RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_corner(c, 14)),
          );
        return RoundedRectangleBorder(
          borderRadius: stacked
              ? BorderRadius.vertical(
                  top: i == 0 ? outer : inner,
                  bottom: i == items.length - 1 ? outer : inner,
                )
              : BorderRadiusDirectional.horizontal(
                  start: i == 0 ? outer : inner,
                  end: i == items.length - 1 ? outer : inner,
                ),
        );
      });
      final style = ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
        visualDensity: VisualDensity.standard,
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        ),
        animationDuration: _motion(c, 180),
        shape: shape,
        backgroundColor: WidgetStatePropertyAll(
          primary || selected
              ? colors(c).primary
              : pillSelection
              ? colors(c).primaryContainer
              : primaryFirst
              ? colors(c).surface
              : colors(c).surfaceContainerHigh,
        ),
        foregroundColor: WidgetStatePropertyAll(
          primary || selected
              ? colors(c).onPrimary
              : pillSelection
              ? colors(c).onPrimaryContainer
              : colors(c).onSurface,
        ),
      );
      final button = Semantics(
        selected: selected,
        child: FilledButton.tonal(
          style: style,
          onPressed: item.tap,
          child: verticalIcon
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    if (item.icon != null || selected)
                      Icon(
                        selected ? Icons.check_rounded : item.icon,
                        size: 18,
                      ),
                    Text(item.label, textAlign: TextAlign.center),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (item.icon != null || selected) ...[
                      Icon(
                        selected ? Icons.check_rounded : item.icon,
                        size: 18,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(item.label, textAlign: TextAlign.center),
                    ),
                  ],
                ),
        ),
      );
      return wrapButton?.call(i, button) ?? button;
    }

    if (stacked)
      return Column(
        spacing: gap,
        children: [for (var i = 0; i < items.length; i++) button(i)],
      );
    return Row(
      spacing: gap,
      children: [
        for (var i = 0; i < items.length; i++)
          Expanded(flex: primaryFirst && i == 0 ? 3 : 2, child: button(i)),
      ],
    );
  },
);

Widget _options<T>(
  BuildContext c,
  Map<T, String> values,
  T current,
  ValueChanged<T> change,
) => _connected(c, [
  for (final option in values.entries)
    (
      label: tr(c, option.value),
      icon: null,
      tap: () => change(option.key),
      selected: current == option.key,
    ),
]);

class _Landscape extends CustomPainter {
  const _Landscape(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final w = size.width, h = size.height;
    final r = math.min(w * .15, h * .32);
    final sun = Offset(w - r * 1.48, h * .34);
    final brush = Paint();
    final horizon = h * .72;
    Path contour(int i) {
      double y = horizon + h * (i - 1) * .075;
      return Path()
        ..moveTo(0, y + h * .09)
        ..cubicTo(
          w * .37,
          y - h * .09,
          w * .44,
          y + h * .37,
          w * .77,
          y - h * .09,
        )
        ..cubicTo(
          w * .90,
          y - h * .26,
          w * .97,
          y - h * .06,
          w * 1.08,
          y - h * (.42 - i * .08),
        );
    }

    // Clip the disc and its rings at the far ridge, even on translucent surfaces.
    canvas.save();
    canvas.clipPath(
      contour(0)
        ..lineTo(w * 1.08, -1)
        ..lineTo(-1, -1)
        ..close(),
    );
    // Work in logical pixels so the sun stays round on both a short
    // sheet header and a tall cover panel.
    for (final d in [1.32, 1.14, 1.0]) {
      brush
        ..style = d == 1 ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = .85
        ..color = color.withValues(alpha: d == 1 ? .105 : .16);
      canvas.drawCircle(sun, r * d, brush);
    }
    canvas.restore();
    for (int i = 0; i < 3; i++) {
      final ridge = contour(i);
      final edge = Path.from(ridge)
        ..lineTo(w * 1.08, h + 2)
        ..lineTo(0, h + 2)
        ..close();
      brush
        ..style = PaintingStyle.fill
        ..color = color.withValues(alpha: .024 + i * .008);
      canvas.drawPath(edge, brush);
      for (int k = 0; k < 4; k++) {
        final path = ridge.shift(Offset(0, k * h * .016));
        brush
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..shader = LinearGradient(
            colors: [
              Colors.transparent,
              color.withValues(alpha: .035),
              color.withValues(alpha: .19),
            ],
            stops: const [0, .38, 1],
          ).createShader(Offset.zero & size);
        canvas.drawPath(path, brush);
        brush.shader = null;
      }
    }
    _star(
      canvas,
      Offset(sun.dx - 1.6 * r, sun.dy - r * .36),
      math.min(8, r * .22),
      color.withValues(alpha: .18),
    );
    _star(
      canvas,
      Offset(w - r * .55, h * .25),
      math.min(4, r * .17),
      color.withValues(alpha: .52),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Landscape old) => color != old.color;
}

// Only navigation destinations share the grid. Switches, data and
// destructive actions stay in full-width rows, even at large widths.
typedef _Destination = (IconData, String, VoidCallback, String?);

// A press brings the icon in from the corner. The InkWell owns the tap,
// focus, ripple and cancellation, including when a press becomes a scroll.
class _NavigationCard extends StatefulWidget {
  const _NavigationCard(this.s, this.item, {this.role, super.key});
  final Session s;
  final _Destination item;
  final int? role;
  @override
  State<_NavigationCard> createState() => _NavigationCardState();
}

class _NavigationCardState extends State<_NavigationCard> {
  bool pressed = false;
  @override
  Widget build(BuildContext c) {
    final (icon, label, open, summary) = widget.item;
    final scheme = colors(c), type = Theme.of(c).textTheme;
    final dense = _dense(c);
    final corner = _radius(widget.s);
    final duration = _motion(c, pressed ? 110 : 260);
    final (background, foreground, strong) = switch (widget.role) {
      1 => (scheme.primaryContainer, scheme.onPrimaryContainer, scheme.primary),
      2 => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
        scheme.tertiary,
      ),
      3 => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        scheme.secondary,
      ),
      _ => (scheme.surfaceContainer, scheme.onSurface, scheme.primary),
    };
    final detail = widget.role == null ? scheme.onSurfaceVariant : foreground;
    final countInk = switch (widget.role) {
      2 => scheme.onTertiary,
      3 => scheme.onSecondary,
      _ => scheme.onPrimary,
    };
    final external =
        label == 'Source code' || label == 'Contact' || label == 'User guide';
    return AnimatedScale(
      scale: pressed ? .974 : 1,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: Card.filled(
        color: background,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(corner),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onHighlightChanged: (v) {
            if (mounted && v != pressed) setState(() => pressed = v);
          },
          onTap: open,
          child: Stack(
            children: [
              if (widget.role != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      key: const ValueKey('browse-landscape'),
                      painter: _Landscape(strong),
                    ),
                  ),
                )
              else
                PositionedDirectional(
                  top: 0,
                  start: 0,
                  end: 0,
                  height: dense ? 64 : 78,
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _Orbit(
                        strong,
                        Directionality.of(c) == TextDirection.rtl,
                        dense,
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.all(dense ? 12 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (widget.role case final role?)
                          _iconSeal(c, icon, role: role)
                        else
                          _badge(c, icon),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: widget.role != null && summary != null
                                ? Material(
                                    key: ValueKey(('browse-count', label)),
                                    color: strong,
                                    shape: const StadiumBorder(),
                                    child: Padding(
                                      padding:
                                          const EdgeInsetsDirectional.fromSTEB(
                                            11,
                                            5,
                                            6,
                                            5,
                                          ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              summary,
                                              style: type.titleMediumEmphasized
                                                  ?.copyWith(
                                                    color: countInk,
                                                    fontWeight: FontWeight.w700,
                                                    fontFeatures: const [
                                                      ui.FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                            ),
                                            Icon(
                                              Icons.chevron_right_rounded,
                                              size: 17,
                                              color: countInk,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  )
                                : Icon(
                                    external
                                        ? Icons.open_in_new_rounded
                                        : Icons.chevron_right_rounded,
                                    size: 19,
                                    color: detail,
                                  ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: dense ? 9 : 15),
                    Text(
                      tr(c, label),
                      style: widget.role == null
                          ? type.titleMediumEmphasized?.copyWith(
                              color: foreground,
                            )
                          : displayType(
                              c,
                              dense || MediaQuery.sizeOf(c).width < 360
                                  ? 21
                                  : 24,
                            ).copyWith(color: foreground, height: 1.1),
                    ),
                    if (widget.role == null &&
                        summary != null &&
                        summary.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        tr(c, summary),
                        style: type.bodySmall?.copyWith(color: detail),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Orbit extends CustomPainter {
  const _Orbit(this.color, this.rtl, this.dense);
  final Color color;
  final bool rtl, dense;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final d = dense ? 29.0 : 36.0;
    final center = Offset(d, d);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .85;
    for (final r in [.74, .89, 1.08]) {
      p.color = color.withValues(alpha: .115 - (r - .74) * .21);
      canvas.drawCircle(center, d * r, p);
    }
    _star(
      canvas,
      Offset(d * 1.83, d * .68),
      d * .106,
      color.withValues(alpha: .62),
    );
    _star(
      canvas,
      Offset(d * .68, d * 1.73),
      d * .061,
      color.withValues(alpha: .53),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Orbit old) =>
      color != old.color || dense != old.dense || rtl != old.rtl;
}

Widget _destinations(
  BuildContext c,
  Session s,
  List<_Destination> items, {
  bool tonal = false,
}) {
  if (items.isEmpty) return const SizedBox.shrink();
  const roles = [1, 2, 2, 3];
  Widget card(int i) => _NavigationCard(
    s,
    items[i],
    role: tonal ? roles[i % roles.length] : null,
    key: ValueKey(items[i].$2),
  );
  return LayoutBuilder(
    builder: (ctx, box) {
      if (_plain(c) ||
          items.length < 2 ||
          box.maxWidth < (tonal ? 280 : 320) ||
          MediaQuery.textScalerOf(c).scale(16) > 19) {
        return _cluster(s, [
          for (final (icon, label, open, info) in items)
            _row(c, s, icon, label, open, info: info),
        ]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < items.length; i += 2) ...[
            if (i + 1 == items.length)
              card(i)
            else
              IntrinsicHeight(
                child: Row(
                  spacing: 8,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: card(i)),
                    Expanded(child: card(i + 1)),
                  ],
                ),
              ),
            const SizedBox(height: 8),
          ],
        ],
      );
    },
  );
}

Widget _emptyPanel(
  BuildContext c,
  Session s, {
  required IconData icon,
  String? title,
  required String hint,
  List<Widget> actions = const [],
}) {
  final cs = colors(c);
  final short = _dense(c) || MediaQuery.sizeOf(c).height < 720;
  return Card.filled(
    margin: EdgeInsets.zero,
    color: cs.surfaceContainer,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(_radius(s)),
    ),
    child: _illustratedPanel(
      c,
      _Motif.shelf,
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              short ? 8 : 24,
              16,
              short ? 8 : 18,
            ),
            child: Center(
              child: Material(
                shape: _scallop,
                color: cs.primaryContainer,
                child: SizedBox.square(
                  dimension: short ? 44 : 64,
                  child: Icon(
                    icon,
                    color: cs.onPrimaryContainer,
                    size: short ? 23 : 30,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title != null) ...[
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: displayType(c, 30),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: Theme.of(c).textTheme.bodyMedium
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  ...actions,
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _feature(
  BuildContext c,
  Session s,
  Widget child, {
  bool illustrated = true,
}) => Card.filled(
  margin: EdgeInsets.zero,
  clipBehavior: Clip.antiAlias,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(_radius(s)),
    side: _plain(c)
        ? BorderSide(color: colors(c).outlineVariant)
        : BorderSide.none,
  ),
  color: _plain(c) ? colors(c).surface : colors(c).primaryContainer,
  child: CustomPaint(
    painter: illustrated && !_plain(c) ? _Landscape(colors(c).primary) : null,
    child: DefaultTextStyle(
      style: Theme.of(c).textTheme.bodyMedium!.copyWith(
        color: _plain(c) ? colors(c).onSurface : colors(c).onPrimaryContainer,
      ),
      child: Padding(
        padding: EdgeInsets.all(_dense(c) ? 10 : 16),
        child: child,
      ),
    ),
  ),
);

bool _isImage(Data b) => b.flag('imageOnly') || b['label'] == 'Image';
String _formatOf(Data b) {
  final ext = path
      .extension(b.str('filename'))
      .replaceFirst('.', '')
      .toUpperCase();
  if (ext.isNotEmpty && ext.length <= 6) return ext;
  return b.str('label', kinds[b['kind']] ?? 'Book');
}

String _positionOf(Data b, [BuildContext? context]) {
  String label(String name) => context == null ? name : tr(context, name);
  if (_isImage(b)) return label('Image');
  if (b['kind'] == 'audio') {
    final duration = b.number('duration');
    return [
      b.number('time') > 0 ? clock(b.number('time')) : label('Not started'),
      if (duration > 0) clock(duration),
    ].join(' / ');
  }
  final position = b.str('position');
  if (context != null &&
      Localizations.localeOf(context).languageCode == 'it' &&
      position.startsWith('Page ')) {
    return position
        .replaceFirst('Page ', 'Pagina ')
        .replaceFirst(' of ', ' di ');
  }
  return position;
}

String _openLabel(Data b) {
  if (_isImage(b)) return 'View image';
  if (b['kind'] == 'audio')
    return b['link'] != null ? 'Open linked reader' : 'Open player';
  if (b.integer('opened') == 0) return 'Start reading';
  final page =
      (b['displayPosition'] as Data?)?.integer('index') ?? b.integer('page');
  return b.integer('pages') > 0 && page + 1 >= b.integer('pages')
      ? 'Open last page'
      : 'Continue reading';
}

IconData _formatIcon(Data b) => b['kind'] == 'audio'
    ? Icons.headphones
    : _isImage(b)
    ? Icons.image_outlined
    : Icons.menu_book_outlined;
String _bookSummary(BuildContext c, Data b) => {
  _formatOf(b),
  if (b['kind'] == 'audio' && b['link'] != null) tr(c, 'Linked'),
  b.str('author'),
  _positionOf(b, c),
}.where((s) => s.isNotEmpty).join(' · ');
String _recentSummary(BuildContext c, Data b) {
  final date = DateTime.fromMillisecondsSinceEpoch(b.integer('opened'));
  return '${MaterialLocalizations.of(c).formatShortDate(date)} · ${_bookSummary(c, b)}';
}

// Thumbnails belong to the library UI. They never enter the 3D texture path
// or create full-size local copies of linked photos.
class _LibraryArt extends StatelessWidget {
  const _LibraryArt(this.s, this.b, {this.fit = BoxFit.cover});
  final Session s;
  final Data b;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    final session = s;
    if (b['kind'] == 'audio') {
      // Linked titles can share a jacket. Keep the two formats distinguishable
      // even with a long title or when the metadata line is clipped.
      return LayoutBuilder(
        builder: (c, box) {
          final small = box.maxWidth < 72;
          return Stack(
            fit: StackFit.expand,
            children: [
              Cover(s, b),
              PositionedDirectional(
                start: small ? 2 : 5,
                bottom: small ? 2 : 10,
                child: Material(
                  color: colors(c).surface,
                  borderRadius: BorderRadius.circular(
                    _corner(context, small ? 6 : 9),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(small ? 2 : 5),
                    child: Icon(
                      Icons.headphones_rounded,
                      color: colors(c).primary,
                      size: small ? 13 : 17,
                      semanticLabel: tr(c, 'Audiobook'),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    }
    if (!_isImage(b) || b['cover'] != null || session is! NativeSession)
      return Cover(s, b);
    return ClipRRect(
      borderRadius: BorderRadius.circular(_corner(context, 8)),
      child: _ImageThumbnail(session, b, fit, key: ValueKey(b['id'])),
    );
  }
}

class _ImageThumbnail extends StatefulWidget {
  const _ImageThumbnail(
    this.session,
    this.book,
    this.fit, {
    super.key,
    this.fallback,
  });
  final Widget? fallback;
  final NativeSession session;
  final Data book;
  final BoxFit fit;
  @override
  State<_ImageThumbnail> createState() => _ImageThumbnailState();
}

class _ImageThumbnailState extends State<_ImageThumbnail> {
  late final Future<Uint8List?> preview = load();
  Future<Uint8List?> load() async {
    final src = await widget.session.source(widget.book);
    if (!mounted) return null;
    return await widget.session.platform('imageThumbnail', {'src': src})
        as Uint8List?;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: preview,
    builder: (c, snapshot) {
      final bytes = snapshot.data;
      final fallback = widget.fallback ?? Cover(widget.session, widget.book);
      if (bytes == null) return fallback;
      return Image.memory(
        bytes,
        fit: widget.fit,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => fallback,
      );
    },
  );
}
