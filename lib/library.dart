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
  String kind = 'All', query = '', field = '', filter = '';
  String? folder;
  bool searching = false;
  final selectedFilter = GlobalKey();
  void revealFilter({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final item = selectedFilter.currentContext;
      if (!mounted || item == null) return;
      final horizontal = Scrollable.of(item, axis: Axis.horizontal);
      horizontal.position.ensureVisible(
        item.findRenderObject()!,
        alignment: .5,
        curve: Curves.easeOutCubic,
        duration: animate && !MediaQuery.disableAnimationsOf(item)
            ? const Duration(milliseconds: 220)
            : Duration.zero,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    final old = s.shelfPosition;
    kind = old.str('kind', 'All');
    filter = old.str('filter');
    field = old.str('field');
    folder = old['folder'];
    query = old.str('query');
    search.text = old.str('search');
    searching = query.isNotEmpty;
    revealFilter(animate: false);
  }

  @override
  void dispose() {
    s.shelfPosition = {
      'kind': kind,
      'field': field,
      'filter': filter,
      'folder': folder,
      'query': query,
      'search': search.text,
    };
    search.dispose();
    super.dispose();
  }

  List<Data> get results {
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
      return switch (kind) {
        'Favorites' => b.flag('favorite'),
        'Recent' => b.integer('opened') > 0 && !b.flag('readingHidden'),
        'Books' => ['epub', 'text', 'pdf'].contains(b['kind']),
        'Audio' => b['kind'] == 'audio',
        'Manga' => b['kind'] == 'manga' && b['label'] != 'Image',
        'Images' => b['label'] == 'Image',
        _ => true,
      };
    }).toList();
  }

  void browse() => sheet(
    context,
    'Browse library',
    (c) => [
      group(c, [
        for (final entry in {
          'author': 'Authors',
          'series': 'Series',
          'publisher': 'Publishers',
          'year': 'Publication years',
          'tags': 'Tags',
        }.entries)
          tile(
            switch (entry.key) {
              'author' => Icons.person_outline,
              'year' => Icons.calendar_today_outlined,
              'series' => Icons.collections_bookmark_outlined,
              'tags' => Icons.sell_outlined,
              _ => Icons.business,
            },
            entry.value,
            () async {
              final options = <String>{
                for (final b in s.books)
                  if (entry.key == 'tags')
                    ...b.items('tags').cast<String>()
                  else if (b.str(entry.key).isNotEmpty)
                    b.str(entry.key),
              }.toList()..sort();
              final selected = await chooseFrom(c, entry.value, options);
              if (selected != null && c.mounted) {
                setState(() {
                  field = entry.key;
                  filter = selected;
                });
                Navigator.pop(c);
              }
            },
          ),
      ]),
      eyebrow('Folders'),
      group(c, [
        for (final f in s.library.rows('folders'))
          SizedBox(
            width: double.infinity,
            child: _choice(
              icon: Icons.folder_outlined,
              label: Text(f.str('path')),
              selected: folder == f['id'],
              onSelected: (_) {
                setState(() => folder = f.str('id'));
                Navigator.pop(c);
              },
            ),
          ),
      ]),
      tile(
        Icons.settings_outlined,
        'Manage folders and tags',
        () => organize(c, s),
      ),
    ],
  );
  void sort() => sheet(
    context,
    'Sort library',
    (c) => [
      group(c, [
        for (final row in s.library.items('sorts'))
          tile(
            row[0] == s.prefs['sort']
                ? Icons.radio_button_checked
                : Icons.radio_button_off,
            row[1],
            () {
              s.setPref('sort', row[0]);
              Navigator.pop(c);
            },
          ),
      ]),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final recent = s.recent;
    final filtered = results;
    final mode = s.prefs.str('shelfMode', 'Shelves');
    final empty = s.books.isEmpty;
    final hero =
        !searching &&
        !empty &&
        recent.isNotEmpty &&
        kind == 'All' &&
        folder == null &&
        field == '';
    final cs = colors(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: searching
            ? TextField(
                controller: search,
                autofocus: true,
                onChanged: (v) =>
                    setState(() => query = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Search library',
                  isDense: true,
                ),
              )
            : Text('Alessandria', style: displayType(context, 34)),
        actions: [
          action(
            searching ? 'Close search' : 'Search',
            searching ? Icons.close : Icons.search,
            () => setState(() {
              searching = !searching;
              query = '';
              search.clear();
            }),
          ),
          ValueListenableBuilder(
            valueListenable: s.jobs,
            builder: (c, jobs, _) => IconButton(
              tooltip: 'Activity',
              onPressed: () => activity(c, s),
              icon: Badge(
                isLabelVisible: jobs.any((j) => j.flag('active')),
                child: const Icon(Icons.history_rounded),
              ),
            ),
          ),
          action(
            tr(context, 'Settings'),
            Icons.tune_rounded,
            () => settings(context, s),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: empty
          ? null
          : FloatingActionButton(
              tooltip: 'Import',
              onPressed: () => importSheet(context, s),
              child: const Icon(Icons.add),
            ),
      bottomNavigationBar: MiniPlayer(s),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: CustomScrollView(
              key: const PageStorageKey('library'),
              slivers: [
                if (empty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 16, 28, 30),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 150, child: BookArt()),
                          Text(
                            'Your library',
                            style: displayType(context, 48),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Bring your books, comics and audiobooks together. Choose files or connect a folder on this device.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 28),
                          FilledButton.icon(
                            onPressed: () => s.send('files'),
                            icon: const Icon(Icons.add),
                            label: Text(tr(context, 'Add books')),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => s.send('folder'),
                            icon: const Icon(Icons.folder_open),
                            label: const Text('Connect folder'),
                          ),
                          TextButton(
                            onPressed: () => organize(context, s),
                            child: const Text('Manage library'),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (hero) ContinueCard(s, recent.first),
                          const SizedBox(height: 12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final k in [
                                  'All',
                                  'Books',
                                  'Audio',
                                  'Manga',
                                  'Favorites',
                                  'Recent',
                                  'Images',
                                ])
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: _choice(
                                      key: kind == k ? selectedFilter : null,
                                      label: Text(k),
                                      selected: kind == k,
                                      onSelected: (_) {
                                        setState(() => kind = k);
                                        revealFilter();
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (folder != null || field.isNotEmpty)
                            Wrap(
                              spacing: 6,
                              children: [
                                if (folder != null)
                                  InputChip(
                                    label: Text(
                                      s.library
                                              .rows('folders')
                                              .where((f) => f['id'] == folder)
                                              .firstOrNull
                                              ?.str('name') ??
                                          'Folder',
                                    ),
                                    onDeleted: () =>
                                        setState(() => folder = null),
                                  ),
                                if (field.isNotEmpty)
                                  InputChip(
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
                              Expanded(
                                child: TextButton.icon(
                                  style: TextButton.styleFrom(
                                    alignment: Alignment.centerLeft,
                                    padding: const EdgeInsets.only(left: 4),
                                  ),
                                  onPressed: browse,
                                  icon: const Icon(Icons.folder_outlined),
                                  label: Text(
                                    'Browse · ' + filtered.length.toString(),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              action('Sort', Icons.sort_rounded, sort),
                              PopupMenuButton<String>(
                                tooltip: 'Layout',
                                position: PopupMenuPosition.under,
                                offset: const Offset(0, 4),
                                icon: Icon(
                                  mode == 'Shelves'
                                      ? Icons.view_week_outlined
                                      : mode == 'Full 3D'
                                      ? Icons.view_in_ar_outlined
                                      : mode == 'List'
                                      ? Icons.view_list_outlined
                                      : Icons.grid_view_rounded,
                                ),
                                onSelected: (v) => s.setPref('shelfMode', v),
                                itemBuilder: (_) => [
                                  for (final k in [
                                    'Shelves',
                                    'Covers',
                                    'List',
                                    'Full 3D',
                                  ])
                                    PopupMenuItem(
                                      value: k,
                                      child: ListTile(
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 10,
                                            ),
                                        dense: true,
                                        selected: k == mode,
                                        selectedTileColor:
                                            cs.secondaryContainer,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        leading: Icon(switch (k) {
                                          'Shelves' => Icons.view_week_outlined,
                                          'Full 3D' =>
                                            Icons.view_in_ar_outlined,
                                          'List' => Icons.view_list_outlined,
                                          _ => Icons.grid_view_rounded,
                                        }),
                                        title: Text(k),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          Divider(height: 1, color: cs.outlineVariant),
                        ],
                      ),
                    ),
                  ),
                  if (filtered.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: Text('No matching books')),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 112),
                      sliver: mode == 'Shelves'
                          ? Shelves(s, filtered)
                          : mode == 'Full 3D'
                          ? ModelShelves(s, filtered)
                          : mode == 'Covers'
                          ? SliverGrid.builder(
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                    maxCrossAxisExtent: 160,
                                    childAspectRatio: .59,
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
                                      Expanded(child: Cover(s, b)),
                                      const SizedBox(height: 6),
                                      Text(
                                        b.str('title'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                );
                              },
                            )
                          : SliverList.builder(
                              itemCount: filtered.length,
                              itemBuilder: (c, i) => bookTile(
                                c,
                                s,
                                filtered[i],
                                () => details(c, s, filtered[i]),
                              ),
                            ),
                    ),
                ],
              ],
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
}) => ListTile(
  contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
  onTap: select,
  leading: SizedBox(width: 40, height: 56, child: Cover(s, book)),
  title: Text(book.str('title'), maxLines: 2, overflow: TextOverflow.ellipsis),
  subtitle: Text(
    subtitle ??
        [
          book['label'],
          book['author'],
        ].whereType<String>().where((t) => t.isNotEmpty).join(' · '),
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
  ),
  trailing: trailing ?? (book.flag('favorite') ? const Icon(Icons.star) : null),
);

class ContinueCard extends StatelessWidget {
  const ContinueCard(this.s, this.b, {super.key});
  final Session s;
  final Data b;
  @override
  Widget build(BuildContext context) {
    final p = paletteFor(s.prefs, s.prefs.str('palette'));
    final recording = b['kind'] == 'audio'
        ? b
        : recordingsFor(s, b).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: p.$1,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          onTap: () => s.send('open', id: b.str('id')),
          onLongPress: () => details(context, s, b),
          child: Stack(
            children: [
              Positioned(
                right: -44,
                top: -4,
                bottom: -36,
                width: 200,
                child: BookArt(color: p.$3.withValues(alpha: .21)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 20, 20),
                child: Row(
                  children: [
                    Expanded(
                      child: DefaultTextStyle(
                        style: TextStyle(
                          color: Colors.white,
                          fontFamily: s.prefs.str('bookFont', 'DM Sans'),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b['kind'] == 'audio'
                                  ? 'CONTINUE LISTENING'
                                  : 'CONTINUE READING',
                              style: TextStyle(
                                color: p.$3,
                                fontSize: 10,
                                letterSpacing: 1.75,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              b.str('title'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: displayType(context, 34, italic: true),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                if (recording != null)
                                  ValueListenableBuilder(
                                    valueListenable: s.audio,
                                    builder: (c, a, _) {
                                      final loaded = a['id'] == recording['id'];
                                      return _playButton(
                                        s,
                                        !loaded || a.flag('paused'),
                                        48,
                                        inverse: true,
                                        onPressed: () => loaded
                                            ? s.send('media', value: 'toggle')
                                            : s.send(
                                                'resumeAudio',
                                                id: recording.str('id'),
                                              ),
                                      );
                                    },
                                  )
                                else
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    b.str('position'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Transform.rotate(
                      angle: .065,
                      child: SizedBox(
                        width: 76,
                        height: 106,
                        child: Cover(s, b),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BookArt extends StatelessWidget {
  const BookArt({super.key, this.color});
  final Color? color;
  @override
  Widget build(BuildContext c) =>
      CustomPaint(painter: _Branch(color ?? colors(c).primary));
}

class _Branch extends CustomPainter {
  _Branch(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    canvas.translate(size.width * .5, size.height * .52);
    final scale = math.min(size.width, size.height) / 158;
    canvas.scale(scale);
    canvas.rotate(.6);
    canvas.drawLine(const Offset(0, -54), const Offset(0, 68), p);
    for (int i = 0; i < 8; i++) {
      canvas.save();
      canvas.translate(0, 51 - i * 14);
      canvas.rotate((i.isEven ? -1 : 1) * (.94 - i * .047));
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(22, -21, 0, -49)
          ..quadraticBezierTo(-19, -20, 0, 0),
        p,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Branch old) => old.color != color;
}

class Shelves extends StatelessWidget {
  const Shelves(this.s, this.books, {super.key});
  final Session s;
  final List<Data> books;
  @override
  Widget build(BuildContext c) => SliverLayoutBuilder(
    builder: (c, constraints) {
      final width = constraints.crossAxisExtent;
      final rows = <List<Data>>[];
      var x = width;
      double weight(Data b) =>
          (35 + b.integer('pages', 150) / 20).clamp(38, 70).toDouble();
      for (final b in books) {
        if (x + weight(b) > width || rows.isEmpty) {
          rows.add([]);
          x = 0;
        }
        rows.last.add(b);
        x += weight(b);
      }
      return SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (ctx, i) => Column(
          children: [
            SizedBox(
              height: 178,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final b in rows[i])
                    Flexible(
                      flex: weight(b).round(),
                      fit: FlexFit.loose,
                      child: Semantics(
                        button: true,
                        label: b.str('title'),
                        child: GestureDetector(
                          onTap: () => details(ctx, s, b),
                          onLongPress: () => s.send('open', id: b.str('id')),
                          child: Container(
                            height: 174.0 - (b.str('title').length % 5) * 4,
                            width: weight(b),
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: _Spine(b, weight(b), false),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              height: 9,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    colors(c).outline,
                    colors(c).outlineVariant,
                    colors(c).surfaceContainerHigh,
                  ],
                  stops: const [0, .32, 1],
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    offset: Offset(0, 3),
                    blurRadius: 5,
                  ),
                ],
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 18),
          ],
        ),
      );
    },
  );
}
