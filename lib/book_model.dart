part of 'main.dart';

const _deg = math.pi / 180;
const _bookHeight = 11.15 * 16;
const _coverWidth = _bookHeight * .67;

// Same page count sizing and binding variants as the original shelves.
double _thickness(Data b) {
  final pages = b.integer('spinePages') > 0
      ? b.integer('spinePages')
      : b.integer('pages', b.integer('pageCount'));
  return 16 * (pages > 0 ? (.48 + pages * .0042).clamp(1.05, 5.1) : 2.55);
}

class BookInspection extends StatefulWidget {
  const BookInspection(this.s, this.b, {super.key});
  final Session s;
  final Data b;
  @override
  State<BookInspection> createState() => _InspectionState();
}

class _InspectionState extends State<BookInspection> {
  double yaw = -20, pitch = -8;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Book cover. Drag to rotate, double tap to reset or tap to change.',
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onTap: () => widget.s.send('changeCover', id: widget.b.str('id')),
      onDoubleTap: () => setState(() {
        yaw = -20;
        pitch = -8;
      }),
      onPanUpdate: (d) => setState(() {
        yaw = (yaw + d.delta.dx * .8) % 360;
        pitch = (pitch - d.delta.dy * .6).clamp(-65, 65);
      }),
      child: SizedBox(
        height: 246,
        child: Center(
          child: BookModel(
            widget.s,
            widget.b,
            yaw: yaw * _deg,
            pitch: pitch * _deg,
          ),
        ),
      ),
    ),
  );
}

// All panels use one camera and a common centre. Translate along the
// panel normal *after* rotation. Cull in model coordinates so an edge-on
// panel never hides the spine or the page block behind it.
class BookModel extends StatelessWidget {
  const BookModel(
    this.s,
    this.b, {
    super.key,
    required this.yaw,
    required this.pitch,
    this.onShelf = false,
    this.edge = true,
    this.flat = false,
    this.lean = false,
  });
  final Session s;
  final Data b;
  final double yaw, pitch;
  final bool onShelf, edge, flat, lean;
  @override
  Widget build(BuildContext context) {
    final depth = _thickness(b);
    const h = _bookHeight, w = _coverWidth;
    final camera = onShelf ? 100000.0 : 700.0;
    final matrix = Matrix4.identity();
    if (!onShelf) matrix.setEntry(3, 2, -1 / camera);
    matrix
      ..rotateX(pitch)
      ..rotateY(yaw);
    if (onShelf) {
      if (flat) matrix.rotateZ(-math.pi / 2);
      if (lean) matrix.rotateZ(-3 * _deg);
      matrix.rotateY(math.pi / 2);
    }
    final x = matrix.entry(2, 0) * camera;
    final y = matrix.entry(2, 1) * camera;
    final z = matrix.entry(2, 2) * camera;
    Widget panel(
      String name,
      double width,
      double height,
      double distance,
      Widget face, {
      double ry = 0,
      double rx = 0,
    }) {
      return Positioned(
        key: ValueKey(name),
        left: (w - width) / 2,
        top: (h - height) / 2,
        width: width,
        height: height,
        child: Transform(
          alignment: Alignment.center,
          transform: matrix.clone()
            ..rotateY(ry)
            ..rotateX(rx)
            ..translateByDouble(0, 0, distance, 1),
          child: face,
        ),
      );
    }

    Widget jacket() => Stack(
      fit: StackFit.expand,
      children: [
        Cover(s, b, radius: 1),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.black45,
                Colors.white24,
                Colors.transparent,
                Colors.transparent,
                Colors.black26,
              ],
              stops: [0, .035, .075, .975, 1],
            ),
          ),
        ),
      ],
    );
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (edge && z.abs() > depth / 2)
            panel(
              z > 0 ? 'front' : 'back',
              w,
              h,
              depth / 2,
              jacket(),
              ry: z > 0 ? 0 : math.pi,
            ),
          if (y.abs() > h / 2)
            panel(
              y < 0 ? 'top' : 'bottom',
              w,
              depth,
              h / 2,
              const CustomPaint(painter: _Edges(true)),
              rx: y < 0 ? math.pi / 2 : -math.pi / 2,
            ),
          if (x > w / 2)
            panel(
              'fore',
              depth,
              h,
              w / 2,
              const CustomPaint(painter: _Edges(false)),
              ry: math.pi / 2,
            ),
          if (x < -w / 2)
            panel(
              'spine',
              depth,
              h,
              w / 2,
              _Spine(b, depth, flat),
              ry: -math.pi / 2,
            ),
        ],
      ),
    );
  }
}

class _Edges extends CustomPainter {
  const _Edges(this.horizontal);
  final bool horizontal;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xfff9eed9);
    canvas.drawRect(Offset.zero & size, paint);
    paint
      ..color = const Color(0xffc7b89d)
      ..strokeWidth = .7;
    for (double v = 1; v < (horizontal ? size.height : size.width); v += 2) {
      canvas.drawLine(
        horizontal ? Offset(0, v) : Offset(v, 0),
        horizontal ? Offset(size.width, v) : Offset(v, size.height),
        paint,
      );
    }
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xff7b5940);
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(_Edges old) => horizontal != old.horizontal;
}

class _Spine extends StatelessWidget {
  const _Spine(this.b, this.thickness, this.flat);
  final bool flat;
  final Data b;
  final double thickness;
  @override
  Widget build(BuildContext c) {
    final id = b.str('id');
    final style =
        (int.tryParse(id.substring(math.max(0, id.length - 2)), radix: 16) ??
            0) %
        4;
    final color = binding(b);
    final size = math.min(15.0, thickness * .63);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color.lerp(Colors.black, color, .36)!,
            Color.lerp(Colors.white, color, .74)!,
            color,
            Color.lerp(Colors.black, color, .45)!,
          ],
          stops: const [0, .16, .4, 1],
        ),
      ),
      child: RotatedBox(
        quarterTurns: flat ? 1 : 3,
        child: Stack(
          alignment: Alignment.center,
          children: [
            for (final x in [
              9.0,
              _bookHeight - 10,
              if (style.isOdd) ...[14.0, _bookHeight - 15],
            ])
              Positioned(
                left: x,
                top: 0,
                bottom: 0,
                width: 1.2,
                child: const ColoredBox(color: Color(0x99edd3a3)),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 17),
              child: Row(
                children: [
                  Icon(
                    b.flag('favorite')
                        ? Icons.star_rounded
                        : symbols[b['kind']] ?? Icons.menu_book_outlined,
                    color: Colors.white70,
                    size: size,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      [
                        b.str('series'),
                        b.str('title'),
                      ].where((v) => v.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: size,
                        fontFamily: style.isEven
                            ? 'Instrument Serif'
                            : 'DM Sans',
                        height: 1.08,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef ShelfSlot = ({Data book, Rect bounds, bool flat, bool lean});

// Port of reader/src/shelf.js. Leave room at the end of each row for
// one or two books on their sides and tilt a spine only where it fits.
List<List<ShelfSlot>> packModels(List<Data> books, double width) {
  const gap = .96;
  final rows = <List<ShelfSlot>>[];
  for (int first = 0; first < books.length;) {
    int last = first, stack = 0, upright = first;
    double used = 0, footprint = 0;
    for (int i = first; i < books.length; i++) {
      final space = used + (i == first ? 0 : gap);
      if (space + _bookHeight <= width) {
        final n = i + 1 < books.length ? 2 : 1;
        if (stack == 0 || i + n - 1 > last) {
          last = i + n - 1;
          stack = n;
          footprint = space + _bookHeight;
        }
      }
      final d = _thickness(books[i]);
      if (i != first && space + d > width) break;
      used = space + d;
      upright = i;
    }
    if (stack == 0) {
      last = upright;
      footprint = used;
    }
    final count = last - first + 1 - stack;
    final tilted = count >= 3 && width - footprint >= 14.4
        ? first + count ~/ 2
        : -1;
    double x = 0, base = _bookHeight;
    final row = <ShelfSlot>[];
    for (int j = first; j <= last; j++) {
      final b = books[j], d = _thickness(b), flat = j >= first + count;
      if (j == tilted) x += 8;
      final r = flat
          ? Rect.fromLTWH(x, base - d, _bookHeight, d)
          : Rect.fromLTWH(x, 0, d, _bookHeight);
      row.add((book: b, bounds: r, flat: flat, lean: j == tilted));
      if (flat) {
        base -= d + 2;
      } else {
        x += d + gap + (j == tilted ? 5 : 0);
      }
    }
    rows.add(row);
    first = last + 1;
  }
  return rows;
}

const _shelfAngle = 32 * _deg, _shelfTilt = -7 * _deg;
final _scaleX = math.cos(_shelfAngle);
final _scaleY = math.cos(_shelfTilt);
final _slope = math.sin(_shelfAngle) * math.sin(_shelfTilt);
final _edge = math.sin(_shelfAngle) * _coverWidth / 2;

class ModelShelves extends StatelessWidget {
  const ModelShelves(this.s, this.books, {super.key});
  final Session s;
  final List<Data> books;
  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (c, constraints) {
      final width = constraints.crossAxisExtent;
      final run = math.max(1.0, (width - 2 * _edge - 8) / _scaleX);
      final rows = packModels(books, run);
      return SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (context, i) =>
            _ModelRow(s, rows[i], run, key: ValueKey(rows[i].first.book['id'])),
      );
    },
  );
}

class _ModelRow extends StatefulWidget {
  const _ModelRow(this.s, this.items, this.run, {super.key});
  final Session s;
  final List<ShelfSlot> items;
  final double run;
  @override
  State<_ModelRow> createState() => _ModelRowState();
}

class _ModelRowState extends State<_ModelRow> {
  int active = -1;
  Offset project(Offset p) => Offset(
    4 + _edge + p.dx * _scaleX,
    16 + (_slope * (p.dx - widget.run)) + p.dy * _scaleY,
  );
  Rect hit(ShelfSlot slot) {
    final rect = slot.bounds;
    return Rect.fromCenter(
      center: project(rect.center) + Offset(_edge, 6),
      width: rect.width * _scaleX + 1,
      height: rect.height * _scaleY + 1,
    );
  }

  void point(Offset position) {
    int selected = -1;
    double distance = 9;
    for (final (i, slot) in widget.items.indexed) {
      final r = hit(slot);
      final dy = position.dy - r.center.dy;
      final dx = position.dx - r.center.dx;
      final gap = math.max(
        dx.abs() - r.width / 2,
        (dy - dx * _slope / _scaleX).abs() - r.height / 2,
      );
      if (gap < distance) {
        distance = gap;
        selected = i;
      }
    }
    if (selected == -1 &&
        position.dx < hit(widget.items.first).left &&
        position.dy >= hit(widget.items.first).top &&
        position.dy <= hit(widget.items.first).bottom)
      selected = 0;
    if (active != selected) setState(() => active = selected);
  }

  void clear() {
    if (active != -1) setState(() => active = -1);
  }

  void release({bool open = false}) {
    final index = active;
    clear();
    if (index < 0 || index >= widget.items.length) return;
    final b = widget.items[index].book;
    if (open) {
      widget.s.send('open', id: b.str('id'));
    } else {
      details(context, widget.s, b);
    }
  }

  @override
  Widget build(BuildContext c) {
    final slots = widget.items;
    final reduced = MediaQuery.disableAnimationsOf(c);
    // Far spines first. Render a jacket only at exposed edges or when pulled.
    final order = [
      for (int i = 0; i < slots.length; i++)
        if (slots[i].flat) i,
      for (int i = slots.length - 1; i >= 0; i--)
        if (!slots[i].flat) i,
    ];
    if (order.remove(active)) order.add(active);
    final height = project(const Offset(0, _bookHeight)).dy + 26;
    return RepaintBoundary(
      child: MouseRegion(
        onHover: (e) => point(e.localPosition),
        onExit: (_) => clear(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (e) => point(e.localPosition),
          onTap: release,
          onTapCancel: clear,
          onLongPressStart: (e) {
            point(e.localPosition);
            release(open: true);
          },
          onHorizontalDragStart: (e) => point(e.localPosition),
          onHorizontalDragUpdate: (e) => point(e.localPosition),
          onHorizontalDragEnd: (_) => release(),
          onHorizontalDragCancel: clear,
          child: SizedBox(
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _Board(colors(c).primary, widget.run),
                  ),
                ),
                for (final i in order)
                  Positioned.fromRect(
                    key: ValueKey(slots[i].book['id']),
                    rect: Rect.fromCenter(
                      center: project(slots[i].bounds.center),
                      width: _coverWidth,
                      height: _bookHeight,
                    ),
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: TweenAnimationBuilder<double>(
                          duration: Duration(
                            milliseconds: reduced
                                ? 0
                                : active == i
                                ? 160
                                : 330,
                          ),
                          curve: Curves.easeOutCubic,
                          tween: Tween(end: active == i ? 1.0 : 0.0),
                          builder: (_, t, _) => Transform.translate(
                            offset: Offset(
                              (hit(slots[i]).center.dx > widget.run * .72
                                      ? -16
                                      : 34) *
                                  t,
                              -14 * t,
                            ),
                            child: BookModel(
                              widget.s,
                              slots[i].book,
                              onShelf: true,
                              yaw: _shelfAngle - t * 24 * _deg,
                              pitch: _shelfTilt,
                              flat: slots[i].flat,
                              lean: slots[i].lean,
                              edge: i == 0 || slots[i].flat || t > 0,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                for (final slot in slots)
                  Positioned.fromRect(
                    rect: hit(slot),
                    child: Semantics(
                      button: true,
                      label: slot.book.str('title'),
                      onTap: () => details(context, widget.s, slot.book),
                      onLongPress: () =>
                          widget.s.send('open', id: slot.book.str('id')),
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Board extends CustomPainter {
  const _Board(this.tint, this.run);
  final Color tint;
  final double run;
  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 20, rise = run * _slope;
    final wood = Color.lerp(const Color(0xff906040), tint, .2)!;
    final x = 2 * _edge;
    final plank = Path()
      ..moveTo(0, base - 13)
      ..lineTo(size.width - x, base + rise - 13)
      ..lineTo(size.width, base + rise + 3)
      ..lineTo(x, base + 3)
      ..close();
    canvas.drawPath(
      plank,
      Paint()..color = Color.lerp(wood, Colors.white, .24)!,
    );
    final lip = Path()
      ..moveTo(x, base + 3)
      ..lineTo(size.width, base + rise + 3)
      ..relativeLineTo(0, 9)
      ..lineTo(x, base + 12)
      ..close();
    canvas.drawPath(lip, Paint()..color = wood);
    canvas.drawPath(
      Path()
        ..moveTo(0, base - 13)
        ..lineTo(x, base + 3)
        ..relativeLineTo(0, 9)
        ..lineTo(0, base - 4)
        ..close(),
      Paint()..color = Color.lerp(wood, Colors.black, .32)!,
    );
  }

  @override
  bool shouldRepaint(_Board old) => old.tint != tint || old.run != run;
}
