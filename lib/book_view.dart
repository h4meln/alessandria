part of 'main.dart';

TextStyle _readerType(BuildContext c, Session s) {
  final r = s.reader;
  return TextStyle(
    fontFamily: switch (r['readingFont']) {
      'sans' => 'DM Sans',
      'serif' => 'serif',
      _ => s.prefs.str('bookFont', 'serif'),
    },
    height: r.number('readingLeading', 1.65),
    fontSize: r.number('readingSize', 100) * .195,
    color: s.prefs.flag('whitePage')
        ? Colors.black
        : s.prefs.flag('night')
        ? const Color(0xffeddbbb)
        : colors(c).onSurface,
  );
}

class Leaf {
  const Leaf(
    this.section, [
    this.start = 0,
    this.end = 0,
    this.top = 0,
    this.bottom = double.infinity,
  ]);
  final int section, start, end;
  final double top, bottom;
}

class ReaderDocument {
  ReaderDocument(
    this.file,
    this.sections,
    this.flow, {
    this.pdfFile,
    this.loose = false,
  });
  final String file;
  final List<Section> sections;
  final bool flow, loose;
  final pdf.PdfDocument? pdfFile;
  List<Leaf> pages = [];
  bool closed = false;
  int revision = 0;
  int _checkedRevision = -1;
  bool _hasOpenings = false;
  bool get hasOpenings {
    if (_checkedRevision != revision) {
      _hasOpenings = sections.any((section) => section.openings.isNotEmpty);
      _checkedRevision = revision;
    }
    return _hasOpenings;
  }

  int pageAt(int section, int offset) => math.max(
    0,
    floorIndex(pages.length, (i) {
      final p = pages[i];
      return p.section < section || p.section == section && p.start <= offset;
    }),
  );
  bool measuring = false;
  // Until all sections have been laid out, a leaf index may include
  // single-page placeholders. Count only the measured prefix as exact.
  final measuredStarts = <int>[];
  int? pageNumber(int i) {
    if (!measuring) return i + 1;
    if (i < 0 || i >= pages.length) return null;
    final section = pages[i].section;
    if (section >= measuredStarts.length) return null;
    final first =
        floorIndex(pages.length, (j) => pages[j].section < section) + 1;
    return measuredStarts[section] + (i - first) + 1;
  }

  // The Android system bars can change the viewport on every single tap.
  // Cache only two bounded lists of leaf boundaries, never text painters.
  final layouts = <Object, List<Leaf>>{};
  int? requestedPage;
  bool prioritizeCount = false;
  List<Leaf> Function(int)? measure;
  // A provisional leaf represents a whole section. If playback arrives
  // before the background layout pass, resolve the exact fragment now.
  int resolve(int i, int? offset, {bool previous = false}) {
    final leaf = pages[i], callback = measure;
    if (!measuring ||
        callback == null ||
        leaf.end != 0 ||
        sections[leaf.section].text.isEmpty)
      return i;
    final fragments = callback(leaf.section);
    pages.replaceRange(i, i + 1, fragments);
    if (offset != null) return pageAt(leaf.section, offset);
    return previous ? i + fragments.length - 1 : i;
  }

  void dispose() {
    closed = true;
    measure = null;
    release();
  }

  Future<void> release() async {
    await pdfFile?.dispose();
    await discardSource(file);
  }
}

Future<void> discardSource(String name) async {
  if (!path.basename(name).startsWith('reader-source-') ||
      !name.endsWith('.cache'))
    return;
  try {
    await File(name).delete();
  } on FileSystemException {
    /* Android can evict cached files. */
  }
}

Future<Uint8List> readLoosePage(String name) async {
  try {
    return await File(name).readAsBytes();
  } finally {
    await discardSource(name);
  }
}

Future<ReaderDocument> loadDocument(
  NativeSession s,
  Data b,
  Data details,
) async {
  final filename = b.str('filename'), kind = b.str('kind');
  final loose =
      kind == 'manga' &&
      (b.flag('loose') ||
          images.contains(ext(filename)) ||
          b.integer('parts') > 1 ||
          b.items('uris').isNotEmpty ||
          b['folderFile']?['images'] != null);
  final file = loose ? '' : await s.materialize(b);
  try {
    if (kind == 'pdf') {
      await pdf.pdfrxInitialize(tmpPath: Directory.systemTemp.path);
      final handle = await pdf.PdfDocument.openFile(file);
      final sections = List.generate(handle.pages.length, (_) => Section(''));
      final d = ReaderDocument(file, sections, false, pdfFile: handle);
      if (s.sound?['link'] == b['id']) {
        for (int i = 0; i < sections.length; i++) {
          if (s.current != b) {
            d.dispose();
            throw StateError('Book closed');
          }
          sections[i] = Section(
            (await handle.pages[i].loadText())?.fullText ?? '',
          );
        }
      }
      return d;
    }
    if (kind == 'manga') {
      final folder = b['folderFile'] as Data?;
      final count = [
        1,
        b.integer('parts'),
        b.items('uris').length,
        folder?.items('images').length ?? 0,
      ].reduce(math.max);
      final sections = loose
          ? List.generate(count, (_) => Section(''))
          : await archivePages(file);
      if (sections.isEmpty)
        throw const FormatException('Archive contains no images');
      return ReaderDocument(file, sections, false, loose: loose);
    }
    var edits = details['edits'] as Data;
    final version = details.integer('layout', b.integer('epubLayout'));
    final anchored =
        edits.isNotEmpty ||
        (details['ink'] as Data).isNotEmpty ||
        (details['marks'] as Data).isNotEmpty;
    var sections = await parseSections(file, filename, false);
    if (kind == 'epub' && sections.isNotEmpty) {
      if (sections.first.language != null)
        b['language'] = sections.first.language;
      if (version < 3 &&
          (anchored || b.integer('page') > 0 || b.integer('pageOffset') > 0)) {
        final original = await oldSections(
          file,
          filename,
          version < 2 && anchored,
        );
        if (s.current != b) throw StateError('Book closed');
        final migration = await migrateLayout(original, sections, b, details);
        if (s.current != b) throw StateError('Book closed');
        if (migration == null) {
          sections = original;
          s.notice('Kept the original layout to protect saved positions.');
        } else {
          if (anchored) {
            final revised = {...details, ...migration.$2, 'layout': 3};
            await s.store.record(b, revised);
            details.addAll(revised);
            edits = details['edits'] as Data;
          }
          b['page'] = migration.$1;
          b['pageOffset'] = migration.$3;
          b['epubLayout'] = 3;
        }
      } else {
        b['epubLayout'] = 3;
      }
    }
    if (sections.isEmpty) throw const FormatException('No readable sections');
    for (int i = 0; i < sections.length; i++) {
      if (edits['$i'] != null) sections[i] = Section(edits['$i']);
    }
    return ReaderDocument(file, sections, true);
  } catch (_) {
    await discardSource(file);
    rethrow;
  }
}

Future<List<Section>> oldSections(String file, String name, bool legacy) =>
    Isolate.run(() => readDocument(file, name, legacy, false));

Future<(int, Data, int)?> migrateLayout(
  List<Section> old,
  List<Section> fresh,
  Data book,
  Data state,
) => Isolate.run(() => relocateSections(old, fresh, book, state));

// A restored stanza can shift the boundaries of every following fragment.
// Move positions only with an exact fragment or unique surrounding text.
// Whole-fragment edits still require an unchanged, unambiguous original.
(int, Data, int)? relocateSections(
  List<Section> old,
  List<Section> fresh,
  Data book,
  Data state,
) {
  final positions = <int, int>{};
  int? locate(int index) {
    if (index < 0 || index >= old.length) return null;
    if (positions.containsKey(index)) return positions[index];
    final source = old[index];
    bool same(int j) =>
        fresh[j].text == source.text && fresh[j].image == source.image;
    if (index < fresh.length && same(index) && old.length == fresh.length)
      return positions[index] = index;
    int? match;
    for (int j = 0; j < fresh.length; j++) {
      if (same(j)) {
        if (match != null) return null;
        match = j;
      }
    }
    if (match != null) positions[index] = match;
    return match;
  }

  final cache = <(int, int), (int, int)?>{};
  (int, int)? anchor(int i, int p) {
    if (i < 0 || i >= old.length || p < 0) return null;
    final key = (i, p);
    if (cache.containsKey(key)) return cache[key];
    final same = locate(i);
    if (same != null) return cache[key] = (same, p);
    final src = old[i];
    if (src.image != null) {
      final matches = [
        for (final (j, section) in fresh.indexed)
          for (final style in section.styles)
            if (style['image'] == src.image) (j, style.integer('start')),
      ];
      return matches.length == 1 ? matches.first : null;
    }
    if (p > src.text.length) return null;
    for (final range in [
      (math.max(0, p - 48), math.min(src.text.length, p + 48)),
      (p, math.min(src.text.length, p + 72)),
      (math.max(0, p - 72), p),
    ]) {
      final phrase = src.text.substring(range.$1, range.$2);
      if (phrase.trim().length < 24) continue;
      (int, int)? match;
      bool duplicate = false;
      for (final (n, section) in fresh.indexed) {
        final at = section.text.indexOf(phrase);
        if (at < 0) continue;
        if (match != null || section.text.indexOf(phrase, at + 1) >= 0) {
          duplicate = true;
          break;
        }
        match = (n, at + p - range.$1);
      }
      if (!duplicate && match != null) return cache[key] = match;
    }
    // Headings can gain paragraph breaks or lose indentation. Match the
    // same words across that whitespace and capture the caret separately.
    // Short standalone labels must occupy a whole line in the new text.
    final left = src.text.substring(math.max(0, p - 48), p);
    final right = src.text.substring(p, math.min(src.text.length, p + 48));
    final short = src.text.trim().length < 24;
    if (src.text.trim().isEmpty) return null;
    String flexible(String text) =>
        text.split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s+');
    final pattern = RegExp(
      (short ? r'^' : '') +
          '(' +
          flexible(left) +
          ')' +
          flexible(right) +
          (short ? r'$' : ''),
      multiLine: true,
    );
    (int, int)? found;
    for (final (j, section) in fresh.indexed) {
      for (final m in pattern.allMatches(section.text)) {
        if (found != null) return cache[key] = null;
        found = (j, m.start + m.group(1)!.length);
      }
    }
    return cache[key] = found;
  }

  final result = <String, dynamic>{};
  for (final field in ['edits', 'marks', 'ink']) {
    final map = <String, dynamic>{};
    for (final entry in (state[field] as Data).entries) {
      final parts = entry.key.split(':');
      final i = int.tryParse(parts.first) ?? -1;
      if (field == 'ink' &&
          entry.value is List &&
          (entry.value as List).isEmpty)
        continue;
      final same = locate(i);
      if (same != null) {
        parts[0] = same.toString();
        final key = parts.join(':');
        if (map.containsKey(key)) return null;
        map[key] = entry.value;
      } else if (field == 'marks') {
        final next = anchor(
          i,
          parts.length == 1 ? 0 : int.tryParse(parts[1]) ?? -1,
        );
        if (next == null) return null;
        final key = next.$1.toString() + ':' + next.$2.toString();
        if (map.containsKey(key)) return null;
        map[key] = entry.value;
      } else if (field == 'ink' && entry.value is List) {
        for (final stroke in (entry.value as List).cast<Data>()) {
          final next = anchor(i, stroke.integer('anchor'));
          if (next == null) return null;
          final revised = {...stroke, 'anchor': next.$2};
          for (final field in ['ranges', 'erasedRanges']) {
            if (stroke[field] == null) continue;
            final mapped = <List<int>>[];
            for (final r in stroke.items(field)) {
              final left = anchor(i, r[0]), right = anchor(i, r[1]);
              if (left == null ||
                  right == null ||
                  left.$1 != next.$1 ||
                  right.$1 != next.$1 ||
                  old[i].text.substring(r[0], r[1]) !=
                      fresh[next.$1].text.substring(left.$2, right.$2))
                return null;
              mapped.add([left.$2, right.$2]);
            }
            revised[field] = mapped;
          }
          (map.putIfAbsent(next.$1.toString(), () => <dynamic>[]) as List).add(
            revised,
          );
        }
      } else {
        return null;
      }
    }
    result[field] = map;
  }
  final current = book.integer('page'), position = book.integer('pageOffset');
  final dest = current == 0 && position == 0
      ? (0, 0)
      : anchor(current, position);
  return dest == null ? null : (dest.$1, result, dest.$2);
}

Future<List<Section>> parseSections(String file, String name, bool legacy) =>
    Isolate.run(() => readDocument(file, name, legacy));
Future<List<Section>> archivePages(String file) => Isolate.run(() async {
  if (await isRar(file)) {
    return withRar(file, (archive) async {
      final names =
          archive.entries
              .where((e) => e.isFile && images.contains(ext(e.path)))
              .map((e) => e.path)
              .toList()
            ..sort(natural);
      return names.map((x) => Section('', image: x)).toList();
    });
  }
  return withZip(file, (zip) {
    final names =
        zip.files
            .where(
              (f) =>
                  f.isFile &&
                  images.contains(ext(f.name)) &&
                  !f.name.startsWith('__MACOSX/'),
            )
            .map((f) => f.name)
            .toList()
          ..sort(natural);
    return names.map((x) => Section('', image: x)).toList();
  });
});
Future<Uint8List> archiveImage(String file, String image) =>
    Isolate.run(() async {
      if (await isRar(file)) {
        return withRar(file, (archive) async {
          final e = archive.entries.firstWhere((e) => e.path == image);
          if (e.uncompressedSize > 48 << 20)
            throw const FormatException('Comic page too large');
          final buffer = BytesBuilder(copy: false);
          await for (final chunk in archive.openRead(e)) {
            buffer.add(chunk);
          }
          return buffer.takeBytes();
        });
      }
      return withZip(file, (zip) => entry(zip, image, max: 48 << 20));
    });

TextPainter _paragraphPainter(
  String text,
  TextStyle style,
  double width,
  double height,
  TextAlign alignment,
  double indent,
  List<Data> ranges,
  int first,
  int limit,
  int base,
) {
  final dims = <PlaceholderDimensions>[];
  final spans = <InlineSpan>[];
  // A zero-height placeholder indents the first line only. It never
  // enters the source text or counts as an image for hit testing.
  if (indent > 0) {
    spans.add(
      const WidgetSpan(
        alignment: ui.PlaceholderAlignment.middle,
        child: SizedBox.shrink(),
      ),
    );
    dims.add(
      PlaceholderDimensions(
        size: Size(indent, 0),
        alignment: ui.PlaceholderAlignment.middle,
      ),
    );
  }
  int i = 0;
  for (int j = first; j < limit; j++) {
    final range = ranges[j];
    final a = range.integer('start') - base, b = range.integer('end') - base;
    if (a < i || b > text.length || b <= a) continue;
    if (a > i) spans.add(TextSpan(text: text.substring(i, a)));
    if (range['image'] != null) {
      final inline = range.flag('inline');
      final w = math.min(
        width,
        range.number(
          'width',
          inline ? style.fontSize! * 1.3 : width * range.number('fraction', 1),
        ),
      );
      dims.add(
        PlaceholderDimensions(
          size: Size(
            inline ? w : width,
            math.min(height * .52, inline ? style.fontSize! * 1.25 : w * .78),
          ),
          alignment: ui.PlaceholderAlignment.middle,
        ),
      );
      spans.add(
        const WidgetSpan(
          alignment: ui.PlaceholderAlignment.middle,
          child: SizedBox.shrink(),
        ),
      );
      i = b;
      continue;
    }
    spans.add(
      TextSpan(
        text: text.substring(a, b),
        style: TextStyle(
          fontSize: range['scale'] == null
              ? null
              : style.fontSize! * range.number('scale'),
          fontFamily: range.flag('code') ? 'monospace' : null,
          fontStyle: range.flag('italic') ? FontStyle.italic : null,
          fontWeight: range.flag('bold') ? FontWeight.bold : null,
          decoration: range['note'] != null ? TextDecoration.underline : null,
          color: range['note'] != null ? const Color(0xff438c92) : null,
        ),
      ),
    );
    i = b;
  }
  if (i < text.length) spans.add(TextSpan(text: text.substring(i)));
  return TextPainter(
      text: TextSpan(style: style, children: spans),
      textAlign: alignment,
      textDirection: TextDirection.ltr,
    )
    ..setPlaceholderDimensions(dims)
    ..layout(minWidth: width, maxWidth: width);
}

class _ParagraphRun {
  _ParagraphRun(
    this.painter,
    this.origin,
    this.start,
    this.end,
    this.prefix, {
    this.display,
  });
  final String? display;
  final TextPainter painter;
  Offset origin;
  final int start, end, prefix;
  int get base => start - prefix;
  // Contract only the ordinal suffix. Shared characters keep their own
  // hit targets and each painted word maps back to its source range.
  int get _tail => display == null || display!.length == end - start
      ? -1
      : display!.lastIndexOf(' ') + 1;
  int local(int offset, {bool trailing = false}) {
    final t = _tail;
    if (t < 0 || offset <= start + t) return offset - base;
    if (offset == end) return display!.length;
    return trailing ? display!.length : t;
  }

  int position(Offset point) {
    final offset = painter.getPositionForOffset(point - origin).offset;
    final t = _tail;
    if (t >= 0 && offset > t)
      return offset == display!.length ? end : start + t;
    return (base + offset).clamp(start, end);
  }

  ui.TextBox shift(ui.TextBox box) => ui.TextBox.fromLTRBD(
    box.left + origin.dx,
    box.top + origin.dy,
    box.right + origin.dx,
    box.bottom + origin.dy,
    box.direction,
  );
}

class BookTextLayout {
  final _runs = <_ParagraphRun>[];
  final _images = <ui.TextBox>[];
  // Only a mounted reader leaf uses these presentation offsets. Pagination,
  // book offsets and saved annotations always use the source paragraph runs.
  late Section _source;
  late TextStyle _style;
  Map<_ParagraphRun, Offset>? _original;
  final illustrationTops = <double>[];
  double chapterInset = 0;
  // Freehand marks are saved in the unillustrated leaf's coordinates. The
  // inverse mapping also handles two chapter headings on a single page.
  final _insets = <({double start, double end, double amount})>[];
  double inkY(double y, {required bool toSource}) {
    for (final range in toSource ? _insets.reversed : _insets) {
      final length = range.end - range.start + (toSource ? range.amount : 0);
      final fraction = ((y - range.start) / length).clamp(0.0, 1.0);
      y += fraction * (toSource ? -range.amount : range.amount);
    }
    return y;
  }

  void _restore() {
    final saved = _original;
    if (saved == null) return;
    for (final r in _runs) {
      if (!saved.containsKey(r)) r.painter.dispose();
    }
    _runs
      ..clear()
      ..addAll(saved.keys);
    for (final r in _runs) {
      r.origin = saved[r]!;
    }
    _original = null;
    chapterInset = 0;
    _insets.clear();
    illustrationTops.clear();
  }

  void placeChapterHeading(
    double height,
    double width, {
    Leaf? page,
    bool confirmedOnly = false,
    Set<String> skipped = const {},
  }) {
    _restore();
    if (height <= 0 || _source.openings.isEmpty) return;
    final pageTop = page?.top ?? 0;
    final end = page?.end ?? 0;
    for (final anchor in _source.openings) {
      if (anchor.start < (page?.start ?? 0) ||
          end > 0 && anchor.end > end ||
          confirmedOnly && !anchor.confirmed ||
          skipped.contains('${page?.section}:${anchor.start}'))
        continue;
      final index = _runs.indexWhere((r) => r.start == anchor.start);
      if (index < 0) continue;
      final last = _runs.lastIndexWhere((r) => r.start < anchor.end);
      if (last < index) continue;
      _original ??= {for (final r in _runs) r: r.origin};
      final previous = index > 0 ? _runs[index - 1] : null;
      final top = previous == null || anchor.start == page?.start
          ? pageTop
          : math.max(
              _runs[index].origin.dy,
              previous.origin.dy + previous.painter.height + 12,
            );
      final nextY = last + 1 < _runs.length
          ? _runs[last + 1].origin.dy
          : _runs[last].origin.dy + _runs[last].painter.height;
      final caption = chapterCaption(
        _source.text.substring(anchor.start, anchor.end),
      );
      final newRuns = <_ParagraphRun>[];
      final column = width * .59;
      final font = _style.fontSize ?? 19.5;
      final ink = _style.color ?? const Color(0xff233a30);
      final sand = ink.computeLuminance() > .43
          ? const Color(0xffefb975)
          : const Color(0xff804322);
      var y = top + 7;
      void add(String value, int start, int end, TextStyle style) {
        final painter = TextPainter(
          text: TextSpan(text: value, style: style),
          textDirection: RegExp(r'[\u0590-\u08ff]').hasMatch(value)
              ? TextDirection.rtl
              : TextDirection.ltr,
          textAlign: TextAlign.right,
        )..layout(minWidth: column, maxWidth: column);
        // Balance a two-line title without inserting breaks in the text.
        var measure = column;
        if (painter.computeLineMetrics().length == 2 && value.contains(' ')) {
          for (final ratio in [.93, .86, .79, .72]) {
            final candidate = column * ratio;
            if (candidate < painter.minIntrinsicWidth) break;
            painter.layout(minWidth: candidate, maxWidth: candidate);
            if (painter.computeLineMetrics().length != 2) break;
            measure = candidate;
          }
          painter.layout(minWidth: measure, maxWidth: measure);
        }
        newRuns.add(
          _ParagraphRun(
            painter,
            Offset(width - measure, y),
            start,
            end,
            0,
            display: value,
          ),
        );
        y += painter.height;
      }

      if (caption.label.isNotEmpty) {
        add(
          caption.label,
          anchor.start,
          anchor.start + caption.labelEnd,
          TextStyle(
            fontFamily: 'DM Sans',
            fontSize: math.max(11, font * .61),
            letterSpacing: 1.55,
            fontWeight: FontWeight.w700,
            color: sand,
            height: 1.2,
          ),
        );
        y += 4;
      }
      add(
        caption.title,
        anchor.start + caption.titleStart,
        anchor.end,
        TextStyle(
          fontFamily: 'Instrument Serif',
          fontSize: math.max(24, font * 1.52),
          height: 1.05,
          color: ink,
        ),
      );
      // Leave space above the ridge for long headings without stretching
      // the sun. Artwork and text share the same upper-right title area.
      final extra = math.max(0.0, y - top - height * .5);
      illustrationTops.add(top - pageTop + extra);
      final delta = math.max(0.0, top + extra + height + 10 - nextY);
      for (final run in _runs.skip(last + 1)) {
        run.origin = run.origin.translate(0, delta);
      }
      _runs.replaceRange(index, last + 1, newRuns);
      if (delta > 0)
        _insets.add((
          start: top - pageTop,
          end: math.max(top + 1, nextY) - pageTop,
          amount: delta,
        ));
      chapterInset += delta;
    }
  }

  List<ui.TextBox>? get inlinePlaceholderBoxes => _images;
  void dispose() {
    _restore();
    for (final run in _runs) {
      run.painter.dispose();
    }
  }

  void paint(Canvas canvas, Offset offset) {
    final clip = canvas.getLocalClipBounds().shift(-offset);
    for (final r in _runs) {
      if (r.origin.dy >= clip.bottom) break;
      if (r.origin.dy + r.painter.height > clip.top)
        r.painter.paint(canvas, offset + r.origin);
    }
  }

  TextPosition getPositionForOffset(Offset point) {
    final i = floorIndex(_runs.length, (i) => _runs[i].origin.dy <= point.dy);
    return TextPosition(offset: _runs[math.max(0, i)].position(point));
  }

  List<ui.TextBox> getBoxesForSelection(TextSelection selection) {
    final boxes = <ui.TextBox>[];
    for (final r in _runs) {
      if (r.start >= selection.end) break;
      if (r.end <= selection.start) continue;
      final range = TextSelection(
        baseOffset: r.local(math.max(selection.start, r.start)),
        extentOffset: r.local(math.min(selection.end, r.end), trailing: true),
      );
      for (final box in r.painter.getBoxesForSelection(range)) {
        boxes.add(r.shift(box));
      }
    }
    return boxes;
  }
}

BookTextLayout layoutText(
  Section section,
  TextStyle style,
  double width, [
  double height = 600,
]) {
  final result = BookTextLayout()
    .._source = section
    .._style = style;
  final blocks = section.paragraphs.isEmpty
      ? [BookParagraph(0, section.text.length, const ParagraphFormat())]
      : section.paragraphs;
  final size = style.fontSize ?? 19.5;
  final centeredPage = blocks.every((b) => b.format.align == 'center');
  double y = 0, after = 0;
  int i = 0;
  try {
    for (final (j, block) in blocks.indexed) {
      final f = block.format;
      final first = i;
      while (i < section.styles.length &&
          section.styles[i].integer('start') < block.end) {
        i++;
      }
      final quoteStart =
          f.quote &&
          !f.credit &&
          !f.verse &&
          (j == 0 || !blocks[j - 1].format.quote);
      if (y > 0)
        y +=
            math.max(
              after,
              math.max(quoteStart ? .6 : 0.0, math.max(f.before, block.space)),
            ) *
            size;
      if (y == 0 && !centeredPage && f.align == 'center' && f.before > 0) {
        y = math.min(f.before * size, height * .10);
      }
      after = math.max(
        f.after,
        f.credit ||
                f.quote &&
                    !f.verse &&
                    j + 1 < blocks.length &&
                    !blocks[j + 1].format.quote &&
                    !blocks[j + 1].format.credit
            ? .65
            : 0.0,
      );
      // Preserve enough width for words, even in a two-page phone layout.
      final left = math.min(
        math.max(f.left, f.quote && !f.verse ? 1.15 : 0.0) * size,
        width * .16,
      );
      final right = math.min(
        math.max(f.right, f.quote && !f.verse ? .6 : 0.0) * size,
        width * .12,
      );
      final lineWidth = width - left - right;
      final indent = math.min(math.max(0.0, f.indent * size), lineWidth * .12);
      final alignment = switch (f.align) {
        'center' => TextAlign.center,
        'right' || 'end' => TextAlign.right,
        // Narrow converted lines can spread three words across a whole
        // column. Keep their natural spacing at phone widths.
        'justify'
            when !f.quote && lineWidth >= size * (block.reflow ? 24 : 18) =>
          TextAlign.justify,
        _ => TextAlign.left,
      };
      final text = block.displayText(section.text);
      final type = f.credit
          ? style.copyWith(fontSize: size * .9, fontWeight: FontWeight.w500)
          : f.quote && !f.verse
          ? style.copyWith(fontStyle: FontStyle.italic)
          : f.verse
          ? style.copyWith(height: (style.height ?? 1.65) * .9)
          : style;
      final painter = _paragraphPainter(
        text,
        type,
        lineWidth,
        height,
        alignment,
        indent,
        section.styles,
        first,
        i,
        block.start,
      );
      final r = _ParagraphRun(
        painter,
        Offset(left, y),
        block.start,
        block.end,
        indent > 0 ? 1 : 0,
      );
      result._runs.add(r);
      final boxes = painter.inlinePlaceholderBoxes;
      if (boxes != null) {
        for (int j = r.prefix; j < boxes.length; j++) {
          result._images.add(r.shift(boxes[j]));
        }
      }
      y += painter.height;
    }
    // On a dedicated title page, balance the group as a whole. A tall
    // page still flows normally at large type sizes.
    if (centeredPage && y < height) {
      final dy = (height - y) / 2;
      for (final run in result._runs) {
        run.origin = run.origin.translate(0, dy);
      }
      for (int n = 0; n < result._images.length; n++) {
        final b = result._images[n];
        result._images[n] = ui.TextBox.fromLTRBD(
          b.left,
          b.top + dy,
          b.right,
          b.bottom + dy,
          b.direction,
        );
      }
    }
  } catch (_) {
    result.dispose();
    rethrow;
  }
  return result;
}

List<Leaf> paginate(
  Section section,
  int number,
  Size size,
  TextStyle style, {
  double illustrationHeight = 0,
  bool confirmedOnly = false,
  Set<String> skipped = const {},
}) {
  if (section.text.isEmpty) return [Leaf(number)];
  final painter = layoutText(section, style, size.width, size.height);
  try {
    final result = <Leaf>[];
    // Measure the exact replacement heading. Keep page offsets in the
    // original text coordinates used by ink, search and narration.
    final insets = <int, double>{};
    if (illustrationHeight > 0) {
      for (final o in section.openings) {
        final run = painter._runs.where((r) => r.start == o.start).firstOrNull;
        if (run == null) continue;
        painter.placeChapterHeading(
          illustrationHeight,
          size.width,
          page: Leaf(number, o.start, o.end, o.start == 0 ? 0 : run.origin.dy),
          confirmedOnly: confirmedOnly,
          skipped: skipped,
        );
        insets[o.start] = painter.chapterInset;
        painter._restore();
      }
    }
    double top = 0;
    int start = 0;
    double limit() => top + size.height - (insets[start] ?? 0);
    for (final (j, run) in painter._runs.indexed) {
      // Start a real opening on its own leaf even when it occurs halfway
      // through an EPUB resource. Each illustrated leaf gets one heading.
      final opening = section.openings
          .where((o) => o.start == run.start)
          .firstOrNull;
      if (opening != null && run.start > start) {
        result.add(Leaf(number, start, run.start, top, run.origin.dy));
        top = run.origin.dy;
        start = run.start;
      }
      // Keep consecutive short verse lines together if the stanza fits
      // on one page. Longer songs break at their normal line boundaries.
      final blocks = section.paragraphs;
      final credit = blocks.isNotEmpty && blocks[j].format.align == 'right';
      if (blocks.isNotEmpty &&
          (credit ||
              blocks[j].format.verse &&
                  (j == 0 ||
                      !blocks[j - 1].format.verse ||
                      blocks[j].space > 0)) &&
          run.start > start) {
        int k = j;
        while (!credit &&
            k + 1 < blocks.length &&
            blocks[k + 1].format.verse &&
            blocks[k + 1].space == 0) {
          k++;
        }
        final last = painter._runs[k];
        final bottom = last.origin.dy + last.painter.height;
        if (bottom > limit() && bottom - run.origin.dy <= size.height * .6) {
          var next = run.start;
          var edge = run.origin.dy;
          // Avoid leaving a short attribution alone at the top of a page.
          if (credit && j > 0) {
            final quote = painter._runs[j - 1];
            final lines = quote.painter.computeLineMetrics();
            if (lines.isNotEmpty) {
              final line = lines[math.max(0, lines.length - 2)];
              final y = quote.origin.dy + line.baseline - line.ascent;
              final p = line.lineNumber == 0
                  ? quote.start
                  : quote.position(
                      Offset(quote.origin.dx, y + line.ascent / 2),
                    );
              if (p > start && bottom - y <= size.height) {
                next = p;
                edge = y;
              }
            }
          }
          result.add(Leaf(number, start, next, top, edge));
          start = next;
          top = edge;
        }
      }
      for (final line in run.painter.computeLineMetrics()) {
        final y = run.origin.dy + line.baseline - line.ascent;
        if (run.origin.dy + line.baseline + line.descent > limit() &&
            y > top + .1) {
          final p = line.lineNumber == 0
              ? run.start
              : run.position(Offset(run.origin.dx, y + line.ascent / 2));
          if (p > start) {
            result.add(Leaf(number, start, p, top, y));
            start = p;
            top = y;
          }
        }
      }
    }
    // Long EPUB chapters are split into storage sections. Do not leave a
    // single trailing word on an otherwise empty leaf at a section boundary.
    // Reuse measured line edges so annotation and narration offsets stay put.
    if (result.isNotEmpty && section.paragraphs.isNotEmpty) {
      final last = painter._runs.last;
      final bottom = last.origin.dy + last.painter.height;
      final prior = result.last;
      if (bottom - top < size.height * .22 &&
          top - prior.top > size.height * .65 &&
          !section.openings.any((o) => o.start == start) &&
          !section.paragraphs.last.format.verse &&
          section.paragraphs.last.format.align != 'right') {
        int split = start;
        double edge = top;
        for (int j = painter._runs.length - 1; j >= 0; j--) {
          final run = painter._runs[j];
          if (run.origin.dy + run.painter.height < top - size.height * .45 ||
              section.paragraphs[j].format.verse)
            break;
          for (final line in run.painter.computeLineMetrics().reversed) {
            final y = run.origin.dy + line.baseline - line.ascent;
            if (y >= edge ||
                bottom - y > size.height ||
                y - prior.top < size.height * .45)
              continue;
            final p = line.lineNumber == 0
                ? run.start
                : run.position(Offset(run.origin.dx, y + line.ascent / 2));
            if (p > prior.start &&
                p < split &&
                !section.openings.any((o) => o.start < p && p < o.end)) {
              edge = y;
              split = p;
            }
            if (bottom - edge >= size.height * .32) break;
          }
          if (bottom - edge >= size.height * .32) break;
        }
        if (split < start) {
          result.last = Leaf(number, prior.start, split, prior.top, edge);
          start = split;
          top = edge;
        }
      }
    }
    result.add(Leaf(number, start, section.text.length, top));
    return result;
  } finally {
    painter.dispose();
  }
}

class BookView extends StatefulWidget {
  const BookView(this.s, {super.key});
  final NativeSession s;
  @override
  State<BookView> createState() => _BookViewState();
}

class _BookViewState extends State<BookView> {
  Object? fingerprint;
  int serial = 0;
  double distance = 0;
  NativeSession get s => widget.s;
  Future<void> flow(
    ReaderDocument doc,
    Size size,
    TextStyle style,
    int id,
    ({double height, bool confirmed, String skip}) art,
  ) async {
    if (!mounted || doc.closed || serial != id || doc != s.doc) return;
    final word = s.highlight.value, track = s.timing;
    if (s.following &&
        s.linked &&
        track != null &&
        word >= 0 &&
        word < track.starts.length) {
      final section = track.section(word);
      s.current!.addAll({
        'page': section,
        'pageOffset': track.starts[word] - track.bases[section],
      });
    }
    final layoutKey = (
      doc.revision,
      art,
      size,
      style.fontFamily,
      style.fontSize,
      style.height,
    );
    final cached = doc.layouts.remove(layoutKey);
    final pages = cached ?? <Leaf>[];
    doc.measuredStarts.clear();
    // Measure the resume section first. Only lightweight line boundaries
    // survive once a section has been measured.
    final visible = <int, List<Leaf>>{};
    final skipped = art.skip.isEmpty
        ? const <String>{}
        : art.skip.split(',').toSet();
    List<Leaf> layout(int j) => visible.putIfAbsent(
      j,
      () => paginate(
        doc.sections[j],
        j,
        size,
        style,
        illustrationHeight: art.height,
        confirmedOnly: art.confirmed,
        skipped: skipped,
      ),
    );
    if (doc.measuring) doc.measure = layout;
    if (cached == null &&
        doc.flow &&
        doc.sections.length > 8 &&
        mounted &&
        !doc.closed &&
        id == serial) {
      final n = s.current!.integer('page').clamp(0, doc.sections.length - 1);
      for (
        int j = math.max(0, n - 1);
        j <= math.min(n + 1, doc.sections.length - 1);
        j++
      ) {
        layout(j);
      }
      doc.measuring = true;
      doc.measure = layout;
      doc.pages = [
        for (int j = 0; j < doc.sections.length; j++)
          ...(visible[j] ?? [Leaf(j)]),
      ];
      final offset = s.current!.integer('pageOffset');
      s.jump(doc.pageAt(n, offset), position: offset, automatic: true);
      await WidgetsBinding.instance.endOfFrame;
    }
    final budget = Stopwatch()..start();
    for (int i = 0; cached == null && i < doc.sections.length; i++) {
      if (!mounted || doc.closed || serial != id) return;
      doc.measuredStarts.add(pages.length);
      if (doc.measuring &&
          s.current!.integer('page') == i &&
          s.reader.flag('chrome')) {
        s.announce();
      }
      if (doc.flow) {
        pages.addAll(layout(i));
      } else {
        pages.add(Leaf(i));
      }
      if (budget.elapsedMilliseconds >= (doc.prioritizeCount ? 10 : 6)) {
        if (s.speech.book != null && s.linked && !doc.prioritizeCount)
          await Future<void>.delayed(const Duration(milliseconds: 12));
        await WidgetsBinding.instance.endOfFrame;
        budget.reset();
      }
    }
    if (!mounted || doc.closed || serial != id) return;
    if (doc.flow && pages.length <= 8000) {
      if (doc.layouts.length >= 2) doc.layouts.remove(doc.layouts.keys.first);
      doc.layouts[layoutKey] = pages;
    }
    doc.measuredStarts.clear();
    doc.measuring = false;
    doc.prioritizeCount = false;
    doc.measure = null;
    doc.pages = pages;
    final requested = doc.requestedPage;
    doc.requestedPage = null;
    if (requested != null && requested < pages.length) {
      s.jump(requested);
      return;
    }
    final offset = s.current!.integer('pageOffset');
    final index = doc.pageAt(s.current!.integer('page'), offset);
    s.jump(index, position: offset, automatic: true);
    if (s.linked &&
        s.following &&
        (!s.audio.value.flag('paused') || s.sample > 0)) {
      s.highlight.value = -1;
      s.syncTime();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = s.reader, d = s.doc;
    if (d == null)
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LoadingIndicator(),
            const SizedBox(height: 14),
            Text(
              '${tr(context, 'Opening')} ${r.str('title')}…',
              textAlign: TextAlign.center,
            ),
            Text(tr(context, 'Restoring your reading position')),
            TextButton(
              onPressed: () => s.send('close'),
              child: Text(tr(context, 'Cancel')),
            ),
          ],
        ),
      );
    final white = s.prefs.flag('whitePage'), warm = s.prefs.flag('night');
    final bg = d.flow
        ? _paper(context, s)
        : white
        ? Colors.white
        : warm
        ? const Color(0xff241c16)
        : colors(context).surface;
    final style = _readerType(context, s);
    final spread = r['layout'] == 'spread';
    final requestedX = d.flow ? r.number('readingMarginX', 20) : 0.0,
        requestedY = d.flow ? r.number('readingMarginY', 36) : 0.0;
    return ColoredBox(
      color: bg,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (c, bounds) {
            final column = bounds.maxWidth / (spread ? 2 : 1);
            // Clamp the padding itself. A larger painter than the padded
            // viewport loses letters in a narrow spread or in landscape.
            // Reserve a small ink gutter even at zero margins. The painter
            // can use it without changing logical word or drawing positions.
            final mx = math
                .max(requestedX, d.flow ? (style.fontSize ?? 19.5) * .22 : 0.0)
                .clamp(0.0, math.max(0.0, (column - 96) / 2))
                .toDouble();
            final my = requestedY
                .clamp(0.0, math.max(0.0, (bounds.maxHeight - 128) / 2))
                .toDouble();
            final size = Size(column - 2 * mx, bounds.maxHeight - 2 * my);
            final rules = _chapterRules(s);
            final art = (
              height:
                  d.flow &&
                      !spread &&
                      _showDunes(s) &&
                      bounds.maxHeight > 500 &&
                      d.hasOpenings
                  ? _artHeight(bounds.maxWidth)
                  : 0.0,
              confirmed: rules.flag('confirmed'),
              skip: rules.items('skip').whereType<String>().join(','),
            );
            final key = (d, d.revision, size, style, art);
            if (fingerprint != key) {
              fingerprint = key;
              final id = ++serial;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                flow(d, size, style, id, art);
              });
            }
            if (d.pages.isEmpty)
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const LoadingIndicator(),
                    Text('${tr(c, 'Calculating pages')}…'),
                  ],
                ),
              );
            final i = r.integer('page').clamp(0, d.pages.length - 1);
            final reading = r['tool'] == 'read';
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: reading
                  ? (e) => s.pageTap(e.localPosition.dx / bounds.maxWidth)
                  : null,
              onHorizontalDragStart: reading ? (_) => distance = 0 : null,
              onHorizontalDragUpdate: reading
                  ? (e) => distance += e.delta.dx
                  : null,
              onHorizontalDragEnd: reading
                  ? (e) => s.swipe(distance, e.primaryVelocity ?? 0)
                  : null,
              child: _ImageFrame(
                session: s,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  textDirection: r.flag('rtl')
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  children: [
                    for (int p = i; p < i + (spread ? 2 : 1); p++)
                      Expanded(
                        child: p >= d.pages.length
                            ? const SizedBox()
                            : Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: mx,
                                  vertical: my,
                                ),
                                child: LeafView(
                                  s,
                                  d,
                                  d.pages[p],
                                  style,
                                  size,
                                  viewport: bounds.biggest,
                                  key: ValueKey((
                                    d,
                                    d.pages[p].section,
                                    d.pages[p].start,
                                    d.revision,
                                    size,
                                    style,
                                  )),
                                ),
                              ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// Keep the full-size image coordinate system for existing ink. Only the
// presentation is scaled when the image toolbar is visible.
class _ImageFrame extends StatelessWidget {
  const _ImageFrame({required this.session, required this.child});
  final NativeSession session;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final reader = session.reader;
    if (!_isImage(reader)) return child;
    final visible =
        reader.flag('chrome') || reader.str('tool', 'read') != 'read';
    return ValueListenableBuilder<double>(
      valueListenable: session.readerPanelHeight,
      child: child,
      builder: (context, measured, image) {
        final safe = MediaQuery.paddingOf(context).bottom;
        final height = measured > 0 ? math.max(0.0, measured - safe) : 0.0;
        return LayoutBuilder(
          builder: (c, bounds) {
            return Padding(
              padding: EdgeInsets.only(
                top: visible ? kToolbarHeight : 0.0,
                bottom: visible
                    ? math.min(bounds.maxHeight * .55, height)
                    : 0.0,
              ),
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox.fromSize(size: bounds.biggest, child: image),
              ),
            );
          },
        );
      },
    );
  }
}

class LeafView extends StatefulWidget {
  const LeafView(
    this.s,
    this.d,
    this.page,
    this.style,
    this.size, {
    this.viewport,
    super.key,
  });
  final Size? viewport;
  final NativeSession s;
  final ReaderDocument d;
  final Leaf page;
  final TextStyle style;
  final Size size;
  @override
  State<LeafView> createState() => _LeafState();
}

class _LeafState extends State<LeafView> {
  NativeSession get s => widget.s;
  ReaderDocument get d => widget.d;
  Leaf get page => widget.page;
  Section get section => d.sections[page.section];
  BookTextLayout? text;
  pdf.PdfPageRawText? raw;
  ui.Image? image;
  Object? failure;
  Offset? second;
  Rect target = Rect.zero;
  Data? stroke;
  int? _pointer;
  int? anchor;
  final transform = TransformationController();
  bool get drawing => s.reader['tool'] != 'read';
  @override
  void initState() {
    super.initState();
    if (d.flow && section.image == null) {
      text = layoutText(
        section,
        widget.style,
        widget.size.width,
        widget.size.height,
      );
      if (text!.inlinePlaceholderBoxes?.isNotEmpty == true) loadIllustrations();
    } else {
      loadImage();
    }
  }

  final illustrations = <(ui.Image, Rect, int)>[];
  Future<void> loadIllustrations() async {
    final boxes = text!.inlinePlaceholderBoxes!;
    int n = 0;
    for (final style in section.styles) {
      if (style['image'] == null) continue;
      final box = boxes[n++].toRect().shift(Offset(0, -page.top));
      if (!box.overlaps(Offset.zero & widget.size) || !mounted) continue;
      try {
        final bytes = await archiveImage(d.file, style.str('image'));
        if (!mounted) return;
        final codec = await ui.instantiateImageCodecWithSize(
          await ui.ImmutableBuffer.fromUint8List(bytes),
          getTargetSize: (w, h) {
            final scale = math.min(
              1.0,
              math.min(box.width * 2 / w, box.height * 2 / h),
            );
            return ui.TargetImageSize(width: math.max(1, (w * scale).round()));
          },
        );
        try {
          final img = (await codec.getNextFrame()).image;
          if (!mounted) {
            img.dispose();
            return;
          }
          final width = math.min(
            box.width,
            style.number('width', box.width * style.number('fraction', 1)),
          );
          final scale = math.min(
            1.0,
            math.min(width / img.width, box.height / img.height),
          );
          setState(
            () => illustrations.add((
              img,
              Rect.fromCenter(
                center: box.center,
                width: img.width * scale,
                height: img.height * scale,
              ),
              style.integer('start'),
            )),
          );
        } finally {
          codec.dispose();
        }
      } catch (_) {
        /* A damaged illustration must not hide the rest of the text. */
      }
    }
  }

  Future<void> loadImage() async {
    try {
      final width = (widget.size.width * 2.5).clamp(320, 1440).round();
      final pdfPage = d.pdfFile?.pages[page.section];
      ui.Image decoded;
      if (pdfPage != null) {
        raw = await pdfPage.loadText();
        if (!mounted) return;
        d.sections[page.section] = Section(raw?.fullText ?? '');
        final scale = math.min(
          width / pdfPage.width,
          math.sqrt(2400000 / (pdfPage.width * pdfPage.height)),
        );
        final img = await pdfPage.render(
          fullWidth: pdfPage.width * scale,
          fullHeight: pdfPage.height * scale,
        );
        if (img == null) throw StateError('Page rendering failed');
        try {
          final ready = Completer<ui.Image>();
          ui.decodeImageFromPixels(
            img.pixels,
            img.width,
            img.height,
            ui.PixelFormat.bgra8888,
            ready.complete,
          );
          decoded = await ready.future;
        } finally {
          img.dispose();
        }
      } else {
        final data = d.loose
            ? await readLoosePage(await s.materialize(s.current!, page.section))
            : await archiveImage(d.file, section.image!);
        if (!mounted) return;
        final buffer = await ui.ImmutableBuffer.fromUint8List(data);
        try {
          final descriptor = await ui.ImageDescriptor.encoded(buffer);
          try {
            final scale = math.min(
              1.0,
              math.min(
                width / descriptor.width,
                math.sqrt(2400000 / (descriptor.width * descriptor.height)),
              ),
            );
            final codec = await descriptor.instantiateCodec(
              targetWidth: math.max(1, (descriptor.width * scale).round()),
            );
            try {
              decoded = (await codec.getNextFrame()).image;
            } finally {
              codec.dispose();
            }
          } finally {
            descriptor.dispose();
          }
        } finally {
          buffer.dispose();
        }
      }
      if (!mounted) {
        decoded.dispose();
        return;
      }
      image = decoded;
      setState(() {});
    } catch (e) {
      if (mounted) setState(() => failure = e);
    }
  }

  @override
  void dispose() {
    text?.dispose();
    transform.dispose();
    for (final pair in illustrations) {
      pair.$1.dispose();
    }
    image?.dispose();
    super.dispose();
  }

  Rect charBox(pdf.PdfRect rect) {
    final p = d.pdfFile!.pages[page.section];
    final x = target.width / p.width, y = target.height / p.height;
    return Rect.fromLTRB(
      target.left + rect.left * x,
      target.bottom - rect.top * y,
      target.left + rect.right * x,
      target.bottom - rect.bottom * y,
    );
  }

  int position(Offset p) {
    if (text != null)
      return text!.getPositionForOffset(p + Offset(0, page.top)).offset;
    if (raw != null) {
      final chars = raw!.charRects;
      for (int i = 0; i < chars.length; i++) {
        if (charBox(chars[i]).inflate(1.5).contains(p)) return i;
      }
    }
    return -1;
  }

  double distance = 0;
  void tap(Offset p, double fraction) {
    final i = position(p);
    for (final r in section.styles) {
      if (r['note'] != null &&
          i >= r.integer('start') &&
          i <= r.integer('end')) {
        s.onPrompt?.call('note', {'value': r['note']});
        return;
      }
    }
    s.pageTap(transform.value.getMaxScaleOnAxis() > 1.01 ? .5 : fraction);
  }

  List get ink => s.state['ink'].putIfAbsent(page.section.toString(), () => []);
  void draw(PointerEvent e, Size size) {
    if (!drawing ||
        s.prefs.flag('stylus') && e.kind != PointerDeviceKind.stylus)
      return;
    if (_pointer != null && e.pointer != _pointer) return;
    final p = e.localPosition;
    // A reflowable book can also contain dedicated image pages. Anchor
    // new ink to the image itself as the linked reading panel expands.
    final picture = image != null && d.flow && !target.isEmpty;
    final xy = picture
        ? [
            (p.dx - target.left) / target.width,
            (p.dy - target.top) / target.height,
          ]
        : [
            p.dx / size.width,
            text == null
                ? p.dy / size.height
                : text!.inkY(p.dy, toSource: true) / widget.size.height,
          ];
    final pos = position(p);
    if (e is PointerDownEvent) {
      _pointer = e.pointer;
      anchor = pos;
      stroke = {
        if (text != null) 'flowInk': true,
        if (picture) 'imageInk': true,
        'drawnAt': DateTime.now().microsecondsSinceEpoch,
        'tool': s.reader['tool'],
        'color': s.reader['color'],
        'width':
            s.reader.number('width') /
            (picture ? target.shortestSide : size.shortestSide),
        'anchor': page.start,
        'points': <dynamic>[],
      };
      ink.add(stroke);
    }
    if (stroke == null) return;
    if (e is PointerMoveEvent || e is PointerDownEvent) {
      stroke!['points'].add(xy);
      if (stroke!['tool'] == 'marker' &&
          pos >= 0 &&
          anchor! >= 0 &&
          pos != anchor) {
        stroke!['ranges'] = [
          [math.min(pos, anchor!), math.max(pos, anchor!)],
        ];
      }
      s.paintRevision.value++;
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      stroke = null;
      _pointer = null;
      s.completeStroke();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (image != null &&
        d.flow &&
        (s.reader.flag('chrome') || drawing) &&
        (s.state['ink']?[page.section.toString()] as List?)?.cast<Data>().any(
              (stroke) => !stroke.flag('imageInk'),
            ) !=
            true) {
      return ValueListenableBuilder<double>(
        valueListenable: s.readerPanelHeight,
        builder: (c, height, _) => _pageContent(
          c,
          math.max(60, height - MediaQuery.paddingOf(c).bottom),
        ),
      );
    }
    return _pageContent(context, 0);
  }

  Widget _pageContent(BuildContext context, double panel) {
    if (failure != null) {
      final current = s.current;
      if (d.flow &&
          page.section == 0 &&
          section.image != null &&
          current != null) {
        return Center(
          child: FractionallySizedBox(
            heightFactor: .7,
            child: AspectRatio(aspectRatio: 2 / 3, child: Cover(s, current)),
          ),
        );
      }
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.broken_image_outlined, size: 40),
            const SizedBox(height: 8),
            Text(tr(context, 'Image unavailable')),
            TextButton.icon(
              icon: const Icon(Icons.refresh),
              label: Text(tr(context, 'Try again')),
              onPressed: () {
                setState(() => failure = null);
                loadImage();
              },
            ),
          ],
        ),
      );
    }
    if (text == null && image == null)
      return const Center(child: LoadingIndicator());
    final size = widget.size;
    var canvas = size;
    final windowed = text != null && s.reader['layout'] != 'spread';
    if (text != null) {
      final width = (widget.viewport ?? size).width;
      final art =
          windowed && _showDunes(s) && (widget.viewport ?? size).height > 500;
      final rules = _chapterRules(s);
      // Preserve the original page coordinate system wherever ink is visible.
      final strokes = s.state['ink']?[page.section.toString()] as List?;
      final originalInk =
          strokes?.cast<Data>().any(
            (stroke) =>
                !stroke.flag('flowInk') &&
                stroke.items('ranges').isEmpty &&
                (stroke['anchor'] == null ||
                    d.pageAt(page.section, stroke.integer('anchor')) ==
                        d.pageAt(page.section, page.start)),
          ) ??
          false;
      text!.placeChapterHeading(
        art && !originalInk ? _artHeight(width) : 0,
        size.width,
        page: page,
        confirmedOnly: rules.flag('confirmed'),
        skipped: rules.items('skip').whereType<String>().toSet(),
      );
      canvas = Size(
        size.width,
        math.max(
          size.height,
          math.min(size.height, page.bottom - page.top) + text!.chapterInset,
        ),
      );
    }
    if (image != null) {
      final ratio = image!.height / image!.width;
      if (!d.flow && s.reader['layout'] == 'width')
        canvas = Size(size.width, math.max(size.height, size.width * ratio));
      // Fit dedicated EPUB images above the linked player as the dock
      // expands. The full canvas remains available for gestures and ink.
      final margin = ((widget.viewport ?? size).height - size.height) / 2;
      final top = panel == 0
          ? 0.0
          : math.max(0.0, kToolbarHeight - margin + 12);
      final bottom = panel == 0 ? 0.0 : math.max(0.0, panel - margin + 14);
      final room = math.max(1.0, canvas.height - top - bottom);
      final w = math.min(
        d.flow
            ? math.min(
                image!.width.toDouble(),
                canvas.width * section.imageFraction,
              )
            : canvas.width,
        room / ratio,
      );
      target = Rect.fromCenter(
        center: Offset(canvas.width / 2, top + room / 2),
        width: w,
        height: w * ratio,
      );
    }
    final listen = drawing ? (PointerEvent e) => draw(e, canvas) : null;
    Widget leaf = Listener(
      onPointerDown: listen ?? (s.linked ? (_) => s.retainTouchedPage() : null),
      onPointerMove: listen,
      onPointerUp: listen,
      onPointerCancel: listen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: drawing
            ? null
            : (e) => tap(
                e.localPosition,
                s.reader['layout'] == 'spread'
                    ? e.globalPosition.dx / MediaQuery.sizeOf(context).width
                    : e.localPosition.dx / widget.size.width,
              ),
        onDoubleTapDown: !drawing && s.linked
            ? (e) => second = e.localPosition
            : null,
        onLongPressStart: !drawing && s.linked && text != null
            ? (e) => _phraseActions(context, this, position(e.localPosition))
            : null,
        onDoubleTap: !drawing && s.linked
            ? () {
                if (second != null) s.seekWord(page.section, position(second!));
              }
            : null,
        onHorizontalDragStart: drawing ? null : (_) => distance = 0,
        onHorizontalDragUpdate: drawing ? null : (e) => distance += e.delta.dx,
        onHorizontalDragEnd: drawing
            ? null
            : (e) {
                if (transform.value.getMaxScaleOnAxis() <= 1.01)
                  s.swipe(distance, e.primaryVelocity ?? 0);
              },
        child: RepaintBoundary(
          child: CustomPaint(
            size: canvas,
            painter: LeafPainter(this, _ReaderPalette.of(context)),
          ),
        ),
      ),
    );
    if (image != null) {
      leaf = InteractiveViewer(
        transformationController: transform,
        scaleEnabled: !drawing,
        panEnabled: !drawing,
        constrained: false,
        child: SizedBox.fromSize(size: canvas, child: leaf),
      );
    }
    if (windowed &&
        (drawing ||
            s.reader.flag('chrome') ||
            text!.illustrationTops.isNotEmpty)) {
      final viewport = widget.viewport ?? canvas;
      return OverflowBox(
        minHeight: viewport.height,
        maxHeight: viewport.height,
        minWidth: viewport.width,
        maxWidth: viewport.width,
        child: _TextWindow(
          view: this,
          child: SizedBox.fromSize(size: canvas, child: leaf),
        ),
      );
    }
    return text != null ? leaf : ClipRect(child: leaf);
  }
}

class LeafPainter extends CustomPainter {
  LeafPainter(this.view, this.palette)
    : super(
        repaint: Listenable.merge([view.s.highlight, view.s.paintRevision]),
      );
  final _LeafState view;
  final _ReaderPalette palette;
  @override
  bool shouldRepaint(LeafPainter old) => true;
  @override
  void paint(Canvas canvas, Size size) {
    final s = view.s, page = view.page;
    final length = view.section.text.length;
    final text = view.text, image = view.image;
    canvas.save();
    // TextPainter lays out advances, not the overhanging ink of italic
    // glyphs. Allow strokes into the margin while keeping the leaf edges
    // vertically exact, so adjacent pages never paint over each other.
    final gutter = text == null
        ? 0.0
        : (view.widget.style.fontSize ?? 19.5) * .32;
    canvas.clipRect(
      Rect.fromLTRB(
        -gutter,
        0,
        size.width + gutter,
        math.min(
          size.height,
          page.bottom - page.top + (text?.chapterInset ?? 0),
        ),
      ),
    );
    if (image != null) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        view.target,
        Paint()..filterQuality = FilterQuality.low,
      );
    }
    void emphasize(int a, int b, Color color, {bool estimated = false}) {
      if (a < 0 || b <= a || a >= length) return;
      void mark(Rect r) {
        final rect = r.inflate(1);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(3)),
          Paint()..color = color,
        );
        if (estimated) {
          final paint = Paint()
            ..color = view.widget.style.color ?? Colors.black
            ..strokeWidth = 1.4;
          for (double x = r.left; x < r.right; x += 5) {
            canvas.drawLine(
              Offset(x, r.bottom),
              Offset(math.min(x + 2, r.right), r.bottom),
              paint,
            );
          }
        }
      }

      if (text != null) {
        for (final box in text.getBoxesForSelection(
          TextSelection(baseOffset: a, extentOffset: math.min(b, length)),
        )) {
          mark(box.toRect().shift(Offset(0, -page.top)));
        }
      } else if (view.raw != null) {
        final chars = view.raw!.charRects;
        for (int i = a; i < math.min(chars.length, b); i++) {
          mark(view.charBox(chars[i]));
        }
      }
    }

    final m = s.selection;
    if (m != null && m['page'] == page.section)
      emphasize(m.integer('start'), m.integer('end'), const Color(0x7794adeb));
    final track = s.timing, i = s.highlight.value;
    if (track != null &&
        i >= 0 &&
        i < track.times.length &&
        track.section(i) == page.section) {
      final base = track.bases[page.section], estimated = track.rank[i] < 2;
      final accent = (view.widget.style.color?.computeLuminance() ?? 0) > .5
          ? (palette.accent.computeLuminance() > .4
                ? palette.accent
                : palette.tone)
          : (palette.accent.computeLuminance() < .4
                ? palette.accent
                : palette.ink);
      if (!estimated && text != null) {
        final span = s.readingMap?.phrase(i);
        if (span != null) {
          emphasize(
            math.max(page.start, track.starts[span.first] - base),
            math.min(page.end, track.ends[span.last] - base),
            accent.withValues(alpha: .12),
          );
        }
      }
      emphasize(
        track.starts[i] - base,
        track.ends[i] - base,
        estimated ? const Color(0x22e4aa59) : accent.withValues(alpha: .36),
        estimated: estimated,
      );
    }
    text?.paint(canvas, Offset(0, -page.top));
    for (final (img, box, offset) in view.illustrations) {
      // Asynchronous inline images must follow their paragraph when an
      // earlier chapter title reserves space on this leaf.
      var shift = Offset.zero;
      if (text != null && text._original != null) {
        final i = text._runs.indexWhere(
          (r) => offset >= r.start && offset < r.end,
        );
        if (i >= 0) {
          final r = text._runs[i];
          shift = r.origin - (text._original![r] ?? r.origin);
        }
      }
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        box.shift(shift),
        Paint()..filterQuality = FilterQuality.low,
      );
    }
    final strokes = s.state['ink']?[page.section.toString()] as List?;
    if (strokes != null && strokes.isNotEmpty) {
      canvas.saveLayer(Offset.zero & size, Paint());
      for (final stroke in strokes.cast<Data>()) {
        final c = Color(
          0xff000000 |
              (int.tryParse(
                    stroke.str('color').replaceAll('#', ''),
                    radix: 16,
                  ) ??
                  0x993311),
        );
        final marker = stroke['tool'] == 'marker';
        if (stroke.items('ranges').isNotEmpty) {
          for (final range in stroke.items('ranges')) {
            emphasize(range[0], range[1], c.withValues(alpha: .31));
          }
          continue;
        }
        if (stroke['anchor'] is int &&
            view.d.pageAt(page.section, stroke.integer('anchor')) !=
                view.d.pageAt(page.section, page.start))
          continue;
        final width = stroke.number('width', .005);
        final rect = stroke.flag('imageInk') && !view.target.isEmpty
            ? view.target
            : Offset.zero & size;
        final brush = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth =
              (width > 1 && !stroke.flag('imageInk')
                  ? width
                  : width * rect.shortestSide) *
              (marker
                  ? 3
                  : stroke['tool'] == 'eraser'
                  ? 5
                  : 1)
          ..color = c.withValues(
            alpha: marker
                ? .36
                : stroke['tool'] == 'pencil'
                ? .63
                : 1,
          );
        if (stroke['tool'] == 'eraser') brush.blendMode = BlendMode.clear;
        final path = ui.Path();
        bool first = true;
        for (final pt in stroke.items('points')) {
          final x = rect.left + pt[0] * rect.width,
              y = text != null && stroke.flag('flowInk')
                  ? text.inkY(pt[1] * view.widget.size.height, toSource: false)
                  : rect.top + pt[1] * rect.height;
          if (first) {
            path.moveTo(x, y);
            first = false;
          }
          path.lineTo(x, y);
        }
        canvas.drawPath(path, brush);
      }
      canvas.restore();
    }
    canvas.restore();
  }
}
