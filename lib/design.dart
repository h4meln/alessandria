part of 'main.dart';

const palettes = <String, (Color, Color, Color)>{
  'Salvia': (Color(0xff244d40), Color(0xfff5f4ec), Color(0xffb6c693)),
  'Carta': (Color(0xff604631), Color(0xfffaf3e6), Color(0xffdac699)),
  'Lavanda': (Color(0xff564567), Color(0xfff5f0f7), Color(0xffd5bddf)),
  'Laguna': (Color(0xff066d6c), Color(0xffeff8f6), Color(0xffa8ccc6)),
  'Terracotta': (Color(0xff944f36), Color(0xfffbf3ee), Color(0xffddb69d)),
  'Indaco': (Color(0xff405d94), Color(0xfff3f4fa), Color(0xffb5c2e5)),
};
const symbols = {
  'star': Icons.star_outline,
  'person': Icons.person_outline,
  'book': Icons.menu_book_outlined,
  'manga': Icons.auto_stories_outlined,
  'tag': Icons.sell_outlined,
  'audio': Icons.headphones,
  'bookmark': Icons.bookmark_border,
  'folder': Icons.folder_outlined,
  'recent': Icons.history,
};
ThemeData themeFor(Data prefs, bool dark) {
  final p = palettes[prefs['palette']] ?? palettes.values.first;
  final scheme = ColorScheme.fromSeed(
    seedColor: p.$1,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  final colors = scheme.copyWith(
    primary: dark ? scheme.primary : p.$1,
    surface: dark
        ? (prefs['brightness'] == 'OLED' ? Colors.black : scheme.surface)
        : p.$2,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surface,
    fontFamily: 'DM Sans',
    filledButtonTheme: const FilledButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: colors.surfaceContainerHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide.none,
      ),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: colors.surface,
      scrolledUnderElevation: 0,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surface,
      showDragHandle: true,
    ),
  );
}

ColorScheme colors(BuildContext c) => Theme.of(c).colorScheme;
TextStyle serif(double size, {bool italic = false}) => TextStyle(
  fontFamily: 'Instrument Serif',
  fontSize: size,
  height: 1.04,
  fontStyle: italic ? FontStyle.italic : FontStyle.normal,
);
Widget eyebrow(String title) => Padding(
  padding: const EdgeInsets.only(top: 18, bottom: 9, left: 4),
  child: Text(
    title.toUpperCase(),
    style: const TextStyle(
      fontWeight: FontWeight.w700,
      letterSpacing: 1.8,
      fontSize: 11,
    ),
  ),
);
Widget tile(
  IconData icon,
  String name,
  VoidCallback? onTap, {
  String? info,
  Widget? end,
}) => ListTile(
  leading: Icon(icon),
  title: Text(name),
  subtitle: info == null || info.isEmpty ? null : Text(info),
  trailing: end,
  onTap: onTap,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
);
Widget action(String label, IconData icon, VoidCallback? call) =>
    IconButton(tooltip: label, onPressed: call, icon: Icon(icon));
Widget group(BuildContext context, List<Widget> children) => Column(
  children: [
    for (int i = 0; i < children.length; i++)
      Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Material(
          color: colors(context).surfaceContainer,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(i == 0 ? 24 : 5),
            bottom: Radius.circular(i == children.length - 1 ? 24 : 5),
          ),
          child: children[i],
        ),
      ),
  ],
);
Future<T?> sheet<T>(
  BuildContext context,
  String title,
  List<Widget> Function(BuildContext) contents, {
  Listenable? listen,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (ctx) {
    Widget body(BuildContext c) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.viewInsetsOf(c).bottom + MediaQuery.paddingOf(c).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: serif(37)),
          const SizedBox(height: 16),
          ...contents(c),
        ],
      ),
    );
    return listen == null
        ? body(ctx)
        : ListenableBuilder(listenable: listen, builder: (c, _) => body(c));
  },
);
Future<bool> confirm(
  BuildContext c,
  String title,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
String clock(num seconds) {
  final t = Duration(seconds: seconds.floor().clamp(0, 99999999));
  String two(int value) => value.toString().padLeft(2, '0');
  return (t.inHours == 0 ? '' : t.inHours.toString() + ':') +
      two(t.inMinutes % 60) +
      ':' +
      two(t.inSeconds % 60);
}

class Cover extends StatefulWidget {
  const Cover(this.s, this.book, {super.key});
  final Session s;
  final Data book;
  @override
  State<Cover> createState() => _CoverState();
}

class _CoverState extends State<Cover> {
  Future<Uint8List?> load() async {
    if (widget.book['cover'] == null) return null;
    final bytes = await widget.s.ask('cover', id: widget.book.str('id'));
    return bytes is String ? base64Decode(bytes) : null;
  }

  late Future<Uint8List?> data = load();
  @override
  void didUpdateWidget(Cover old) {
    super.didUpdateWidget(old);
    if (old.book['cover'] != widget.book['cover'] ||
        old.book['id'] != widget.book['id'])
      data = load();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    final fallback = ColoredBox(
      color: binding(b),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 90,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    symbols[b['kind']] ?? Icons.menu_book,
                    color: Colors.white70,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    b.str('title'),
                    style: serif(20).copyWith(color: Colors.white),
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: FutureBuilder<Uint8List?>(
        future: data,
        builder: (c, snapshot) => snapshot.hasData
            ? Image.memory(
                snapshot.data!,
                cacheWidth: 300,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              )
            : fallback,
      ),
    );
  }
}

Color binding(Data b) => Color(
  int.tryParse(b.str('color').replaceFirst('#', 'ff'), radix: 16) ?? 0xff365749,
);

// Four real faces share the book's local origin. Rotation never recreates
// the image or fetches a new cover while the pointer is moving.
class BookInspection extends StatefulWidget {
  const BookInspection(this.s, this.b, {super.key});
  final Session s;
  final Data b;
  @override
  State<BookInspection> createState() => _InspectionState();
}

class _InspectionState extends State<BookInspection> {
  double yaw = -.42;
  @override
  Widget build(BuildContext context) {
    final b = widget.b;
    final depth = (12 + b.integer('pages', 100) / 24).clamp(12, 38).toDouble();
    final color = binding(b);
    final front = math.cos(yaw) >= 0;
    final spine = math.sin(yaw) > 0;
    Widget face(double angle, double width, double distance, Widget child) =>
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .002)
            ..rotateY(yaw + angle)
            ..translateByDouble(0, 0, distance, 1),
          child: SizedBox(width: width, height: 136, child: child),
        );
    return SizedBox(
      width: 98,
      height: 156,
      child: Semantics(
        label: 'Book cover. Drag to rotate or tap to change.',
        button: true,
        child: GestureDetector(
          onTap: () => widget.s.send('changeCover', id: b.str('id')),
          onHorizontalDragUpdate: (d) =>
              setState(() => yaw += d.delta.dx * .025),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              face(
                spine ? -math.pi / 2 : math.pi / 2,
                depth,
                44,
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: spine
                          ? [Colors.black87, color, Colors.black54]
                          : const [
                              Color(0xff957f63),
                              Color(0xfffff6dc),
                              Color(0xffd5c09f),
                            ],
                    ),
                  ),
                  child: spine
                      ? Center(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: Text(
                              b.str('title'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        )
                      : null,
                ),
              ),
              face(
                front ? 0 : math.pi,
                88,
                depth / 2,
                front
                    ? Cover(widget.s, b)
                    : ColoredBox(
                        color: color,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              b.str('author'),
                              style: serif(14).copyWith(color: Colors.white),
                              textAlign: TextAlign.center,
                              maxLines: 4,
                            ),
                          ),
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
