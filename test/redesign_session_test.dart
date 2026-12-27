import 'dart:io';

import 'package:alessandria/main.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReviewSession extends NativeSession {
  final prepared = <Data>[];
  @override
  Future<dynamic> platform(String op, [Data args = const {}]) async {
    switch (op) {
      case 'audioChapters':
        return [
          {'start': 0.0, 'title': 'Part I'},
          {'start': 321.0, 'title': 'Part II'},
        ];
      case 'prepare':
        prepared.add(args);
      case 'pick':
        return [
          {'uri': 'content://fixture/replacement.png'},
        ];
      case 'copy':
        await store.file(args.str('id')).writeAsString('replacement');
      default:
        throw StateError('Unexpected platform call $op');
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _ReviewSession s;
  late Data book, audio;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('alessandria-ui-');
    s = _ReviewSession()..store = Store(dir.path);
    addTearDown(() async {
      s.dispose();
      await s.store.queue;
      await dir.delete(recursive: true);
    });
    await s.store.load();
    book = {
      'id': 'book',
      'kind': 'epub',
      'title': 'Example',
      'page': 16,
      'pageCount': 25,
      'opened': 100,
      'cover': 1,
    };
    audio = {
      'id': 'audio',
      'kind': 'audio',
      'title': 'Recording',
      'link': 'book',
      'time': 121.25,
      'duration': 600,
    };
    s.store.index.items('books').addAll([
      book,
      audio,
      <String, dynamic>{
        'id': 'short',
        'title': 'Short',
        'kind': 'pdf',
        'pageCount': 4,
      },
    ]);
    s.prefs = {'autoSpeech': false};
    s.rebuildLibrary();
  });
  test(
    'opening a linked recording in the player leaves the ebook untouched',
    () async {
      final notes = <String, dynamic>{
        'marks': {'2:16': true},
        'edits': {'2': 'a local edit'},
        'ink': {'2': []},
      };
      await s.store.record(book, notes);
      await s.dispatch('player', 'audio', null);
      expect(s.prepared.single['time'], 121250);
      expect(s.audio.value.rows('chapters').last['start'], 321.0);
      expect(s.reader['kind'], 'audio');
      expect(s.playerRecording, 'audio');
      expect(s.reader['ready'], true);
      expect(s.current, same(audio));
      expect(audio['link'], 'book');
      expect(book['page'], 16);
      expect(book['opened'], 100);
      expect(await s.store.details(book), notes);
    },
  );
  test(
    'dismissing a cover preview leaves the old file and no staged copy',
    () async {
      final original = s.store.file('book.cover');
      await original.writeAsString('original');
      Data? prompt;
      s.onPrompt = (name, data) {
        prompt = data;
        s.send('confirm', id: data.str('key'), value: false);
      };
      await s.editCatalog('changeCover', 'book', null);
      expect(prompt?['title'], 'Replace cover?');
      expect(File(prompt!.str('preview')).existsSync(), false);
      expect(await original.readAsString(), 'original');
      expect(book['cover'], 1);
    },
  );
  test(
    'Removing a tag preserves other tags, links and both positions',
    () async {
      s.store.index.items('tags').add(<String, dynamic>{'name': 'Test'});
      book['tags'] = ['Test', 'Keep'];
      audio['tags'] = ['Test'];
      await s.editCatalog('removeTag', 'Test', null);
      expect(book.items('tags'), ['Keep']);
      expect(audio.items('tags'), isEmpty);
      expect(
        s.store.index.rows('tags').any((tag) => tag.str('name') == 'Test'),
        isFalse,
      );
      expect(audio['link'], 'book');
      expect(audio['time'], 121.25);
      expect(book['page'], 16);
      expect(s.books, hasLength(3));
    },
  );
  test('catalog status preserves the audio point and the book page', () async {
    for (final n in [2, 0, 1]) {
      await s.editCatalog('listeningState', 'audio', n);
      expect(audio['listeningState'], n);
      expect(audio['time'], 121.25);
      expect(book['page'], 16);
    }
  });
  test('hiding and restoring a title keeps its saved page', () async {
    await s.editCatalog('hide', 'book', null);
    expect(s.recent, isEmpty);
    await s.editCatalog('unhide', 'book', null);
    expect(s.recent.single['page'], 16);
    expect(s.byId.keys, containsAll(['book', 'audio', 'short']));
  });
  test('both page count orders put unknown lengths last', () {
    s.prefs['sort'] = 'pages-asc';
    s.rebuildLibrary();
    expect(s.books.map((b) => b['id']), ['short', 'book', 'audio']);
    s.prefs['sort'] = 'pages';
    s.rebuildLibrary();
    expect(s.books.map((b) => b['id']), ['book', 'short', 'audio']);
  });
}
