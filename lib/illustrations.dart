part of 'main.dart';

// Local, reproducible jacket art. No artwork is written into the library.
// Stable across launches and theme changes, including in the mini-player.
int _editionSeed(Data book) {
  var n = 17;
  for (final code in (book.str('title') + book.str('author')).runes) {
    n = (n * 31 + code) & 0x7fffffff;
  }
  return n;
}

// The book is content, just like an imported cover. Its ink is independent
// of the system palette used by the controls around it.
const _inks = [
  (0xff222740, 0xffd78250, 0xffffd590, 0xff5d2635),
  (0xff0e3548, 0xff549395, 0xffffde9d, 0xff112e3c),
  (0xff332a51, 0xffb3788d, 0xffffd5a5, 0xff322343),
  (0xff203d34, 0xff8ea77c, 0xffffdfa4, 0xff1a302b),
  (0xff1f304e, 0xff839cbd, 0xffffecd3, 0xff182c49),
  (0xff552637, 0xffc76747, 0xffffdfa6, 0xff411e2c),
];

class _Bookplate extends CustomPainter {
  const _Bookplate(this.seed, this.title, this.author, this.rtl);
  final int seed;
  final String title, author;
  final bool rtl;
  static const ivory = Color(0xfffff3d9);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const frame = Rect.fromLTWH(0, 0, 200, 300);
    final (sky, horizon, sun, soil) = _inks[seed % _inks.length];
    final dark = Color(soil), light = Color(sun);
    // Only the palette and lettering vary between editions. All six inks
    // use exactly the same sky, sun and dune silhouettes.
    final rnd = math.Random(17);
    canvas.save();
    canvas.scale(size.width / 200, size.height / 300);
    canvas.clipRect(frame);
    canvas.drawRect(
      frame,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(sky),
            Color.lerp(Color(sky), Color(horizon), .3)!,
            Color(horizon),
            light,
            dark,
          ],
          stops: const [0, .28, .59, .79, 1],
        ).createShader(frame),
    );
    final paint = Paint();
    void line(
      double x,
      double y,
      double x2,
      double y2,
      Color color, [
      double width = 1,
    ]) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x2, y2),
        paint
          ..color = color
          ..strokeWidth = width
          ..style = PaintingStyle.stroke,
      );
    }

    void circle(Offset center, double r, Color color, {bool ring = false}) {
      canvas.drawCircle(
        center,
        r,
        paint
          ..style = ring ? PaintingStyle.stroke : PaintingStyle.fill
          ..strokeWidth = .7
          ..color = color,
      );
    }

    for (var i = 0; i < 38; i++) {
      final at = Offset(8 + rnd.nextDouble() * 186, 90 + rnd.nextDouble() * 93);
      circle(
        at,
        .28 + rnd.nextDouble() * .82,
        ivory.withValues(alpha: .28 + rnd.nextDouble() * .55),
      );
    }
    const orb = Offset(130, 159);
    for (final r in [48.0, 52.0, 79.0]) {
      circle(orb, r, light.withValues(alpha: .45), ring: true);
    }
    circle(orb, 40, light);
    circle(const Offset(49, 131), 5.5, ivory);
    circle(const Offset(49, 131), 9, ivory.withValues(alpha: .46), ring: true);

    // Distant dunes mask the base of the sun. Alternating slopes keep the
    // ridges legible even when the jacket is reduced to a thumbnail.
    const dunes = [
      (185.0, 193.0, 154.0, 169.0, .18),
      (183.0, 168.0, 224.0, 192.0, .37),
      (225.0, 241.0, 188.0, 196.0, .56),
      (218.0, 205.0, 262.0, 225.0, .77),
      (253.0, 272.0, 227.0, 243.0, 1.0),
    ];
    for (final (start, left, right, end, depth) in dunes) {
      final fill = Color.lerp(light, dark, depth)!;
      final hill = Path()
        ..moveTo(-2, start)
        ..cubicTo(53, left, 148, right, 206, end);
      final silhouette = Path.from(hill)
        ..lineTo(206, 310)
        ..lineTo(-2, 310)
        ..close();
      canvas.drawPath(
        silhouette,
        paint
          ..color = fill
          ..style = PaintingStyle.fill,
      );
      for (int k = 0; k < 7; k++) {
        canvas.drawPath(
          hill.shift(Offset(0, 2 + k * 2.35)),
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = .65
            ..color = light.withValues(alpha: depth < .2 ? .42 : .26),
        );
      }
    }
    // A bookplate is decorative. The owning tile exposes title and author
    // at the user's text scale, so small jackets never carry unique text.
    void letter(
      String text,
      double top,
      double height,
      double maxSize,
      int lines, {
      bool small = false,
    }) {
      if (text.isEmpty) return;
      final painter = TextPainter(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLines: lines,
        ellipsis: '…',
      );
      for (double f = maxSize; f >= 9; f -= 1) {
        painter.text = TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: small ? 'DM Sans' : 'Instrument Serif',
            fontWeight: small ? FontWeight.w700 : FontWeight.w400,
            letterSpacing: small ? 1.9 : .2,
            color: ivory,
            fontSize: f,
            height: 1.04,
          ),
        );
        painter.layout(maxWidth: 170);
        if (!painter.didExceedMaxLines && painter.height <= height) break;
      }
      painter.paint(
        canvas,
        Offset(102 - painter.width / 2, top + (height - painter.height) / 2),
      );
      painter.dispose();
    }

    letter(title, 16, 75, 43, 3);
    line(65, 99, 94, 99, ivory.withValues(alpha: .7), .7);
    line(110, 99, 139, 99, ivory.withValues(alpha: .7), .7);
    _star(canvas, const Offset(102, 99), 4, ivory);
    if (author.isNotEmpty) {
      letter(author.toUpperCase(), 263, 26, 12, 2, small: true);
    } else {
      _star(canvas, const Offset(101, 277), 6, ivory);
      circle(
        const Offset(101, 277),
        10,
        ivory.withValues(alpha: .45),
        ring: true,
      );
    }
    canvas.drawRect(
      frame,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0x70000000),
            Color(0x08ffffff),
            Color(0x41000000),
            Color(0x29ffffff),
            Color(0x00ffffff),
            Color(0x00000000),
            Color(0x29000000),
          ],
          stops: [0, .018, .036, .048, .095, .977, 1],
        ).createShader(frame),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Bookplate old) =>
      seed != old.seed ||
      title != old.title ||
      author != old.author ||
      rtl != old.rtl;
}

void _star(Canvas canvas, Offset center, double radius, Color color) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(radius);
  canvas.drawPath(
    Path()
      ..moveTo(0, -1)
      ..quadraticBezierTo(.09, -.08, .82, 0)
      ..quadraticBezierTo(.09, .08, 0, 1)
      ..quadraticBezierTo(-.09, .08, -.82, 0)
      ..quadraticBezierTo(-.09, -.08, 0, -1),
    Paint()..color = color,
  );
  canvas.restore();
}

class _Jacket extends StatelessWidget {
  const _Jacket(this.book);
  final Data book;
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size(100, 150),
      painter: _Bookplate(
        _editionSeed(book),
        book.str('title'),
        book.str('author'),
        Directionality.of(context) == TextDirection.rtl,
      ),
    ),
  );
}

// The lower contour runs to the sheet edges and meets its content without
// a second card outline. The small scene always occupies the trailing side.
class _Panorama extends CustomPainter {
  const _Panorama(this.accent, this.ink, this.motif, this.rtl);
  final Color accent, ink;
  final _Motif motif;
  final bool rtl;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final p = Paint()..isAntiAlias = true;
    final r = math.min(w * .093, 36.0);
    final sun = Offset(w - r * 2.85, h * .49);
    p
      ..style = PaintingStyle.fill
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          accent.withValues(alpha: 0),
          accent.withValues(alpha: .025),
          accent.withValues(alpha: .17),
        ],
        stops: const [0, .5, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, p);
    p.shader = null;
    Path contour(int i) {
      double base = h - 20 + i * 7;
      return Path()
        ..moveTo(-1, base + 8)
        ..cubicTo(w * .18, base - 4, w * .35, base + 17, w * .57, base + 1)
        ..cubicTo(
          w * .76,
          base - 16,
          w * .82,
          base + 10,
          w + 1,
          base - 18 - i * 4,
        );
    }

    // Clip the disc and its rings at the far ridge, even on translucent surfaces.
    canvas.save();
    canvas.clipPath(
      contour(0)
        ..lineTo(w + 1, -1)
        ..lineTo(-1, -1)
        ..close(),
    );
    canvas.drawCircle(sun, r, p..color = accent.withValues(alpha: .115));
    for (final d in [1.11, 1.19, 1.58]) {
      canvas.drawCircle(
        sun,
        r * d,
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..color = accent.withValues(alpha: .21),
      );
    }
    for (final (x, y, s) in [
      (.65, .20, 3.8),
      (.92, .17, 2.7),
      (.56, .75, 2.4),
    ]) {
      _star(canvas, Offset(w * x, h * y), s, accent.withValues(alpha: .64));
    }
    canvas.restore();
    for (int i = 0; i < 3; i++) {
      final edge = contour(i);
      final hill = Path.from(edge)
        ..lineTo(w + 1, h + 1)
        ..lineTo(-1, h + 1)
        ..close();
      canvas.drawPath(
        hill,
        p
          ..style = PaintingStyle.fill
          ..color = accent.withValues(alpha: .048 + .024 * i),
      );
      for (final k in [0.0, 2.4]) {
        canvas.drawPath(
          edge.shift(Offset(0, k)),
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = .7
            ..color = accent.withValues(alpha: .22),
        );
      }
    }
    canvas.translate(w - r * 2.85, h - 5);
    canvas.scale(math.min(1.0, w / 370));
    void stroke(Offset start, Offset end, double opacity, [double thick = 1]) {
      canvas.drawLine(
        start,
        end,
        p
          ..color = ink.withValues(alpha: opacity)
          ..strokeWidth = thick
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }

    switch (motif) {
      case _Motif.shelf:
        for (final (x, width, tall, tilt) in [
          (-29.0, 8.0, 23.0, 0.0),
          (-19.0, 10.0, 30.0, 0.0),
          (-7.0, 7.0, 26.0, 0.0),
          (2.0, 9.0, 21.0, 0.0),
          (23.0, 8.0, 28.0, -.34),
        ]) {
          canvas.save();
          canvas.translate(x, 0);
          canvas.rotate(tilt);
          final block = RRect.fromRectAndRadius(
            Rect.fromLTWH(0, -tall, width, tall),
            const Radius.circular(1.5),
          );
          canvas.drawRRect(
            block,
            p
              ..style = PaintingStyle.fill
              ..color = accent.withValues(alpha: x == -19 ? .64 : .42),
          );
          for (final y in [-tall + 3, -4.0]) {
            stroke(Offset(1.5, y), Offset(width - 1.5, y), .5, .9);
          }
          canvas.restore();
        }
        stroke(const Offset(-43, 1), const Offset(43, 1), .35, 1.4);
      case _Motif.voice:
        for (int i = -12; i <= 12; i++) {
          final tall =
              2 +
              math.pow(math.cos(i * .52), 2) * 13 * (1 - i.abs() / 13) +
              math.pow(math.sin(i * .88), 2) * 4;
          stroke(
            Offset(i * 4.8, -13 - tall * .8),
            Offset(i * 4.8, -13 + tall * .8),
            .6 - i.abs() * .025,
            2.3,
          );
        }
      case _Motif.pages:
        for (final side in [-1, 1]) {
          canvas.save();
          canvas.scale(side.toDouble(), 1);
          for (int k = 0; k < 4; k++) {
            final page = Path()
              ..moveTo(0, -2)
              ..quadraticBezierTo(
                10,
                -16.0 + k * 3,
                34.0 + k * 1.6,
                -19.0 + 5 * k,
              );
            canvas.drawPath(
              page,
              p
                ..style = PaintingStyle.stroke
                ..color = ink.withValues(alpha: .46)
                ..strokeWidth = 1.35,
            );
          }
          canvas.restore();
        }
      case _Motif.horizon:
        _star(canvas, const Offset(0, -12), 9, ink.withValues(alpha: .52));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Panorama old) =>
      accent != old.accent ||
      ink != old.ink ||
      motif != old.motif ||
      rtl != old.rtl;
}
