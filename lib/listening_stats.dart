import 'dart:math' as math;

enum ListeningPeriod { week, month, year, all }

// UTC here represents calendar labels, not instants. Retain the offset at
// playback so a trip or a daylight saving transition cannot move old bars.
DateTime calendarDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);
const minuteMs = 60000, hourMs = 60 * minuteMs;
DateTime _monday(DateTime d) => d.subtract(Duration(days: d.weekday - 1));

class ListeningSample {
  ListeningSample(
    this.id,
    this.start,
    this.end,
    this.heard,
    this.audio,
    this.finished,
  );
  final String id;
  final DateTime start, end;
  final int heard, audio;
  final bool finished;
  factory ListeningSample.fromRow(List row) {
    DateTime at(int i) =>
        DateTime.fromMillisecondsSinceEpoch(row[i] + row[3], isUtc: true);
    return ListeningSample(row[0], at(1), at(2), row[4], row[5], row[6]);
  }
}

class ListeningStats {
  ListeningStats(
    List<ListeningSample> samples, {
    required DateTime date,
    required this.period,
    this.back = 0,
    int weekStartsOn = DateTime.monday,
    Map<String, DateTime> marked = const {},
  }) : today = calendarDay(date) {
    final byDay = <DateTime, int>{};
    final perBook = <String, int>{};
    final completed = <String, DateTime>{};
    DateTime? initial;
    for (final sample in samples) {
      final day = calendarDay(sample.start);
      if (sample.heard > 0 &&
          !day.isAfter(today) &&
          (initial == null || day.isBefore(initial)))
        initial = day;
    }
    first = initial;
    final weekAnchor = today.subtract(
      Duration(days: (today.weekday - weekStartsOn) % 7),
    );
    DateTime boundary(int offset) => switch (period) {
      ListeningPeriod.week => weekAnchor.subtract(Duration(days: offset * 7)),
      ListeningPeriod.month => DateTime.utc(today.year, today.month - offset),
      ListeningPeriod.year => DateTime.utc(today.year - offset),
      ListeningPeriod.all => first ?? today,
    };
    start = boundary(back);
    end = period == ListeningPeriod.all
        ? today.add(const Duration(days: 1))
        : boundary(back - 1);
    bool includes(DateTime day) => !day.isBefore(start) && day.isBefore(end);
    final bucketCount = switch (period) {
      ListeningPeriod.all => 0,
      ListeningPeriod.year => 12,
      _ => end.difference(start).inDays,
    };
    bars = List.filled(bucketCount, 0);
    void finish(String id, DateTime when) {
      final day = calendarDay(when);
      if (includes(day) &&
          !day.isAfter(today) &&
          (completed[id] == null || completed[id]!.isBefore(day)))
        completed[id] = day;
    }

    for (final s in samples) {
      if (s.heard <= 0 || calendarDay(s.start).isAfter(today)) continue;
      if (s.finished) finish(s.id, s.end);
      int at = s.start.millisecondsSinceEpoch;
      final end = math.max(at + 1, s.end.millisecondsSinceEpoch);
      final total = end - at;
      int remaining = s.heard;
      while (at < end) {
        final stamp = DateTime.fromMillisecondsSinceEpoch(at, isUtc: true);
        final day = calendarDay(stamp);
        final until = math.min(end, (at ~/ hourMs + 1) * hourMs);
        final amount = until == end
            ? remaining
            : s.heard * (until - at) ~/ total;
        remaining -= amount;
        at = until;
        if (amount <= 0 || day.isAfter(today)) continue;
        byDay.update(day, (n) => n + amount, ifAbsent: () => amount);
        if (includes(day)) {
          perBook[s.id] = (perBook[s.id] ?? 0) + amount;
          hours[stamp.hour] += amount;
          if (day.weekday <= 5) workHours[stamp.hour] += amount;
          if (s.audio > 0) {
            audio += (s.audio * amount / s.heard).round();
            measured += amount;
          }
        }
      }
    }
    final days = byDay.keys.toList()..sort();
    int run = 0;
    DateTime? last;
    final weeks = <DateTime>{};
    for (final day in days) {
      run = last != null && day.difference(last).inDays == 1 ? run + 1 : 1;
      last = day;
      bestStreak = math.max(bestStreak, run);
      if (today.difference(day).inDays <= 1) streak = run;
      if (today.difference(day).inDays < 14) recent += byDay[day]!;
      if (!includes(day)) continue;
      final duration = byDay[day]!;
      activeDays++;
      weeks.add(_monday(day));
      weekdays[day.weekday - 1] += duration;
      listened += duration;
      if (bucketCount > 0) {
        bars[period == ListeningPeriod.year
                ? day.month - 1
                : day.difference(start).inDays] +=
            duration;
      }
    }
    activeWeeks = weeks.length;
    titles = perBook.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final eligible = <String>{};
    for (final s in samples) {
      if (s.heard <= 0) continue;
      eligible.add(s.id);
      if (!includes(calendarDay(s.start))) continue;
      longest = math.max(longest, s.heard);
    }
    for (final entry in marked.entries) {
      if (eligible.contains(entry.key) && includes(calendarDay(entry.value)))
        finish(entry.key, entry.value);
    }
    finished = completed.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final before = boundary(back + 1);
    if (period != ListeningPeriod.all &&
        first != null &&
        !first!.isAfter(before)) {
      final span = today.difference(start).inDays + 1;
      final preceding = byDay.entries.where(
        (e) =>
            !e.key.isBefore(before) &&
            e.key.isBefore(start) &&
            (back != 0 || e.key.difference(before).inDays < span),
      );
      change = listened - preceding.fold<int>(0, (n, d) => n + d.value);
    }
    final since = first != null && first!.isAfter(start) ? first! : start;
    countedDays = math.max(
      1,
      (back == 0 ? today.add(const Duration(days: 1)) : end)
          .difference(since)
          .inDays,
    );
    habitDays = countedDays - (back == 0 && !byDay.containsKey(today) ? 1 : 0);
  }
  final ListeningPeriod period;
  final int back;
  final DateTime today;
  late final DateTime start, end;
  late final DateTime? first;
  late final List<int> bars;
  late final List<MapEntry<String, int>> titles;
  late final List<MapEntry<String, DateTime>> finished;
  final hours = List.filled(24, 0),
      workHours = List.filled(24, 0),
      weekdays = List.filled(7, 0);
  int listened = 0,
      activeDays = 0,
      activeWeeks = 0,
      measured = 0,
      audio = 0,
      longest = 0,
      streak = 0,
      bestStreak = 0,
      recent = 0,
      countedDays = 0,
      habitDays = 0;
  int? change;
  bool get earlier =>
      period != ListeningPeriod.all && first != null && first!.isBefore(start);
  double get speed =>
      measured == 0 ? 1 : (100 * audio / measured).round() / 100;
  int get saved => audio - measured;
  List<int> get parts => [
    for (final range in [(5, 12), (12, 17), (17, 22)])
      hours.sublist(range.$1, range.$2).reduce((a, b) => a + b),
    hours[22] + hours[23] + hours.take(5).reduce((a, b) => a + b),
  ];
  DateTime? estimate(int remainingMs) {
    if (recent == 0 ||
        first == null ||
        remainingMs < minuteMs ||
        back != 0 ||
        period == ListeningPeriod.all)
      return null;
    final days = math.min(14, today.difference(first!).inDays + 1);
    final ahead = (remainingMs * days / recent).ceil() - 1;
    return ahead > 60 ? null : today.add(Duration(days: ahead));
  }
}
