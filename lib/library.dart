part of 'main.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen(this.s, {super.key});
  final Session s;
  @override
  State<LibraryScreen> createState() => _LibraryState();
}

class _LibraryState extends State<LibraryScreen> {
  Session get s => widget.s;
  final search = TextEditingController();
  final libraryScroll = ScrollController();
  String query = '', field = '', filter = '';
  final kinds = <String>{};
  String? get kind => kinds.length == 1 ? kinds.single : null;
  String? folder;
  bool searching = false;
  int tab = 0;
  bool _showMenu = true, _menuTop = true;
  static const defaultFilters = [
    'Books',
    'Audio',
    'Manga',
    'Favorites',
    'Recent',
    'Images',
  ];
  List<String> get filters => <String>{
    ...s.prefs
        .items('libraryFilterOrder')
        .whereType<String>()
        .where(defaultFilters.contains),
    ...defaultFilters,
  }.toList();

  void _moveFilter(String from, String to) {
    final ordered = filters;
    final target = ordered.indexOf(to);
    if (from == to || target < 0 || !ordered.remove(from)) return;
    ordered.insert(target, from);
    s.setPref('libraryFilterOrder', ordered);
  }

  void selectKind(String value) => setState(() {
    if (!kinds.add(value)) kinds.remove(value);
  });
  void clearScope() {
    setState(() {
      tab = 0;
      kinds.clear();
      folder = null;
      field = '';
      filter = '';
      query = '';
      search.clear();
      searching = false;
    });
  }

  void _navigate(BuildContext c, _LibraryAction action) {
    switch (action) {
      case _LibraryAction.library:
        clearScope();
        if (libraryScroll.hasClients) {
          if (MediaQuery.disableAnimationsOf(c)) {
            libraryScroll.jumpTo(0);
          } else {
            libraryScroll.animateTo(
              0,
              duration: _motion(c, 280),
              curve: Curves.easeOutCubic,
            );
          }
        }
      case _LibraryAction.search:
        setState(() {
          tab = 0;
          searching = true;
          query = '';
          search.clear();
        });
      case _LibraryAction.add:
        importSheet(c, s);
      case _LibraryAction.settings:
        // The settings scroll position is retained by PageStorage.
        setState(() => tab = 2);
      case _LibraryAction.activity:
        setState(() => tab = 1);
    }
  }

  Widget _libraryPill(BuildContext c) => Semantics(
    label: 'Alessandria',
    header: true,
    excludeSemantics: true,
    child: Material(
      key: const ValueKey('library-brand'),
      color: colors(c).primaryContainer,
      shape: const StadiumBorder(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 3),
        child: SizedBox.square(dimension: 34, child: _appArt()),
      ),
    ),
  );

  Widget _libraryFilters(BuildContext context, bool narrow) {
    final visible = filters
        .where((k) => k == 'Books' || k == 'Audio' || kinds.contains(k))
        .toList();
    return Wrap(
      spacing: narrow ? 4 : 6,
      runSpacing: 2,
      children: [
        for (final k in visible)
          _filterChip(context, k, visible, () => selectKind(k), narrow: narrow),
        ActionChip(
          visualDensity: VisualDensity.standard,
          padding: narrow
              ? const EdgeInsets.symmetric(horizontal: 4, vertical: 6)
              : null,
          labelPadding: const EdgeInsets.symmetric(horizontal: 3),
          avatar: const Icon(Icons.tune, size: 18),
          label: Text(tr(context, 'More')),
          onPressed: () => moreFilters(context),
        ),
      ],
    );
  }

  Widget _filterChip(
    BuildContext context,
    String k,
    List<String> order,
    VoidCallback onTap, {
    bool narrow = false,
  }) {
    final index = order.indexOf(k);
    final chip = FilterChip(
      showCheckmark: false,
      avatar: Icon(
        kinds.contains(k)
            ? Icons.check_rounded
            : k == 'Books'
            ? Icons.menu_book_rounded
            : k == 'Audio'
            ? Icons.headphones_rounded
            : Icons.filter_alt_outlined,
        size: 18,
      ),
      visualDensity: VisualDensity.standard,
      shape: kinds.contains(k)
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_corner(context, 13)),
            )
          : RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_corner(context, 20)),
            ),
      padding: narrow
          ? const EdgeInsets.symmetric(horizontal: 6, vertical: 6)
          : null,
      labelPadding: EdgeInsets.symmetric(horizontal: narrow ? 3 : 6),
      label: Text(tr(context, k)),
      selected: kinds.contains(k),
      onSelected: (_) => onTap(),
    );
    return Semantics(
      key: ValueKey('filter-$k'),
      customSemanticsActions: {
        if (index > 0)
          CustomSemanticsAction(
            label: _it(context, 'Sposta prima', 'Move earlier'),
          ): () =>
              _moveFilter(k, order[index - 1]),
        if (index + 1 < order.length)
          CustomSemanticsAction(
            label: _it(context, 'Sposta dopo', 'Move later'),
          ): () =>
              _moveFilter(k, order[index + 1]),
      },
      child: DragTarget<String>(
        onWillAcceptWithDetails: (d) => d.data != k && order.contains(d.data),
        onAcceptWithDetails: (d) => _moveFilter(d.data, k),
        builder: (c, incoming, _) => AnimatedScale(
          scale: incoming.isEmpty ? 1 : .92,
          duration: _motion(c, 140),
          child: LongPressDraggable<String>(
            data: k,
            maxSimultaneousDrags: 1,
            feedback: Material(
              type: MaterialType.transparency,
              child: Transform.translate(
                offset: const Offset(0, 30),
                child: Chip(
                  elevation: 5,
                  backgroundColor: colors(c).primaryContainer,
                  avatar: const Icon(Icons.drag_indicator_rounded, size: 18),
                  label: Text(tr(c, k)),
                ),
              ),
            ),
            childWhenDragging: Opacity(opacity: .32, child: chip),
            child: chip,
          ),
        ),
      ),
    );
  }

  Widget _layoutGrid(BuildContext c, List<String> choices, String mode) {
    final key = kind == 'Audio' ? 'audioShelfMode' : 'shelfMode';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 384),
        child: Column(
          spacing: 16,
          children: [
            for (int i = 0; i < choices.length; i += 2)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final layout in choices.skip(i).take(2))
                    _previewChoice(
                      c,
                      tr(c, layout),
                      _previewLibrary(c, layout),
                      layout == mode,
                      () {
                        Navigator.pop(c);
                        s.setPref(key, layout);
                      },
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  void moreFilters(BuildContext context) => sheet(
    context,
    'Show in library',
    (c) => [
      StatefulBuilder(
        builder: (c, redraw) => ListenableBuilder(
          listenable: s,
          builder: (c, _) => Wrap(
            spacing: 8,
            children: [
              for (final k in filters)
                _filterChip(c, k, filters, () => redraw(() => selectKind(k))),
              if (kinds.isNotEmpty || folder != null || field.isNotEmpty)
                TextButton.icon(
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: Text(tr(c, 'Clear filters')),
                  onPressed: () => redraw(
                    () => setState(() {
                      kinds.clear();
                      folder = null;
                      field = '';
                      filter = '';
                    }),
                  ),
                ),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          _it(
            c,
            'Tieni premuto un filtro e trascinalo per riordinare gli scaffali.',
            'Touch and hold a filter, then drag it to reorder the shelves.',
          ),
          style: Theme.of(c).textTheme.bodySmall,
        ),
      ),
      if (s.books.any((b) => b['kind'] == 'audio'))
        ListenableBuilder(
          listenable: s,
          builder: (ctx, _) => _islandToggle(
            ctx,
            s,
            'audioFirst',
            Icons.headphones_rounded,
            _it(ctx, 'Apri su Audio', 'Start in Audio'),
            hint: _it(
              ctx,
              'Mostra gli audiolibri all’avvio.',
              'Show audiobooks at launch.',
            ),
            role: 2,
          ),
        ),
      tile(Icons.folder_outlined, tr(c, 'Browse by folder or tag'), () {
        Navigator.pop(c);
        browse();
      }),
    ],
  );
  Widget noMatches(BuildContext c) {
    final scoped = folder != null || field.isNotEmpty;
    final (title, hint) = query.isNotEmpty
        ? (
            '${tr(c, 'No results for')} “${search.text.trim()}”',
            'Try a shorter title or a different author.',
          )
        : folder == '' && kinds.isEmpty
        ? (
            'No direct imports',
            'Files added individually will appear here. Your connected folders are still available.',
          )
        : scoped
        ? ('No matching titles', 'Try another folder or remove a filter.')
        : switch (kind) {
            'Manga' => (
              'No manga yet',
              'Add a CBZ or CBR file or check your comic formats in Settings.',
            ),
            'Favorites' => (
              'No favorites yet',
              'Select the star in a title’s details to find it here.',
            ),
            'Recent' => (
              'No recent titles',
              'Books you open will appear here.',
            ),
            'Images' => (
              'No images yet',
              'Import a picture or connect an image folder.',
            ),
            'Audio' => (
              'No audiobooks yet',
              'Add a recording or connect an audiobook folder.',
            ),
            _ => ('No matching books', 'Try a different filter or add a book.'),
          };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: _emptyPanel(
        c,
        s,
        icon: query.isNotEmpty
            ? Icons.search_off_rounded
            : switch (kind) {
                'Audio' => Icons.headphones_rounded,
                'Favorites' => Icons.star_border_rounded,
                'Images' => Icons.image_outlined,
                'Recent' => Icons.history_rounded,
                _ => Icons.auto_stories_outlined,
              },
        title: tr(c, title),
        hint: tr(c, hint),
        actions: [
          if (query.isNotEmpty)
            FilledButton(
              onPressed: () {
                search.clear();
                setState(() => query = '');
              },
              child: Text(tr(c, 'Clear search')),
            )
          else ...[
            if (!['Favorites', 'Recent'].contains(kind))
              FilledButton.icon(
                onPressed: () => _handoff(c, s, 'files'),
                icon: const Icon(Icons.add),
                label: Text(tr(c, 'Choose files')),
              ),
            if (kind == 'Audio')
              OutlinedButton.icon(
                onPressed: () => _handoff(c, s, 'folder'),
                icon: const Icon(Icons.folder_open),
                label: Text(tr(c, 'Connect folder')),
              ),
            if (kind == 'Manga')
              TextButton(
                onPressed: () => _data(c, s),
                child: Text(tr(c, 'Import settings')),
              ),
            TextButton(onPressed: clearScope, child: Text(tr(c, 'Show all'))),
          ],
        ],
      ),
    );
  }

  List<String> optionsFor(String key) => (<String>{
    for (final b in s.books)
      if (key == 'tags')
        ...b.items('tags').cast<String>()
      else if (b.str(key).isNotEmpty)
        b.str(key),
    if (key == 'tags')
      for (final t in s.library.rows('tags')) t.str('name'),
  }.toList()..sort());
  Future<void> browseField(BuildContext c, String key, String title) async {
    final options = optionsFor(key);
    if (options.isEmpty) {
      await _task<void>(
        c,
        title,
        (ctx) => [
          const SizedBox(height: 48),
          Card.filled(
            color: colors(ctx).surfaceContainer,
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: colors(ctx).secondaryContainer,
                    child: Icon(
                      switch (key) {
                        'author' => Icons.person_outline,
                        'tags' => Icons.sell_outlined,
                        'publisher' => Icons.business,
                        'year' => Icons.calendar_month_outlined,
                        _ => Icons.collections_bookmark_outlined,
                      },
                      size: 32,
                      color: colors(ctx).onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    tr(ctx, 'No ${title.toLowerCase()} yet'),
                    style: Theme.of(ctx).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(ctx, switch (key) {
                      'tags' =>
                        'Create a tag and assign it to titles in Edit details.',
                      'author' => 'Add an author in book details to group titles by writer.',
                      'series' => 'Add a series in book details to group related volumes.',
                      'year' => 'Add the publication year in book details. The import date is separate.',
                      _ =>
                        'Add the publisher in book details to start this list.',
                    }),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  if (key == 'tags')
                    FilledButton.icon(
                      onPressed: () => editTag(ctx, s, ''),
                      icon: const Icon(Icons.add),
                      label: Text(tr(ctx, 'Create tag')),
                    )
                  else if (s.books.isNotEmpty)
                    FilledButton.icon(
                      onPressed: () async {
                        final books = s.books.toList();
                        final index = await chooseFrom(ctx, 'Choose a title', [
                          for (final b in books) b.str('title'),
                        ], row: (cc, i, tap) => bookTile(cc, s, books[i], tap));
                        if (index != null && ctx.mounted)
                          editBook(ctx, s, books[int.parse(index)]);
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: Text(tr(ctx, 'Edit book details')),
                    ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(tr(ctx, 'Back to Browse')),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
      return;
    }
    final selected = await chooseFrom(c, title, options);
    if (selected != null && mounted && c.mounted) {
      setState(() {
        field = key;
        filter = selected;
        kinds.clear();
      });
      Navigator.pop(c);
    }
  }

  @override
  void initState() {
    super.initState();
    final old = s.shelfPosition;
    kinds.addAll(
      filters.where((k) => old.items('kinds').contains(k) || old['kind'] == k),
    );
    if (old.isEmpty && s.prefs.flag('audioFirst')) kinds.add('Audio');
    filter = old.str('filter');
    field = old.str('field');
    folder = old['folder'];
    query = old.str('query');
    search.text = old.str('search');
    searching = query.isNotEmpty;
  }

  @override
  void dispose() {
    s.shelfPosition = {
      'kinds': kinds.toList(),
      'field': field,
      'filter': filter,
      'folder': folder,
      'query': query,
      'search': search.text,
    };
    libraryScroll.dispose();
    search.dispose();
    super.dispose();
  }

  String? _formatFilter(Data b) => switch (b['kind']) {
    'epub' || 'text' || 'pdf' => 'Books',
    'audio' => 'Audio',
    'manga' when b['label'] != 'Image' => 'Manga',
    _ => b['label'] == 'Image' ? 'Images' : null,
  };

  // Keep the catalogue's sort inside each format. Until the user moves a
  // chip, keep their original mixed shelf, including the global sort order.
  List<List<Data>> _orderedShelves(List<Data> books) {
    if (searching ||
        kinds.contains('Recent') ||
        s.prefs.items('libraryFilterOrder').isEmpty)
      return [books];
    final groups = <String?, List<Data>>{};
    for (final book in books) {
      (groups[_formatFilter(book)] ??= []).add(book);
    }
    return [
      for (final name in [...filters, null])
        if (groups[name] case final group?) group,
    ];
  }

  List<Data> get results {
    // Formats are alternatives. Favorites and Recent narrow that union.
    final formats = kinds.difference(const {'Favorites', 'Recent'});
    final paths = {if (folder != null) folder!};
    for (final f in s.library.rows('folders')) {
      if (paths.contains(f['parentId'])) paths.add(f.str('id'));
    }
    return s.books.where((b) {
      if (folder != null && !paths.contains(b['folder'])) return false;
      if (field == 'tags' && !b.items('tags').contains(filter)) return false;
      if (field.isNotEmpty && field != 'tags' && b.str(field) != filter)
        return false;
      if (query.isNotEmpty &&
          ![
            b['title'],
            b['author'],
            b['filename'],
            b['series'],
            b['publisher'],
            ...b.items('tags'),
          ].any((v) => v != null && v.toString().toLowerCase().contains(query)))
        return false;
      if (kinds.contains('Favorites') && !b.flag('favorite')) return false;
      if (kinds.contains('Recent') &&
          (b.integer('opened') <= 0 || b.flag('readingHidden')))
        return false;
      return formats.isEmpty || formats.contains(_formatFilter(b));
    }).toList();
  }

  void selectFolder(BuildContext c, Data f) {
    setState(() {
      folder = f.str('id');
      kinds.clear();
      field = '';
      filter = '';
    });
    Navigator.popUntil(c, (r) => r.isFirst);
  }

  void browse() {
    final pins = _Style(_Area.browse, s).pins;
    void foldersPage(BuildContext c) => _task<void>(
      c,
      'Folders',
      (ctx) => [
        group(ctx, [
          for (final f in s.library.rows('folders'))
            tile(
              Icons.folder_outlined,
              _folderLabel(ctx, f),
              () => selectFolder(ctx, f),
              info: f.str('path') == _folderName(f) ? null : f.str('path'),
            ),
          tile(
            Icons.settings_outlined,
            tr(ctx, 'Manage folders and tags'),
            () => organize(ctx, s),
          ),
        ]),
      ],
      listen: s,
    );
    _task<void>(
      context,
      'Browse library',
      (c) {
        final folders = s.library.rows('folders');
        final counts = <String, int>{};
        for (final b in s.books) {
          final id = b.str('folder');
          counts[id] = (counts[id] ?? 0) + 1;
        }
        for (final f in folders.reversed) {
          if (f['parentId'] != null)
            counts[f.str('parentId')] =
                (counts[f.str('parentId')] ?? 0) + (counts[f.str('id')] ?? 0);
        }
        Widget source(Data f) => tile(
          Icons.folder_outlined,
          _folderLabel(c, f),
          () => selectFolder(c, f),
          info: _folderInfo(c, f, counts[f.str('id')] ?? 0),
          end: Icon(folder == f['id'] ? Icons.check : Icons.chevron_right),
        );
        return [
          eyebrow('Browse by'),
          _destinations(c, s, [
            for (final (key, label, icon) in const [
              ('author', 'Authors', Icons.person_outline),
              ('series', 'Series', Icons.collections_bookmark_outlined),
              ('publisher', 'Publishers', Icons.business),
              ('year', 'Publication years', Icons.calendar_today_outlined),
              ('tags', 'Tags', Icons.sell_outlined),
            ])
              if (!pins.any((p) => p.label == label))
                (
                  icon,
                  label,
                  () => browseField(c, key, label),
                  optionsFor(key).length.toString(),
                ),
          ]),
          eyebrow('Folders'),
          group(c, [
            for (final f in folders.where((f) => f['parentId'] == null))
              source(f),
            if (folders.isNotEmpty && !pins.contains(_Pin.folders))
              tile(
                Icons.folder_copy_outlined,
                tr(c, 'All folders'),
                () => _task<void>(
                  c,
                  'Folders',
                  (ctx) => [
                    group(ctx, [for (final f in folders) source(f)]),
                  ],
                ),
              ),
            tile(
              Icons.settings_outlined,
              tr(c, 'Manage folders and tags'),
              () => organize(c, s),
            ),
          ]),
        ];
      },
      listen: s,
      area: _Area.browse,
      footer: (c) => _pinBar(c, _Style(_Area.browse, s), {
        _Pin.authors: () => browseField(c, 'author', 'Authors'),
        _Pin.series: () => browseField(c, 'series', 'Series'),
        _Pin.tags: () => browseField(c, 'tags', 'Tags'),
        _Pin.folders: () => foldersPage(c),
      }),
    );
  }

  void sort(BuildContext context) => sheet(
    context,
    'Sort library',
    (c) => [
      RadioGroup<String>(
        groupValue: s.prefs.str('sort', 'recent'),
        onChanged: (value) {
          if (value != null) s.setPref('sort', value);
          Navigator.pop(c);
        },
        child: group(c, [
          for (final row in s.library.items('sorts'))
            RadioListTile<String>(
              value: row[0],
              controlAffinity: ListTileControlAffinity.trailing,
              title: Text(tr(c, row[1])),
              subtitle: ['pages', 'pages-asc'].contains(row[0])
                  ? Text(tr(c, 'Items without a page count appear last.'))
                  : null,
            ),
        ]),
      ),
    ],
  );
  String get _layout => kind == 'Audio'
      ? s.prefs.str('audioShelfMode', 'List')
      : s.prefs.str('shelfMode', switch (kind) {
          'Images' => 'Covers',
          'Recent' => 'List',
          _ => 'Shelves',
        });

  @override
  Widget build(BuildContext context) => _Surface(
    s,
    tab == 2
        ? _Area.settings
        : tab == 0 && _layout == 'Full 3D'
        ? null
        : _Area.library,
    _body,
  );
  Widget _body(BuildContext context) {
    final recent = tab == 0 ? s.recent : <Data>[];
    final shelves = tab == 0 ? _orderedShelves(results) : <List<Data>>[];
    final filtered = shelves.length == 1
        ? shelves.single
        : shelves.expand((g) => g).toList();
    final recentsOnly =
        searching &&
        query.isEmpty &&
        recent.isNotEmpty &&
        kinds.isEmpty &&
        folder == null &&
        field.isEmpty;
    final visible = recentsOnly ? recent : filtered;
    if (kinds.contains('Recent'))
      filtered.sort(
        (a, b) => b.integer('opened').compareTo(a.integer('opened')),
      );
    final mode = _layout;
    final empty = s.books.isEmpty;
    final hero =
        !searching &&
        !empty &&
        recent.isNotEmpty &&
        (kinds.isEmpty ||
            kind == 'Audio' && recent.any((r) => r['kind'] == 'audio')) &&
        folder == null &&
        field == '' &&
        mode != 'Full 3D';
    final audioList = kind == 'Audio' && mode == 'List' && !searching;
    final pinned = hero && audioList
        ? (s.byId[s.audio.value['id']] ??
              recent.firstWhere((b) => b['kind'] == 'audio'))
        : null;
    final remaining = audioList
        ? visible.where((b) => b['id'] != pinned?['id']).toList()
        : <Data>[];
    final cs = colors(context);
    const layouts = {
      'Shelves': Icons.view_week_outlined,
      'Full 3D': Icons.view_in_ar_outlined,
      'Covers': Icons.grid_view_rounded,
      'List': Icons.view_list_outlined,
    };
    final activeSearch = tab == 0 && searching;
    final narrow =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(1) > 1.15;
    return PopScope(
      canPop: tab == 0 && !searching,
      onPopInvokedWithResult: (popped, _) {
        if (!popped)
          setState(() {
            if (tab != 0) {
              tab = 0;
            } else {
              searching = false;
              search.clear();
              query = '';
            }
          });
      },
      child: Scaffold(
        appBar: tab == 2
            ? null
            : tab != 0
            ? AppBar(
                leading: BackButton(onPressed: () => setState(() => tab = 0)),
                title: Text(
                  tr(context, 'Activity'),
                  style: displayType(context, 34),
                ),
                flexibleSpace: !_plain(context)
                    ? CustomPaint(painter: _Landscape(cs.primary))
                    : null,
              )
            : AppBar(
                titleSpacing: 16,
                toolbarHeight: searching ? 76 : null,
                title: searching
                    ? SearchBar(
                        shape: const WidgetStatePropertyAll(StadiumBorder()),
                        backgroundColor: WidgetStatePropertyAll(
                          colors(context).primaryContainer,
                        ),
                        side: WidgetStatePropertyAll(BorderSide.none),
                        elevation: const WidgetStatePropertyAll(0),
                        controller: search,
                        autoFocus: true,
                        leading: action(
                          tr(context, 'Close search'),
                          Icons.arrow_back,
                          () => setState(() {
                            search.clear();
                            query = '';
                            searching = false;
                          }),
                        ),
                        trailing: [
                          if (query.isNotEmpty)
                            action(
                              tr(context, 'Clear search'),
                              Icons.clear,
                              () {
                                search.clear();
                                setState(() => query = '');
                              },
                            ),
                        ],
                        textInputAction: TextInputAction.search,
                        hintText: tr(
                          context,
                          narrow ? 'Search' : 'Search library',
                        ),
                        onChanged: (v) =>
                            setState(() => query = v.trim().toLowerCase()),
                      )
                    : _libraryPill(context),
              ),
        floatingActionButton: tab == 2 && !_showMenu
            ? null
            : _LibraryMenu(
                s,
                (action) => _navigate(context, action),
                current: tab == 2
                    ? _LibraryAction.settings
                    : tab == 1
                    ? _LibraryAction.activity
                    : activeSearch
                    ? _LibraryAction.search
                    : _LibraryAction.library,
              ),
        body: _Enter(
          key: ValueKey(tab),
          child: SafeArea(
            top: false,
            bottom: activeSearch,
            child: tab == 2
                ? ListenableBuilder(
                    listenable: s.update,
                    builder: (c, _) => NotificationListener<Notification>(
                      onNotification: (e) {
                        final metrics = switch (e) {
                          ScrollUpdateNotification(depth: 0) => e.metrics,
                          ScrollMetricsNotification(depth: 0) => e.metrics,
                          _ => null,
                        };
                        if (metrics == null || metrics.axis != Axis.vertical)
                          return false;
                        final top = metrics.pixels <= 4;
                        final show = top || metrics.extentAfter <= 4;
                        if (mounted && (show != _showMenu || top != _menuTop))
                          setState(() {
                            _showMenu = show;
                            _menuTop = top;
                          });
                        return false;
                      },
                      child: _settingsScroll(
                        c,
                        s,
                        () => setState(() => tab = 0),
                        reserve: _menuTop,
                      ),
                    ),
                  )
                : tab != 0
                ? Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: ListenableBuilder(
                        listenable: s.update,
                        builder: (c, _) => ListView(
                          key: PageStorageKey('destination-$tab'),
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                          children: _activityContent(c, s, embedded: true),
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1120),
                      child: CustomScrollView(
                        controller: libraryScroll,
                        key: PageStorageKey((
                          mode,
                          defaultFilters.where(kinds.contains).join(','),
                          field,
                          filter,
                          folder,
                          searching,
                        )),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        slivers: [
                          if (empty && kind != 'Audio')
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  28,
                                  16,
                                  28,
                                  92,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (!_plain(context)) ...[
                                      _WelcomeShelf(s),
                                      const SizedBox(height: 18),
                                    ],
                                    Text(
                                      tr(context, 'Your library'),
                                      style: displayType(context, 44),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      tr(
                                        context,
                                        'Bring your books, comics and audiobooks together. Choose files or connect a folder on this device.',
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 28),
                                    FilledButton.icon(
                                      onPressed: () =>
                                          _handoff(context, s, 'files'),
                                      icon: const Icon(Icons.add),
                                      label: Text(tr(context, 'Add books')),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _handoff(context, s, 'folder'),
                                      icon: const Icon(Icons.folder_open),
                                      label: Text(
                                        tr(context, 'Connect folder'),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => organize(context, s),
                                      child: Text(
                                        tr(context, 'Manage library'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else ...[
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _libraryFilters(context, narrow),
                                    if (hero) const SizedBox(height: 8),
                                    if (hero)
                                      ValueListenableBuilder(
                                        valueListenable: s.audio,
                                        builder: (c, a, _) {
                                          final active = s.byId[a['id']];
                                          if (active != null &&
                                              active['kind'] == 'audio' &&
                                              (kind == 'Audio' ||
                                                  s.playerRecording ==
                                                      active['id'] ||
                                                  s.byId[active['link']] ==
                                                      null))
                                            return _listeningNow(
                                              c,
                                              s,
                                              active,
                                              a,
                                            );
                                          final latest = kind == 'Audio'
                                              ? recent.firstWhere(
                                                  (r) => r['kind'] == 'audio',
                                                )
                                              : recent.first;
                                          if (active == null &&
                                              latest['kind'] == 'audio')
                                            return _listeningNow(
                                              c,
                                              s,
                                              latest,
                                              {},
                                            );
                                          final title =
                                              s.byId[active?['link']] ??
                                              active ??
                                              recent.first;
                                          return ContinueCard(
                                            s,
                                            title,
                                            playback: active == null
                                                ? const {}
                                                : a,
                                          );
                                        },
                                      ),
                                    const SizedBox(height: 10),
                                    if (folder != null || field.isNotEmpty)
                                      Wrap(
                                        spacing: 6,
                                        children: [
                                          if (folder != null)
                                            InputChip(
                                              visualDensity:
                                                  VisualDensity.standard,
                                              label: Text(
                                                s.library
                                                        .rows('folders')
                                                        .where(
                                                          (f) =>
                                                              f['id'] == folder,
                                                        )
                                                        .firstOrNull
                                                        ?.str('name') ??
                                                    'Folder',
                                              ),
                                              onDeleted: () =>
                                                  setState(() => folder = null),
                                            ),
                                          if (field.isNotEmpty)
                                            InputChip(
                                              visualDensity:
                                                  VisualDensity.standard,
                                              label: Text(filter),
                                              onDeleted: () => setState(() {
                                                filter = '';
                                                field = '';
                                              }),
                                            ),
                                        ],
                                      ),
                                    Row(
                                      children: [
                                        if (searching) ...[
                                          Expanded(
                                            child: Text(
                                              recentsOnly
                                                  ? tr(context, 'Recent')
                                                  : '${visible.length} ${tr(context, visible.length == 1 ? 'result' : 'results')}',
                                              style: displayType(context, 26),
                                            ),
                                          ),
                                          if (MediaQuery.viewInsetsOf(context)
                                                  .bottom >
                                              0)
                                            action(
                                              'Hide keyboard',
                                              Icons.keyboard_hide_outlined,
                                              () =>
                                                  FocusScope.of(context)
                                                      .unfocus(),
                                            ),
                                        ] else ...[
                                          Expanded(
                                            child: TextButton.icon(
                                              style: TextButton.styleFrom(
                                                alignment: Alignment.centerLeft,
                                                padding: const EdgeInsets.only(
                                                  left: 4,
                                                ),
                                              ),
                                              onPressed: browse,
                                              icon: const Icon(
                                                Icons.folder_outlined,
                                              ),
                                              label: Text(
                                                '${tr(context, 'Browse')} · ${filtered.length}',
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ),
                                          if (!kinds.contains('Recent'))
                                            IconButton.filledTonal(
                                              tooltip: tr(context, 'Sort'),
                                              onPressed: () => sort(context),
                                              icon: const Icon(
                                                Icons.sort_rounded,
                                              ),
                                            ),
                                          IconButton.filledTonal(
                                            tooltip: tr(context, 'Layout'),
                                            icon: Icon(
                                              layouts[mode] ??
                                                  Icons.grid_view_rounded,
                                            ),
                                            onPressed: () => sheet(
                                              context,
                                              'Library layout',
                                              (c) => [
                                                _layoutGrid(
                                                  c,
                                                  layouts.keys.toList(),
                                                  mode,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (audioList && visible.isNotEmpty) ...[
                              for (final section in [
                                (
                                  _it(context, 'In corso', 'In progress'),
                                  remaining
                                      .where((b) => _audioStatus(b) == 1)
                                      .toList(),
                                ),
                                (
                                  _it(
                                    context,
                                    'Non ancora iniziato',
                                    'Not started',
                                  ),
                                  remaining
                                      .where((b) => _audioStatus(b) == 0)
                                      .toList(),
                                ),
                                (
                                  _it(context, 'Completati', 'Finished'),
                                  remaining
                                      .where((b) => _audioStatus(b) == 2)
                                      .toList(),
                                ),
                              ])
                                if (section.$2.isNotEmpty) ...[
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        18,
                                        20,
                                        10,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              section.$1,
                                              style: displayType(context, 26),
                                            ),
                                          ),
                                          Badge.count(
                                            count: section.$2.length,
                                            backgroundColor:
                                                cs.secondaryContainer,
                                            textColor: cs.onSecondaryContainer,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  SliverPadding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    sliver: _bookList(s, section.$2),
                                  ),
                                ],
                            ] else if (visible.isEmpty)
                              SliverToBoxAdapter(child: noMatches(context))
                            else
                              SliverPadding(
                                padding: EdgeInsets.fromLTRB(
                                  16,
                                  10,
                                  16,
                                  mode == 'Full 3D' ? 112 : 24,
                                ),
                                sliver: searching || mode == 'List'
                                    ? _bookList(
                                        s,
                                        visible,
                                        recent:
                                            kinds.contains('Recent') ||
                                            recentsOnly,
                                        featureFirst:
                                            !searching &&
                                            (kinds.contains('Recent') ||
                                                kind == 'Audio' ||
                                                kinds.isEmpty && !hero),
                                      )
                                    : mode == 'Shelves' || mode == 'Full 3D'
                                    ? SliverMainAxisGroup(
                                        slivers: [
                                          for (final group in shelves)
                                            if (mode == 'Full 3D')
                                              ModelShelves(s, group)
                                            else
                                              Shelves(
                                                s,
                                                group,
                                                showList: identical(
                                                  group,
                                                  shelves.first,
                                                ),
                                                audio: kind == 'Audio',
                                              ),
                                        ],
                                      )
                                    : mode == 'Covers'
                                    ? SliverGrid.builder(
                                        gridDelegate:
                                            SliverGridDelegateWithMaxCrossAxisExtent(
                                              maxCrossAxisExtent: 160,
                                              mainAxisExtent:
                                                  160 +
                                                  MediaQuery.textScalerOf(
                                                    context,
                                                  ).scale(66),
                                              crossAxisSpacing: 14,
                                              mainAxisSpacing: 18,
                                            ),
                                        itemCount: filtered.length,
                                        itemBuilder: (c, i) {
                                          final b = filtered[i];
                                          return InkWell(
                                            onTap: () => details(c, s, b),
                                            onLongPress: () =>
                                                s.send('open', id: b.str('id')),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                SizedBox(
                                                  height: 160,
                                                  child: Stack(
                                                    fit: StackFit.expand,
                                                    children: [
                                                      _LibraryArt(s, b),
                                                      if (b.flag('favorite'))
                                                        PositionedDirectional(
                                                          top: 6,
                                                          end: 6,
                                                          child: CircleAvatar(
                                                            radius: 13,
                                                            backgroundColor:
                                                                cs.surface,
                                                            child: Icon(
                                                              Icons
                                                                  .star_rounded,
                                                              size: 17,
                                                              color: cs.primary,
                                                              semanticLabel: tr(
                                                                c,
                                                                'Favorite',
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      if (_readFraction(b)
                                                          case final double
                                                              value
                                                          when value > 0)
                                                        Positioned(
                                                          left: 4,
                                                          right: 4,
                                                          bottom: 3,
                                                          child: Material(
                                                            color: cs.surface,
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  _corner(
                                                                    context,
                                                                    6,
                                                                  ),
                                                                ),
                                                            child: Padding(
                                                              padding:
                                                                  const EdgeInsets.all(
                                                                    3,
                                                                  ),
                                                              child:
                                                                  _ReadingProgress(
                                                                    value,
                                                                    small: true,
                                                                  ),
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Flexible(
                                                  child: Text(
                                                    b.str('title'),
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(c)
                                                        .textTheme
                                                        .titleSmall,
                                                  ),
                                                ),
                                                Text(
                                                  [
                                                    _formatOf(b),
                                                    if (b['link'] != null)
                                                      tr(c, 'Linked'),
                                                  ].join(' · '),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(c)
                                                      .textTheme
                                                      .labelMedium
                                                      ?.copyWith(
                                                        color: cs.primary,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      )
                                    : _bookList(s, filtered),
                              ),
                          ],
                          if (!empty && mode != 'Full 3D')
                            const SliverToBoxAdapter(
                              child: SizedBox(height: 74),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

Widget bookTile(
  BuildContext c,
  Session s,
  Data book,
  VoidCallback select, {
  Widget? trailing,
  String? subtitle,
}) {
  return ListTile(
    key: ValueKey("book-row-${book.str('id')}"),
    contentPadding: EdgeInsets.symmetric(
      vertical: _dense(c) ? 3 : 7,
      horizontal: 12,
    ),
    onTap: select,
    leading: SizedBox(width: 40, height: 56, child: _LibraryArt(s, book)),
    titleTextStyle: Theme.of(c).textTheme.titleMediumEmphasized
        ?.copyWith(color: colors(c).onSurface),
    subtitleTextStyle: Theme.of(c).textTheme.bodySmall
        ?.copyWith(color: colors(c).onSurfaceVariant),
    title: Text(
      book.str('title'),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    subtitle: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          subtitle ?? _bookSummary(c, book),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (_readFraction(book) case final double value when value > 0) ...[
          const SizedBox(height: 6),
          _ReadingProgress(value, small: true),
        ],
      ],
    ),
    trailing:
        trailing ??
        (book.flag('favorite')
            ? Icon(Icons.star_rounded, color: colors(c).primary)
            : null),
  );
}

Widget _bookList(
  Session s,
  List<Data> items, {
  bool recent = false,
  bool featureFirst = false,
}) {
  return SliverList.builder(
    itemCount: items.length,
    itemBuilder: (c, i) => Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: i == 0 && featureFirst && !_plain(c)
          ? _feature(
              c,
              s,
              bookTile(
                c,
                s,
                items[i],
                () => details(c, s, items[i]),
                subtitle: recent
                    ? _recentSummary(c, items[i])
                    : _bookSummary(c, items[i]),
                trailing: items[i]['kind'] == 'audio'
                    ? _audioPlay(s, items[i])
                    : const Icon(Icons.chevron_right),
              ),
            )
          : Material(
              color: colors(c).surfaceContainer,
              clipBehavior: Clip.antiAlias,
              borderRadius: _corners(24, i, items.length),
              child: bookTile(
                c,
                s,
                items[i],
                () => details(c, s, items[i]),
                subtitle: recent ? _recentSummary(c, items[i]) : null,
                trailing: items[i]['kind'] == 'audio'
                    ? _audioPlay(s, items[i])
                    : Icon(
                        items[i].flag('favorite')
                            ? Icons.star_rounded
                            : Icons.chevron_right,
                      ),
              ),
            ),
    ),
  );
}

// A saved layout index is in reader pages. Printed page counts and
// section numbers are different units and must never be mixed here.
double? _readFraction(Data book) {
  if (book['kind'] == 'audio') {
    final duration = book.number('duration');
    if (duration <= 0) return null;
    return (book.number('time') / duration).clamp(0, 1).toDouble();
  }
  if (_isImage(book) || book.integer('opened') <= 0) return null;
  final display = book['displayPosition'];
  final pos = display is Data ? display : null;
  final count = pos?.integer('count') ?? book.integer('pageCount');
  final index = pos?.integer('index') ?? book.integer('page');
  if (count < 2 || index < 0 || index >= count) return null;
  return (index + 1) / count;
}

class _ReadingProgress extends StatelessWidget {
  const _ReadingProgress(this.value, {this.small = false});
  final double value;
  final bool small;
  @override
  Widget build(BuildContext context) {
    final scheme = colors(context);
    return LinearProgressIndicator(
      value: value,
      stopIndicatorRadius: 0,
      borderRadius: BorderRadius.circular(_corner(context, 4)),
      minHeight: small ? 3 : 5,
      color: scheme.primary,
      backgroundColor: scheme.primary.withValues(alpha: .15),
      semanticsLabel: tr(context, 'Progress'),
    );
  }
}

Future<void> _stopListening(BuildContext context, Session s, String id) async {
  if (await confirm(
        context,
        'Stop audiobook?',
        'Your listening position will be saved.',
        'Stop playback',
      ) &&
      s.audio.value['id'] == id)
    s.send('media', value: 'stop');
}

class ContinueCard extends StatelessWidget {
  const ContinueCard(this.s, this.b, {super.key, this.playback = const {}});
  final Data playback;
  final Session s;
  final Data b;
  @override
  Widget build(BuildContext context) {
    final audio = b['kind'] == 'audio';
    final recording =
        s.byId[playback['id']] ?? (audio ? b : recordingsFor(s, b).firstOrNull);
    final ink = _plain(context)
        ? colors(context).onSurface
        : colors(context).onPrimaryContainer;
    final small = MediaQuery.sizeOf(context).width < 350;
    void open() => s.send('open', id: b.str('id'));
    final style = _Style(_Area.library, s);
    final progress = _readFraction(b);
    final live = playback.isNotEmpty;
    final id = playback.str('id');
    final paired = _linkedActions(
      context,
      s,
      b,
      scope: 'library',
      compact: style.compact,
      active: live ? recording : null,
    );
    final outer = Radius.circular(_corner(context, 21));
    final join = Radius.circular(_corner(context, 5));
    RoundedRectangleBorder edge(bool start) => RoundedRectangleBorder(
      borderRadius: BorderRadiusDirectional.horizontal(
        start: start ? outer : join,
        end: start ? join : outer,
      ),
    );
    final actions = live
        ? Row(
            children: [
              if (paired != null)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(
                        [
                          clock(playback.number('time')),
                          if (playback.number('duration') > 0)
                            clock(playback.number('duration')),
                        ].join(' / '),
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      if (playback.number('duration') > 0)
                        _ReadingProgress(
                          (playback.number('time') /
                                  playback.number('duration'))
                              .clamp(0, 1),
                          small: true,
                        ),
                    ],
                  ),
                )
              else
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('expand-recording'),
                    onPressed: () => s.send(
                      s.playerRecording == id ? 'player' : 'open',
                      id: id,
                    ),
                    icon: Icon(
                      audio || s.playerRecording == id
                          ? Icons.headphones_rounded
                          : Icons.menu_book_rounded,
                    ),
                    label: Text(
                      tr(
                        context,
                        audio || s.playerRecording == id
                            ? 'Expand audio'
                            : 'Continue',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          _corner(context, 21),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              _playButton(
                s,
                id,
                playback.flag('paused'),
                diameter: 52,
                shape: edge(true),
              ),
              const SizedBox(width: 3),
              SizedBox.square(
                dimension: 52,
                child: IconButton.filledTonal(
                  tooltip: tr(context, 'Stop playback'),
                  style: IconButton.styleFrom(
                    padding: EdgeInsets.zero,
                    iconSize: 29,
                    shape: edge(false),
                    backgroundColor: colors(context).surface,
                    foregroundColor: colors(context).primary,
                  ),
                  icon: const Icon(Icons.stop_rounded),
                  onPressed: () => _stopListening(context, s, id),
                ),
              ),
            ],
          )
        : paired ??
              _pinBar(
                context,
                style,
                {
                  _Pin.read: open,
                  _Pin.bookmarks: () =>
                      _openTool(context, s, b, _Pin.bookmarks),
                  _Pin.details: () => details(context, s, b),
                  if (recording != null)
                    _Pin.listen: () {
                      final id = recording.str('id');
                      if (!MediaQuery.disableAnimationsOf(context))
                        s.beginPlayFeedback(id);
                      s.send('resumeAudio', id: id);
                    },
                },
                labels: {
                  _Pin.read: tr(
                    context,
                    !audio && !_isImage(b) && style.raw.isNotEmpty
                        ? 'Read'
                        : _openLabel(b),
                  ),
                  if (audio) _Pin.listen: tr(context, 'Resume'),
                },
                icons: {
                  _Pin.read: audio && b['link'] != null
                      ? Icons.menu_book_outlined
                      : _formatIcon(b),
                  if (audio) _Pin.listen: Icons.play_arrow_rounded,
                },
                primary: true,
                fallback: _Pin.read,
              );
    if (style.compact && !live) {
      final info = KeyedSubtree(
        key: paired != null && style.pins.contains(_Pin.details)
            ? const ValueKey('pin-library-details')
            : null,
        child: InkWell(
          key: const ValueKey('compact-resume-details'),
          borderRadius: BorderRadius.circular(_corner(context, 14)),
          onTap: () => details(context, s, b),
          child: Row(
            children: [
              SizedBox(width: 44, height: 66, child: _LibraryArt(s, b)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(context, 'Resume'),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    Text(
                      b.str('title'),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                      style: displayType(context, 24),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      return _feature(
        context,
        s,
        LayoutBuilder(
          builder: (c, box) {
            final width = paired != null
                ? 174.0
                : style.pins.length == 2
                ? 108.0
                : 52.0;
            if (box.maxWidth < width + 172) {
              return Column(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [info, actions],
              );
            }
            return Row(
              spacing: 4,
              children: [
                Expanded(child: info),
                SizedBox(width: width, child: actions),
              ],
            );
          },
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: _feature(
          context,
          s,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${tr(context, 'Last opened').toUpperCase()}  /  ${_formatOf(b).toUpperCase()}',
                          style: TextStyle(
                            color: ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          b.str('title'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: displayType(
                            context,
                            b.str('title').length > 13
                                ? 32
                                : small
                                ? 36
                                : 46,
                          ),
                        ),
                        if (b.str('author').isNotEmpty)
                          Text(
                            b.str('author'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        const SizedBox(height: 8),
                        Text(
                          [
                            _positionOf(b, context),
                            if (live && paired == null)
                              clock(playback.number('time'))
                            else if (!live &&
                                !audio &&
                                recording != null &&
                                recording.number('time') > 0)
                              '${tr(context, 'Audio')} ${clock(recording.number('time'))}',
                          ].where((v) => v.isNotEmpty).join(' · '),
                          style: TextStyle(fontSize: 13, color: ink),
                        ),
                        if (progress != null && progress > 0) ...[
                          const SizedBox(height: 9),
                          Row(
                            children: [
                              Expanded(child: _ReadingProgress(progress)),
                              const SizedBox(width: 10),
                              Text(
                                progress < .01
                                    ? '<1%'
                                    : '${(progress * 100).floor()}%',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: ink),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Transform.rotate(
                    angle: .09,
                    child: Semantics(
                      button: true,
                      label: tr(context, 'Book details'),
                      child: GestureDetector(
                        onTap: () => details(context, s, b),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              _corner(context, 9),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: colors(context).shadow
                                    .withValues(alpha: .21),
                                blurRadius: 11,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: SizedBox(
                            width: small ? 72 : 88,
                            height: small ? 108 : 132,
                            child: _LibraryArt(s, b),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (paired != null && live) ...[
                paired,
                const SizedBox(height: 8),
              ],
              actions,
              if (paired != null && style.pins.contains(_Pin.details)) ...[
                const SizedBox(height: 6),
                _pinBar(context, style, {
                  _Pin.details: () => details(context, s, b),
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// Untitled jackets on the empty shelf are illustrations, not sample books.
class _WelcomeShelf extends StatelessWidget {
  const _WelcomeShelf(this.s);
  final Session s;
  @override
  Widget build(BuildContext context) {
    final cs = colors(context);
    final short = MediaQuery.sizeOf(context).height < 700;
    final height = short ? 134.0 : 184.0;
    Widget book(int seed, double x, double tilt, bool front) {
      final h = height * (front ? .78 : .67);
      return Transform.translate(
        offset: Offset(x * height, front ? 0 : 8),
        child: Transform.rotate(
          angle: tilt,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(_corner(context, 5)),
              boxShadow: [
                BoxShadow(
                  color: cs.shadow.withValues(alpha: .28),
                  blurRadius: 9,
                  offset: const Offset(2, 5),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(_corner(context, 5)),
              child: CustomPaint(
                size: Size(h * 2 / 3, h),
                painter: _Bookplate(
                  seed,
                  front ? 'Alessandria' : '',
                  '',
                  false,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ExcludeSemantics(
      child: Material(
        clipBehavior: Clip.antiAlias,
        color: cs.primaryContainer,
        borderRadius: BorderRadius.circular(_radius(s)),
        child: CustomPaint(
          painter: _Landscape(cs.primary),
          child: SizedBox(
            height: height,
            child: Stack(
              alignment: Alignment.center,
              children: [
                book(19, -.37, -.19, false),
                book(40, .37, .18, false),
                book(11, 0, 0, true),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Shelves extends StatelessWidget {
  const Shelves(
    this.s,
    this.books, {
    super.key,
    this.showList = true,
    this.audio = false,
  });
  final bool showList, audio;
  final Session s;
  final List<Data> books;
  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (c, constraints) {
      final width = constraints.crossAxisExtent;
      // Large text also needs room along a printed spine. Grow the flat shelf
      // with the type while keeping each row at a shared baseline.
      final extra = (MediaQuery.textScalerOf(c).scale(18) - 18)
          .clamp(0.0, 18.0)
          .toDouble();
      final height = 180 + extra * 4.5;
      final count = math.max(1, (width / (54 + extra * .65)).floor());
      final size = (width / count).clamp(0, 68).toDouble();
      return SliverList.builder(
        itemCount: (books.length / count).ceil(),
        itemBuilder: (c, i) {
          final start = i * count, end = math.min(books.length, start + count);
          return _Enter(
            distance: 7,
            child: Column(
              children: [
                SizedBox(
                  height: height + 4,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (int k = start; k < end; k++)
                        SizedBox(
                          width: size,
                          child: _Volume(s, books[k], height),
                        ),
                    ],
                  ),
                ),
                Container(
                  height: 10,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xffa59076),
                        Color(0xffc2aa8b),
                        Color(0xff90795c),
                        Color(0xff665242),
                      ],
                      stops: [0, .24, .42, 1],
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        offset: Offset(0, 4),
                        blurRadius: 6,
                      ),
                    ],
                    borderRadius: BorderRadius.circular(_corner(context, 4)),
                  ),
                ),
                if (showList && i == 0 && books.length > 1)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          books
                                  .take(end)
                                  .every(
                                    (b) => b['author'] == books.first['author'],
                                  )
                              ? books.first.str('author')
                              : '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(c).textTheme.bodySmall,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => s.setPref(
                          audio ? 'audioShelfMode' : 'shelfMode',
                          'List',
                        ),
                        icon: const Icon(Icons.list),
                        label: Text(tr(c, 'See list')),
                      ),
                    ],
                  )
                else
                  const SizedBox(height: 20),
              ],
            ),
          );
        },
      );
    },
  );
}

// The flat shelf keeps its own layout and hit targets, independent of BookModel.
class _Volume extends StatelessWidget {
  const _Volume(this.s, this.book, this.height);
  final double height;
  final Session s;
  final Data book;
  @override
  Widget build(BuildContext c) {
    final base = book.str('color').isNotEmpty
        ? binding(book)
        : Color(_inks[_editionSeed(book) % _inks.length].$1);
    final dark = Color.lerp(base, Colors.black, .34)!;
    final ground = base.computeLuminance() > .16 ? dark : base;
    final ink = ground.computeLuminance() > .175 ? Colors.black : Colors.white;
    void inspect() => details(c, s, book);
    void open() => s.send(
      book['kind'] == 'audio' ? 'resumeAudio' : 'open',
      id: book.str('id'),
    );
    return Semantics(
      onTap: inspect,
      onLongPress: open,
      button: true,
      label: '${book.str('title')}, ${_formatOf(book)}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1.5),
        child: Material(
          borderRadius: BorderRadius.circular(_corner(c, 6)),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  dark,
                  Color.lerp(ground, Colors.white, .13)!,
                  ground,
                  ground,
                  dark,
                ],
                stops: const [0, .16, .34, .85, 1],
              ),
            ),
            height: height,
            child: InkWell(
              onTap: inspect,
              onLongPress: open,
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Divider(height: 3, color: ink.withValues(alpha: .7)),
                  Expanded(
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: Center(
                        child: Text(
                          book.str('title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: displayType(c, 18).copyWith(color: ink),
                        ),
                      ),
                    ),
                  ),
                  Icon(
                    book.flag('favorite')
                        ? Icons.star_rounded
                        : _formatIcon(book),
                    color: ink,
                    size: 16,
                  ),
                  const SizedBox(height: 7),
                  Divider(height: 3, color: ink.withValues(alpha: .7)),
                  const SizedBox(height: 9),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
