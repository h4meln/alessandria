import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:alessandria/main.dart';
import 'package:flutter_test/flutter_test.dart';

Data entry(String relative) => {
  'relative': relative,
  'name': relative.split('/').last,
  'uri': 'content://fixture/$relative',
};

class FolderSession extends NativeSession {
  List<Data> selectedFiles = [];
  Uint8List? pdf;
  bool badImage = false;
  List<int>? epub;
  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    if (op == 'scan' || op == 'pick') return selectedFiles;
    if (op == 'pdfThumbnail') return pdf;
    if (op == 'imageThumbnail') {
      if (badImage) throw RangeError('Corrupt image');
      return Uint8List.fromList(args.str('src').codeUnits);
    }
    if (op == 'cacheJacketSource' && epub != null) {
      final tmp = store.file('reader-jacket-test.cache');
      await tmp.writeAsBytes(epub!);
      return tmp.path;
    }
    if (op == 'copy')
      await store.file(args.str('id')).writeAsString(args.str('src'));
    return null;
  }
}

Future<FolderSession> testFolder() async {
  final dir = await Directory.systemTemp.createTemp('reader-folder-cases');
  final s = FolderSession()..store = Store(dir.path);
  addTearDown(() async {
    await s.store.queue;
    await dir.delete(recursive: true);
  });
  addTearDown(s.dispose);
  await s.store.load();
  s.prefs = {
    'formats': ['pdf', 'epub', 'manga', 'audio'],
  };
  s.store.index.items('folders').add(<String, dynamic>{
    'id': 'tree',
    'path': 'Library',
    'tree': 'content://fixture',
  });
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'an old library pairs sibling images at startup without a rescan',
    () async {
      final s = await testFolder();
      final book = <String, dynamic>{
        'sourceId': 'tree',
        'id': 'book',
        'kind': 'epub',
        'filename': 'Novel.epub',
        'relative': 'N/Novel.epub',
        'opened': 9,
      };
      final pic = <String, dynamic>{
        'sourceId': 'tree',
        'id': 'art',
        'imageOnly': true,
        'kind': 'manga',
        'filename': 'Novel.jpg',
        'relative': 'N',
        'opened': 12,
        'favorite': true,
        'tags': ['red'],
      };
      final other = <String, dynamic>{
        ...pic,
        'sourceId': 'other',
        'id': 'other-art',
      };
      s.store.index.items('books').addAll([book, pic, other]);
      s.rebuildLibrary();
      expect(s.matchedJackets['book'], same(pic));
      expect(s.books, containsAll([book, other]));
      expect(s.books, hasLength(2));
      expect(s.byId['art'], same(pic));
      expect(s.recent, contains(book));
      s.setPref('showCoverImages', true);
      expect(s.books, hasLength(3));
      expect(pic['tags'], ['red']);
      expect(pic['opened'], 12);
      expect(pic.flag('favorite'), isTrue);
    },
  );
  test(
    'Dune volumes, Italian sidecars, multi-format siblings and ambiguous art',
    () {
      final rows = folderContents([
        for (final name in [
          'Dune/01 - Dune.epub',
          'Dune/01 - Dune.m4b',
          'Dune/02. Messiah.pdf',
          'Dune/Copertine/Dune (cover).jpg',
          'Dune/Copertine/Copertina_Messiah.webp',
          'Dune/cover.jpg',
          'Dune/map.jpg',
          'Other/01 - Dune.epub',
          'Other/02 - Dune.epub',
          'Other/Dune.jpg',
          'Other/Dune/map.webp',
          'Art/Book.pdf',
          'Art/Book.jpg',
          'Art/Book.png',
          'Art/Comic/001.png',
          'Art/Comic/002.png',
          'Art/Comic/cover.jpg',
          'Last/Libro.epub',
          'Last/Libro.epub.png',
          'Last/001.jpg',
        ])
          entry(name),
      ]);
      final map = {for (final row in rows) row['relative']: row};
      for (final key in ['Dune/01 - Dune.epub', 'Dune/01 - Dune.m4b']) {
        expect(map[key]!['folderCover']['name'], 'Dune (cover).jpg');
      }
      expect(
        map['Dune/02. Messiah.pdf']!['folderCover']['name'],
        'Copertina_Messiah.webp',
      );
      expect(map['Last/Libro.epub']!['folderCover']['name'], 'Libro.epub.png');
      expect(
        map.keys,
        containsAll([
          'Dune/cover.jpg',
          'Dune/map.jpg',
          'Other/Dune.jpg',
          'Other/Dune/map.webp',
          'Art/Book.jpg',
          'Art/Book.png',
          'Art/Comic/001.png',
          'Art/Comic/002.png',
          'Art/Comic/cover.jpg',
          'Last/001.jpg',
        ]),
      );
    },
  );

  test(
    'a fresh scan keeps covers hidden until enabled, with one entry per file',
    () async {
      final s = await testFolder();
      s.selectedFiles = [
        entry('Both/Story.pdf'),
        entry('Both/Story.mp3'),
        entry('Both/cover.jpg'),
        entry('Both/Map.jpg'),
        entry('Shelf/First.pdf'),
        entry('Shelf/Second.epub'),
        entry('Shelf/Covers/First.jpg'),
        entry('Shelf/Covers/Second.png'),
      ];
      await s.importItems('refresh', 'tree');
      expect(s.prefs.flag('showCoverImages'), isFalse);
      expect(s.library.integer('matchedImages'), 3);
      expect(
        s.books.where((b) => b.flag('imageOnly')).single['filename'],
        'Map.jpg',
      );
      final count = s.books.length;
      final folders = s.store.index.rows('folders');
      s.setPref('showCoverImages', true);
      expect(s.books, hasLength(count + 3));
      final cover = s.books.singleWhere((b) => b['filename'] == 'cover.jpg');
      expect(await s.source(cover), 'content://fixture/Both/cover.jpg');
      cover['tags'] = ['original'];
      cover['opened'] = 43;
      await s.importItems('refresh', 'tree');
      expect(s.books, hasLength(count + 3));
      expect(
        s.books.singleWhere((b) => b['filename'] == 'cover.jpg'),
        same(cover),
      );
      s.setPref('showCoverImages', false);
      expect(s.recent, isNot(contains(cover)));
      expect(s.books, hasLength(count));
      expect(s.byId[cover['id']], same(cover));
      expect(
        s.matchedJackets.values.where((b) => identical(b, cover)),
        hasLength(2),
      );
      expect(folders.single['tree'], 'content://fixture');
      s.setPref('showCoverImages', true);
      expect(cover['tags'], ['original']);
      expect(cover['opened'], 43);
    },
  );

  test(
    'opened jackets collapse without losing history or access to the original',
    () async {
      final s = await testFolder();
      s.selectedFiles = [entry('Dune/Dune.jpg')];
      await s.importItems('refresh', 'tree');
      final original = s.books.single;
      expect(original.flag('imageOnly'), isTrue);
      s.selectedFiles.add(entry('Dune/01 - Dune.pdf'));
      await s.importItems('refresh', 'tree');
      expect(s.library.integer('matchedImages'), 1);
      expect(s.books.single['kind'], 'pdf');
      expect(s.store.index.items('books'), hasLength(2));
      s.setPref('showCoverImages', true);
      expect(s.byId[original['id']], same(original));
      original['opened'] = 33;
      s.store.index['last'] = original['id'];
      s.setPref('showCoverImages', false);
      expect(s.books.single['kind'], 'pdf');
      expect(s.matchedJackets[s.books.single['id']], same(original));
      expect(original['opened'], 33);
      expect(s.byId[original['id']], same(original));
      expect(s.store.index.rows('folders').single['tree'], 'content://fixture');
    },
  );

  test('folder and embedded jacket switch without overwriting existing files or reading progress', () async {
    final s = await testFolder();
    s.pdf = Uint8List.fromList([11, 12, 13]);
    s.selectedFiles = [entry('Dune.pdf'), entry('Dune - Cover.png')];
    await s.importItems('refresh', 'tree');
    final b = s.books.single;
    b['page'] = 8;
    b['opened'] = 45;
    final id = b['id'];
    expect(jacketFile(b, 'book'), '$id.book.cover');
    expect(jacketFile(b, 'folder'), '$id.cover');
    expect(jacketFile(b, 'illustrated'), isNull);
    expect(
      await s.store.file('$id.cover').readAsString(),
      'content://fixture/Dune - Cover.png',
    );
    expect(await s.store.file('$id.book.cover').readAsBytes(), [11, 12, 13]);
    b['coverSource'] = 'manual';
    for (final source in ['folder', 'book', 'illustrated']) {
      s.setPref('jacketSource', source);
      expect(jacketFile(b, source), '$id.cover');
    }
    await s.importItems('refresh', 'tree');
    expect(b['page'], 8);
    expect(b['opened'], 45);
    expect(b['uri'], 'content://fixture/Dune.pdf');
    expect(jacketFile({'id': 'old', 'cover': 1}, 'illustrated'), 'old.cover');
  });

  test(
    'unreadable sidecar falls back to the book page and can be retried',
    () async {
      final s = await testFolder();
      s.badImage = true;
      s.pdf = Uint8List.fromList([21, 22, 23]);
      s.selectedFiles = [entry('Moon.pdf'), entry('Moon.png')];
      await s.importItems('refresh', 'tree');
      final b = s.books.single;
      final id = b['id'];
      expect(b['coverSource'], 'book');
      expect(jacketFile(b, 'folder'), '$id.cover');
      expect(await s.store.file('$id.cover').readAsBytes(), [21, 22, 23]);
      s.badImage = false;
      await s.importItems('refresh', 'tree');
      expect(jacketFile(b, 'folder'), '$id.folder.cover');
      expect(jacketFile(b, 'book'), '$id.cover');
      expect(s.books.single['id'], id);
    },
  );

  test('linked EPUB discovers first-page artwork without renaming an existing title', () async {
    final s = await testFolder();
    s.selectedFiles = [entry('First.epub')];
    final volume = Archive();
    void add(String file, String value) =>
        volume.addFile(ArchiveFile.string(file, value));
    add(
      'META-INF/container.xml',
      '<container><rootfile full-path="package.opf"/></container>',
    );
    add(
      'package.opf',
      '<package><metadata><title>First title</title></metadata><manifest><item id="a" href="a.xhtml"/></manifest><spine><itemref idref="a"/></spine></package>',
    );
    add('a.xhtml', '<html><body><img src="first.png"></body></html>');
    add('first.png', 'art');
    s.epub = ZipEncoder().encode(volume);
    await s.importItems('refresh', 'tree');
    final b = s.books.single;
    expect(b['title'], 'First title');
    expect(b['uri'], 'content://fixture/First.epub');
    expect(await s.store.file(jacketFile(b, 'book')!).readAsString(), 'art');
    expect(await s.store.file('reader-jacket-test.cache').exists(), false);
    b['title'] = 'My title';
    await s.importItems('refresh', 'tree');
    expect(s.books.single['title'], 'My title');
  });

  test(
    'folder covers stay with the correct title and never consume comic pages',
    () {
      final rows = folderContents([
        for (final name in [
          'a/Book.epub',
          'a/Book.MP3',
          'a/Cover.JPG',
          'a/map.jpg',
          'b/One.pdf',
          'b/Two.epub',
          'b/ONE.cover.png',
          'b/cover.jpg',
          'c/cover.jpg',
          'c/001.jpg',
        ])
          entry(name),
      ]);
      final files = {for (final row in rows) row['relative']: row};
      expect(files.containsKey('a/Cover.JPG'), isFalse);
      for (final item in ['a/Book.epub', 'a/Book.MP3']) {
        expect(files[item]!['folderCover']['name'], 'Cover.JPG');
      }
      expect(files.containsKey('a/map.jpg'), isTrue);
      expect(files['b/One.pdf']!['folderCover']['name'], 'ONE.cover.png');
      expect(files['b/Two.epub']!['folderCover'], isNull);
      expect(
        files.keys,
        containsAll(['b/cover.jpg', 'c/cover.jpg', 'c/001.jpg']),
      );
    },
  );
  test(
    'refresh finds artwork with image imports off and preserves chosen covers',
    () async {
      final dir = await Directory.systemTemp.createTemp('reader-folder-test');
      final s = FolderSession()..store = Store(dir.path);
      addTearDown(() async {
        await s.store.queue;
        await dir.delete(recursive: true);
      });
      addTearDown(s.dispose);
      await s.store.load();
      s.prefs = {
        'formats': ['pdf'],
      };
      s.store.index.items('folders').add(<String, dynamic>{
        'id': 'tree',
        'path': 'Library',
        'tree': 'content://fixture',
      });
      s.selectedFiles = [entry('Novel.pdf')];
      await s.importItems('refresh', 'tree');
      final b = s.books.single;
      expect(b['cover'], isNull);
      s.selectedFiles.add(entry('cover.jpg'));
      await s.importItems('refresh', 'tree');
      final art = s.store.file('${b['id']}.cover');
      expect(await art.readAsString(), 'content://fixture/cover.jpg');
      expect(s.books.single['cover'], isNotNull);
      await art.writeAsString('chosen');
      s.prefs['formats'] = ['pdf', 'manga'];
      await s.importItems('refresh', 'tree');
      expect(s.books, hasLength(1));
      s.selectedFiles = [entry('Novel.jpg')];
      await s.importItems('files', null);
      expect(s.books, hasLength(2));
      expect(await art.readAsString(), 'chosen');
    },
  );
}
