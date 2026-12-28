part of 'main.dart';

enum _LibraryAction {
  search('Search', Icons.search_rounded),
  add('Add', Icons.add_rounded),
  settings('Settings', Icons.settings_outlined),
  activity('Activity', Icons.history_rounded),
  library('Library', Icons.local_library_outlined);

  const _LibraryAction(this.label, this.icon);
  final String label;
  final IconData icon;
}

// Original single-ink mark, scaled like a Material symbol. The light room,
// alternating tower bands and two beams stay legible on a 56 dp FAB.
class _Lighthouse extends CustomPainter {
  const _Lighthouse(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final p = Paint()
      ..color = color
      ..isAntiAlias = true
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void line(double x, double y, double x2, double y2, [double weight = 2]) {
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = weight;
      canvas.drawLine(Offset(x, y), Offset(x2, y2), p);
    }

    void fill(Path path) =>
        canvas.drawPath(path, p..style = PaintingStyle.fill);
    line(16, 2, 16, 4);
    fill(
      Path()
        ..moveTo(9, 8)
        ..lineTo(16, 3)
        ..lineTo(23, 8)
        ..close(),
    );
    line(12, 8, 12, 13);
    line(20, 8, 20, 13);
    line(9.5, 13, 22.5, 13, 2.4);
    p.style = PaintingStyle.fill;
    canvas.drawCircle(const Offset(16, 10.4), 1.25, p);
    for (final flip in [false, true]) {
      canvas.save();
      if (flip) {
        canvas.translate(32, 0);
        canvas.scale(-1, 1);
      }
      fill(
        Path()
          ..moveTo(2, 7)
          ..lineTo(8, 9.5)
          ..lineTo(8, 11)
          ..lineTo(2, 13)
          ..close(),
      );
      canvas.restore();
    }
    line(12, 14, 9, 28);
    line(20, 14, 23, 28);
    fill(
      Path()
        ..moveTo(11.9, 14)
        ..lineTo(20, 14)
        ..lineTo(20.3, 15.3)
        ..lineTo(11, 19.5)
        ..close(),
    );
    fill(
      Path()
        ..moveTo(10, 23.2)
        ..lineTo(21, 18.3)
        ..lineTo(22, 22.8)
        ..lineTo(9, 28.2)
        ..close(),
    );
    line(5, 28.5, 27, 28.5, 2.5);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Lighthouse old) => color != old.color;
}

class _LibraryMenu extends StatelessWidget {
  const _LibraryMenu(this.s, this.onSelect, {required this.current});
  final _LibraryAction current;
  final Session s;
  final ValueChanged<_LibraryAction> onSelect;
  // The main action retains a square silhouette even with pill-shaped menu items.
  RoundedRectangleBorder get _launcher => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(18 * (_radius(s) / 32).clamp(0, 1)),
  );
  OutlinedBorder _shape(double height) {
    final scale = (_radius(s) / 32).clamp(0.0, 1.0);
    if (scale == 1) return const StadiumBorder();
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(height * .5 * scale),
    );
  }

  Future<void> open(BuildContext c) async {
    final box = c.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    FocusScope.of(c).unfocus();
    final actions = _LibraryAction.values.where((v) => v != current).toList();
    Future<dynamic>? dismissed;
    final choice = await showGeneralDialog<_LibraryAction>(
      context: c,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(c).modalBarrierDismissLabel,
      barrierColor: colors(c).scrim.withValues(alpha: .42),
      transitionDuration: _motion(c, 330),
      transitionBuilder: (_, animation, __, child) => FadeTransition(
        opacity: animation.drive(CurveTween(curve: const Interval(0, .64))),
        child: child,
      ),
      pageBuilder: (ctx, animation, _) {
        dismissed = ModalRoute.of(ctx)?.completed;
        final size = MediaQuery.sizeOf(ctx);
        final inset = MediaQuery.paddingOf(ctx);
        final cs = colors(ctx);
        final align = Directionality.of(ctx) == TextDirection.ltr
            ? Alignment.bottomRight
            : Alignment.bottomLeft;
        // The search keyboard collapses after the tap. Follow the live
        // inset, otherwise Close stays suspended above a second lighthouse.
        final bottom = current == _LibraryAction.search
            ? math.max(
                    MediaQuery.viewInsetsOf(ctx).bottom,
                    MediaQuery.viewPaddingOf(ctx).bottom,
                  ) +
                  kFloatingActionButtonMargin
            : (size.height - anchor.bottom)
                  .clamp(12.0, math.max(12.0, size.height * .36))
                  .toDouble();
        final edge =
            (align == Alignment.bottomRight
                    ? size.width - anchor.right
                    : anchor.left)
                .clamp(12.0, 36.0)
                .toDouble();
        Widget item(_LibraryAction action) {
          final label = tr(ctx, action.label);
          final icon = Icon(action.icon, size: 23, color: cs.primary);
          final index = actions.length - 1 - actions.indexOf(action);
          final movement = animation.drive(
            CurveTween(
              curve: Interval(
                .09 * index,
                .7 + .09 * index,
                curve: Curves.easeOutCubic,
              ),
            ),
          );
          return Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: FadeTransition(
              opacity: movement,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, .52),
                  end: Offset.zero,
                ).animate(movement),
                child: ScaleTransition(
                  alignment: align,
                  scale: Tween<double>(begin: .78, end: 1).animate(movement),
                  child: FilledButton(
                    key: ValueKey('menu-${action.name}'),
                    onPressed: () => Navigator.pop(ctx, action),
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.surfaceContainerLow,
                      foregroundColor: cs.onSurface,
                      shape: _shape(52),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      minimumSize: const Size(0, 52),
                      visualDensity: VisualDensity.standard,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            style: Theme.of(ctx).textTheme.titleMediumEmphasized
                                ?.copyWith(color: cs.onSurface),
                          ),
                        ),
                        const SizedBox(width: 16),
                        if (action == _LibraryAction.activity)
                          ValueListenableBuilder(
                            valueListenable: s.jobs,
                            builder: (c, jobs, _) => Badge(
                              isLabelVisible: jobs.any((j) => j.flag('active')),
                              child: icon,
                            ),
                          )
                        else
                          icon,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        // On small displays the choices scroll, leaving Close anchored.
        return Padding(
          padding: EdgeInsets.fromLTRB(edge, inset.top + 12, edge, bottom),
          child: Align(
            alignment: align,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [for (final action in actions) item(action)],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox.square(
                  dimension: 56,
                  child: IconButton.filled(
                    tooltip: MaterialLocalizations.of(ctx).closeButtonTooltip,
                    style: IconButton.styleFrom(
                      shape: _launcher,
                      visualDensity: VisualDensity.standard,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    icon: RotationTransition(
                      turns: Tween<double>(
                        begin: -.14,
                        end: 0,
                      ).animate(animation),
                      child: const Icon(Icons.close_rounded, size: 29),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    // Search requests keyboard focus. Let the outgoing menu detach first.
    if (choice == _LibraryAction.search) await dismissed;
    if (c.mounted && choice != null) onSelect(choice);
  }

  @override
  Widget build(BuildContext context) {
    final shape = _launcher;
    final cs = colors(context);
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: [
          BoxShadow(
            color: cs.shadow.withValues(alpha: .18),
            offset: const Offset(0, 4),
            blurRadius: 11,
          ),
        ],
      ),
      child: FloatingActionButton(
        key: const ValueKey('lighthouse'),
        tooltip: tr(context, 'Main menu'),
        elevation: 0,
        heroTag: null,
        shape: shape,
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        onPressed: () => open(context),
        child: CustomPaint(
          size: const Size.square(31),
          painter: _Lighthouse(cs.onPrimary),
        ),
      ),
    );
  }
}
