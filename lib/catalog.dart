part of 'main.dart';

const sourcesUrl = 'https://github.com/h4meln/alessandria';
final _random = math.Random.secure();
String uniqueId() => [8, 4, 4, 4, 12]
    .map(
      (n) =>
          List.generate(n, (_) => _random.nextInt(16).toRadixString(16)).join(),
    )
    .join('-');
const kinds = {
  'audio': 'Audiobook',
  'text': 'Book',
  'epub': 'EPUB',
  'pdf': 'PDF',
  'manga': 'Manga',
};
int _comparePages(int a, int b, bool ascending) {
  if (a <= 0 || b <= 0) return a <= 0 ? (b <= 0 ? 0 : 1) : -1;
  return ascending ? a.compareTo(b) : b.compareTo(a);
}

const sorts = [
  ['recent', 'Recent activity'],
  ['title-asc', 'Title A–Z'],
  ['title-desc', 'Title Z–A'],
  ['author', 'Author A–Z'],
  ['author-desc', 'Author Z–A'],
  ['added', 'Newest added'],
  ['added-asc', 'Oldest added'],
  ['pages', 'Most pages'],
  ['pages-asc', 'Fewest pages'],
];
final formats = [
  'pdf',
  'epub',
  'text',
  ...textFormats,
  'manga',
  'archive',
  'audio',
];

// Match only within a scanned tree. Multi-file pickers can contain unrelated
// paths, and an image-only directory may be a comic rather than cover art.
List<Data> folderContents(List<Data> entries) {
  final folders = <String, List<Data>>{};
  for (final entry in entries) {
    final parent = path.posix.dirname(entry.str('relative'));
    folders.putIfAbsent(parent, () => []).add(entry);
  }
  final covers = <Data, Data>{};
  final used = <Data>{};
  const jacketDirs = {'covers', 'copertine', 'cover', 'artwork'};
  const names = {'cover', 'folder', 'front', 'copertina', 'front cover'};
  String stem(Data row) =>
      path.posix.basenameWithoutExtension(row.str('name')).trim().toLowerCase();
  String normalized(String name) =>
      name.toLowerCase().replaceAll(RegExp(r'[\s_.,\-–—()\[\]]+'), ' ').trim();
  String unnumber(String name) =>
      name.replaceFirst(RegExp(r'^\d{1,3} +(?=\D)'), '');
  String jacketTitle(String name) =>
      normalized(name)
          .replaceFirst(RegExp(r'^(cover|front|copertina) '), '')
          .replaceFirst(RegExp(r' (cover|front|copertina)$'), '');
  bool image(Data row) => images.contains(ext(row.str('name')));
  final subfolders = <String, List<Data>>{};
  for (final f in folders.entries) {
    if (jacketDirs.contains(path.posix.basename(f.key).toLowerCase()) &&
        f.value.every(image)) {
      subfolders
          .putIfAbsent(path.posix.dirname(f.key), () => [])
          .addAll(f.value);
    }
  }
  for (final f in folders.entries) {
    final books = f.value
        .where(
          (v) =>
              !image(v) &&
              const {
                'audio',
                'epub',
                'pdf',
                'text',
                'manga',
              }.contains(fileKind(v.str('name'))),
        )
        .toList();
    if (books.isEmpty) continue;
    final titles = books.map((v) => normalized(stem(v))).toSet();
    final pictures = [...f.value.where(image), ...?subfolders[f.key]];
    if (pictures.isEmpty) continue;
    final match = <String, List<Data>>{};
    final byFilename = <String, List<Data>>{};
    final simple = <String, Set<String>>{};
    for (final title in titles) {
      simple.putIfAbsent(unnumber(title), () => {}).add(title);
    }
    for (final picture in pictures) {
      final name = stem(picture);
      byFilename.putIfAbsent(name, () => []).add(picture);
      // A numbered comic page must never become part of the title matching.
      if (RegExp(r'^\d+$').hasMatch(name)) continue;
      final key = jacketTitle(name);
      final candidates = simple[unnumber(key)];
      final title = titles.contains(key)
          ? key
          : candidates?.length == 1
          ? candidates!.single
          : titles.length == 1 && names.contains(normalized(name))
          ? titles.single
          : null;
      if (title != null) match.putIfAbsent(title, () => []).add(picture);
    }
    for (final book in books) {
      final candidates =
          byFilename[book.str('name').toLowerCase()] ??
          match[normalized(stem(book))];
      if (candidates == null) continue;
      final specific = candidates
          .where((p) => !names.contains(normalized(stem(p))))
          .toList();
      final best = specific.isNotEmpty ? specific : candidates;
      // Ambiguous images remain accessible. Never guess which is the cover.
      if (best.length != 1) continue;
      covers[book] = best.single;
      used.add(best.single);
    }
  }
  return [
    for (final row in entries)
      if (!used.contains(row))
        if (covers.containsKey(row))
          {...row, 'folderCover': covers[row]}
        else
          row,
  ];
}

// Older loose image imports stored the directory rather than the file path.
String _catalogPath(Data book) {
  var relative = book.str('relative');
  if (relative.isEmpty && book['sourceKey'] != null) {
    try {
      relative = jsonDecode(book.str('sourceKey'))[1] as String;
    } catch (_) {}
  }
  if (relative.isEmpty) return '';
  final name = book.str('filename');
  if (book.flag('imageOnly') && path.posix.basename(relative) != name) {
    relative = path.posix.join(relative, name);
  }
  return path.posix.normalize(relative);
}

// Keep links to newly scanned cover files so the switch can reveal the
// original images immediately. Never copy a file or merge it into a comic.
void _indexFolderCovers(List<Data> books, String source, List<Data> selection) {
  final pictures = <String>{};
  final covers = <String>{};
  for (final book in books) {
    if (book['sourceId'] != source) continue;
    if (book.flag('imageOnly')) pictures.add(_catalogPath(book));
    if (book['jacketRelative'] != null) covers.add(book.str('jacketRelative'));
  }
  for (final item in selection) {
    final image = item['folderCover'];
    if (image is! Data || image.str('uri').isEmpty) continue;
    final relative = image.str('relative');
    if (!covers.contains(relative) ||
        !pictures.add(path.posix.normalize(relative)))
      continue;
    final name = image.str('name');
    books.add({
      'id': uniqueId(),
      'sourceId': source,
      'sourceKey': jsonEncode([source, relative, 'jacket']),
      'relative': relative,
      'filename': name,
      'title': path.basenameWithoutExtension(name),
      'kind': 'manga',
      'imageOnly': true,
      'loose': true,
      'pageCount': 1,
      'uris': [image.str('uri')],
      'tags': <String>[],
    });
  }
}

// Reuse the scanner's ambiguity rules for imports predating folder covers.
Map<String, Data> existingJackets(List<Data> books) {
  final trees = <String, List<Data>>{};
  final pictures = <(String, String), Data>{};
  for (final book in books) {
    final source = book.str('sourceId');
    final name = book.str('filename');
    if (source.isEmpty || name.isEmpty) continue;
    if (images.contains(ext(name)) && !book.flag('imageOnly')) continue;
    final relative = _catalogPath(book);
    if (relative.isEmpty) continue;
    if (book.flag('imageOnly')) pictures[(source, relative)] = book;
    trees.putIfAbsent(source, () => []).add({
      'name': name,
      'relative': relative,
      'record': book,
    });
  }
  final result = <String, Data>{};
  for (final tree in trees.values) {
    if (!tree.any((e) => e['record']['imageOnly'] == true)) continue;
    for (final row in folderContents(tree)) {
      final image = row['folderCover']?['record'];
      if (image is Data && image.flag('imageOnly')) {
        result[row['record']['id'] as String] = image;
      }
    }
  }
  for (final book in books) {
    if (book['jacketRelative'] == null) continue;
    final key = (
      book.str('sourceId'),
      path.posix.normalize(book.str('jacketRelative')),
    );
    if (pictures[key] case final image?) result[book.str('id')] = image;
  }
  return result;
}

// Previously saved jackets have no provenance. Treat them as user choices.
String? jacketFile(Data book, String preference) {
  if (book['cover'] == null) return null;
  final main = book.str('coverSource'), id = book.str('id');
  if (main != 'book' && main != 'folder') return '$id.cover';
  if (preference == 'illustrated') return null;
  if (main != preference &&
      book.flag(preference == 'book' ? 'hasBookCover' : 'hasFolderCover')) {
    return preference == 'book' ? '$id.book.cover' : '$id.folder.cover';
  }
  return '$id.cover';
}

Future<Data> _epubMetadata(String file, String target) => Isolate.run(
  () => withZip(file, (archive) => EpubPackage(archive).metadata(target)),
);

class Store {
  Store(this.root);
  final String root;
  Data index = {};
  Future<void> queue = Future.value();
  File file(String name) {
    if (!RegExp(r'^[A-Za-z0-9_-][A-Za-z0-9._-]*$').hasMatch(name))
      throw const FormatException('Invalid library identifier');
    return File(path.join(root, name));
  }

  Future<Data> read(String name) async {
    await queue;
    final src = file(name);
    if (!await src.exists()) return {};
    if (await src.length() > 262144)
      return Isolate.run(() => jsonDecode(src.readAsStringSync()) as Data);
    return jsonDecode(await src.readAsString()) as Data;
  }

  Future<void> load() async {
    index = await read('library.json');
    for (final name in ['books', 'tags', 'folders', 'history', 'hidden']) {
      index[name] ??= <dynamic>[];
    }
    index['prefs'] ??= <String, dynamic>{};
  }

  Future<void> put(String name, Data value) {
    final out = file(name);
    final task = queue.then((_) async {
      final staged = File(out.path + '.writing');
      if (name.endsWith('.record') &&
          (value.items('transcript').length > 300 ||
              value.items('continuousTranscript').length > 300)) {
        await Isolate.run(
          () => staged.writeAsStringSync(jsonEncode(value), flush: true),
        );
      } else {
        await staged.writeAsString(jsonEncode(value), flush: true);
      }
      await staged.rename(out.path);
    });
    queue = task.catchError((Object _) {});
    return task;
  }

  Future<void> save() => put('library.json', index);
  Future<void> record(Data b, Data state) =>
      put(b.str('id') + '.record', state);
  Future<Data> details(Data b) async {
    final data = await read(b.str('id') + '.record');
    for (final name in ['edits', 'marks', 'ink']) {
      data[name] ??= <String, dynamic>{};
    }
    return data;
  }
}

extension Catalog on NativeSession {
  Future<void> start() async {
    startupError = null;
    announce();
    try {
      final dir = await platform('bootstrap');
      store = Store(dir as String);
      await store.load();
      final saved = store.index;
      prefs = saved['prefs'];
      if (Platform.isAndroid &&
          saved.rows('books').any((b) => b['kind'] == 'audio')) {
        final positions = await platform('audioPositions');
        if (positions is Map)
          restoreAudioPositions(saved.rows('books'), positions);
      }
      if (prefs.flag('compactAlignment') &&
          await platform('getAlignmentPack') != true) {
        prefs.remove('compactAlignment');
      }
      await syncScreenAwake();
      await refreshPalette();
      for (final entry in <String, dynamic>{
        'formats': formats.toList(),
        'sort': 'recent',
        'rtl': true,
        'depth': 3,
        'shelfMode': 'Shelves',
      }.entries) {
        prefs.putIfAbsent(entry.key, () => entry.value);
      }
      prefs.putIfAbsent('automaticUpdates', () => true);
      prefs.putIfAbsent('prereleases', () => true);
      update.value = {'version': await platform('version')};
      jobs.value = saved.rows('history').toList();
      rebuildLibrary();
      ready = true;
      announce();
      final last = byId[saved['last']];
      if (prefs.flag('resume') && !prefs.flag('audioFirst') && last != null) {
        // Combined reading records the ebook ID. A recording ID belongs to the standalone player.
        await open(last, audioOnly: last['kind'] == 'audio');
      }
      final pending = books
          .where(
            (b) =>
                b['pendingTranscription'] == 'device' &&
                !b.flag('transcriptionPaused'),
          )
          .firstOrNull;
      if (pending != null &&
          speech.book == null &&
          prefs['autoSpeech'] != false)
        await speech.start(pending);
      unawaited(checkUpdate());
    } catch (e) {
      startupError =
          'Could not open your library. The old files are still intact.\n$e';
      ready = false;
      announce();
    }
  }

  void rebuildLibrary() {
    final hidden = store.index.items('hidden').toSet();
    final entries = store.index
        .rows('books')
        .where((b) => !hidden.contains(b['sourceId']))
        .toList();
    matchedJackets = existingJackets(entries);
    final matched = matchedJackets.values.toSet();
    if (!prefs.flag('showCoverImages')) entries.removeWhere(matched.contains);
    final tree = <String, Data>{};
    for (final f in store.index.rows('folders')) {
      tree[f.str('id')] = {...f, 'sourceId': f['id'], 'name': f['path']};
    }
    for (final b in entries) {
      final id = b.str('id');
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id))
        throw const FormatException('Invalid book identifier');
      final audio = b['kind'] == 'audio';
      final pos = b['displayPosition'] as Data?;
      final pages = b.integer(
        'catalogPageCount',
        pos?.integer('count') ?? b.integer('pageCount'),
      );
      b['pages'] = pages;
      b['label'] = b.flag('imageOnly') ? 'Image' : kinds[b['kind']];
      b['position'] = audio
          ? 'Audiobook · ' + clock(b.number('time'))
          : 'Page ' +
                ((pos?.integer('index') ?? b.integer('page')) + 1).toString() +
                (pages > 0 ? ' of $pages' : '');
      b['tags'] ??= <dynamic>[];
      String folder = b.str('sourceId');
      if (!tree.containsKey(folder)) folder = '';
      tree.putIfAbsent(
        '',
        () => {'id': '', 'name': 'Imported files', 'path': 'Imported files'},
      );
      final relative = _catalogPath(b);
      for (final part in relative.split('/')..removeLast()) {
        final parent = folder;
        folder = '$parent/$part';
        tree[folder] = {
          'name': part,
          'id': folder,
          'path': tree[parent]!.str('path') + '/$part',
          'parentId': parent,
        };
      }
      b['folder'] = folder;
    }
    entries.sort((a, b) {
      final order = switch (prefs['sort']) {
        'recent' =>
          b
              .integer('opened', b.integer('created'))
              .compareTo(a.integer('opened', a.integer('created'))),
        'added' => b.integer('created').compareTo(a.integer('created')),
        'added-asc' => a.integer('created').compareTo(b.integer('created')),
        'author' => natural(a.str('author'), b.str('author')),
        'author-desc' => natural(b.str('author'), a.str('author')),
        'pages' || 'pages-asc' => _comparePages(
          a.integer('pages'),
          b.integer('pages'),
          prefs['sort'] == 'pages-asc',
        ),
        'title-desc' => natural(b.str('title'), a.str('title')),
        _ => 0,
      };
      return order != 0 ? order : natural(a.str('title'), b.str('title'));
    });
    byId = {
      for (final b in matched) b.str('id'): b,
      for (final b in entries) b.str('id'): b,
    };
    library = {
      'books': entries,
      'matchedImages': matched.length,
      'folders': tree.values.toList(),
      'sorts': sorts,
      'tags': store.index['tags'],
      'formats': [
        for (final f in formats) [f, '', f.toUpperCase()],
      ],
      'settings': prefs,
    };
  }

  Future<void> changed() async {
    rebuildLibrary();
    announce();
    await store.save();
  }

  Future<String> source(Data b, [int i = 0]) async {
    final folder = b['folderFile'] as Data?;
    if (folder != null) {
      final entry = folder.items('images').isEmpty
          ? folder
          : folder.rows('images')[i];
      return await platform('document', {
        'src': folder['tree'],
        'id': entry['documentId'],
      }) as String;
    }
    if (b.items('uris').isNotEmpty) return b.items('uris')[i] as String;
    if (b['uri'] != null) return b.str('uri');
    return b.str('id') + '.$i';
  }

  Future<String> materialize(Data b, [int i = 0]) async {
    final src = await source(b, i);
    if (!src.startsWith('content://')) return store.file(src).path;
    return await platform('cache', {'src': src}) as String;
  }

  Future<List<Data>> pick(String type, {bool multiple = false}) async {
    final items = await platform('pick', {'type': type, 'multiple': multiple});
    return [for (final item in items ?? []) Map<String, dynamic>.from(item)];
  }

  // Originals stay in their source folders. Cache the two possible jackets
  // separately so switching presentation never rewrites a book or its data.
  Future<void> _addArtwork(Data book, Data row, {bool fresh = false}) async {
    final sidecar = row['folderCover'];
    if (sidecar is Data) book['jacketRelative'] = sidecar['relative'];
    bool locked() =>
        book['cover'] != null &&
        !const ['folder', 'book'].contains(book['coverSource']);
    if (locked()) return;
    if (sidecar is Data) {
      await _saveJacket(book, 'folder', (stage) async {
        // Decode at shelf resolution. A failed decode leaves the book's own
        // artwork eligible, even if the provider reported a bogus file size.
        final bytes = await platform('imageThumbnail', {'src': sidecar['uri']});
        if (bytes is Uint8List && bytes.isNotEmpty)
          await stage.writeAsBytes(bytes);
      });
    }
    if (book.flag('imageOnly') ||
        !const ['pdf', 'epub', 'manga'].contains(book['kind']))
      return;
    await _saveJacket(book, 'book', (stage) async {
      final src = await source(book);
      if (book['kind'] == 'pdf' || book.flag('loose')) {
        final data = await platform(
          book.flag('loose') ? 'imageThumbnail' : 'pdfThumbnail',
          {'src': src},
        );
        if (data is Uint8List && data.isNotEmpty)
          await stage.writeAsBytes(data);
        return;
      }
      final linked = src.startsWith('content://');
      if (linked && row.integer('size') > 64 << 20) return;
      File? temporary;
      try {
        if (linked) {
          final tmp = await platform('cacheJacketSource', {'src': src});
          if (tmp is! String ||
              !path.basename(tmp).startsWith('reader-jacket-'))
            return;
          temporary = File(tmp);
        }
        final file = temporary?.path ?? store.file(src).path;
        if (book['kind'] == 'epub') {
          final metadata = await _epubMetadata(file, stage.path);
          if (fresh) {
            metadata.remove('cover');
            book.addAll(metadata);
          }
        } else {
          final page = (await archivePages(file)).firstOrNull?.image;
          if (page != null) {
            final bytes = await archiveImage(file, page);
            if (bytes.length <= 4 << 20) await stage.writeAsBytes(bytes);
          }
        }
      } finally {
        if (temporary != null && await temporary.exists())
          await temporary.delete();
      }
    });
  }

  Future<void> _saveJacket(
    Data book,
    String origin,
    Future<void> Function(File) produce,
  ) async {
    final flag = origin == 'book' ? 'hasBookCover' : 'hasFolderCover';
    if (book.flag(flag)) return;
    final id = book.str('id'), version = book['cover'];
    final name = version == null ? '$id.cover' : '$id.$origin.cover';
    final target = store.file(name);
    final stage = store.file('$id.${uniqueId()}.jacketPart');
    try {
      if (await target.exists()) return;
      await produce(stage);
      if (!await stage.exists() ||
          await stage.length() == 0 ||
          await target.exists() ||
          book['cover'] != version)
        return;
      await stage.rename(target.path);
      if (version == null) {
        book['cover'] = 1;
        book['coverSource'] = origin;
      }
      book[flag] = true;
    } catch (e) {
      // Artwork is optional. Some malformed archives also throw RangeError
      // or TypeError when inspecting the first page.
      debugPrint('Could not read $origin artwork (${e.runtimeType})');
    } finally {
      try {
        if (await stage.exists()) await stage.delete();
      } on FileSystemException {
        // A provider or the OS may have removed the temporary file already.
      }
    }
  }

  Future<void> importItems(String op, String? id) async {
    if (importing) return;
    cancelUpdate();
    final finished = importFinished = Completer<void>();
    cancelImport = false;
    final operation = uniqueId();
    int added = 0, skipped = 0;
    try {
      final folders = store.index.rows('folders');
      Data? folder = folders.where((f) => f['id'] == id).firstOrNull;
      List<Data> selection;
      if (op == 'files') {
        selection = await pick('*/*', multiple: true);
        folder = null;
      } else {
        if (op == 'folder') {
          final tree = await platform('pick', {
            'tree': true,
            'src': folder?['tree'],
          });
          if (tree == null) return;
          folder = folders.where((f) => f['tree'] == tree).firstOrNull;
          if (folder == null) {
            folder = {
              'id': uniqueId(),
              'tree': tree,
              'path': Uri.decodeComponent((tree as String).split('/').last)
                  .replaceFirst('primary:', 'Internal storage/'),
            };
            store.index.items('folders').add(folder);
          }
          store.index.items('hidden').remove(folder['id']);
        }
        if (folder == null) return;
        selection = folderContents([
          for (final entry in await platform('scan', {'src': folder['tree']}))
            Map<String, dynamic>.from(entry),
        ]);
      }
      if (selection.isEmpty) {
        await changed();
        return;
      }
      await platform('work', {'active': true});
      importJob = operation;
      final seen = {
        for (final b in store.index.rows('books')) b.str('sourceKey'): b,
      };
      final groups = <String, List<Data>>{};
      for (final item in selection) {
        final name = item.str('name');
        if (images.contains(ext(name))) {
          final dir = path.posix.dirname(item.str('relative'));
          groups.putIfAbsent(dir, () => []).add(item);
        }
      }
      final activeFormats = prefs.items('formats');
      final rows = selection
          .where((row) => !images.contains(ext(row.str('name'))))
          .toList();
      for (final group in groups.entries) {
        group.value.sort((a, b) => natural(a.str('name'), b.str('name')));
        rows.add({
          ...group.value.first,
          'group': group.value,
          'relative': group.key,
          'name': group.value.length > 1 && group.key != '.'
              ? path.basename(group.key) + '.cbz'
              : group.value.first.str('name'),
        });
      }
      for (int i = 0; i < rows.length && !cancelImport; i++) {
        final item = rows[i], name = item.str('name');
        final key = jsonEncode([
          folder?['id'],
          item.str('relative'),
          item['group'] == null ? [] : 'images',
        ]);
        if (folder != null && seen.containsKey(key)) {
          await _addArtwork(seen[key]!, item);
          continue;
        }
        final kind = fileKind(name);
        if (kind == null ||
            !activeFormats.contains(kind == 'text' ? ext(name) : kind))
          continue;
        reportJob(operation, 'Library import', name, 100 * i / rows.length);
        try {
          final uid = uniqueId();
          final b = <String, dynamic>{
            'id': uid,
            'title': path.basenameWithoutExtension(name),
            'author': '',
            'filename': name,
            'kind': kind,
            'tags': <String>[],
            'created': DateTime.now().millisecondsSinceEpoch,
            'color': const [
              '#865643',
              '#395a50',
              '#5d506a',
              '#59653d',
              '#335b73',
              '#8f633c',
            ][store.index.items('books').length % 6],
            if (folder != null) 'sourceId': folder['id'],
            'relative': item['relative'],
            'sourceKey': key,
          };
          final files = item['group'] == null ? [item] : item.rows('group');
          if (item['group'] != null) {
            b['imageOnly'] = files.length == 1;
            b['pageCount'] = files.length;
            b['loose'] = true;
          }
          final linkFile =
              folder == null &&
              prefs.flag('linkFiles') &&
              files.length == 1 &&
              kind != 'archive';
          if (linkFile &&
              await platform('retainSource', {'src': item['uri']}) != true) {
            throw StateError(
              'This document cannot be linked. Import it as a copy.',
            );
          }
          if ((folder != null && !prefs.flag('copyFolderBooks') || linkFile) &&
              kind != 'archive') {
            if (item['group'] != null) {
              b['uris'] = files.map((f) => f.str('uri')).toList();
            } else {
              b['uri'] = item['uri'];
            }
          } else {
            for (int n = 0; n < files.length; n++) {
              await platform('copy', {'src': files[n]['uri'], 'id': '$uid.$n'});
            }
            b['parts'] = files.length;
          }
          if (kind == 'archive') {
            final children = await unpack(
              b,
              prefs.integer('depth', 3),
              activeFormats,
            );
            store.index.items('books').addAll(children);
            added += children.length;
          } else {
            await _addArtwork(b, item, fresh: true);
            store.index.items('books').add(b);
            added++;
          }
          if (added % 20 == 0) await changed();
        } catch (e) {
          skipped++;
          notice('$name · $e');
        }
      }
      if (folder != null && !cancelImport) {
        _indexFolderCovers(
          store.index.rows('books'),
          folder.str('id'),
          selection,
        );
      }
      await changed();
      reportJob(
        operation,
        'Library import',
        '$added imported · $skipped skipped',
        null,
        done: true,
      );
    } finally {
      try {
        if (importJob != null) {
          importJob = null;
          await platform('work', {'active': false});
        }
      } finally {
        importFinished = null;
        finished.complete();
        _checkWhenIdle();
      }
    }
  }

  Future<List<Data>> unpack(Data b, int depth, List allowed) async {
    final dir = store.root;
    return Isolate.run(() async {
      final file = path.join(dir, b.str('id') + '.0');
      if (await isRar(file)) return unpackRar(dir, b, depth, allowed);
      return unpackArchive(dir, b, depth, allowed);
    });
  }

  Future<void> editCatalog(String op, String? id, dynamic value) async {
    final b = byId[id];
    switch (op) {
      case 'files':
      case 'folder':
      case 'refresh':
        return importItems(op, id);
      case 'forget':
        store.index.items('hidden').add(id);
        store.index.items('folders').removeWhere((f) => f['id'] == id);
      case 'removeTag':
        if (id == null || id.isEmpty) return;
        for (final entry in store.index.rows('books')) {
          if (entry.items('tags').contains(id)) {
            entry['tags'] = entry
                .items('tags')
                .where((tag) => tag != id)
                .toList();
          }
        }
        store.index.items('tags').removeWhere((tag) => tag['name'] == id);
      case 'tag':
        final name = value['name'].toString().trim();
        if (name.isEmpty) throw const FormatException('Enter a tag name');
        if (id != name &&
            store.index
                .rows('tags')
                .any((t) => t.str('name').toLowerCase() == name.toLowerCase()))
          throw const FormatException('This tag already exists');
        for (final entry in store.index.rows('books')) {
          entry['tags'] = [
            for (final t in entry.items('tags')) t == id ? name : t,
          ];
        }
        store.index.items('tags').removeWhere((t) => t['name'] == id);
        store.index.items('tags').add(value);
      case 'listeningState':
        if (b == null ||
            b['kind'] != 'audio' ||
            value is! int ||
            value < 0 ||
            value > 2)
          return;
        // A catalog label must never seek, erase a checkpoint or affect a paired book.
        if (value == 2 && b['listeningState'] != 2 && b.number('time') > 0) {
          b['finishedOn'] = calendarDay(DateTime.now()).millisecondsSinceEpoch;
        } else if (value != 2) {
          b.remove('finishedOn');
        }
        b['listeningState'] = value;
      case 'favorite':
        b!['favorite'] = value;
      case 'save':
        for (final key in metadata.keys) {
          b![key] = key == 'catalogPageCount'
              ? int.tryParse(value[key].toString())
              : value[key];
        }
        b!['tags'] = value['tags']
            .toString()
            .split(',')
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toSet()
            .toList();
        b['favorite'] = value['favorite'];
      case 'changeCover':
        final file = (await pick('image/*')).firstOrNull;
        if (file == null) return;
        final stagingName = '$id.${uniqueId()}.newCover';
        final pendingCover = store.file(stagingName);
        try {
          await platform('copy', {'src': file['uri'], 'id': stagingName});
          if (!await _requestConfirmation(
            'Replace cover?',
            b!.str('title'),
            'Replace cover',
            preview: pendingCover.path,
          ))
            return;
          if (byId[id] != b) return;
          await pendingCover.rename(store.file('$id.cover').path);
        } finally {
          if (await pendingCover.exists()) await pendingCover.delete();
        }
        await ResizeImage.resizeIfNeeded(
          216,
          null,
          FileImage(store.file('$id.cover')),
        ).evict();
        b['coverSource'] = 'manual';
        b['cover'] = b.integer('cover') + 1;
      case 'link':
        if (b == null || b['kind'] != 'audio' || b['link'] == value) return;
        if (value != null && (byId[value] == null || !canNarrate(byId[value]!)))
          return;
        final details = await stateOf(b);
        if (b['link'] != null)
          details.putIfAbsent('links', () => <String, dynamic>{})[b['link']] =
              details['ebookLink'];
        b['link'] = value;
        details['ebookLink'] = value == null
            ? null
            : details['links']?[value] ?? {'bookId': value};
        await store.record(b, details);
        if (reading &&
            (current == b || sound == b || current?['id'] == value)) {
          if (value == null && linked && sound == b && current != null) {
            final book = current!;
            final token = generation;
            await media('stop');
            if (generation == token) await open(book);
          } else {
            await open(b);
          }
        }
      case 'unhide':
        if (b == null) return;
        b.remove('readingHidden');
        if (store.index['last'] == null && recent.firstOrNull == b)
          store.index['last'] = id;
      case 'hide':
        b!['readingHidden'] = true;
        if (store.index['last'] == id) store.index.remove('last');
      case 'reset':
        if (b == null ||
            !await confirmAction(
              b['kind'] == 'audio'
                  ? 'Reset listening position?'
                  : 'Reset reading position?',
              '${b.str('title')} · ${_formatOf(b)} · ${_positionOf(b)}\n\nThis title will reopen at the beginning. Bookmarks, annotations and timings stay in place.',
              'Reset position',
            ))
          return;
        b.remove('listeningState');
        b.remove('finishedOn');
        b.remove('displayPosition');
        b.addAll({'page': 0, 'pageOffset': 0, 'time': 0});
        if (sound == b) media('stop');
        await platform('resetTime', {'id': id});
      case 'remove':
        if (b == null ||
            !await confirmAction(
              'Remove ${b.str('title')}?',
              '${_formatOf(b)} · ${b.str('filename')}\n\nThis removes the library entry, local notes and edits. ${_linkedSource(b) ? 'The original file stays in place.' : 'The private copy in this app will be deleted.'}',
              'Remove item',
            ))
          return;
        if (sound == b) media('stop');
        if (speech.book == b) await speech.stop();
        store.index.items('books').removeWhere((item) => item['id'] == id);
        for (final entry in store.index.rows('books')) {
          if (entry['link'] == id) entry.remove('link');
        }
        await changed();
        await for (final f in Directory(store.root).list()) {
          if (f is File && path.basename(f.path).startsWith('$id.'))
            await f.delete();
        }
        return;
    }
    await changed();
  }
}

List<Data> unpackArchive(String dir, Data parent, int depth, List allowed) {
  final file = File(path.join(dir, parent.str('id') + '.0'));
  final found = withZip(file.path, (zip) {
    final items = zip.files
        .where((f) => f.isFile && !f.name.startsWith('__MACOSX/'))
        .toList();
    if (items.any((f) => f.size > 512 << 20) ||
        items.fold<int>(0, (n, f) => n + f.size) > 2 << 30)
      throw const FormatException('Archive exceeds import limit');
    if (items.any((f) => images.contains(ext(f.name))) &&
        !items.any(
          (f) => ['audio', 'text', 'epub', 'pdf'].contains(fileKind(f.name)),
        )) {
      return <Data>[
        {...parent, 'kind': 'manga'},
      ];
    }
    final result = <Data>[];
    for (final f in items) {
      final k = fileKind(f.name);
      if (k == null ||
          !allowed.contains(k == 'text' ? ext(f.name) : k) ||
          k == 'archive' && depth <= 0)
        continue;
      final id = uniqueId(), output = OutputFileStream(path.join(dir, '$id.0'));
      try {
        f.writeContent(output);
      } finally {
        output.closeSync();
      }
      final b = <String, dynamic>{
        ...parent,
        'id': id,
        'kind': k,
        'filename': path.posix.basename(f.name),
        'title': path.posix.basenameWithoutExtension(f.name),
        'relative': f.name,
        'parts': 1,
      };
      if (k == 'archive') {
        result.addAll(unpackArchive(dir, b, depth - 1, allowed));
      } else {
        result.add(b);
      }
    }
    return result;
  });
  if (found.isEmpty) throw const FormatException('No supported files');
  if (found.first['id'] != parent['id']) file.deleteSync();
  return found;
}

Future<bool> isRar(String file) async {
  final src = await arc.FileByteSource.open(file);
  try {
    return await const RarFormat().matches(src);
  } finally {
    await src.close();
  }
}

Future<T> withRar<T>(
  String file,
  Future<T> Function(arc.ArchiveReader) read,
) async {
  final src = await arc.FileByteSource.open(file);
  try {
    final archive = await const RarFormat().createReader(
      src,
      const arc.ArchiveReadOptions(
        maxEntrySize: 128 << 20,
        maxEntryCount: 50000,
        maxContainerDecodeSize: 256 << 20,
      ),
    );
    try {
      return await read(archive);
    } finally {
      await archive.close();
    }
  } finally {
    await src.close();
  }
}

Future<List<Data>> unpackRar(
  String dir,
  Data parent,
  int depth,
  List allowed,
) async {
  final file = File(path.join(dir, parent.str('id') + '.0'));
  final items = await withRar(file.path, (archive) async {
    final docs = archive.entries.where(
      (e) =>
          e.isFile && fileKind(e.path) != null && !images.contains(ext(e.path)),
    );
    if (docs.isEmpty &&
        archive.entries.any((e) => images.contains(ext(e.path)))) {
      return <Data>[
        {...parent, 'kind': 'manga'},
      ];
    }
    final result = <Data>[];
    for (final e in docs) {
      final k = fileKind(e.path);
      if (!allowed.contains(k == 'text' ? ext(e.path) : k) ||
          k == 'archive' && depth <= 0)
        continue;
      final id = uniqueId(), dest = File(path.join(dir, '$id.0'));
      await archive.openRead(e).cast<List<int>>().pipe(dest.openWrite());
      final b = <String, dynamic>{
        ...parent,
        'id': id,
        'kind': k,
        'filename': path.posix.basename(e.path),
        'title': path.posix.basenameWithoutExtension(e.path),
        'relative': e.path,
        'parts': 1,
      };
      if (k == 'archive') {
        result.addAll(
          await isRar(dest.path)
              ? await unpackRar(dir, b, depth - 1, allowed)
              : unpackArchive(dir, b, depth - 1, allowed),
        );
      } else {
        result.add(b);
      }
    }
    return result;
  });
  if (items.isEmpty) throw const FormatException('No supported files');
  if (items.first['id'] != parent['id']) await file.delete();
  return items;
}

// A cold start can follow a pause while the library was already in the foreground.
// The native clock is newer than the last library edit. Never move a text page.
void restoreAudioPositions(List<Data> books, Map positions) {
  for (final b in books) {
    if (b['kind'] != 'audio') continue;
    final ms = positions[b['id']];
    if (ms is! int || ms < 0) continue;
    final duration = b.number('duration');
    b['time'] = duration > 0 ? math.min(ms / 1000, duration) : ms / 1000;
  }
}
