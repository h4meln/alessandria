part of 'main.dart';

// The original four Alessandria motifs stay behind the sheet, outside the scrolling content.
Widget _illustratedPanel(BuildContext c, _Motif motif, Widget child) {
  final cs = colors(c);
  if (_plain(c) || MediaQuery.highContrastOf(c) || cs.surface == Colors.black)
    return child;
  final dark = cs.brightness == Brightness.dark;
  final accent = switch (motif) {
    _Motif.pages => cs.tertiary,
    _Motif.horizon => cs.tertiary,
    _ => cs.primary,
  };
  final tint = switch (motif) {
    _Motif.pages => cs.tertiaryContainer,
    _Motif.horizon => cs.tertiaryContainer,
    _ => cs.primaryContainer,
  };
  return Stack(
    key: const ValueKey("sheet-artwork"),
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: ClipRect(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.lerp(
                        cs.surfaceContainerLow,
                        tint,
                        dark ? .36 : .52,
                      )!,
                      cs.surfaceContainerLow,
                      Color.lerp(
                        cs.surfaceContainerLow,
                        cs.tertiaryContainer,
                        dark ? .27 : .41,
                      )!,
                    ],
                    stops: const [0, .5, 1],
                  ),
                ),
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(
                    sigmaX: 1.55,
                    sigmaY: 1.55,
                    tileMode: TileMode.clamp,
                  ),
                  child: Opacity(
                    opacity: dark ? .44 : .64,
                    child: CustomPaint(
                      painter: _SheetScape(
                        accent,
                        cs.onSurface,
                        motif,
                        Directionality.of(c) == TextDirection.rtl,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      Material(type: MaterialType.transparency, child: child),
    ],
  );
}

class _SheetScape extends CustomPainter {
  const _SheetScape(this.accent, this.ink, this.motif, this.rtl);
  final Color accent, ink;
  final _Motif motif;
  final bool rtl;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    // Keep the horizon clear of labels. Scale the original scene equally along both axes.
    final full = _Panorama(accent, ink, motif, false);
    final zoom = (w / 234).clamp(1.3, 2.1);
    canvas.save();
    canvas.scale(zoom);
    full.paint(canvas, Size(w / zoom, h / zoom));
    canvas.restore();
    // A soft glow and a second horizon at the trailing edge of tall panels.
    if (h > 450) {
      final glow = Rect.fromCircle(center: Offset(w * .91, 58), radius: 160);
      canvas.drawRect(
        glow,
        Paint()
          ..shader = RadialGradient(
            colors: [
              accent.withValues(alpha: .21),
              accent.withValues(alpha: 0),
            ],
          ).createShader(glow),
      );
      final rect = Rect.fromLTWH(0, 0, w, 146);
      canvas.saveLayer(
        rect,
        Paint()..color = Colors.white.withValues(alpha: .70),
      );
      full.paint(canvas, Size(w, 128));
      canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Colors.white, Colors.transparent],
            stops: [0, .54, .87],
          ).createShader(rect),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SheetScape old) =>
      old.accent != accent ||
      old.ink != ink ||
      old.motif != motif ||
      old.rtl != rtl;
}

Widget _screenPaper(BuildContext c, Widget child) {
  final cs = colors(c);
  if (_plain(c) || MediaQuery.highContrastOf(c) || cs.surface == Colors.black)
    return ColoredBox(color: cs.surface, child: child);
  return DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          Color.lerp(cs.primaryContainer, cs.surface, .40)!,
          cs.surface,
          Color.lerp(cs.tertiaryContainer, cs.surface, .55)!,
        ],
        stops: const [0, .55, 1],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

Widget _badge(BuildContext c, IconData icon) {
  if (_plain(c)) return Icon(icon);
  final cs = colors(c);
  final danger = {
    Icons.delete_outline,
    Icons.delete_outline_rounded,
    Icons.folder_off_outlined,
  }.contains(icon);
  final voice = {
    Icons.headphones_rounded,
    Icons.headphones,
    Icons.graphic_eq,
    Icons.transcribe,
    Icons.history,
    Icons.headphones_outlined,
    Icons.update,
    Icons.lightbulb_outline,
    Icons.system_update_alt_outlined,
    Icons.landscape_outlined,
  }.contains(icon);
  final folder = {
    Icons.folder_outlined,
    Icons.create_new_folder_outlined,
    Icons.folder_copy_outlined,
    Icons.storage_rounded,
    Icons.storage_outlined,
    Icons.link,
    Icons.forum_outlined,
    Icons.palette_outlined,
    Icons.share_outlined,
    Icons.copy_all_outlined,
  }.contains(icon);
  final book = {
    Icons.menu_book,
    Icons.menu_book_outlined,
    Icons.sell_outlined,
    Icons.text_fields,
    Icons.font_download_outlined,
    Icons.timer_outlined,
    Icons.description_outlined,
    Icons.science_outlined,
    Icons.bug_report_outlined,
  }.contains(icon);
  final shape = danger
      ? MaterialShapes.cookie9Sided
      : voice
      ? MaterialShapes.clover8Leaf
      : folder
      ? MaterialShapes.cookie6Sided
      : book
      ? MaterialShapes.pentagon
      : MaterialShapes.cookie4Sided;
  final (bg, fg) = danger
      ? (cs.errorContainer, cs.onErrorContainer)
      : voice
      ? (cs.tertiaryContainer, cs.onTertiaryContainer)
      : folder
      ? (cs.primaryContainer, cs.onPrimaryContainer)
      : book
      ? (cs.secondaryContainer, cs.onSecondaryContainer)
      : (
          Color.alphaBlend(cs.secondary.withValues(alpha: .14), cs.surface),
          cs.onSurface,
        );
  return Material(
    shape: MaterialShapeBorder(shape: shape),
    color: bg,
    child: SizedBox.square(
      dimension: _dense(c) ? 36 : 42,
      child: Icon(icon, color: fg, size: 22),
    ),
  );
}
