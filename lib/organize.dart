part of 'main.dart';

String _folderName(Data f) => path.posix.basename(f.str('path', f.str('name')));
String _folderLabel(BuildContext c, Data f) =>
    f['id'] == '' ? tr(c, 'Imported files') : _folderName(f);
String _itemCount(BuildContext c, int count) =>
    '$count ${tr(c, count == 1 ? 'item' : 'items')}';
String _folderInfo(BuildContext c, Data f, int count) => [
  if (f.str('path') != _folderName(f)) f.str('path'),
  _itemCount(c, count),
].join(' · ');
int _sourceCount(Session s, Data f) =>
    s.books.where((b) => b['sourceId'] == f['id']).length;

Future<String?> chooseFrom(
  BuildContext c,
  String title,
  List<String> options, {
  String? source,
  Widget Function(BuildContext, int, VoidCallback)? row,
}) async {
  String query = '';
  final themes = InheritedTheme.capture(from: c, to: Navigator.of(c).context);
  return Navigator.push<String>(
    c,
    MaterialPageRoute(
      builder: (ctx) => themes.wrap(
        StatefulBuilder(
          builder: (c, set) {
            final indexes = [
              for (int i = 0; i < options.length; i++)
                if (options[i].toLowerCase().contains(query)) i,
            ];
            return _screenPaper(
              c,
              Scaffold(
                backgroundColor: Colors.transparent,
                appBar: _pageBar(c, tr(c, title)),
                body: SafeArea(
                  top: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (source != null)
                              _Island(
                                _it(c, 'Titolo di partenza', 'Source title'),
                                [
                                  ListTile(
                                    leading: _badge(c, Icons.link),
                                    title: Text(
                                      source,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      _it(
                                        c,
                                        'Scegli un titolo per controllare l’abbinamento prima di confermare.',
                                        'Choose a title to review the pairing.',
                                      ),
                                    ),
                                  ),
                                ],
                                role: 1,
                              ),
                            if (options.isNotEmpty)
                              SearchBar(
                                shape: const WidgetStatePropertyAll(
                                  StadiumBorder(),
                                ),
                                elevation: const WidgetStatePropertyAll(0),
                                leading: const Icon(Icons.search),
                                hintText: tr(c, 'Search'),
                                textInputAction: TextInputAction.search,
                                onChanged: (v) =>
                                    set(() => query = v.trim().toLowerCase()),
                              ),
                            const SizedBox(height: 12),
                            if (indexes.isEmpty)
                              Text(
                                options.isEmpty
                                    ? 'No compatible titles in your library.'
                                    : 'No matches for “$query”',
                              ),
                            Expanded(
                              child: ListView.builder(
                                key: ValueKey(query),
                                itemCount: indexes.length,
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                itemBuilder: (context, index) {
                                  final i = indexes[index];
                                  void select() => Navigator.pop(
                                    ctx,
                                    row == null ? options[i] : i.toString(),
                                  );
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: Material(
                                      color: colors(c).surfaceContainer,
                                      borderRadius: _corners(
                                        22,
                                        index,
                                        indexes.length,
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child:
                                          row?.call(c, i, select) ??
                                          ListTile(
                                            title: Text(options[i]),
                                            onTap: select,
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

// Explain what Android is about to receive. Android retains ownership of its picker and Sharesheet.
Future<void> _handoff(
  BuildContext c,
  Session s,
  String op, {
  Data? book,
  String? id,
}) async {
  final (title, actionName, icon, info) = switch (op) {
    'files' => (
      'Choose files',
      'Choose files',
      Icons.file_open_outlined,
      s.prefs.flag('linkFiles')
          ? 'Select one or more files. Single files use the original where possible. Archives and image sets are copied.'
          : 'Select one or more files. Alessandria saves private copies and leaves your originals in place.',
    ),
    'folder' => (
      'Connect a folder',
      'Choose folder',
      Icons.folder_open,
      '${tr(c, 'Alessandria keeps access to this folder and scans its subfolders.')} ${tr(c, s.prefs.flag('copyFolderBooks') ? 'New titles are copied into the app.' : 'Books stay in the original folder.')}',
    ),
    'changeCover' => (
      'Choose a cover',
      'Choose image',
      Icons.image_outlined,
      tr(
        c,
        'Select an image for “{title}”. Review it before replacing the current cover.',
      ).replaceFirst('{title}', book?.str('title') ?? ''),
    ),
    'alignment' => (
      'Import word timings',
      'Choose JSON file',
      Icons.file_open_outlined,
      tr(
        c,
        'Choose a timing JSON file for “{title}”. Make sure the edition and recording match.',
      ).replaceFirst(
        '{title}',
        book?.str('title') ?? s.audio.value.str('title'),
      ),
    ),
    'share' => (
      'Share app link',
      'Share link',
      Icons.share_outlined,
      'Choose a recipient in Android. Only this link will be shared.',
    ),
    _ => throw ArgumentError(op),
  };
  final ok = await sheet<bool>(
    c,
    title,
    (ctx) => [
      if (op == 'changeCover' && book != null)
        Center(child: SizedBox(width: 96, height: 144, child: Cover(s, book)))
      else
        Center(
          child: CircleAvatar(
            radius: 38,
            backgroundColor: colors(ctx).primaryContainer,
            foregroundColor: colors(ctx).onPrimaryContainer,
            child: Icon(icon, size: 32),
          ),
        ),
      if (book != null) ...[
        const SizedBox(height: 12),
        Text(
          book.str('title'),
          textAlign: TextAlign.center,
          style: Theme.of(ctx).textTheme.titleLarge,
        ),
        Text(_formatOf(book), textAlign: TextAlign.center),
      ],
      const SizedBox(height: 16),
      Text(tr(ctx, info)),
      if (op == 'share') SelectableText(sourcesUrl),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: () => Navigator.pop(ctx, true),
        icon: const Icon(Icons.open_in_new),
        label: Text(tr(ctx, actionName)),
      ),
      TextButton(
        onPressed: () => Navigator.pop(ctx),
        child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
      ),
    ],
  );
  if (ok == true && c.mounted)
    await s.send(
      op,
      id: id ?? book?.str('id'),
      value: op == 'share' ? sourcesUrl : null,
    );
}

void importSheet(BuildContext context, Session s) => sheet(
  context,
  'Add to library',
  (c) => [
    group(c, [
      tile(
        Icons.upload_file_outlined,
        tr(c, 'Choose files'),
        () {
          Navigator.pop(c);
          _handoff(context, s, 'files');
        },
        info: tr(
          c,
          s.prefs.flag('linkFiles')
              ? 'Reads single files from their original location.'
              : 'Saves a private copy of each file in the app.',
        ),
      ),
      tile(
        Icons.create_new_folder_outlined,
        tr(c, 'Connect a folder'),
        () {
          Navigator.pop(c);
          _handoff(context, s, 'folder');
        },
        info: tr(
          c,
          s.prefs.flag('copyFolderBooks')
              ? 'New files will be copied into the app.'
              : 'Books and audio stay in the selected folder.',
        ),
      ),
      toggle(
        s,
        'copyFolderBooks',
        'Copy new folder books',
        info: 'Uses extra space. This only affects new folder imports.',
      ),
    ]),
    const SizedBox(height: 12),
    tile(
      Icons.folder_copy_outlined,
      tr(c, 'Folders and tags'),
      () => organize(c, s),
    ),
  ],
  listen: s,
  area: _Area.organize,
);

Widget _jacketOptions(BuildContext c, Session s) {
  final mode = s.prefs.str('jacketSource', 'folder');
  final help = switch (mode) {
    'illustrated' =>
      'Use Alessandria artwork. Covers you set yourself always take priority.',
    'book' => 'Use the embedded cover or first page when available, then a matching folder image.',
    _ => 'Use a matching folder image first, then the embedded cover or first page.',
  };
  return Card.filled(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          _connected(c, [
            for (final v in [
              ('folder', 'Folder', Icons.folder_outlined),
              ('book', 'Book file', Icons.menu_book_outlined),
              ('illustrated', 'Illustrated', Icons.landscape_outlined),
            ])
              (
                label: tr(c, v.$2),
                icon: v.$3,
                tap: () => s.setPref('jacketSource', v.$1),
                selected: mode == v.$1,
              ),
          ]),
          Semantics(
            liveRegion: true,
            child: Text(tr(c, help), style: Theme.of(c).textTheme.bodyMedium),
          ),
          Text(
            tr(
              c,
              'Rescan a connected folder to find covers for existing titles.',
            ),
            style: Theme.of(c).textTheme.bodySmall
                ?.copyWith(color: colors(c).onSurfaceVariant),
          ),
          if (s.library.integer('matchedImages') > 0)
            toggle(
              s,
              'showCoverImages',
              'Show matched images as titles',
              info: 'Keep previously imported cover images visible in the library.',
            ),
        ],
      ),
    ),
  );
}

void organize(BuildContext context, Session s) => _task<void>(
  context,
  'Manage library',
  (c) {
    final pins = _Style(_Area.organize, s).pins;
    final folders = s.library
        .rows('folders')
        .where((f) => f['parentId'] == null && f['sourceId'] != null);
    final tags = {
      for (final b in s.books) ...b.items('tags').cast<String>(),
      for (final t in s.library.rows('tags')) t.str('name'),
    }.toList()..sort();
    return [
      eyebrow('Source folders'),
      group(c, [
        for (final f in folders)
          Column(
            children: [
              tile(
                Icons.folder_outlined,
                _folderName(f),
                () => _handoff(c, s, 'folder', id: f.str('id')),
                info: _folderInfo(c, f, _sourceCount(s, f)),
              ),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 10,
                children: [
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.refresh),
                    label: Text(tr(c, 'Rescan')),
                    onPressed: () => s.send('refresh', id: f.str('id')),
                  ),
                  IconButton(
                    tooltip: tr(c, 'Remove folder'),
                    icon: Icon(
                      Icons.folder_off_outlined,
                      color: colors(c).error,
                    ),
                    onPressed: () async {
                      if (await confirm(
                        c,
                        tr(c, 'Remove folder?'),
                        '${f.str('path')} · ${_itemCount(c, _sourceCount(s, f))}. ${tr(c, 'These titles will be hidden. Your original files stay on the device.')}',
                        tr(c, 'Remove folder'),
                      ))
                        s.send('forget', id: f.str('id'));
                    },
                  ),
                ],
              ),
            ],
          ),
        if (!pins.contains(_Pin.folder))
          tile(
            _Pin.folder.icon,
            tr(c, 'Add folder'),
            () => _handoff(c, s, 'folder'),
          ),
        toggle(
          s,
          'copyFolderBooks',
          'Copy new folder books',
          info: 'Applies to future imports only.',
        ),
      ]),
      eyebrow('Book covers'),
      _jacketOptions(c, s),
      eyebrow('Tags'),
      group(c, [
        for (final tag in tags)
          tile(
            symbols[s.library
                    .rows('tags')
                    .where((t) => t['name'] == tag)
                    .firstOrNull?['symbol']] ??
                Icons.sell_outlined,
            tag,
            () => editTag(c, s, tag),
            end: const Icon(Icons.edit_outlined),
          ),
        if (!pins.contains(_Pin.tag))
          tile(_Pin.tag.icon, tr(c, 'Create tag'), () => editTag(c, s, '')),
      ]),
    ];
  },
  listen: s,
  area: _Area.organize,
  footer: (c) => _pinBar(c, _Style(_Area.organize, s), {
    _Pin.files: () => _handoff(c, s, 'files'),
    _Pin.folder: () => _handoff(c, s, 'folder'),
    _Pin.tag: () => editTag(c, s, ''),
    if (s is NativeSession) _Pin.imports: () => _imports(c, s),
  }),
);
void editTag(BuildContext c, Session s, String original) {
  String name = original;
  String choice =
      s.library
          .rows('tags')
          .where((t) => t['name'] == name)
          .firstOrNull
          ?.str('symbol') ??
      'tag';
  sheet(
    c,
    original.isEmpty ? 'Create tag' : 'Edit tag',
    (ctx) => [
      StatefulBuilder(
        builder: (c, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Chip(
                avatar: Icon(symbols[choice] ?? Icons.sell_outlined),
                label: Text(
                  name.trim().isEmpty ? tr(c, 'Tag name') : name.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                backgroundColor: colors(c).primaryContainer,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              autofocus: true,
              initialValue: name,
              onChanged: (v) => set(() => name = v),
              decoration: InputDecoration(
                labelText: tr(c, 'Tag name'),
                hintText: tr(c, 'To reread'),
              ),
            ),
            eyebrow('Icon'),
            Wrap(
              spacing: 4,
              children: [
                for (final option in symbols.entries)
                  IconButton.filledTonal(
                    isSelected: choice == option.key,
                    tooltip: tr(
                      ctx,
                      '${option.key[0].toUpperCase()}${option.key.substring(1)}',
                    ),
                    icon: Icon(option.value),
                    onPressed: () => set(() => choice = option.key),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: name.trim().isEmpty
                  ? null
                  : () async {
                      final ok = await s.ask(
                        'tag',
                        id: original,
                        value: {'name': name.trim(), 'symbol': choice},
                      );
                      if (ok != false && ctx.mounted) Navigator.pop(ctx);
                    },
              child: Text(
                tr(c, original.isEmpty ? 'Create tag' : 'Save changes'),
              ),
            ),
            if (original.isNotEmpty)
              TextButton.icon(
                icon: const Icon(Icons.sell_outlined),
                style: TextButton.styleFrom(foregroundColor: colors(c).error),
                label: Text(tr(c, 'Remove tag')),
                onPressed: () async {
                  final count = s.books
                      .where((b) => b.items('tags').contains(original))
                      .length;
                  if (!await confirm(
                        c,
                        tr(c, 'Remove tag?'),
                        _it(
                          c,
                          'Rimuovi «$original» dai titoli associati ($count). Libri, note e posizioni resteranno invariati.',
                          'Remove “$original” from linked titles ($count). Books, notes and positions will stay in place.',
                        ),
                        tr(c, 'Remove tag'),
                      ) ||
                      !ctx.mounted)
                    return;
                  if (await s.ask('removeTag', id: original) != false &&
                      ctx.mounted)
                    Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    ],
  );
}

typedef _BookCommand = ({
  String name,
  String label,
  IconData icon,
  VoidCallback run,
  String id,
});

/// Connected reading actions, with a separate fluted outline for listening.
/// Holding a button lends it some space from its neighbours. Keep the same
/// hit-test nodes through the transition so pointer cancellation stays safe.
class _BookActions extends StatefulWidget {
  const _BookActions(this.items, {required this.compact});
  final List<_BookCommand> items;
  final bool compact;
  @override
  State<_BookActions> createState() => _BookActionsState();
}

class _BookActionsState extends State<_BookActions> {
  late final states = List.generate(
    3,
    (_) => WidgetStatesController()..addListener(_pressChanged),
  );
  int pressed = -1;
  void _pressChanged() {
    final index = states.indexWhere(
      (s) => s.value.contains(WidgetState.pressed),
    );
    if (index != pressed) setState(() => pressed = index);
  }

  @override
  void dispose() {
    for (final s in states) {
      s.removeListener(_pressChanged);
      s.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final cs = colors(c);
    final items = widget.items;
    final triple = items.length == 3;
    // The last-opened card itself uses primaryContainer. Keep the Listen
    // shape visible on that surface as well as on plain detail pages.
    final listenFill = Color.alphaBlend(
      cs.primary.withValues(alpha: .14),
      cs.primaryContainer,
    );
    final compact = widget.compact;
    final duration = _motion(c, pressed < 0 ? 300 : 135);
    final font = Theme.of(c).textTheme.labelLarge!
        .copyWith(fontWeight: FontWeight.w700, fontSize: 13);
    return LayoutBuilder(
      builder: (c, box) {
        final small = box.maxWidth < 320;
        final stack =
            !compact &&
            (box.maxWidth < (triple ? 284 : 234) ||
                MediaQuery.textScalerOf(c).scale(13) > (small ? 14 : 16));
        final h = compact
            ? 62.0
            : triple
            ? (small ? 93.0 : 105.0)
            : 88.0;
        final gap = triple ? 4.0 : 2.0;
        final width = box.maxWidth - (items.length - 1) * gap;
        final grow = MediaQuery.disableAnimationsOf(c) || small || stack
            ? 0.0
            : 8.0;
        Widget action(int i) {
          final data = items[i], held = pressed == i;
          final primary = i == 1, last = i == items.length - 1;
          final inner = Radius.circular(_corner(c, held ? 13 : 7));
          final outer = Radius.circular(_corner(c, held ? 18 : 48));
          final shape = stack
              ? RoundedRectangleBorder(
                  borderRadius: _corners(_corner(c, 22), i, items.length),
                )
              : i == 2
              ? MaterialShapeBorder(
                  shape: held
                      ? MaterialShapes.cookie6Sided
                      : MaterialShapes.cookie12Sided,
                  squash: .9,
                )
              : RoundedRectangleBorder(
                  borderRadius: BorderRadiusDirectional.horizontal(
                    start: i == 0 ? outer : inner,
                    end: !triple && last
                        ? outer
                        : Radius.circular(
                            _corner(c, primary && !held ? 18 : 8),
                          ),
                  ),
                );
          final icon = Icon(
            data.icon,
            size: stack
                ? 24
                : compact
                ? 26
                : primary
                ? 36
                : 31,
          );
          final title = Text(
            stack && !triple ? data.name : data.label,
            style: font.copyWith(
              color: primary
                  ? cs.onPrimary
                  : i == 2
                  ? cs.onPrimaryContainer
                  : cs.onSurface,
            ),
            textAlign: TextAlign.center,
          );
          final button = FilledButton(
            key: ValueKey(data.id),
            statesController: states[i],
            style: FilledButton.styleFrom(
              shape: shape,
              animationDuration: duration,
              backgroundColor: primary
                  ? cs.primary
                  : i == 2
                  ? listenFill
                  : cs.surfaceContainerHighest,
              foregroundColor: primary
                  ? cs.onPrimary
                  : i == 2
                  ? cs.onPrimaryContainer
                  : cs.onSurface,
              minimumSize: const Size(48, 52),
              padding: EdgeInsets.symmetric(
                horizontal: stack ? 16 : 4,
                vertical: stack ? 12 : 4,
              ),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
            ),
            onPressed: data.run,
            child: Semantics(
              label: data.name,
              excludeSemantics: true,
              child: compact
                  ? icon
                  : stack
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 10,
                      children: [
                        icon,
                        Flexible(child: title),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [icon, title],
                    ),
            ),
          );
          return Tooltip(
            message: data.name,
            excludeFromSemantics: !compact,
            child: button,
          );
        }

        if (stack)
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 2,
            children: [for (var i = 0; i < items.length; i++) action(i)],
          );
        // Interpolate widths together, so the total never overshoots the row.
        return TweenAnimationBuilder<Alignment>(
          duration: duration,
          curve: pressed < 0 ? Curves.easeOutBack : Curves.easeOutCubic,
          tween: AlignmentTween(
            end: Alignment(
              pressed < 0
                  ? 0
                  : pressed == 0
                  ? grow
                  : -grow / (items.length - 1),
              !triple || pressed < 0
                  ? 0
                  : pressed == 2
                  ? grow
                  : -grow / 2,
            ),
          ),
          builder: (c, shift, _) => SizedBox(
            height: h,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                SizedBox(
                  width: width * (triple ? .305 : .4) + shift.x,
                  child: action(0),
                ),
                Expanded(child: action(1)),
                if (triple)
                  SizedBox(width: width * .31 + shift.y, child: action(2)),
              ],
            ),
          ),
        );
      },
    );
  }
}

// Resolve a pair from either side. Selecting a specific audiobook always
// opens that edition, even if the same book has multiple narrators.
Widget? _linkedActions(
  BuildContext c,
  Session s,
  Data b, {
  required String scope,
  required bool compact,
  bool preview = false,
  Data? active,
}) {
  final audio = b['kind'] == 'audio';
  final book = audio ? s.byId[b['link']] : b;
  if (book == null || book['kind'] == 'audio') return null;
  final choices = audio
      ? [b]
      : active != null && active['link'] == book['id']
      ? [active]
      : recordingsFor(s, book).toList();
  if (choices.isEmpty) return null;
  final library = scope == 'library';
  final expandPlayer = active != null && s.playerRecording == active['id'];
  Future<void> start(bool listen) async {
    if (preview) return;
    final selected = choices.length == 1
        ? choices.single
        : await sheet<Data>(
            c,
            'Choose an audiobook',
            (ctx) => [
              for (final recording in choices)
                bookTile(
                  ctx,
                  s,
                  recording,
                  () => Navigator.pop(ctx, recording),
                ),
            ],
          );
    if (!c.mounted || selected == null || selected['link'] != book['id'])
      return;
    Navigator.popUntil(c, (r) => r.isFirst);
    final target = !listen && !audio && choices.length == 1 && active == null
        ? book
        : selected;
    await s.send(
      listen ? (active == null ? 'resumeAudio' : 'player') : 'open',
      id: target.str('id'),
    );
  }

  return _BookActions([
    (
      id: 'pin-$scope-bookmarks',
      icon: Icons.bookmark_outline_rounded,
      name: tr(c, 'Bookmarks'),
      label: tr(c, 'Bookmarks'),
      run: () {
        if (!preview) _openTool(c, s, book, _Pin.bookmarks);
      },
    ),
    (
      id: active != null && !expandPlayer
          ? 'expand-recording'
          : library
          ? 'pin-library-read'
          : '$scope-open',
      icon: Icons.menu_book_rounded,
      name: tr(c, 'Open linked reader'),
      label: tr(c, 'Continue'),
      run: () => start(false),
    ),
    (
      id: expandPlayer
          ? 'expand-recording'
          : library
          ? 'pin-library-listen'
          : '$scope-listen',
      icon: Icons.headphones_rounded,
      name: tr(c, 'Listen'),
      label: tr(c, 'Listen'),
      run: () => start(true),
    ),
  ], compact: compact);
}

Widget _detailsShortcuts(
  BuildContext c,
  Session s,
  _Style style,
  Data b, {
  required VoidCallback open,
  bool preview = false,
}) {
  final group = _linkedActions(
    c,
    s,
    b,
    scope: 'details',
    compact: style.compact,
    preview: preview,
  );
  final mainTitle = _openLabel(b);
  final text = s.byId[b['link']] ?? b;
  final actions = <_Pin, VoidCallback>{
    _Pin.bookmarks: () => _openTool(c, s, b, _Pin.bookmarks),
    if (text['kind'] != 'audio')
      _Pin.notes: () => _openTool(c, s, text, _Pin.notes),
    if (!const ['audio', 'manga', 'pdf'].contains(text['kind'])) ...{
      _Pin.find: () => _openTool(c, s, text, _Pin.find),
      _Pin.highlights: () => _openTool(c, s, text, _Pin.highlights),
    },
  };
  final first = group != null
      ? _Pin.bookmarks
      : style.pins.where(actions.containsKey).firstOrNull ?? _Pin.bookmarks;
  final secondary = actions.remove(first)!;
  final short = switch (mainTitle) {
    'Continue reading' => 'Continue',
    'Start reading' => 'Read',
    'Open last page' => 'Last page',
    _ => mainTitle,
  };
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      group ??
          _BookActions([
            (
              id: 'pin-details-${first.name}',
              icon: first == _Pin.bookmarks
                  ? Icons.bookmark_outline_rounded
                  : first.icon,
              name: tr(c, first.label),
              label: tr(c, first == _Pin.notes ? 'Draw' : first.label),
              run: secondary,
            ),
            (
              id: 'details-open',
              icon: _formatIcon(b),
              name: tr(c, mainTitle),
              label: tr(c, short),
              run: open,
            ),
          ], compact: style.compact),
      if (style.pins.any(actions.containsKey)) ...[
        const SizedBox(height: 6),
        _pinBar(c, style, actions),
      ],
    ],
  );
}

void details(BuildContext context, Session s, Data original) {
  if (original['kind'] == 'audio') {
    _audioDetails(context, s, original);
    return;
  }
  final id = original.str('id');
  final full3D = s.prefs['shelfMode'] == 'Full 3D';
  final title = _isImage(original) ? 'Image details' : 'Book details';
  List<Widget> contents(BuildContext c) {
    final b = s.byId[id] ?? original;
    final recordings = recordingsFor(s, b).toList();
    final paired = recordings.isNotEmpty;

    void open() {
      Navigator.popUntil(c, (r) => r.isFirst);
      s.send('open', id: id);
    }

    final mainTitle = _openLabel(b);
    Widget remove(BuildContext ctx) => TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: colors(ctx).error),
      icon: const Icon(Icons.delete_outline),
      label: Text(tr(ctx, 'Remove from library')),
      onPressed: () {
        if (!full3D) Navigator.pop(ctx);
        Navigator.pop(c);
        s.send('remove', id: id);
      },
    );
    return [
      if (full3D) BookInspection(s, b, key: ValueKey(id)),
      _feature(
        c,
        s,
        Row(
          children: [
            if (!full3D) ...[
              if (_isImage(b))
                SizedBox(
                  width: 92,
                  height: 138,
                  child: _LibraryArt(s, b, fit: BoxFit.contain),
                )
              else
                SizedBox(
                  width: 102,
                  height: 151,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: SizedBox(
                      width: 180,
                      child: BookInspection(s, b, key: ValueKey(id)),
                    ),
                  ),
                ),
              const SizedBox(width: 16),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(b.str('title'), style: displayType(c, 32)),
                  const SizedBox(height: 6),
                  if (b.str('author').isNotEmpty) Text(b.str('author')),
                  const SizedBox(height: 8),
                  Text(
                    [
                      _formatOf(b),
                      _positionOf(b, c),
                    ].where((s) => s.isNotEmpty).join(' · '),
                  ),
                  if (!full3D)
                    if (_readFraction(b) case final double value
                        when value > 0) ...[
                      const SizedBox(height: 12),
                      _ReadingProgress(value),
                    ],
                ],
              ),
            ),
          ],
        ),
        illustrated: !full3D && !_isImage(b),
      ),
      const SizedBox(height: 12),
      if (!full3D || paired) ...[
        _detailsShortcuts(c, s, _Style(_Area.details, s), b, open: open),
        const SizedBox(height: 10),
      ],
      if (full3D && !paired) ...[
        FilledButton.icon(
          icon: Icon(_formatIcon(b)),
          label: Text(tr(c, mainTitle)),
          onPressed: open,
        ),
        const SizedBox(height: 10),
      ],
      _audioRows(c, [
        _audioAction(
          c,
          Icons.star_border_rounded,
          tr(c, b.flag('favorite') ? 'Saved' : 'Favorite'),
          () => s.send('favorite', id: id, value: !b.flag('favorite')),
          end: Icon(
            b.flag('favorite') ? Icons.check_rounded : Icons.add_rounded,
          ),
        ),
        _audioAction(
          c,
          Icons.edit_outlined,
          tr(c, 'Edit'),
          () => editBook(c, s, b),
        ),
        _audioAction(
          c,
          Icons.image_outlined,
          tr(c, 'Cover'),
          () => _handoff(c, s, 'changeCover', book: b),
        ),
        if (canNarrate(b))
          _audioAction(
            c,
            Icons.headphones_rounded,
            tr(
              c,
              recordings.isEmpty ? 'Link an audiobook' : 'Linked audiobook',
            ),
            () => linkRecording(c, s, b),
            info: recordings.isEmpty
                ? tr(c, 'Read along while listening')
                : recordings.map((a) => a.str('title')).join(' · '),
          ),
      ]),
      const SizedBox(height: 22),
      _audioRows(c, [
        for (final entry in metadata.entries)
          if (!['title', 'author'].contains(entry.key) &&
              b.str(entry.key).isNotEmpty)
            ListTile(
              leading: _badge(c, switch (entry.key) {
                'year' => Icons.calendar_month_outlined,
                'publisher' => Icons.business_outlined,
                'editor' => Icons.person_outline,
                'series' => Icons.collections_bookmark_outlined,
                'isbn' => Icons.qr_code_rounded,
                'catalogPageCount' => Icons.auto_stories_outlined,
                _ => Icons.menu_book_outlined,
              }),
              title: Text(tr(c, entry.value)),
              subtitle: Text(b.str(entry.key)),
            ),
        if (b.items('tags').isNotEmpty)
          ListTile(
            leading: _badge(c, Icons.sell_outlined),
            title: Text(b.items('tags').join(', ')),
          ),
        if (b.str('filename').isNotEmpty)
          ListTile(
            leading: _badge(c, Icons.description_outlined),
            title: Text(b.str('filename')),
            subtitle: Text(
              tr(c, _linkedSource(b) ? 'Original file' : 'Private copy'),
            ),
          ),
      ]),
      if (full3D)
        remove(c)
      else
        TextButton.icon(
          icon: const Icon(Icons.more_horiz),
          label: Text(tr(c, 'More actions')),
          onPressed: () => sheet(
            c,
            'More actions',
            (ctx) => [
              Text(b.str('title'), style: Theme.of(ctx).textTheme.titleMedium),
              remove(ctx),
            ],
          ),
        ),
    ];
  }

  if (full3D) {
    sheet<void>(context, title, contents, listen: s);
  } else {
    _task<void>(context, title, contents, listen: s, area: _Area.details);
  }
}

const metadata = {
  'title': 'Title',
  'author': 'Author',
  'year': 'Year',
  'publisher': 'Publisher',
  'editor': 'Editor',
  'edition': 'Edition',
  'series': 'Series',
  'isbn': 'ISBN',
  'catalogPageCount': 'Printed pages',
};
void editBook(BuildContext context, Session s, Data b) {
  final values = <String, dynamic>{
    for (final k in metadata.keys) k: b.str(k),
    'tags': b.items('tags').join(', '),
    'favorite': b.flag('favorite'),
  };
  final form = GlobalKey<FormState>();
  _task<void>(
    context,
    'Edit book details',
    (c) => [
      Form(
        key: form,
        child: LayoutBuilder(
          builder: (c, box) {
            final paired =
                box.maxWidth >= 320 * MediaQuery.textScalerOf(c).scale(1);
            // Keep the same elements and draft values when the keyboard or
            // window changes size. Wrap can reflow fields without reparenting.
            Widget input(String name, {bool half = false}) => SizedBox(
              width: half && paired
                  ? (box.maxWidth - 34) / 2
                  : box.maxWidth - 24,
              child: TextFormField(
                key: ValueKey('metadata-$name'),
                initialValue: values[name],
                textInputAction: name == 'catalogPageCount'
                    ? TextInputAction.done
                    : TextInputAction.next,
                decoration: InputDecoration(
                  labelText: name == 'title'
                      ? _it(c, 'Titolo obbligatorio', 'Required title')
                      : tr(c, metadata[name] ?? 'Tags'),
                  floatingLabelBehavior: FloatingLabelBehavior.auto,
                  fillColor: colors(c).surface,
                  helperText: switch (name) {
                    'tags' => tr(c, 'Separate tags with commas.'),
                    _ => null,
                  },
                  helperMaxLines: 3,
                  errorMaxLines: 2,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_corner(context, 14)),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_corner(context, 14)),
                    borderSide: BorderSide.none,
                  ),
                ),
                keyboardType: name == 'catalogPageCount'
                    ? TextInputType.number
                    : TextInputType.text,
                validator: (v) => name == 'title' && v!.trim().isEmpty
                    ? tr(c, 'Enter a title')
                    : name == 'catalogPageCount' &&
                          v!.isNotEmpty &&
                          (int.tryParse(v) ?? 0) <= 0
                    ? tr(c, 'Enter a positive number')
                    : null,
                onSaved: (v) => values[name] = v!.trim(),
              ),
            );
            return Column(
              children: [
                _Island(_it(c, 'Titolo e autore', 'Title and author'), [
                  Wrap(
                    spacing: 10,
                    runSpacing: 18,
                    children: [
                      input('title'),
                      input('author'),
                      input('series'),
                      input('tags'),
                    ],
                  ),
                ], role: 1),
                _Island(tr(c, 'Publication'), [
                  Wrap(
                    spacing: 10,
                    runSpacing: 18,
                    children: [
                      input('year', half: true),
                      input('edition', half: true),
                      input('publisher', half: true),
                      input('editor', half: true),
                      input('isbn', half: true),
                      input('catalogPageCount', half: true),
                    ],
                  ),
                ], role: 2),
              ],
            );
          },
        ),
      ),
    ],
    footer: (c) => OverflowBar(
      alignment: MainAxisAlignment.end,
      children: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(MaterialLocalizations.of(c).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: () async {
            if (!form.currentState!.validate()) return;
            form.currentState!.save();
            final ok = await s.ask('save', id: b.str('id'), value: values);
            if (ok != false && c.mounted) Navigator.pop(c);
          },
          child: Text(tr(c, 'Save changes')),
        ),
      ],
    ),
  );
}

bool canNarrate(Data book) =>
    const ['pdf', 'epub', 'text'].contains(book['kind']);

Iterable<Data> recordingsFor(Session s, Data book) => s.books.where(
  (item) => item['kind'] == 'audio' && item['link'] == book['id'],
);

Future<void> linkRecording(BuildContext c, Session s, Data book) async {
  final linked = recordingsFor(s, book).toList();
  if (linked.isNotEmpty) {
    final pick = await sheet<String>(
      c,
      'Linked audiobook',
      (ctx) => [
        for (final recording in linked) ...[
          bookTile(
            ctx,
            s,
            recording,
            () => Navigator.pop(ctx, recording.str('id')),
          ),
          if (!s.reading)
            tile(Icons.headphones, tr(ctx, 'Open player'), () {
              Navigator.popUntil(ctx, (r) => r.isFirst);
              s.send('player', id: recording.str('id'));
            }),
          TextButton.icon(
            onPressed: () async {
              if (await confirm(
                    ctx,
                    'Unlink audiobook?',
                    '“${recording.str('title')}” and “${book.str('title')}” will stay in your library.',
                    'Unlink',
                  ) &&
                  ctx.mounted) {
                Navigator.pop(ctx);
                s.send('link', id: recording.str('id'));
              }
            },
            icon: const Icon(Icons.link_off),
            label: Text(tr(ctx, 'Unlink audiobook')),
          ),
        ],
        tile(
          Icons.add_link,
          'Link another audiobook',
          () => Navigator.pop(ctx, ''),
          info: 'Keep the current recording linked.',
        ),
      ],
    );
    if (!c.mounted || pick == null) return;
    if (pick.isNotEmpty) {
      final item = s.byId[pick];
      if (item != null) details(c, s, item);
      return;
    }
  }
  final candidates = s.books
      .where((a) => a['kind'] == 'audio' && a['link'] != book['id'])
      .toList();
  if (candidates.isEmpty) {
    await sheet<void>(
      c,
      'Link an audiobook',
      (ctx) => [
        tile(Icons.add, 'Import an audiobook', () {
          Navigator.pop(ctx);
          _handoff(c, s, 'files');
        }),
      ],
    );
    return;
  }
  final index = await chooseFrom(
    c,
    'Link an audiobook',
    [for (final a in candidates) a.str('title') + ' ' + a.str('author')],
    source: book.str('title'),
    row: (ctx, i, tap) => bookTile(
      ctx,
      s,
      candidates[i],
      tap,
      trailing: Icon(
        candidates[i]['link'] != null
            ? Icons.link
            : Icons.radio_button_unchecked,
      ),
    ),
  );
  if (!c.mounted || index == null) return;
  final audio = candidates[int.parse(index)];
  final previous = s.byId[audio['link']];
  if (!await _reviewLink(c, audio, book, previous)) return;
  await s.send('link', id: audio.str('id'), value: book['id']);
}

Future<void> linkBook(BuildContext c, Session s, Data audio) async {
  final candidates = s.books.where(canNarrate).toList();
  final previous = s.byId[audio['link']];
  if (previous != null) {
    final action = await sheet<String>(
      c,
      'Linked ebook',
      (context) => [
        bookTile(context, s, previous, () => Navigator.pop(context, 'details')),
        tile(
          Icons.swap_horiz,
          'Choose another ebook',
          () => Navigator.pop(context, 'replace'),
        ),
        tile(
          Icons.link_off,
          'Unlink ebook',
          () => Navigator.pop(context, 'remove'),
        ),
      ],
    );
    if (action == null || !c.mounted) return;
    if (action == 'details') {
      details(c, s, previous);
      return;
    }
    if (action == 'remove') {
      if (await confirm(
        c,
        'Unlink ebook?',
        '“${previous.str('title')}” and “${audio.str('title')}” will stay in your library.',
        'Unlink',
      ))
        s.send('link', id: audio.str('id'));
      return;
    }
  }
  final index = await chooseFrom(
    c,
    'Link an ebook',
    [for (final b in candidates) b.str('title') + ' ' + b.str('author')],
    source: audio.str('title'),
    row: (c, i, tap) => bookTile(
      c,
      s,
      candidates[i],
      tap,
      trailing: Icon(
        candidates[i]['id'] == previous?['id']
            ? Icons.check_circle
            : Icons.radio_button_unchecked,
      ),
    ),
  );
  if (index == null || !c.mounted) return;
  final book = candidates[int.parse(index)];
  if (book['id'] == previous?['id']) return;
  if (await _reviewLink(c, audio, book, previous))
    await s.send('link', id: audio.str('id'), value: book['id']);
}

Future<bool> _reviewLink(
  BuildContext c,
  Data audio,
  Data book,
  Data? previous,
) => confirm(
  c,
  previous == null ? 'Confirm pairing' : 'Change linked ebook?',
  'Audiobook · ${audio.str('title')}\nEbook · ${book.str('title')}\n\n' +
      (previous == null
          ? 'Check that the volume and edition match.'
          : 'This replaces the link to “${previous.str('title')}”.'),
  previous == null ? 'Confirm link' : 'Change link',
);
