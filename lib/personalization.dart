part of 'main.dart';

// Enum names are stable storage IDs. Display strings can change independently.
enum _Pin {
  read('Read', Icons.menu_book_outlined),
  listen('Listen', Icons.headphones_rounded),
  bookmarks('Bookmarks', Icons.bookmarks_outlined),
  details('Details', Icons.info_outline),
  authors('Authors', Icons.person_outline),
  folders('Folders', Icons.folder_outlined),
  series('Series', Icons.collections_bookmark_outlined),
  tags('Tags', Icons.sell_outlined),
  files('Add files', Icons.note_add_outlined),
  tag('Create tag', Icons.new_label_outlined),
  folder('Connect a folder', Icons.create_new_folder_outlined),
  imports('Imports', Icons.folder_copy_outlined),
  highlights('Highlights', Icons.border_color_outlined),
  notes('Draw on page', Icons.draw_outlined),
  find('Find', Icons.search),
  draw('Draw', Icons.draw_outlined),
  pages('Image bookmark', Icons.bookmark_border),
  fit('Fit', Icons.photo_size_select_large_outlined),
  full('Full screen', Icons.fullscreen),
  pen('Pen', Icons.create_outlined),
  marker('Marker', Icons.border_color_outlined),
  eraser('Eraser', Icons.layers_clear_outlined),
  pencil('Pencil', Icons.edit_outlined),
  speed('Speed', Icons.speed),
  fine('Fine seek', Icons.av_timer_rounded),
  transcript('Transcript', Icons.subtitles_outlined),
  themes('Themes', Icons.palette_outlined),
  storage('Storage', Icons.storage_outlined),
  font('Font', Icons.font_download_outlined),
  language('Language', Icons.language),
  checkpoints('Checkpoints', Icons.graphic_eq_rounded),
  formats('Formats', Icons.filter_alt_outlined),
  device('Device', Icons.phone_android),
  privacy('Privacy', Icons.shield_outlined),
  contact('Contact', Icons.forum_outlined),
  licenses('Licenses', Icons.description_outlined);

  const _Pin(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum _Area {
  library(
    'Library',
    'Resume card',
    Icons.auto_stories_outlined,
    [_Pin.read, _Pin.listen, _Pin.bookmarks, _Pin.details],
    layouts: ['Reading card', 'Compact resume'],
    count: 2,
  ),
  browse('Browse', 'Browse shortcuts', Icons.search, [
    _Pin.authors,
    _Pin.folders,
    _Pin.series,
    _Pin.tags,
  ]),
  organize('Manage library', 'Library tools', Icons.folder_copy_outlined, [
    _Pin.files,
    _Pin.tag,
    _Pin.folder,
    _Pin.imports,
  ]),
  details('Details', 'Title shortcuts', Icons.book_outlined, [
    _Pin.bookmarks,
    _Pin.highlights,
    _Pin.notes,
    _Pin.find,
  ]),
  reader(
    'EPUB reader',
    'Reading tools',
    Icons.menu_book_outlined,
    [_Pin.find, _Pin.draw, _Pin.highlights, _Pin.bookmarks],
    layouts: ['Start folded', 'Full controls', 'Read along'],
    count: 2,
  ),
  images('Image reader', 'Image tools', Icons.image_outlined, [
    _Pin.draw,
    _Pin.pages,
    _Pin.fit,
    _Pin.full,
  ], count: 2),
  drawing(
    'Drawing',
    'Favorite tools',
    Icons.draw_outlined,
    [_Pin.pencil, _Pin.pen, _Pin.marker, _Pin.eraser],
    layouts: ['Pencil case', 'Margin rail', 'Split controls', 'Thumb fan'],
    count: 2,
  ),
  player(
    'Audiobook',
    'Listening tools',
    Icons.headphones_outlined,
    [_Pin.speed, _Pin.bookmarks, _Pin.fine, _Pin.transcript],
    layouts: ['Cover and controls', 'Listening tools'],
  ),
  settings('Settings', 'Settings shortcuts', Icons.settings_outlined, [
    _Pin.themes,
    _Pin.storage,
    _Pin.font,
    _Pin.language,
  ]),
  storage('Data and storage', 'Data shortcuts', Icons.storage_outlined, [
    _Pin.checkpoints,
    _Pin.imports,
    _Pin.formats,
    _Pin.device,
  ]),
  about('About', 'Information', Icons.info_outline, [
    _Pin.privacy,
    _Pin.contact,
    _Pin.licenses,
  ]);

  const _Area(
    this.title,
    this.group,
    this.icon,
    this.tools, {
    this.layouts = const [],
    this.count = 1,
  });
  final String title, group;
  final IconData icon;
  final List<_Pin> tools;
  final List<String> layouts;
  bool get tonalEditor => switch (this) {
    browse || organize || details || storage => true,
    _ => false,
  };
  final int count;
}

_Area _readerArea(Session s) =>
    _isImage(s.reader) ? _Area.images : _Area.reader;
// Old screen accent IDs stay in storage so a theme change never erases
// personalization. All surfaces now inherit the app's live ColorScheme.
Data _screenPrefs(Session s) => s.prefs['screenStyles'] is Data
    ? s.prefs['screenStyles'] as Data
    : const {};

class _Style {
  _Style(this.area, Session s, {Data? preview}) {
    final entry = _screenPrefs(s)[area.name];
    raw = {if (entry is Data) ...entry, ...?preview};
    final ids = raw['pins'];
    final valid = area.tools
        .where((p) => ids is List && ids.contains(p.name))
        .take(2);
    pins =
        (valid.isNotEmpty
                ? valid
                : area == _Area.images
                ? const [_Pin.draw, _Pin.fit]
                : area.tools.take(area.count))
            .toList();
    compact = raw['compact'] is bool
        ? raw.flag('compact')
        : s.prefs.flag('compact');
    paper = raw.flag('paper');
    layout = area == _Area.library
        ? (compact ? 1 : 0)
        : area == _Area.reader && !raw.containsKey('layout')
        ? (s.prefs.flag('readerDockFolded') ? 0 : 1)
        : area == _Area.player && !raw.containsKey('layout')
        ? 1
        : raw['layout'] is int && area.layouts.isNotEmpty
        ? raw.integer('layout').clamp(0, area.layouts.length - 1)
        : 0;
  }
  final _Area area;
  late final Data raw;
  late final List<_Pin> pins;
  late final bool compact, paper;
  late final int layout;

  void save(Session s, Data changes) => s.setPref('screenStyles', {
    ..._screenPrefs(s),
    area.name: {...raw, ...changes},
  });
  void reset(Session s) =>
      s.setPref('screenStyles', {..._screenPrefs(s)}..remove(area.name));
}

class _ScreenStyle extends InheritedTheme {
  const _ScreenStyle(this.style, {required super.child});
  final _Style style;
  static _Style? of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<_ScreenStyle>()?.style;
  @override
  Widget wrap(BuildContext context, Widget child) =>
      _ScreenStyle(style, child: child);
  @override
  bool updateShouldNotify(_ScreenStyle oldWidget) => style != oldWidget.style;
}

bool _plain(BuildContext c) => _ScreenStyle.of(c)?.paper ?? false;
bool _dense(BuildContext c) =>
    _ScreenStyle.of(c)?.compact ??
    (Theme.of(c).visualDensity == VisualDensity.compact);

// Only the controls are themed. A screen never writes into the global palette.
class _Surface extends StatefulWidget {
  const _Surface(this.s, this.area, this.builder, {this.preview});
  final _Style? preview;
  final Session s;
  final _Area? area;
  final WidgetBuilder builder;
  @override
  State<_Surface> createState() => _SurfaceState();
}

class _SurfaceState extends State<_Surface> {
  Object? previous;
  late ThemeData theme;
  @override
  Widget build(BuildContext c) {
    final area = widget.area;
    if (area == null) return widget.builder(c);
    final s = widget.s, style = widget.preview ?? _Style(area, s);
    final base = _ScreenStyle.of(c) == null
        ? Theme.of(c)
        : Theme.of(Navigator.of(c).context);
    final key = (base, style.compact, style.paper);
    if (key != previous) {
      previous = key;
      theme = base;
      final scheme = theme.colorScheme;
      theme = theme.copyWith(
        visualDensity: style.compact
            ? VisualDensity.compact
            : VisualDensity.standard,
        colorScheme: style.paper
            ? scheme.copyWith(
                surfaceContainer: scheme.surface,
                surfaceContainerLow: scheme.surface,
                surfaceContainerHigh: scheme.surface,
              )
            : null,
        navigationBarTheme: style.paper
            ? theme.navigationBarTheme.copyWith(backgroundColor: scheme.surface)
            : null,
      );
    }
    return _ScreenStyle(
      style,
      child: Theme(
        data: theme,
        child: Builder(builder: widget.builder),
      ),
    );
  }
}

typedef _Actions = Map<_Pin, VoidCallback?>;
Widget _pinBar(
  BuildContext c,
  _Style style,
  _Actions actions, {
  Map<_Pin, String> labels = const {},
  Map<_Pin, IconData> icons = const {},
  bool primary = false,
  _Pin? fallback,
}) {
  final pins = style.pins.where(actions.containsKey).toList();
  if (pins.isEmpty && fallback != null && actions.containsKey(fallback))
    pins.add(fallback);
  if (pins.isEmpty) return const SizedBox.shrink();
  Widget button(_Pin pin, {bool stack = false}) {
    final title = labels[pin] ?? tr(c, pin.label);
    final filled = !style.compact && primary && pin == pins.first;
    final start = pin == pins.first;
    final outer = Radius.circular(_corner(c, 16)),
        inner = Radius.circular(_corner(c, 6));
    final scheme = colors(c);
    // Keep the secondary action distinct on palettes whose two containers
    // use exactly the same tone, including the default Salvia palette.
    final inset =
        !filled &&
        primary &&
        !style.paper &&
        scheme.primaryContainer == scheme.secondaryContainer;
    final shape = FilledButton.styleFrom(
      backgroundColor: inset ? scheme.surface : null,
      foregroundColor: inset ? scheme.onSurface : null,
      shape: style.compact
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_corner(c, 18)),
            )
          : pins.length == 1 || stack
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_corner(c, 16)),
            )
          : RoundedRectangleBorder(
              borderRadius: BorderRadiusDirectional.horizontal(
                start: start ? outer : inner,
                end: start ? inner : outer,
              ),
            ),
      minimumSize: const Size(48, 48),
      visualDensity: VisualDensity.standard,
      padding: const EdgeInsets.symmetric(horizontal: 10),
    );
    final icon = Icon(icons[pin] ?? pin.icon, size: 21);
    final label = style.compact
        ? icon
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(width: 8),
              Flexible(child: Text(title, textAlign: TextAlign.center)),
            ],
          );
    final key = ValueKey('pin-${style.area.name}-${pin.name}');
    final button = filled
        ? FilledButton(
            key: key,
            style: shape,
            onPressed: actions[pin],
            child: label,
          )
        : FilledButton.tonal(
            key: key,
            style: shape,
            onPressed: actions[pin],
            child: label,
          );
    if (pin == _Pin.speed)
      return Tooltip(message: tr(c, 'Playback speed'), child: button);
    if (style.compact) return Tooltip(message: title, child: button);
    return button;
  }

  return LayoutBuilder(
    builder: (c, box) {
      final stack =
          !style.compact &&
          pins.length == 2 &&
          box.maxWidth < 270 * MediaQuery.textScalerOf(c).scale(1);
      if (stack)
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: pins.map((pin) => button(pin, stack: true)).toList(),
        );
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 4,
        children: [
          for (final pin in pins)
            if (style.compact)
              SizedBox(width: 52, child: button(pin))
            else
              Expanded(
                flex:
                    primary &&
                        style.area == _Area.library &&
                        pins.length == 2 &&
                        pins.first == pin &&
                        (labels[pin] ?? '').length > 10
                    ? 3
                    : 2,
                child: button(pin),
              ),
        ],
      );
    },
  );
}

Widget _pinnedFooter(BuildContext c, Widget child) => SafeArea(
  top: false,
  child: Align(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 580),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: child,
      ),
    ),
  ),
);

void _personalize(BuildContext context, Session s) {
  var area = _Area.library;
  var lastPin = false;
  _scrollPage(
    context,
    s,
    'Personalize screens',
    (_) => StatefulBuilder(
      builder: (c, refresh) {
        final current = _Style(area, s);
        final selector = DropdownButtonFormField<_Area>(
          key: const ValueKey('personalize-screen'),
          initialValue: area,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down),
          decoration: InputDecoration(
            filled: true,
            fillColor: colors(c).surfaceContainer,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(_corner(c, 20)),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(_corner(c, 20)),
              borderSide: BorderSide.none,
            ),
          ),
          items: [
            for (final item in _Area.values)
              DropdownMenuItem(
                value: item,
                child: Row(
                  children: [
                    Icon(item.icon),
                    const SizedBox(width: 12),
                    Flexible(child: Text(tr(c, item.title))),
                  ],
                ),
              ),
          ],
          onChanged: (value) {
            if (value != null) {
              refresh(() {
                area = value;
                lastPin = false;
              });
            }
          },
        );
        final sample = _Surface(
          s,
          area,
          (ctx) => _styleSample(ctx, s, current),
        );
        final toolsFirst = area.tonalEditor;
        final scheme = colors(c);
        Widget label(String title, bool selected, {bool disabled = false}) =>
            Text(
              tr(c, title),
              style: TextStyle(
                fontFamily: 'DM Sans',
                color: selected
                    ? scheme.onSecondaryContainer
                    : disabled
                    ? scheme.onSurfaceVariant
                    : scheme.onSurface,
              ),
            );
        final controls = ChipTheme(
          data: ChipTheme.of(c).copyWith(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_corner(c, 20)),
            ),
            side: BorderSide(color: scheme.outlineVariant),
            selectedColor: scheme.secondaryContainer,
            checkmarkColor: scheme.onSecondaryContainer,
            backgroundColor: scheme.surface,
            disabledColor: scheme.surface,
            labelStyle: Theme.of(c).textTheme.labelLarge,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr(c, area.group),
                      style: Theme.of(c).textTheme.titleSmall
                          ?.copyWith(color: scheme.primary),
                    ),
                  ),
                  Text('${current.pins.length} / 2'),
                ],
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (c, box) {
                  final twoAcross =
                      box.maxWidth >= 304 * MediaQuery.textScalerOf(c).scale(1);
                  return Wrap(
                    spacing: 8,
                    children: [
                      for (final pin in area.tools)
                        SizedBox(
                          width: twoAcross
                              ? (box.maxWidth - 8) / 2
                              : box.maxWidth,
                          child: FilterChip(
                            visualDensity: VisualDensity.standard,
                            shape: current.pins.contains(pin)
                                ? RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      _corner(c, 14),
                                    ),
                                  )
                                : RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      _corner(c, 20),
                                    ),
                                  ),
                            side: current.pins.contains(pin)
                                ? BorderSide.none
                                : BorderSide(color: scheme.outlineVariant),

                            key: ValueKey('choose-${pin.name}'),
                            avatar: current.pins.contains(pin)
                                ? null
                                : area == _Area.drawing
                                ? Image.asset(
                                    'assets/tools/instrument-${pin.name}.png',
                                    width: 18,
                                    height: 21,
                                  )
                                : Icon(pin.icon, size: 18),
                            label: SizedBox(
                              width: math.max(
                                48.0,
                                (twoAcross
                                        ? (box.maxWidth - 8) / 2
                                        : box.maxWidth) -
                                    60,
                              ),
                              child: label(
                                pin.label,
                                current.pins.contains(pin),
                                disabled:
                                    current.pins.length == 2 &&
                                    !current.pins.contains(pin),
                              ),
                            ),
                            selected: current.pins.contains(pin),
                            onSelected:
                                current.pins.length == 2 &&
                                    !current.pins.contains(pin)
                                ? null
                                : (on) {
                                    lastPin = !on && current.pins.length == 1;
                                    if (lastPin) {
                                      refresh(() {});
                                      return;
                                    }
                                    final pins = {...current.pins};
                                    if (on) {
                                      pins.add(pin);
                                    } else {
                                      pins.remove(pin);
                                    }
                                    current.save(s, {
                                      'pins': pins.map((p) => p.name).toList(),
                                    });
                                  },
                          ),
                        ),
                    ],
                  );
                },
              ),
              Semantics(
                liveRegion: true,
                child: Text(
                  tr(
                    c,
                    lastPin
                        ? 'Select another shortcut first.'
                        : current.pins.length == 2
                        ? 'Two selected · Remove one to swap.'
                        : 'Choose one or two.',
                  ),
                  style: Theme.of(c).textTheme.bodySmall,
                ),
              ),
              if (area.layouts.isNotEmpty) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const ValueKey('compare-layouts'),
                    icon: const Icon(Icons.view_carousel_outlined),
                    label: Text(tr(c, 'Compare layouts')),
                    onPressed: () => _compareLayouts(c, s, current),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (int i = 0; i < area.layouts.length; i++)
                      ChoiceChip(
                        visualDensity: VisualDensity.standard,
                        label: label(area.layouts[i], i == current.layout),
                        selected: i == current.layout,
                        onSelected: (_) =>
                            current.save(s, _layoutChoice(area, i)),
                      ),
                  ],
                ),
              ],
              if (area == _Area.drawing) _InkPreferences(s, current),
              if (toolsFirst)
                Padding(padding: const EdgeInsets.only(top: 10), child: sample),
              eyebrow('Surfaces'),
              ListTile(
                key: const ValueKey('screen-theme'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 3,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(_corner(c, 18)),
                ),
                leading: CircleAvatar(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  child: const Icon(Icons.palette_outlined),
                ),
                title: Text(tr(c, 'App theme')),
                subtitle: Text(tr(c, s.prefs.str('palette', 'Salvia'))),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => themes(c, s),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                tileColor: scheme.surfaceContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(_corner(c, 18)),
                ),
                title: Text(tr(c, 'Compact')),
                value: current.compact,
                onChanged: (v) => current.save(s, {'compact': v}),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                tileColor: scheme.surfaceContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(_corner(c, 18)),
                ),
                title: Text(tr(c, 'Plain paper')),
                subtitle: Text(
                  tr(c, 'Use flat surfaces and hide decorative artwork.'),
                ),
                value: current.paper,
                onChanged: (v) => current.save(s, {'paper': v}),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.center,
                child: TextButton.icon(
                  onPressed: current.raw.isEmpty
                      ? null
                      : () {
                          lastPin = false;
                          current.reset(s);
                        },
                  icon: const Icon(Icons.restart_alt),
                  label: Text(tr(c, 'Reset this screen')),
                ),
              ),
              Text(
                tr(c, 'Full 3D and Android dialogs keep their own controls.'),
                style: Theme.of(c).textTheme.bodySmall,
              ),
            ],
          ),
        );
        return LayoutBuilder(
          builder: (c, box) {
            final sticky =
                box.maxHeight > 620 &&
                MediaQuery.textScalerOf(c).scale(1) <= 1.25;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                children: [
                  selector,
                  const SizedBox(height: 12),
                  if (sticky && !toolsFirst) sample,
                  Expanded(
                    child: SingleChildScrollView(
                      key: ValueKey(area),
                      padding: const EdgeInsets.only(bottom: 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!sticky && !toolsFirst) sample,
                          const SizedBox(height: 16),
                          controls,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );
}

Data _layoutChoice(_Area area, int index) => switch (area) {
  _Area.library => {'compact': index == 1},
  _ => {'layout': index},
};

void _compareLayouts(BuildContext context, Session s, _Style current) {
  final area = current.area;
  var index = current.layout;
  sheet(
    context,
    'Compare layouts',
    (sheetContext) => [
      StatefulBuilder(
        builder: (c, refresh) {
          final choice = _layoutChoice(area, index);
          final sample = _Style(area, s, preview: choice);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Surface(
                s,
                area,
                (ctx) => _styleSample(ctx, s, sample),
                preview: sample,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (int i = 0; i < area.layouts.length; i++)
                    ChoiceChip(
                      visualDensity: VisualDensity.standard,
                      label: Text(tr(c, area.layouts[i])),
                      selected: i == index,
                      onSelected: (_) {
                        if (i == index) return;
                        refresh(() => index = i);
                        current.save(s, _layoutChoice(area, i));
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                tr(c, switch (area) {
                  _Area.library =>
                    index == 0
                        ? 'Keep the cover and reading position in view.'
                        : 'Make more room for recently opened titles.',
                  _Area.reader => [
                    'Keep playback within reach and leave room for the page.',
                    'Show speed, skip and seek while reading.',
                    'Show jumps and timing details beside the current passage.',
                  ][index],
                  _Area.drawing => [
                    'Keep drawing tools within thumb reach.',
                    'Leave the lower part of the page clear for your hand.',
                    'Adjust stroke width directly above the tools.',
                    'Fold the tools into the corner.',
                  ][index],
                  _ =>
                    index == 0 ? 'Focus on the cover and playback controls.' : 'Keep bookmarks, the linked book and transcription in view.',
                }),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => Navigator.pop(sheetContext),
                child: Text(tr(c, 'Back to choices')),
              ),
            ],
          );
        },
      ),
    ],
  );
}

Widget _styleSample(BuildContext c, Session s, _Style style) {
  final area = style.area;
  final scheme = colors(c);
  final accent = scheme.primary;
  final bar = _pinBar(c, style, {
    for (final p in style.pins) p: () {},
  }, primary: area == _Area.library);
  final small = style.compact;
  Widget lines() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final f in [.88, .61])
        FractionallySizedBox(
          widthFactor: f,
          child: Divider(
            color: accent.withValues(alpha: .38),
            height: 9,
            thickness: 3,
          ),
        ),
    ],
  );
  Widget heading(String label) => Text(
    label,
    style: displayType(c, 24),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
  final books = s.books;
  final sampleBook = s.recent.firstOrNull ?? books.firstOrNull;
  final example = area == _Area.player
      ? books.where((b) => b['kind'] == 'audio').firstOrNull ?? sampleBook
      : sampleBook;
  Widget cover(double h) => SizedBox(
    width: h * 2 / 3,
    height: h,
    child: example == null
        ? ClipRRect(
            borderRadius: BorderRadius.circular(_corner(c, 5)),
            child: const _Jacket({'title': 'Alessandria', 'author': ''}),
          )
        : Cover(s, example, radius: 5),
  );
  Widget sample() {
    if (area == _Area.library) {
      final title = s.recent.firstOrNull?.str('title') ?? 'Alessandria';
      return _feature(
        c,
        s,
        Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Row(
              children: [
                if (small) ...[cover(52), const SizedBox(width: 8)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(c, small ? 'Resume' : 'Last opened'),
                        style: Theme.of(c).textTheme.labelSmall,
                      ),
                      heading(title),
                      if (!small)
                        if (example != null &&
                            _readFraction(example) != null) ...[
                          const SizedBox(height: 8),
                          _ReadingProgress(
                            _readFraction(example)!,
                            small: true,
                          ),
                        ] else
                          lines(),
                    ],
                  ),
                ),
                if (small)
                  SizedBox(width: style.pins.length == 2 ? 108 : 52, child: bar)
                else
                  cover(78),
              ],
            ),
            if (!small) bar,
          ],
        ),
      );
    }
    if (area == _Area.reader) {
      final jumps = ReaderJumps(s.prefs);
      return Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (style.layout == 0)
            Row(
              children: [
                Icon(Icons.play_circle_fill_rounded, color: accent, size: 34),
                const SizedBox(width: 8),
                Expanded(child: Text(tr(c, area.layouts.first))),
                Icon(Icons.expand_less, color: accent),
              ],
            )
          else ...[
            if (style.layout == 2)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr(c, 'Read along'),
                      style: Theme.of(c).textTheme.labelMedium,
                    ),
                  ),
                  const Icon(Icons.av_timer_rounded, size: 18),
                  const SizedBox(width: 8),
                  const Icon(Icons.expand_more_rounded, size: 18),
                ],
              )
            else
              LinearProgressIndicator(
                value: .42,
                color: accent,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            _jumpSample(
              c,
              jumps.steps,
              compact: jumps.quiet || style.layout == 2,
              along: style.layout == 2,
            ),
          ],
          Row(
            spacing: 8,
            children: [
              Icon(Icons.chevron_left, color: accent),
              Expanded(child: lines()),
              Icon(Icons.chevron_right, color: accent),
              for (final p in style.pins) Icon(p.icon, color: accent),
              Icon(Icons.more_horiz, color: accent),
            ],
          ),
        ],
      );
    }
    if (area == _Area.drawing) return _DrawingSample(s, style);
    if (area == _Area.player) {
      final tools = style.layout == 1;
      return Column(
        spacing: 8,
        children: [
          _feature(
            c,
            s,
            tools
                ? Row(
                    children: [
                      cover(50),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(c, 'Listening tools'),
                              style: Theme.of(c).textTheme.labelSmall,
                            ),
                            heading(
                              example?.str('title') ?? tr(c, 'Audiobook'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Center(child: cover(74)),
            illustrated: true,
          ),
          _jumpSample(
            c,
            _playerSteps(s),
            player: true,
            compact: ReaderJumps(s.prefs).quiet,
          ),
          _playerTools(c, style, 1, {
            for (final action in area.tools) action: () {},
          }, preview: true),
        ],
      );
    }
    // Use real metadata where it exists. These previews are non-interactive
    // and never open a file or update the user's history.
    final book = sampleBook;
    final folders = s.library.rows('folders');
    final title = switch (area) {
      _Area.about => 'Alessandria',
      _Area.images =>
        books.where(_isImage).firstOrNull?.str('title') ?? tr(c, area.title),
      _Area.details => book?.str('title') ?? tr(c, area.title),
      _ => tr(c, area.title),
    };
    final caption = switch (area) {
      _Area.settings =>
        '${_paletteName(c, s)} · ${tr(c, s.prefs.str('brightness', 'System'))}',
      _Area.about => s.update.value.str('version', 'h4meln'),
      _Area.organize => '${tr(c, 'Folders')} · ${folders.length}',
      _Area.storage => _itemCount(c, books.length),
      _Area.browse => _itemCount(c, books.length),
      _Area.details => book == null ? '' : _bookSummary(c, book),
      _ => '',
    };
    return Column(
      spacing: 8,
      children: [
        _feature(
          c,
          s,
          Row(
            children: [
              if (area == _Area.details)
                cover(small ? 44 : 62)
              else if (area == _Area.settings)
                CircleAvatar(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  child: Icon(area.icon),
                )
              else
                Icon(area.icon, color: accent, size: small ? 24 : 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading(title),
                    if (caption.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(c).textTheme.bodySmall?.copyWith(
                          color: style.paper
                              ? scheme.onSurface
                              : scheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (area == _Area.details && book != null)
          _detailsShortcuts(
            c,
            s,
            style,
            book,
            open: () {},
            listenNow:
                book['kind'] != 'audio' && recordingsFor(s, book).length == 1
                ? () {}
                : null,
          )
        else
          bar,
      ],
    );
  }

  return Semantics(
    label: tr(c, 'Preview'),
    image: true,
    excludeSemantics: true,
    child: IgnorePointer(
      child: ExcludeFocus(
        child: _resize(
          duration: _motion(c),
          curve: Curves.easeOutCubic,
          child: Material(
            clipBehavior: Clip.antiAlias,
            color: scheme.surface,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(_radius(s)),
            ),
            child: Padding(padding: const EdgeInsets.all(10), child: sample()),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openTool(BuildContext c, Session s, Data b, _Pin pin) async {
  final id = b.str('id');
  Navigator.popUntil(c, (route) => route.isFirst);
  final request = (id: id, pin: pin);
  s._pendingTool = request;
  try {
    await s.send(b['kind'] == 'audio' ? 'player' : 'open', id: id);
  } finally {
    if (s._pendingTool == request &&
        (s.reader['id'] != id || !s.reader.flag('ready')))
      s._pendingTool = null;
  }
}

void _showRequestedTool(BuildContext c, Session s) {
  final request = s._pendingTool;
  if (request == null) return;
  final r = s.reader;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!c.mounted || s._pendingTool != request) return;
    s._pendingTool = null;
    if (!identical(s.reader, r) || r['id'] != request.id || !r.flag('ready'))
      return;
    if (request.pin == _Pin.notes) {
      _startDrawing(s);
    } else if (request.pin == _Pin.bookmarks) {
      pages(c, s);
    } else if (r.flag('text')) {
      findInBook(c, s, highlights: request.pin == _Pin.highlights);
    }
  });
}
