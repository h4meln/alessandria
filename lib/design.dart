part of 'main.dart';

const palettes = <String, (Color, Color, Color)>{
  'Salvia': (Color(0xff10654e), Color(0xfff7faf6), Color(0xffcdeedf)),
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
  final sage = prefs.str('palette', 'Salvia') == 'Salvia' && contrast == 0;
  final radius = prefs.number('radius', 30).clamp(0, 48).toDouble();
  final palette = sage
      ? colors.copyWith(
          primary: dark ? const Color(0xffa1e4c3) : const Color(0xff10654e),
          onPrimary: dark ? const Color(0xff07382a) : Colors.white,
          primaryContainer: dark
              ? const Color(0xff214a3b)
              : const Color(0xffcdeedf),
          onPrimaryContainer: dark
              ? const Color(0xffd7ffee)
              : const Color(0xff123e30),
          secondaryContainer: dark
              ? const Color(0xff214a3b)
              : const Color(0xffcdeedf),
          onSecondaryContainer: dark
              ? const Color(0xffd7ffee)
              : const Color(0xff123e30),
          surface: dark && prefs['brightness'] != 'OLED'
              ? const Color(0xff0f1714)
              : colors.surface,
          surfaceContainerLow: dark
              ? const Color(0xff17231e)
              : const Color(0xffeff5f0),
          surfaceContainer: dark
              ? const Color(0xff1b2822)
              : const Color(0xffeaf2eb),
          surfaceContainerHigh: dark
              ? const Color(0xff263830)
              : const Color(0xffdceae0),
        )
      : colors;
  // Scale geometry from the same setting as sheets and list groups. Preserve
  // a smaller corner on press even on a very rounded theme.
  RoundedRectangleBorder surface(double size) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius * size / 30),
  );
  final buttons = ButtonStyle(
    shapeVariant: ButtonShapeVariant.square,
    shape: WidgetStateProperty.resolveWith(
      (states) => surface(states.contains(WidgetState.pressed) ? 9 : 15),
    ),
  );
  return ThemeData(
    useMaterial3: true,
    visualDensity: prefs.flag('compact')
        ? VisualDensity.compact
        : VisualDensity.standard,
    colorScheme: palette,
    typography: Typography.material2025(colorScheme: palette),
    scaffoldBackgroundColor: palette.surface,
    fontFamily: 'DM Sans',
    textTheme: const TextTheme(
      displaySmall: TextStyle(fontFamily: 'Instrument Serif'),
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
    textButtonTheme: TextButtonThemeData(
      style: buttons,
      variant: StyleVariant.material3Expressive,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: buttons,
      variant: StyleVariant.material3Expressive,
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: buttons,
      variant: StyleVariant.material3Expressive,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: buttons,
      variant: StyleVariant.material3Expressive,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: buttons,
      variant: StyleVariant.material3Expressive,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.surfaceContainer,
      indicatorColor: palette.secondaryContainer,
      elevation: 0,
      height: 76,
    ),
    cardTheme: CardThemeData(
      color: palette.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
      ),
    ),
    chipTheme: ChipThemeData(shape: surface(14)),
    dialogTheme: DialogThemeData(shape: surface(28)),
    listTileTheme: ListTileThemeData(shape: surface(16)),
    searchBarTheme: SearchBarThemeData(
      shape: WidgetStatePropertyAll(surface(22)),
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(palette.surfaceContainerHigh),
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(color: palette.primary, width: 2)
            : BorderSide.none,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: surface(18),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: palette.surfaceContainerHigh,
      border: UnderlineInputBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius * .4)),
      ),
    ),
    appBarTheme: AppBarThemeData(
      centerTitle: false,
      backgroundColor: palette.surface,
      scrolledUnderElevation: 0,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
      ),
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
    final bottom = immersive || MediaQuery.viewInsetsOf(context).bottom > 0
        ? 0.0
        : MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      key: const ValueKey('system-bars'),
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemStatusBarContrastEnforced: false,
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

TextStyle displayType(BuildContext c, double size, {bool italic = false}) =>
    TextStyle(
      fontFamily: Theme.of(c).textTheme.displaySmall?.fontFamily,
      fontSize: size,
      height: 1.04,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    );
Widget eyebrow(String title) => Padding(
  padding: const EdgeInsetsDirectional.fromSTEB(4, 14, 4, 9),
  child: Builder(
    builder: (c) => Semantics(
      header: true,
      child: Text(
        tr(c, title),
        style: Theme.of(c).textTheme.labelLargeEmphasized
            ?.copyWith(color: colors(c).primary),
      ),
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
  leading: Builder(builder: (c) => _badge(c, icon)),
  title: Builder(
    builder: (c) =>
        Text(name, style: Theme.of(c).textTheme.titleMediumEmphasized),
  ),
  subtitle: info == null || info.isEmpty ? null : Text(info),
  trailing:
      end ?? (onTap == null ? null : const Icon(Icons.chevron_right_rounded)),
  onTap: onTap,
);
Widget action(String label, IconData icon, VoidCallback? call) =>
    IconButton(tooltip: label, onPressed: call, icon: Icon(icon));
Widget group(
  BuildContext context,
  List<Widget> children, {
  bool divided = false,
}) => Column(
  children: [
    for (int i = 0; i < children.length; i++)
      if (divided || _plain(context)) ...[
        children[i],
        if (i < children.length - 1) const Divider(height: 1),
      ] else
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Card.filled(
            margin: EdgeInsets.zero,
            color: colors(context).surface.withValues(alpha: .86),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: _corners(_corner(context, 24), i, children.length),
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
  _Area? area,
  Widget Function(WidgetBuilder body)? liveSurface,
}) {
  // Retain fields and unsaved controls if the keyboard changes the layout.
  final contentKey = GlobalKey();
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    // A live corner preview owns its material. Avoid clipping it with the
    // bottom sheet shape captured at route creation.
    backgroundColor: liveSurface == null ? null : Colors.transparent,
    elevation: liveSurface == null ? null : 0,
    clipBehavior: liveSurface == null ? Clip.antiAlias : Clip.none,
    builder: (ctx) {
      Widget sheetContent(BuildContext c) {
        final bottom = MediaQuery.viewInsetsOf(c).bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: LayoutBuilder(
            builder: (c, box) {
              // Keep the header draggable even over long lists. When the IME
              // consumes most of the window, let the entire sheet scroll.
              final short =
                  box.maxHeight < 320 ||
                  MediaQuery.textScalerOf(c).scale(20) > 32;
              final header = _sheetHeading(c, title, short: short);
              final list = SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.zero,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (short) header,
                    Padding(
                      key: contentKey,
                      padding: EdgeInsets.fromLTRB(
                        16,
                        14,
                        16,
                        20 + MediaQuery.paddingOf(c).bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: contents(c),
                      ),
                    ),
                  ],
                ),
              );
              if (short) return list;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Flexible(child: list),
                ],
              );
            },
          ),
        );
      }

      Widget body(BuildContext c) => _illustratedPanel(
        c,
        _sheetMotif(title) ?? _Motif.horizon,
        sheetContent(c),
      );
      if (liveSurface != null) return liveSurface(body);
      return listen == null
          ? body(ctx)
          : ListenableBuilder(
              listenable: listen,
              builder: (c, _) => area != null && listen is Session
                  ? _Surface(listen, area, body)
                  : body(c),
            );
    },
  );
}

Future<bool> confirm(
  BuildContext c,
  String title,
  String message,
  String action,
) async {
  final danger = RegExp(r'^(Remove|Clear|Discard|Reset|Unlink|Delete)')
      .hasMatch(action);
  return await showDialog<bool>(
        context: c,
        builder: (ctx) => AlertDialog(
          icon: Icon(
            danger ? Icons.warning_amber_rounded : Icons.info_outline,
            color: danger ? colors(ctx).error : colors(ctx).primary,
          ),
          title: Text(tr(ctx, title)),
          content: Text(tr(ctx, message)),
          scrollable: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
            ),
            FilledButton(
              style: danger
                  ? FilledButton.styleFrom(
                      backgroundColor: colors(ctx).errorContainer,
                      foregroundColor: colors(ctx).onErrorContainer,
                    )
                  : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr(ctx, action)),
            ),
          ],
        ),
      ) ??
      false;
}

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
    // Leave Full 3D textures alone. The 2D details preview follows the shelf.
    final inspection = radius == 0 && s.prefs['shelfMode'] == 'Full 3D';
    final companion =
        !inspection && book['kind'] == 'audio' && book['cover'] == null
        ? s.byId[book['link']]
        : null;
    final b = companion ?? book;
    final file = inspection
        ? (b['cover'] == null ? null : '${b.str('id')}.cover')
        : jacketFile(b, s.prefs.str('jacketSource', 'folder'));
    final fallback = !inspection && !_isImage(b) && !_plain(context)
        ? _Jacket(b)
        : ColoredBox(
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
    final session = s;
    final cached = file != null && s is NativeSession
        ? Image.file(
            (s as NativeSession).store.file(file),
            key: ValueKey((file, b['cover'])),
            cacheWidth: 216,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          )
        : fallback;
    final picture =
        session is NativeSession &&
            !inspection &&
            s.prefs.str('jacketSource', 'folder') == 'folder' &&
            (b['cover'] == null ||
                b['coverSource'] == 'book' && !b.flag('hasFolderCover'))
        ? session.matchedJackets[b['id']]
        : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(_corner(context, radius)),
      child: picture == null
          ? cached
          : _ImageThumbnail(
              session as NativeSession,
              picture,
              BoxFit.cover,
              key: ValueKey(('jacket', picture['id'])),
              fallback: cached,
            ),
    );
  }
}

Color binding(Data b) => Color(
  (int.tryParse(b.str('color').replaceFirst('#', ''), radix: 16) ?? 0x365749) |
      0xff000000,
);
