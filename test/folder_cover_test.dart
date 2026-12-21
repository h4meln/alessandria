import 'dart:io';

import 'package:alessandria/main.dart';
import 'package:flutter_test/flutter_test.dart';

Data entry(String relative) => {
  'relative': relative,
  'name': relative.split('/').last,
  'uri': 'content://fixture/$relative',
};

class FolderSession extends NativeSession {
  List<Data> selectedFiles = [];
  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    if (op == 'scan' || op == 'pick') return selectedFiles;
    if (op == 'copy')
      await store.file(args.str('id')).writeAsString(args.str('src'));
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
