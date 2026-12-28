part of 'main.dart';

String _durationText(int ms) {
  final minutes = ms ~/ minuteMs;
  if (minutes == 0 && ms > 0) return '<1 min';
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

class _ListeningActivity extends StatefulWidget {
  const _ListeningActivity(this.session);
  final Session session;
  @override
  State<_ListeningActivity> createState() => _ListeningActivityState();
}

class _ListeningActivityState extends State<_ListeningActivity>
    with WidgetsBindingObserver {
  Session get s => widget.session;
  ListeningPeriod period = ListeningPeriod.week;
  int back = 0;
  List<ListeningSample> samples = [];
  Timer? refresh;
  bool pending = false, failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    refresh = Timer.periodic(const Duration(seconds: 30), (_) => load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    refresh?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    if (pending) return;
    pending = true;
    try {
      final rows = await s.ask('listeningStats');
      if (!mounted) return;
      final data = [
        if (rows is List)
          for (final row in rows.whereType<List>())
            ListeningSample.fromRow(row),
      ];
      setState(() {
        failed = rows == false;
        if (!failed) samples = data;
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      pending = false;
    }
  }

  @override
  Widget build(BuildContext c) {
    final mat = MaterialLocalizations.of(c);
    final cs = colors(c);
    final stats = ListeningStats(
      samples,
      date: DateTime.now(),
      period: period,
      back: back,
      weekStartsOn: mat.firstDayOfWeekIndex == 0 ? 7 : mat.firstDayOfWeekIndex,
      marked: {
        for (final book in s.books)
          if (book.integer('finishedOn') > 0)
            book.str('id'): DateTime.fromMillisecondsSinceEpoch(
              book.integer('finishedOn'),
              isUtc: true,
            ),
      },
    );
    final labels = [
      _it(c, 'Settimana', 'Week'),
      _it(c, 'Mese', 'Month'),
      _it(c, 'Anno', 'Year'),
      _it(c, 'Sempre', 'All time'),
    ];
    final caption = switch (period) {
      ListeningPeriod.week =>
        mat.formatShortDate(stats.start) +
            ' – ' +
            mat.formatShortDate(stats.end.subtract(const Duration(days: 1))),
      ListeningPeriod.month => mat.formatMonthYear(stats.start),
      ListeningPeriod.year => stats.start.year.toString(),
      ListeningPeriod.all =>
        stats.first == null
            ? labels.last
            : _it(c, 'Dal ', 'Since ') + mat.formatMediumDate(stats.first!),
    };
    void move(int delta) {
      if (delta > 0 ? !stats.earlier : back == 0) return;
      setState(() => back += delta);
    }

    final theme = Theme.of(c).textTheme;
    final daily =
        period == ListeningPeriod.month || period == ListeningPeriod.week;
    final dayCount = stats.activeDays;
    final daysText = daily
        ? _it(
            c,
            dayCount == 1
                ? '1 giorno su ${stats.bars.length}'
                : '$dayCount giorni su ${stats.bars.length}',
            '$dayCount of ${stats.bars.length} days',
          )
        : dayCount == 1
        ? _it(c, '1 giorno', '1 day')
        : _it(c, '$dayCount giorni', '$dayCount days');
    final bars = stats.bars;
    String label(int i) {
      if (period == ListeningPeriod.week)
        return mat.narrowWeekdays[stats.start.add(Duration(days: i)).weekday %
            7];
      if (period == ListeningPeriod.month) return i % 7 == 0 ? '${i + 1}' : '';
      return mat
          .formatMonthYear(DateTime.utc(stats.start.year, i + 1))[0]
          .toUpperCase();
    }

    String date(int i) => period == ListeningPeriod.year
        ? mat.formatMonthYear(DateTime.utc(stats.start.year, i + 1))
        : mat.formatMediumDate(stats.start.add(Duration(days: i)));
    final known = stats.titles.where((e) => s.byId.containsKey(e.key)).toList();
    Widget bookRow(String id, String description) {
      final book = s.byId[id];
      if (book == null)
        return ListTile(
          title: Text(
            _it(c, 'Titolo fuori biblioteca', 'Title outside the library'),
          ),
          subtitle: Text(description),
        );
      return ListTile(
        leading: SizedBox(
          width: 44,
          height: 54,
          child: Cover(s, book, radius: 8),
        ),
        title: Text(
          book.str('title'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(description),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () {
          Navigator.popUntil(c, (r) => r.isFirst);
          s.send('player', id: id);
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            _it(c, 'Ascolto', 'Listening'),
            style: displayType(c, 29),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final p in ListeningPeriod.values)
              ChoiceChip(
                key: ValueKey(('listening-period', p.name)),
                label: Text(labels[p.index]),
                selected: p == period,
                showCheckmark: false,
                shape: const StadiumBorder(),
                selectedColor: cs.primary,
                labelStyle: theme.labelLarge?.copyWith(
                  color: p == period ? cs.onPrimary : cs.onSurface,
                ),
                onSelected: (_) {
                  if (period != p)
                    setState(() {
                      period = p;
                      back = 0;
                    });
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onHorizontalDragEnd: (e) {
            final dx = e.primaryVelocity ?? 0;
            if (dx.abs() > 160)
              move(
                (dx > 0) == (Directionality.of(c) == TextDirection.ltr)
                    ? 1
                    : -1,
              );
          },
          child: Card.filled(
            margin: EdgeInsets.zero,
            color: cs.primaryContainer,
            clipBehavior: Clip.antiAlias,
            child: CustomPaint(
              painter: _plain(c) ? null : _Landscape(cs.primary),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
                child: Column(
                  children: [
                    Row(
                      children: [
                        if (period != ListeningPeriod.all)
                          IconButton(
                            tooltip: _it(
                              c,
                              'Periodo precedente',
                              'Previous period',
                            ),
                            onPressed: stats.earlier ? () => move(1) : null,
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                        Expanded(
                          child: Text(
                            caption,
                            textAlign: TextAlign.center,
                            style: theme.titleSmallEmphasized?.copyWith(
                              color: cs.onPrimaryContainer,
                            ),
                          ),
                        ),
                        if (period != ListeningPeriod.all)
                          IconButton(
                            tooltip: _it(
                              c,
                              'Periodo successivo',
                              'Next period',
                            ),
                            onPressed: back > 0 ? () => move(-1) : null,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: TweenAnimationBuilder<int>(
                        tween: IntTween(begin: 0, end: stats.listened),
                        duration: _motion(c, 680),
                        curve: Curves.easeOutCubic,
                        builder: (ctx, value, _) => Text(
                          _durationText(value),
                          style: theme.displayMediumEmphasized?.copyWith(
                            color: cs.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      daysText,
                      style: theme.labelLarge?.copyWith(
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                    if (bars.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _ListeningBars(
                        bars,
                        label,
                        date,
                        cs.primary,
                        cs.onPrimaryContainer,
                      ),
                    ],
                    if (failed)
                      TextButton(
                        onPressed: load,
                        child: Text(
                          _it(
                            c,
                            'Caricamento non riuscito. Riprova',
                            'Unable to load. Retry',
                          ),
                        ),
                      )
                    else if (stats.listened == 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(
                          stats.first == null
                              ? _it(
                                  c,
                                  'Avvia un audiolibro per vedere qui i tuoi ascolti. I dati restano sul dispositivo.',
                                  'Play an audiobook to see your listening here. Data stays on this device.',
                                )
                              : _it(
                                  c,
                                  'Nessun ascolto in questo periodo.',
                                  'No listening in this period.',
                                ),
                          textAlign: TextAlign.center,
                          style: theme.bodyMedium?.copyWith(
                            color: cs.onPrimaryContainer,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (stats.listened >= minuteMs) ...[
          ..._listeningFacts(c, stats),
          if (stats.listened >= 2 * hourMs) _listeningHours(c, stats),
          if (known.where((e) => e.value >= minuteMs).length >= 2) ...[
            eyebrow(_it(c, 'Più ascoltato', 'Most listened')),
            _audioRows(c, [
              bookRow(known.first.key, _durationText(known.first.value)),
            ]),
          ],
          if (back == 0 && period != ListeningPeriod.all)
            ..._forecast(c, stats, bookRow),
        ],
        if (stats.finished.isNotEmpty) ...[
          eyebrow(
            _it(c, 'Audiolibri completati', 'Finished audiobooks') +
                ' · ${stats.finished.length}',
          ),
          _audioRows(c, [
            for (final e in stats.finished)
              bookRow(e.key, mat.formatMediumDate(e.value)),
          ]),
        ],
        const SizedBox(height: 18),
      ],
    );
  }

  List<Widget> _forecast(
    BuildContext c,
    ListeningStats stats,
    Widget Function(String, String) row,
  ) {
    for (final sample in samples.reversed) {
      if (stats.today.difference(calendarDay(sample.start)).inDays >= 14) break;
      final b = s.byId[sample.id];
      if (b == null || b.flag('readingHidden') || _audioStatus(b) != 1)
        continue;
      final a = s.audio.value['id'] == sample.id ? s.audio.value : b;
      final left =
          ((a.number('duration', b.number('duration')) -
                      a.number('time', b.number('time'))) *
                  1000 /
                  math.max(.1, a.number('rate', b.number('narrationSpeed', 1))))
              .round();
      final day = stats.estimate(left);
      if (day == null) return [];
      final target = day == stats.today
          ? _it(c, 'oggi', 'today')
          : MaterialLocalizations.of(c).formatMediumDate(day);
      return [
        eyebrow(
          _it(
            c,
            'Fine stimata al ritmo attuale',
            'Estimated finish at your current pace',
          ),
        ),
        _audioRows(c, [
          row(
            sample.id,
            '$target · ' + _durationText(left) + _it(c, ' rimanenti', ' left'),
          ),
        ]),
      ];
    }
    return [];
  }
}

class _ListeningBars extends StatelessWidget {
  const _ListeningBars(
    this.values,
    this.label,
    this.description,
    this.fill,
    this.ink, {
    this.byHour = false,
  });
  final List<int> values;
  final String Function(int) label, description;
  final Color fill, ink;
  final bool byHour;
  @override
  Widget build(BuildContext c) {
    final maxValue = math.max(minuteMs, values.reduce(math.max));
    final compact = values.length > 12;
    final cs = colors(c);
    return SizedBox(
      height: 118,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: compact ? 2 : 6,
        children: [
          for (final (i, value) in values.indexed)
            Expanded(
              child: Tooltip(
                message: description(i) + ' · ' + _durationText(value),
                triggerMode: TooltipTriggerMode.tap,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AnimatedContainer(
                      duration: _motion(c, 440),
                      curve: Curves.easeOutCubic,
                      height: value == 0
                          ? 4
                          : math.max(6, 89 * value / maxValue),
                      decoration: BoxDecoration(
                        color: value == 0
                            ? ink.withValues(alpha: .15)
                            : !byHour
                            ? fill
                            : i < 5 || i >= 22
                            ? cs.secondary
                            : i < 12
                            ? cs.primary
                            : i < 17
                            ? cs.tertiary
                            : cs.onSurfaceVariant,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    SizedBox(
                      height: 24,
                      child: Center(
                        child: OverflowBox(
                          maxWidth: compact ? 24 : null,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label(i),
                              style: Theme.of(c).textTheme.labelSmall
                                  ?.copyWith(color: ink),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

List<Widget> _listeningFacts(BuildContext c, ListeningStats v) {
  final mat = MaterialLocalizations.of(c), cs = colors(c);
  final theme = Theme.of(c).textTheme;
  final names = <(IconData, String, String)>[];
  final details = <(IconData, String, String)>[];
  String percent(int t) => '${(100 * t / v.listened).round()}%';
  String amount(int n) => _it(c, '$n giorni', '$n days');
  String speed() =>
      v.speed.toStringAsFixed(2).replaceFirst('.', _it(c, ',', '.')) + '×';
  final marks = v.parts;
  if (v.listened >= 2 * hourMs) {
    final average = v.listened ~/ v.countedDays;
    final early = v.hours.sublist(5, 9).reduce((a, b) => a + b);
    final weekend = v.weekdays[5] + v.weekdays[6];
    final titles = v.titles.where((e) => e.value >= minuteMs * 30).length;
    int commute(int from) =>
        v.workHours.sublist(from, from + 3).reduce((a, b) => a + b);
    if (average >= hourMs * 2)
      names.add((
        Icons.headphones_rounded,
        _it(c, 'Ascolto intensivo', 'Avid listener'),
        _durationText(average) + _it(c, ' al giorno', ' per day'),
      ));
    if (v.longest >= 3 * hourMs)
      names.add((
        Icons.av_timer_rounded,
        _it(c, 'Maratona di ascolto', 'Marathon listener'),
        _durationText(v.longest) +
            _it(c, ' in una sessione', ' in one session'),
      ));
    if (marks[3] >= v.listened * .4)
      names.add((
        Icons.nightlight_outlined,
        _it(c, 'Ascolto notturno', 'Night owl'),
        percent(marks[3]) +
            _it(c, ' tra le 22 e le 5', ' between 10 pm and 5 am'),
      ));
    if (early >= v.listened * .4)
      names.add((
        Icons.wb_sunny_outlined,
        _it(c, 'Sveglia presto', 'Early bird'),
        percent(early) + _it(c, ' tra le 5 e le 9', ' between 5 am and 9 am'),
      ));
    if (commute(6) >= v.listened * .25 && commute(16) >= v.listened * .25)
      names.add((
        Icons.train_outlined,
        _it(c, 'Ritmo da pendolare', 'Commuter'),
        _it(
          c,
          'Soprattutto prima e dopo il lavoro',
          'Mostly before and after work',
        ),
      ));
    if (v.period == ListeningPeriod.week && titles >= 3)
      names.add((
        Icons.bookmarks_outlined,
        _it(c, 'Più storie insieme', 'Juggling stories'),
        _it(
          c,
          'Almeno mezz’ora su $titles titoli',
          'At least half an hour on each of $titles titles',
        ),
      ));
    if (v.speed >= 1.5)
      names.add((
        Icons.speed,
        _it(c, 'Ascolto veloce', 'Speed listener'),
        _it(c, 'Velocità media ', 'Average speed ') + speed(),
      ));
    if (weekend >= v.listened * .6 && v.countedDays >= 7)
      names.add((
        Icons.bedtime_outlined,
        _it(c, 'Ascolto nel weekend', 'Weekend listener'),
        percent(weekend) + _it(c, ' tra sabato e domenica', ' on weekends'),
      ));
    if (v.habitDays >= 5 && v.activeDays >= v.habitDays)
      names.add((
        Icons.history,
        _it(c, 'Abitudine quotidiana', 'Daily listener'),
        amount(v.activeDays),
      ));
    if (names.isEmpty) {
      final peak = marks.take(3).reduce(math.max);
      names.add((
        Icons.headphones_rounded,
        _it(c, 'Il tuo momento', 'Your time of day'),
        percent(peak) + ' · ' + _partNames(c)[marks.indexOf(peak)],
      ));
    }
  }
  if (v.change != null && v.change!.abs() >= minuteMs) {
    details.add((
      Icons.history,
      _it(c, 'Variazione sul periodo precedente', 'Change from last period'),
      (v.change! > 0 ? '+' : '−') + _durationText(v.change!.abs()),
    ));
  }
  if (v.bars.where((x) => x > 0).length > 1 &&
      v.bars.reduce(math.max) >= minuteMs) {
    final peak = v.bars.reduce(math.max), index = v.bars.indexOf(peak);
    final month = v.period == ListeningPeriod.year;
    final date = month
        ? mat.formatMonthYear(DateTime.utc(v.start.year, index + 1))
        : mat.formatMediumDate(v.start.add(Duration(days: index)));
    details.add((
      Icons.star_border_rounded,
      month
          ? _it(c, 'Mese più intenso', 'Top month')
          : _it(c, 'Giorno più intenso', 'Top day'),
      '$date\n' + _durationText(peak),
    ));
  }
  if (v.speed >= 1.25 && v.saved >= minuteMs)
    details.add((
      Icons.speed,
      _it(c, 'Tempo risparmiato', 'Time saved'),
      _durationText(v.saved) + ' · ' + speed(),
    ));
  if (v.longest >= hourMs)
    details.add((
      Icons.av_timer_rounded,
      _it(c, 'Sessione più lunga', 'Longest session'),
      _durationText(v.longest),
    ));
  if (v.period != ListeningPeriod.week && v.activeWeeks >= 4) {
    final index = v.weekdays.indexOf(v.weekdays.reduce(math.max));
    final day = _it(
      c,
      'Lunedì Martedì Mercoledì Giovedì Venerdì Sabato Domenica',
      'Monday Tuesday Wednesday Thursday Friday Saturday Sunday',
    ).split(' ')[index];
    details.add((
      Icons.wb_sunny_outlined,
      _it(c, 'Il tuo giorno', 'Your day'),
      day,
    ));
  }
  if (v.back == 0 && v.bestStreak >= 2)
    details.add((
      Icons.local_fire_department_outlined,
      _it(c, 'Giorni di fila', 'Listening streak'),
      _it(
        c,
        '${v.streak} · record ${v.bestStreak}',
        '${v.streak} · best ${v.bestStreak}',
      ),
    ));
  return [
    if (names.isNotEmpty)
      Builder(
        builder: (c) {
          final name =
              names[(v.today.millisecondsSinceEpoch ~/
                      Duration.millisecondsPerDay) %
                  names.length];
          return Card.filled(
            color: cs.tertiaryContainer,
            margin: const EdgeInsets.only(top: 10),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: _AudioActionIcon(name.$1),
              title: Text(
                name.$2,
                style: displayType(
                  c,
                  25,
                ).copyWith(color: cs.onTertiaryContainer),
              ),
              subtitle: Text(
                name.$3,
                style: theme.bodyMedium?.copyWith(
                  color: cs.onTertiaryContainer,
                ),
              ),
            ),
          );
        },
      ),
    if (details.isNotEmpty)
      LayoutBuilder(
        builder: (c, box) {
          final cols =
              box.maxWidth < 300 || MediaQuery.textScalerOf(c).scale(14) > 18
              ? 1
              : 2;
          Widget factCard((IconData, String, String) fact) => Card.filled(
            margin: EdgeInsets.zero,
            color: cs.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _AudioActionIcon(fact.$1),
                  const SizedBox(height: 10),
                  Text(fact.$2, style: theme.labelLargeEmphasized),
                  const SizedBox(height: 4),
                  Text(fact.$3, style: displayType(c, 23)),
                ],
              ),
            ),
          );
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              spacing: 8,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int i = 0; i < details.length; i += cols)
                  if (cols == 1 || i + 1 == details.length)
                    factCard(details[i])
                  else
                    IntrinsicHeight(
                      child: Row(
                        spacing: 8,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: factCard(details[i])),
                          Expanded(child: factCard(details[i + 1])),
                        ],
                      ),
                    ),
              ],
            ),
          );
        },
      ),
  ];
}

List<String> _partNames(BuildContext c) => [
  _it(c, 'Mattina', 'Morning'),
  _it(c, 'Pomeriggio', 'Afternoon'),
  _it(c, 'Sera', 'Evening'),
  _it(c, 'Notte', 'Night'),
];

Widget _listeningHours(BuildContext c, ListeningStats stats) {
  final cs = colors(c);
  final parts = stats.parts;
  final names = _partNames(c);
  final inks = [cs.primary, cs.tertiary, cs.onSurfaceVariant, cs.secondary];
  return Card.filled(
    margin: const EdgeInsets.only(top: 10),
    color: cs.surfaceContainer,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _it(c, 'Quando ascolti', 'When you listen'),
            style: displayType(c, 26),
          ),
          const SizedBox(height: 12),
          _ListeningBars(
            stats.hours,
            (i) => i % 4 == 0 ? '$i' : '',
            (i) => '${i.toString().padLeft(2, '0')}:00',
            cs.primary,
            cs.onSurface,
            byHour: true,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              for (final (i, n) in parts.indexed)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 10, color: inks[i]),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        '${names[i]} ${(100 * n / stats.listened).round()}%',
                        style: Theme.of(c).textTheme.labelLargeEmphasized,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
