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
Color customSeed(Data prefs) => Color(prefs.integer('custom', 0xff244d40));
(Color, Color, Color) paletteFor(Data prefs, String name) {
  final tones = prefs.items('systemPalette');
  if (name == 'System colors' && tones.length == 5) {
    return (Color(tones[0]), Color(tones[2]), Color(tones[4]));
  }
  if (name == 'Custom color') {
    final scheme = ColorScheme.fromSeed(seedColor: customSeed(prefs));
    return (scheme.primary, scheme.surface, scheme.secondaryContainer);
  }
  return palettes[name] ?? palettes.values.first;
}

ThemeData themeFor(Data prefs, bool dark) {
  final p = paletteFor(prefs, prefs.str('palette'));
  final tones = prefs.items('systemPalette');
  final system = prefs['palette'] == 'System colors' && tones.length == 5;
  final custom = prefs['palette'] == 'Custom color';
  final contrast = switch (prefs['contrast']) {
    'High' => 1.0,
    'Medium' => .5,
    _ => 0.0,
  };
  final lagoon = dark && prefs['palette'] == 'Laguna' && contrast == 0;
  final scheme = ColorScheme.fromSeed(
    seedColor: custom ? customSeed(prefs) : p.$1,
    contrastLevel: contrast,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  final colors = scheme.copyWith(
    primary: system && contrast == 0
        ? Color(tones[dark ? 1 : 0])
        : lagoon
        ? const Color(0xff80d5d2)
        : (dark || custom || contrast > 0)
        ? scheme.primary
        : p.$1,
    onPrimary: lagoon ? const Color(0xff003737) : null,
    surfaceContainer: lagoon ? const Color(0xff1b2221) : null,
    secondaryContainer: lagoon ? const Color(0xff324b4a) : null,
    tertiaryContainer: lagoon ? const Color(0xff334860) : null,
    surface: dark
        ? (prefs['brightness'] == 'OLED'
              ? Colors.black
              : system && contrast == 0
              ? Color(tones[3])
              : lagoon
              ? const Color(0xff0d1413)
              : scheme.surface)
        : custom || contrast > 0
        ? scheme.surface
        : p.$2,
  );
  return ThemeData(
    useMaterial3: true,
    visualDensity: prefs.flag('compact')
        ? VisualDensity.compact
        : VisualDensity.standard,
    colorScheme: colors,
    typography: Typography.material2025(colorScheme: colors),
    scaffoldBackgroundColor: colors.surface,
    fontFamily: prefs.str('bookFont', 'DM Sans'),
    textTheme: TextTheme(
      displaySmall: TextStyle(
        fontFamily: prefs.str('bookFont', 'Instrument Serif'),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded)
            : null,
      ),
    ),
    // material_ui 1.14 still defaults to the 2023 track and round thumb.
    // Use the library's gapped track, handle and stop indicator together.
    // ignore: deprecated_member_use
    sliderTheme: const SliderThemeData(year2023: false),
    // ignore: deprecated_member_use
    progressIndicatorTheme: const ProgressIndicatorThemeData(year2023: false),
    textButtonTheme: const TextButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    elevatedButtonTheme: const ElevatedButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    outlinedButtonTheme: const OutlinedButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    filledButtonTheme: const FilledButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    iconButtonTheme: const IconButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    inputDecorationTheme: const InputDecorationThemeData(filled: true),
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

// Edge-to-edge Android draws the three-button controls over the app.
// Paint the actual inset so a scrolling list cannot change their contrast.
class _SystemBars extends StatelessWidget {
  const _SystemBars({required this.immersive, required this.child});
  final bool immersive;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final surface = colors(context).surface;
    final background = ThemeData.estimateBrightnessForColor(surface);
    final icons = background == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    final bottom = immersive ? 0.0 : MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      key: const ValueKey('system-bars'),
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: background,
        statusBarIconBrightness: icons,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: icons,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          if (bottom > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: bottom,
              child: IgnorePointer(
                child: ColoredBox(
                  key: const ValueKey('navigation-surface'),
                  color: surface,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// Material 3 Expressive applies its selected shape and semantics when
// isSelected is non-null. Keep the same button mounted during a toggle.
Widget _choice({
  required Widget label,
  required bool selected,
  required ValueChanged<bool> onSelected,
  IconData? icon,
  Key? key,
}) => FilledButton.tonalIcon(
  key: key,
  isSelected: selected,

  onPressed: () => onSelected(!selected),
  icon: icon == null ? null : Icon(icon),
  label: label,
);
TextStyle displayType(BuildContext c, double size, {bool italic = false}) =>
    TextStyle(
      fontFamily: Theme.of(c).textTheme.displaySmall?.fontFamily,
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
        child: Card.filled(
          margin: EdgeInsets.zero,
          color: colors(context).surfaceContainer,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: _corners(24, i, children.length),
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
          Text(title, style: displayType(c, 37)),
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

class Cover extends StatelessWidget {
  const Cover(this.s, this.book, {super.key, this.radius = 8});
  final Session s;
  final Data book;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final b = book;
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
                    style: displayType(
                      context,
                      20,
                    ).copyWith(color: Colors.white),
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
      borderRadius: BorderRadius.circular(radius),
      child: b['cover'] != null && s is NativeSession
          ? Image.file(
              (s as NativeSession).store.file(b.str('id') + '.cover'),
              key: ValueKey((b['id'], b['cover'])),
              cacheWidth: 216,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            )
          : fallback,
    );
  }
}

Color binding(Data b) => Color(
  (int.tryParse(b.str('color').replaceFirst('#', ''), radix: 16) ?? 0x365749) |
      0xff000000,
);
