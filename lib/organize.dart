part of 'main.dart';

Future<String?> chooseFrom(
  BuildContext c,
  String title,
  List<String> options, {
  Widget Function(BuildContext, int, VoidCallback)? row,
}) {
  String query = '';
  return showModalBottomSheet<String>(
    context: c,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (c, set) {
        final indexes = [
          for (var i = 0; i < options.length; i++)
            if (options[i].toLowerCase().contains(query)) i,
        ];
        return Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            0,
            18,
            MediaQuery.viewInsetsOf(c).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: displayType(c, 34)),
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => set(() => query = v.trim().toLowerCase()),
              ),
              if (indexes.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No matches'),
                ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: indexes.length,
                  itemBuilder: (context, index) {
                    final i = indexes[index];
                    void select() => Navigator.pop(ctx, i.toString());
                    return row?.call(c, i, select) ??
                        ListTile(title: Text(options[i]), onTap: select);
                  },
                ),
              ),
            ],
          ),
        );
      },
    ),
  ).then(
    (index) => index == null
        ? null
        : row == null
        ? options[int.parse(index)]
        : index,
  );
}

void importSheet(BuildContext context, Session s) => sheet(
  context,
  'Add to library',
  (c) => [
    group(c, [
      tile(
        Icons.upload_file_outlined,
        'Choose files',
        () {
          Navigator.pop(c);
          s.send('files');
        },
        info: s.prefs.flag('linkFiles')
            ? 'Reads single files from their original location.'
            : 'Saves a private copy of each file in the app.',
      ),
      tile(
        Icons.create_new_folder_outlined,
        'Connect a folder',
        () {
          Navigator.pop(c);
          s.send('folder');
        },
        info: s.prefs.flag('copyFolderBooks')
            ? 'New files will be copied into the app.'
            : 'Books and audio stay in the selected folder.',
      ),
      toggle(
        s,
        'copyFolderBooks',
        'Copy new folder books',
        info: 'Uses extra space. This only affects new folder imports.',
      ),
    ]),
    const SizedBox(height: 12),
    tile(Icons.folder_copy_outlined, 'Folders and tags', () => organize(c, s)),
  ],
  listen: s,
);

void organize(BuildContext context, Session s) =>
    sheet(context, 'Manage library', (c) {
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
            tile(
              Icons.folder_outlined,
              f.str('path'),
              () => s.send('folder', id: f.str('id')),
              end: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  action(
                    'Refresh folder',
                    Icons.refresh,
                    () => s.send('refresh', id: f.str('id')),
                  ),
                  action('Remove folder', Icons.close, () async {
                    if (await confirm(
                      c,
                      'Remove folder?',
                      'This hides its books from the library. Your files stay on the device.',
                      'Remove',
                    ))
                      s.send('forget', id: f.str('id'));
                  }),
                ],
              ),
            ),
          tile(Icons.add, 'Add folder', () => s.send('folder')),
          toggle(s, 'copyFolderBooks', 'Copy files into the app'),
        ]),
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
          tile(Icons.add, 'Create tag', () => editTag(c, s, '')),
        ]),
      ];
    }, listen: s);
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
    (context) => [
      TextFormField(
        initialValue: name,
        onChanged: (v) => name = v,
        decoration: const InputDecoration(labelText: 'Name'),
      ),
      const SizedBox(height: 12),
      StatefulBuilder(
        builder: (c, set) => Wrap(
          children: [
            for (final option in symbols.entries)
              IconButton(
                isSelected: choice == option.key,
                tooltip: option.key,
                icon: Icon(option.value),
                style: IconButton.styleFrom(
                  backgroundColor: choice == option.key
                      ? colors(c).primaryContainer
                      : null,
                ),
                onPressed: () => set(() => choice = option.key),
              ),
          ],
        ),
      ),
      FilledButton(
        onPressed: () async {
          if (name.trim().isEmpty) return;
          final result = await s.ask(
            'tag',
            id: original,
            value: {'name': name.trim(), 'symbol': choice},
          );
          if (result != false && context.mounted) Navigator.pop(context);
        },
        child: const Text('Save'),
      ),
    ],
  );
}

void details(BuildContext context, Session s, Data original) {
  final id = original.str('id');
  sheet(context, 'Book details', (c) {
    final b = s.byId[id] ?? original;
    final linked = s.byId[b['link']];
    final recordings = recordingsFor(s, b).toList();
    return [
      BookInspection(s, b, key: ValueKey(id)),
      const SizedBox(height: 8),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(b.str('title'), style: displayType(c, 28)),
          const SizedBox(height: 4),
          Text(b.str('author')),
          Text(
            b.str('label') + ' · ' + b.str('position'),
            style: Theme.of(c).textTheme.bodySmall,
          ),
          Wrap(
            children: [
              action(
                'Favorite',
                b.flag('favorite')
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
                () => s.send('favorite', id: id, value: !b.flag('favorite')),
              ),
              action(
                'Change cover',
                Icons.add_photo_alternate_outlined,
                () => s.send('changeCover', id: id),
              ),
              action(
                'Edit details',
                Icons.edit_outlined,
                () => editBook(c, s, b),
              ),
            ],
          ),
        ],
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        icon: Icon(b['kind'] == 'audio' ? Icons.headphones : Icons.menu_book),
        label: Text(b.integer('opened') > 0 ? 'Continue' : 'Open'),
        onPressed: () {
          Navigator.pop(c);
          s.send('open', id: id);
        },
      ),
      const SizedBox(height: 10),
      group(c, [
        if (b['kind'] == 'audio')
          tile(
            Icons.link,
            linked == null ? 'Link an ebook' : 'Linked ebook',
            () => linkBook(c, s, b),
            info: linked?.str('title'),
          )
        else if (canNarrate(b))
          tile(
            Icons.headphones_rounded,
            recordings.isEmpty ? 'Link an audiobook' : 'Linked audiobook',
            () => linkRecording(c, s, b),
            info: recordings.isEmpty
                ? null
                : recordings.map((a) => a.str('title')).join(' · '),
            end: const Icon(Icons.chevron_right),
          ),
        for (final entry in metadata.entries)
          if (!['title', 'author'].contains(entry.key) &&
              b.str(entry.key).isNotEmpty)
            ListTile(
              title: Text(entry.value),
              subtitle: Text(b.str(entry.key)),
            ),
        if (b.items('tags').isNotEmpty)
          ListTile(
            leading: const Icon(Icons.sell_outlined),
            title: Text(b.items('tags').join(', ')),
          ),
        if (b.str('filename').isNotEmpty)
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(b.str('filename')),
          ),
      ]),
      TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: colors(c).error),
        icon: const Icon(Icons.delete_outline),
        label: const Text('Remove from library'),
        onPressed: () {
          Navigator.pop(c);
          s.send('remove', id: id);
        },
      ),
    ];
  }, listen: s);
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
  sheet(
    context,
    'Edit details',
    (c) => [
      Form(
        key: form,
        child: Column(
          children: [
            for (final field in {
              ...metadata,
              'tags': 'Tags, separated by commas',
            }.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextFormField(
                  initialValue: values[field.key],
                  decoration: InputDecoration(labelText: field.value),
                  keyboardType: field.key == 'catalogPageCount'
                      ? TextInputType.number
                      : TextInputType.text,
                  validator: (v) => field.key == 'title' && v!.trim().isEmpty
                      ? 'Enter a title'
                      : field.key == 'catalogPageCount' &&
                            v!.isNotEmpty &&
                            (int.tryParse(v) ?? 0) <= 0
                      ? 'Enter a positive number'
                      : null,
                  onSaved: (v) => values[field.key] = v!.trim(),
                ),
              ),
          ],
        ),
      ),
      FilledButton(
        onPressed: () async {
          if (!form.currentState!.validate()) return;
          form.currentState!.save();
          final ok = await s.ask('save', id: b.str('id'), value: values);
          if (ok != false && c.mounted) Navigator.pop(c);
        },
        child: const Text('Save changes'),
      ),
    ],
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
        for (final recording in linked)
          bookTile(
            ctx,
            s,
            recording,
            () => Navigator.pop(ctx, recording.str('id')),
            trailing: action('Unlink audiobook', Icons.link_off, () {
              Navigator.pop(ctx);
              s.send('link', id: recording.str('id'));
            }),
          ),
        tile(
          Icons.add_link,
          'Link another audiobook',
          () => Navigator.pop(ctx, ''),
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
          s.send('files');
        }),
      ],
    );
    return;
  }
  final index = await chooseFrom(c, 'Link an audiobook', [
    for (final a in candidates) a.str('title') + ' ' + a.str('author'),
  ], row: (ctx, i, tap) => bookTile(ctx, s, candidates[i], tap));
  if (!c.mounted || index == null) return;
  final audio = candidates[int.parse(index)];
  final previous = s.byId[audio['link']];
  if (previous != null &&
      !await confirm(
        c,
        'Change linked ebook?',
        'This recording is linked to “${previous.str('title')}”. Link it to “${book.str('title')}” instead?',
        'Change link',
      ))
    return;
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
      s.send('link', id: audio.str('id'));
      return;
    }
  }
  final index = await chooseFrom(c, 'Link an ebook', [
    for (final b in candidates) b.str('title') + ' ' + b.str('author'),
  ], row: (c, i, tap) => bookTile(c, s, candidates[i], tap));
  if (index != null)
    s.send(
      'link',
      id: audio.str('id'),
      value: candidates[int.parse(index)]['id'],
    );
}
