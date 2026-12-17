import 'package:alessandria/narration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final words = List.generate(40, (i) => 'term${100 + i}');
  final text = words.join(' ');
  String wordAt(int i) => words[i];
  Row cue(int i, int t) => {
    'offset': i * 8,
    'word': words[i],
    'start': t / 1000,
  };
  Narration initial() => Narration.build(
    [text],
    20000,
    [],
    {
      'spokenWordCorrections': [cue(2, 1000), cue(14, 7000), cue(38, 19000)],
    },
    [],
  );
  final anchors = [
    for (int i = 9; i <= 20; i++)
      if (i != 12) cue(i, i * 500 + 120),
  ];
  test('a forced passage is local and preserves prior corrections', () {
    final n = initial(), original = initial();
    expect(n.refine(anchors, wordAt, 20000), isTrue);
    expect(n.times[14], 7000);
    expect(n.hasEvidenceNear(7000, 100), isTrue);
    expect(n.hasEvidenceNear(15000, 50), isFalse);
    expect(n.hasEvidenceNear(18950, 50), isTrue);
    expect(n.rank[14], 10);
    expect(n.times[10], 5120);
    expect(n.rank[12], lessThan(2));
    expect(n.times[12], 6120);
    expect(n.times.take(7), original.times.take(7));
    expect(n.times.skip(24), original.times.skip(24));
    expect(n.evidence, [2, 9, 10, 11, 13, 14, 15, 16, 17, 18, 19, 20, 38]);
    for (int i = 1; i < n.times.length; i++) {
      expect(n.times[i], greaterThan(n.times[i - 1]));
    }
    expect(n.following(5500, selected: 11, selectedAt: 5500), 11);
    expect(n.following(5630), 11);
    expect(n.refine(anchors, wordAt, 20000), isFalse);
    expect(n.evidence.toSet().length, n.evidence.length);
    expect(initial().rank[10], 0);
  });
  test(
    'reject stale text, crossing clocks and incomplete results atomically',
    () {
      final n = initial(), original = initial();
      for (final window in [
        anchors.take(5).toList(),
        [...anchors]..[3] = {...anchors[3], 'word': 'missing'},
        [...anchors]..[3] = {...anchors[3], 'offset': -1},
        [...anchors]
          ..[3] = cue(13, 7010)
          ..[4] = cue(14, 7200),
        [...anchors]..[2] = cue(11, 4800),
        [...anchors]..last = cue(20, 20100),
      ]) {
        expect(n.refine(window, wordAt, 20000), isFalse);
        expect(n.times, original.times);
        expect(n.rank, original.rank);
        expect(n.evidence, original.evidence);
      }
    },
  );
  test('overlapping windows keep a continuous word clock', () {
    final n = initial();
    expect(n.refine(anchors, wordAt, 20000), isTrue);
    expect(
      n.refine(
        [for (int i = 17; i < 28; i++) cue(i, i * 500 - 60)],
        wordAt,
        20000,
      ),
      isTrue,
    );
    expect(n.times[20], 10120);
    expect(n.times[21], 10440);
    expect(
      n.evidence.where((i) => i >= 17 && i < 28),
      orderedEquals(List.generate(11, (i) => i + 17)),
    );
    expect(n.following(10460), 21);
  });
}
