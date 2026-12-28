import 'package:alessandria/listening_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 1, 7);
  ListeningSample play(
    String id,
    DateTime day,
    int minutes, {
    int speed = 1,
    bool finished = false,
  }) => ListeningSample(
    id,
    day,
    day.add(Duration(minutes: minutes)),
    minutes * minuteMs,
    minutes * minuteMs * speed,
    finished,
  );
  test(
    'Playback respects the recorded offset, midnight and the week boundary',
    () {
      final at = DateTime.utc(2026, 1, 4, 22, 30).millisecondsSinceEpoch;
      final row = ListeningSample.fromRow([
        'b',
        at,
        at + hourMs,
        hourMs,
        hourMs,
        2 * hourMs,
        true,
      ]);
      final v = ListeningStats([row], date: now, period: ListeningPeriod.week);
      expect(v.bars, [30 * minuteMs, 0, 0, 0, 0, 0, 0]);
      expect(v.hours[0], 30 * minuteMs);
      expect(v.earlier, isTrue);
      expect(v.speed, 2);
      expect(v.saved, 30 * minuteMs);
      expect(v.finished.single.key, 'b');
      final last = ListeningStats(
        [row],
        date: now,
        period: ListeningPeriod.week,
        back: 1,
      );
      expect(last.hours[23], 30 * minuteMs);
      expect(last.finished, isEmpty);
      final sun = ListeningStats(
        [row],
        date: now,
        period: ListeningPeriod.week,
        weekStartsOn: 7,
      );
      expect(sun.listened, hourMs);
      expect(sun.activeDays, 2);
      expect(sun.bestStreak, 2);
    },
  );
  test(
    'Month, year and all time group real minutes, days and unique finishes',
    () {
      final rows = [
        play('a', DateTime.utc(2025, 12, 25), 30),
        play('b', DateTime.utc(2026, 1, 4, 6), 40, finished: true),
        play('b', DateTime.utc(2026, 1, 5, 12), 60, finished: true),
        play('a', DateTime.utc(2026, 1, 6, 16, 30), 60, speed: 2),
      ];
      final v = ListeningStats(
        rows,
        date: now,
        period: ListeningPeriod.month,
        marked: {'a': now, 'c': now},
      );
      expect(v.parts, [40 * minuteMs, 90 * minuteMs, 30 * minuteMs, 0]);
      expect(v.bars.length, 31);
      expect(v.titles.first.key, 'b');
      expect(v.streak, 3);
      expect(v.bestStreak, 3);
      expect(v.saved, hourMs);
      expect(v.finished.map((e) => e.key), ['a', 'b']);
      expect(v.estimate(190 * minuteMs), DateTime.utc(2026, 1, 20));
      expect(v.estimate(2000 * minuteMs), isNull);
      final year = ListeningStats(
        rows,
        date: now,
        period: ListeningPeriod.year,
      );
      expect(year.bars.length, 12);
      expect(year.bars.first, 160 * minuteMs);
      final all = ListeningStats(rows, date: now, period: ListeningPeriod.all);
      expect(all.bars, isEmpty);
      expect(all.listened, 190 * minuteMs);
      expect(all.earlier, isFalse);
    },
  );
  test(
    'Current period compares the same elapsed days, and gaps reset streaks',
    () {
      final rows = [
        play('x', DateTime.utc(2025, 12, 29), 20),
        play('x', DateTime.utc(2026, 1, 4), 50),
        play('y', now, 90),
      ];
      final v = ListeningStats(rows, date: now, period: ListeningPeriod.week);
      expect(v.change, 70 * minuteMs);
      expect(v.streak, 1);
      expect(v.activeDays, 1);
      expect(v.longest, 90 * minuteMs);
    },
  );
  test('Empty and leap months use calendar length without invented totals', () {
    final v = ListeningStats(
      [],
      date: DateTime.utc(2024, 2, 28),
      period: ListeningPeriod.month,
    );
    expect(v.listened, 0);
    expect(v.bars.length, 29);
    expect(v.first, isNull);
    expect(v.change, isNull);
    expect(v.estimate(hourMs), isNull);
  });
}
