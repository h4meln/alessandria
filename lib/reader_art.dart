part of 'main.dart';

// Keep pagination based on the full viewport. These measurements only change
// the visible window, never stored offsets, pen coordinates or page counts.
class _MeasurePanel extends SingleChildRenderObjectWidget {
  const _MeasurePanel({required this.session, required super.child});
  final Session session;
  @override
  _PanelBox createRenderObject(BuildContext context) => _PanelBox(session);
  @override
  void updateRenderObject(BuildContext context, _PanelBox renderObject) {
    renderObject.session = session;
  }
}

class _PanelBox extends RenderProxyBox {
  _PanelBox(this.session);
  Session session;
  @override
  void performLayout() {
    super.performLayout();
    final s = session;
    if (s is! NativeSession || s.readerPanelHeight.value == size.height) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached && hasSize && !s.disposed)
        s.readerPanelHeight.value = size.height;
    });
  }
}

class _TextWindow extends StatefulWidget {
  const _TextWindow({required this.view, required this.child});
  final _LeafState view;
  final Widget child;
  @override
  State<_TextWindow> createState() => _TextWindowState();
}

class _TextWindowState extends State<_TextWindow> {
  final scroll = ScrollController();
  NativeSession get s => widget.view.s;
  double lead = 0;
  bool queued = false;
  double? lastViewport;
  bool revealing = false;
  @override
  void initState() {
    super.initState();
    s.highlight.addListener(reveal);
  }

  @override
  void dispose() {
    s.highlight.removeListener(reveal);
    scroll.dispose();
    super.dispose();
  }

  void reveal() {
    if (queued) return;
    queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      queued = false;
      if (!mounted ||
          widget.view.drawing ||
          !scroll.hasClients ||
          !scroll.position.hasContentDimensions)
        return;
      final position = scroll.position;
      final resized = lastViewport != position.viewportDimension;
      lastViewport = position.viewportDimension;
      if (position.isScrollingNotifier.value && !revealing) return;
      final t = s.timing, i = s.highlight.value, p = widget.view.page;
      if (s.linked &&
          s.following &&
          s.sample == 0 &&
          i < 0 &&
          s.reader.integer('page') == 0 &&
          scroll.offset > 0) {
        scroll.jumpTo(0);
        return;
      }
      if (t == null ||
          i < 0 ||
          i >= t.times.length ||
          t.section(i) != p.section)
        return;
      final base = t.bases[p.section];
      final boxes = widget.view.text!.getBoxesForSelection(
        TextSelection(
          baseOffset: t.starts[i] - base,
          extentOffset: t.ends[i] - base,
        ),
      );
      if (boxes.isEmpty) return;
      final box = boxes.first;
      final y = lead + box.top - p.top;
      final h = scroll.position.viewportDimension;
      if (y >= scroll.offset &&
          y + box.bottom - box.top <= scroll.offset + h - 8)
        return;
      final target = (y - h * .36)
          .clamp(0.0, scroll.position.maxScrollExtent)
          .toDouble();
      // Opening the book and measuring the dock can happen in consecutive
      // frames. Correct the restored word against the final viewport even
      // when the first scroll has not completed yet.
      if (resized || MediaQuery.disableAnimationsOf(context)) {
        scroll.jumpTo(target);
      } else if (!revealing) {
        revealing = true;
        scroll
            .animateTo(
              target,
              duration: const Duration(milliseconds: 230),
              curve: Curves.easeOutCubic,
            )
            .whenComplete(() {
              revealing = false;
            });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    return ValueListenableBuilder<double>(
      valueListenable: s.readerPanelHeight,
      builder: (c, height, _) {
        final mq = MediaQuery.of(c);
        final panel = height > 0 ? height - mq.padding.bottom : 60.0;
        final openings = view.text!.illustrationTops;
        final width = (view.widget.viewport ?? view.widget.size).width;
        final artHeight = _artHeight(width);
        lead = openings.isNotEmpty && openings.first == 0 ? 0 : 12;
        // Drawing replaces the reader chrome in place. Never size the page
        // or move its origin according to the shape or position of a tool.
        final visible = s.reader.flag('chrome') || view.drawing;
        final footer =
            s.reader.number('readingMarginY', 36) >= 26 && mq.size.height > 240
            ? mq.textScaler.scale(12) * 1.35 + 9
            : 0.0;
        final bottom = visible ? math.max(0.0, panel) : footer;
        final page = Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            for (final (index, top) in openings.indexed)
              Positioned(
                top: top + lead,
                left: 0,
                right: 0,
                height: artHeight,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: CustomPaint(
                      key: ValueKey(
                        index == 0
                            ? 'reader-illustration'
                            : 'reader-illustration-$index',
                      ),
                      painter: _Dunes(_paper(c, s)),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.only(top: lead),
              child: widget.child,
            ),
          ],
        );
        if (!view.drawing) reveal();
        return Padding(
          padding: EdgeInsets.only(
            top: visible ? kToolbarHeight : 0,
            bottom: view.drawing ? 0 : bottom,
          ),
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (event) {
              if (event.depth == 0 &&
                  lastViewport != event.metrics.viewportDimension) {
                reveal();
                WidgetsBinding.instance.ensureVisualUpdate();
              }
              return false;
            },
            child: ClipRect(
              clipper: _WholeLines(scroll, view.text!, view.page, lead),
              child: SingleChildScrollView(
                controller: scroll,
                primary: false,
                physics: view.drawing && !s.prefs.flag('stylus')
                    ? const NeverScrollableScrollPhysics()
                    : null,
                // Retain scroll extent if the linked player was open at the
                // very end of a page. All text may paint underneath the tools.
                padding: EdgeInsets.only(bottom: view.drawing ? bottom : 0),
                child: page,
              ),
            ),
          ),
        );
      },
    );
  }
}

bool _showDunes(Session s) =>
    s.prefs.str('readerIllustration', 'dune') == 'dune' &&
    !_Style(_Area.reader, s).paper;

class _ReaderPalette {
  const _ReaderPalette(
    this.accent,
    this.onAccent,
    this.panel,
    this.tone,
    this.bright,
    this.ink,
  );
  final Color accent, onAccent, panel, tone, bright, ink;
  factory _ReaderPalette.of(BuildContext c) {
    final scheme = colors(c);
    return _ReaderPalette(
      scheme.primary,
      scheme.onPrimary,
      scheme.surfaceContainer,
      scheme.secondaryContainer,
      scheme.surface,
      scheme.onSecondaryContainer,
    );
  }
}

Color _paper(BuildContext c, Session s) {
  if (s.prefs.flag('whitePage')) return Colors.white;
  if (s.prefs.flag('night')) return const Color(0xff241c16);
  return colors(c).surface;
}

Data _chapterRules(NativeSession s) {
  final rules = s.prefs['chapterRules']?[s.current?['id']];
  return rules is Data ? rules : const {};
}

// Draw just the original heading runs. This preview never opens a page,
// starts narration or writes a position to the book.
class _OpeningSample extends CustomPainter {
  _OpeningSample(
    this.section,
    this.opening,
    this.style,
    this.paper,
    this.artHeight,
    this.mx,
  );
  final Section section;
  final ChapterOpening opening;
  final TextStyle style;
  final Color paper;
  final double artHeight, mx;
  @override
  void paint(Canvas canvas, Size size) {
    final width = math.max(90.0, size.width - 2 * mx);
    final layout = layoutText(section, style, width);
    try {
      final first = layout._runs.indexWhere((r) => r.start == opening.start);
      if (first < 0) return;
      final edge = layout._runs[first].origin.dy;
      final leaf = Leaf(0, opening.start, opening.end, edge);
      layout.placeChapterHeading(artHeight, width, page: leaf);
      if (layout.illustrationTops.isEmpty) return;
      canvas.save();
      canvas.clipRect(Offset.zero & size);
      canvas.save();
      canvas.translate(0, layout.illustrationTops.first);
      _Dunes(paper).paint(canvas, Size(size.width, artHeight));
      canvas.restore();
      for (final run in layout._runs.skip(first)) {
        if (run.start >= opening.end) break;
        run.painter.paint(canvas, run.origin.translate(mx, -edge));
      }
      canvas.restore();
    } finally {
      layout.dispose();
    }
  }

  @override
  bool shouldRepaint(_OpeningSample old) =>
      style != old.style ||
      opening != old.opening ||
      mx != old.mx ||
      paper != old.paper ||
      artHeight != old.artHeight;
}

void _previewOpening(
  BuildContext c,
  NativeSession s,
  Section section,
  ChapterOpening opening,
) {
  final paper = _paper(c, s);
  final style = _readerType(c, s);
  sheet(
    c,
    'Preview',
    (ctx) => [
      LayoutBuilder(
        builder: (c, box) {
          final width = box.maxWidth;
          final height = _artHeight(width);
          final mx = s.reader
              .number('readingMarginX', 20)
              .clamp(0.0, width * .2)
              .toDouble();
          final layout = layoutText(
            section,
            style,
            math.max(90.0, width - 2 * mx),
          );
          double bottom = height;
          try {
            final top = layout._runs
                .firstWhere((r) => r.start == opening.start)
                .origin
                .dy;
            layout.placeChapterHeading(
              height,
              width,
              page: Leaf(0, opening.start, opening.end, top),
            );
            final last = layout._runs.lastWhere((r) => r.start < opening.end);
            bottom = math.max(
              height + (layout.illustrationTops.firstOrNull ?? 0),
              last.origin.dy + last.painter.height - top,
            );
          } finally {
            layout.dispose();
          }
          return Semantics(
            label: section.text.substring(opening.start, opening.end),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(_corner(c, 18)),
              child: ColoredBox(
                color: paper,
                child: CustomPaint(
                  key: const ValueKey('opening-preview'),
                  size: Size(width, bottom + 12),
                  painter: _OpeningSample(
                    section,
                    opening,
                    style,
                    paper,
                    height,
                    mx,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ],
  );
}

void _checkOpenings(BuildContext context, NativeSession s) {
  final id = s.current?.str('id');
  final sections = s.doc?.sections;
  if (id == null || sections == null) return;
  final entries = [
    for (final (i, section) in sections.indexed)
      for (final opening in section.openings)
        (
          key: '$i:${opening.start}',
          title: section.text
              .substring(opening.start, opening.end)
              .replaceAll(RegExp(r'\s*\n\s*'), '\n'),
          section: section,
          opening: opening,
          verified: opening.confirmed,
        ),
  ];
  var confirmed = _chapterRules(s).flag('confirmed');
  final skipped = _chapterRules(s).items('skip').whereType<String>().toSet();
  void save() {
    s.setPref('chapterRules', {
      ...?s.prefs['chapterRules'] as Data?,
      id: {'confirmed': confirmed, 'skip': skipped.toList()},
    });
  }

  sheet(
    context,
    'Check chapter openings',
    (ctx) => [
      StatefulBuilder(
        builder: (c, update) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr(c, 'These choices apply only to this book.')),
              const SizedBox(height: 12),
              if (entries.any((e) => !e.verified))
                SwitchListTile(
                  title: Text(tr(c, 'Only confirmed headings')),
                  value: confirmed,
                  onChanged: (v) {
                    update(() => confirmed = v);
                    save();
                  },
                ),
              SizedBox(
                height: math.min(
                  MediaQuery.sizeOf(c).height * .48,
                  entries.length * 106.0,
                ),
                child: ListView.separated(
                  primary: false,
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final row = entries[i];
                    final enabled = !confirmed || row.verified;
                    return Material(
                      color: colors(c).surfaceContainer,
                      borderRadius: BorderRadius.circular(_corner(c, 18)),
                      clipBehavior: Clip.antiAlias,
                      child: Row(
                        children: [
                          const SizedBox(width: 6),
                          IconButton.filledTonal(
                            tooltip: tr(c, 'Preview'),
                            icon: const Icon(Icons.landscape_outlined),
                            onPressed: () =>
                                _previewOpening(c, s, row.section, row.opening),
                          ),
                          Expanded(
                            child: CheckboxListTile(
                              value: enabled && !skipped.contains(row.key),
                              onChanged: !enabled
                                  ? null
                                  : (v) {
                                      update(() {
                                        if (v == true) {
                                          skipped.remove(row.key);
                                        } else {
                                          skipped.add(row.key);
                                        }
                                      });
                                      save();
                                    },
                              title: Text(
                                row.title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                tr(
                                  c,
                                  row.verified
                                      ? 'Book heading'
                                      : 'Detected by text',
                                ),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}

void _illustrationPicker(BuildContext context, Session s) {
  sheet(
    context,
    'Reader illustrations',
    (c) => [
      Text(tr(c, 'Illustrations frame the book’s own chapter headings.')),
      const SizedBox(height: 12),
      for (final dune in [true, false])
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: colors(c).surfaceContainer,
            shape: RoundedRectangleBorder(
              side: dune == _showDunes(s)
                  ? BorderSide(color: colors(c).primary, width: 2)
                  : BorderSide.none,
              borderRadius: BorderRadius.circular(_corner(context, 24)),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              selected: dune == _showDunes(s),
              contentPadding: const EdgeInsets.all(14),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(_corner(context, 12)),
                child: SizedBox(
                  width: 96,
                  height: 54,
                  child: ColoredBox(
                    color: colors(c).surface,
                    child: dune
                        ? CustomPaint(painter: _Dunes(colors(c).surface))
                        : Icon(
                            Icons.subject_rounded,
                            color: colors(c).onSurfaceVariant,
                          ),
                  ),
                ),
              ),
              title: Text(dune ? 'Dune' : tr(c, 'Plain paper')),
              trailing: Icon(
                dune == _showDunes(s)
                    ? Icons.check_circle
                    : Icons.circle_outlined,
              ),
              onTap: () {
                final style = _Style(_Area.reader, s);
                if (dune && style.paper) style.save(s, {'paper': false});
                s.setPref('readerIllustration', dune ? 'dune' : 'none');
                Navigator.pop(c);
              },
            ),
          ),
        ),
      if (s is NativeSession &&
          s.current != null &&
          _showDunes(s) &&
          (s.doc?.sections.any((v) => v.openings.isNotEmpty) ?? false))
        OutlinedButton.icon(
          onPressed: () => _checkOpenings(c, s),
          icon: const Icon(Icons.fact_check_outlined),
          label: Text(tr(c, 'Check chapter openings')),
        ),
    ],
  );
}

// Paint on the reader chrome, never in the section text or its ink layer.
class _Dunes extends CustomPainter {
  const _Dunes(this.paper);
  final Color paper;
  @override
  void paint(Canvas canvas, Size size) {
    final dark = paper.computeLuminance() < .4;
    final sand = dark ? const Color(0xffc68751) : const Color(0xffeaab58);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = sand;
    final paint = Paint();
    void fill(Path path, int color) =>
        canvas.drawPath(path, paint..color = Color(color));
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width, 0);
    canvas.scale(-size.width / 392, size.height / 132);
    canvas.drawPath(
      Path()
        ..moveTo(30, 99)
        ..cubicTo(143, 90, 189, -4, 392, 1)
        ..lineTo(392, 100)
        ..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [paper, sand.withValues(alpha: .21)],
        ).createShader(const Rect.fromLTWH(0, 0, 392, 104)),
    );
    const sun = Offset(307, 54);
    canvas.save();
    canvas.translate(sun.dx, 0);
    canvas.scale(size.height * 392 / (size.width * 132), 1);
    canvas.translate(-sun.dx, 0);
    canvas.drawCircle(sun, 48, line);
    canvas.drawCircle(
      sun,
      41.5,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xfff8c56d), Color(0xffda6835)],
        ).createShader(const Rect.fromLTWH(265, 12, 84, 84)),
    );
    canvas.restore();
    canvas.drawCircle(const Offset(263, 14), 4, Paint()..color = sand);
    for (final star in [
      const Offset(246, 22),
      const Offset(218, 55),
      const Offset(368, 23),
    ]) {
      canvas.drawLine(
        star - const Offset(0, 4),
        star + const Offset(0, 4),
        line,
      );
      canvas.drawLine(
        star - const Offset(4, 0),
        star + const Offset(4, 0),
        line,
      );
    }
    for (double i = 0; i < 5; i++) {
      canvas.drawLine(
        Offset(247, 49 + 4.5 * i),
        Offset(360, 49 + 4.5 * i),
        line
          ..strokeWidth = .6 + i * .35
          ..color = paper.withValues(alpha: .5),
      );
    }
    fill(
      Path()
        ..moveTo(110, 97)
        ..quadraticBezierTo(152, 80, 209, 78)
        ..lineTo(270, 71)
        ..lineTo(284, 65)
        ..lineTo(295, 67)
        ..lineTo(302, 61)
        ..lineTo(311, 65)
        ..lineTo(335, 57)
        ..lineTo(363, 60)
        ..lineTo(392, 53)
        ..lineTo(392, 101)
        ..close(),
      0xffedb577,
    );
    fill(
      Path()
        ..moveTo(221, 98)
        ..lineTo(308, 73)
        ..lineTo(335, 69)
        ..lineTo(358, 57)
        ..lineTo(360, 46)
        ..lineTo(369, 44)
        ..lineTo(375, 36)
        ..lineTo(381, 39)
        ..lineTo(392, 28)
        ..lineTo(392, 85)
        ..close(),
      0xffc46b3c,
    );
    fill(
      Path()
        ..moveTo(392, 23)
        ..lineTo(384, 34)
        ..lineTo(380, 46)
        ..lineTo(374, 49)
        ..lineTo(369, 59)
        ..lineTo(340, 69)
        ..lineTo(312, 82)
        ..lineTo(392, 80)
        ..close(),
      0xff783c2b,
    );
    fill(
      Path()
        ..moveTo(0, 92)
        ..quadraticBezierTo(61, 74, 134, 85)
        ..quadraticBezierTo(218, 93, 307, 76)
        ..lineTo(180, 117)
        ..lineTo(0, 116)
        ..close(),
      0xfff3c586,
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, 81)
        ..cubicTo(81, 81, 112, 107, 162, 106)
        ..cubicTo(245, 104, 294, 52, 392, 68)
        ..lineTo(392, 128)
        ..lineTo(0, 128)
        ..close(),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xfff3bd75), Color(0xffd58243), Color(0xffa44a2b)],
        ).createShader(const Rect.fromLTWH(0, 60, 392, 65)),
    );
    fill(
      Path()
        ..moveTo(151, 109)
        ..cubicTo(249, 104, 298, 59, 392, 69)
        ..lineTo(392, 112)
        ..close(),
      0xffac5431,
    );
    fill(
      Path()
        ..moveTo(131, 118)
        ..cubicTo(205, 100, 250, 104, 297, 96)
        ..cubicTo(349, 87, 376, 65, 392, 61)
        ..lineTo(392, 118)
        ..close(),
      0xffecac5f,
    );
    line
      ..strokeWidth = .7
      ..color = const Color(0x99ffdfa1);
    for (double i = 0; i < 12; i++) {
      canvas.drawPath(
        Path()
          ..moveTo(190 + i * 6, 114)
          ..quadraticBezierTo(277 + i * 1.6, 94 + i * 2, 403, 56 + i * 3.4),
        line,
      );
      canvas.drawPath(
        Path()
          ..moveTo(-5, 92 + i * 3.1)
          ..quadraticBezierTo(69, 71 + i * 4.2, 174, 117 + i * 1.2),
        line,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(0, 89)
        ..cubicTo(85, 92, 133, 133, 257, 95)
        ..cubicTo(331, 73, 351, 84, 392, 81)
        ..lineTo(392, 132)
        ..lineTo(0, 132)
        ..close(),
      paint..color = paper,
    );
    for (double i = 0; i < 2; i++) {
      canvas.drawPath(
        Path()
          ..moveTo(0, 94 + i * 6)
          ..cubicTo(112, 113 + i * 6, 160, 141 + i * 6, 263, 102 + i * 6)
          ..cubicTo(314, 83 + i * 6, 347, 88 + i * 6, 392, 86 + i * 6),
        line..color = sand.withValues(alpha: .6 - i * .22),
      );
    }
    for (final x in [271.0, 281.0]) {
      final k = x == 271 ? 1.0 : .78;
      canvas.save();
      canvas.translate(x, x == 271 ? 91 : 89);
      canvas.scale(k);
      canvas.drawCircle(
        const Offset(0, -12),
        1.85,
        paint..color = const Color(0xff432b24),
      );
      fill(
        Path()
          ..moveTo(-2, -10)
          ..lineTo(2, -10)
          ..lineTo(4, 0)
          ..lineTo(-4, 0)
          ..lineTo(-1, -6)
          ..lineTo(-7, -5)
          ..close(),
        0xff432b24,
      );
      fill(
        Path()
          ..moveTo(-2, 0)
          ..lineTo(-17, 7)
          ..lineTo(4, 0)
          ..close(),
        0x806e4329,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Dunes old) => old.paper != paper;
}

double _artHeight(double width) => (width * .325).clamp(92.0, 138.0);

// Exclude partial lines at both edges of the viewport. The scroll view
// still owns the full leaf, so dragging never changes pagination or anchors.
class _WholeLines extends CustomClipper<Rect> {
  _WholeLines(this.scroll, this.layout, this.page, this.lead)
    : super(reclip: scroll);
  final ScrollController scroll;
  final BookTextLayout layout;
  final Leaf page;
  final double lead;

  @override
  Rect getClip(Size size) {
    final dy = lead - page.top - (scroll.hasClients ? scroll.offset : 0);
    var top = 0.0, bottom = size.height;
    for (final run in layout._runs) {
      final start = run.origin.dy + dy;
      final end = start + run.painter.height;
      if (start >= size.height) break;
      if (end <= 0 || (start >= 0 && end <= size.height)) continue;
      for (final line in run.painter.computeLineMetrics()) {
        final baseline = start + line.baseline;
        final a = baseline - line.ascent, b = baseline + line.descent;
        if (b - a >= size.height * .6) continue;
        if (a < -.5 && b > 0) top = b;
        if (a < size.height && b > size.height + .5) bottom = a;
      }
    }
    return Rect.fromLTRB(0, top, size.width, math.max(top, bottom));
  }

  @override
  bool shouldReclip(_WholeLines old) => true;
}
