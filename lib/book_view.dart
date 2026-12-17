part of 'main.dart';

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
  int pageAt(int section, int offset) => math.max(
    0,
    floorIndex(pages.length, (i) {
      final p = pages[i];
      return p.section < section || p.section == section && p.start <= offset;
    }),
  );
  bool measuring = false;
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
    final edits = details['edits'] as Data;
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
        final migration = relocateSections(original, sections, b, details);
        if (migration == null) {
          sections = original;
          s.notice('Kept the original layout to protect saved positions.');
        } else {
          if (anchored) {
            final revised = {...details, ...migration.$2, 'layout': 3};
            await s.store.record(b, revised);
            details.addAll(revised);
          }
          b['page'] = migration.$1;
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

// Only migrate annotations when their entire source fragment is unchanged.
// Never guess between repeated paragraphs, move a stroke to another text,
// or discard an edited section. The record carries its own layout version.
(int, Data)? relocateSections(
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

  final result = <String, dynamic>{};
  for (final field in ['edits', 'marks', 'ink']) {
    final map = <String, dynamic>{};
    for (final entry in (state[field] as Data).entries) {
      final parts = entry.key.split(':');
      final next = locate(int.tryParse(parts.first) ?? -1);
      if (next == null) return null;
      parts[0] = next.toString();
      if (map.containsKey(parts.join(':'))) return null;
      map[parts.join(':')] = entry.value;
    }
    result[field] = map;
  }
  final current = book.integer('page');
  final dest = current == 0 && book.integer('pageOffset') == 0
      ? 0
      : locate(current);
  return dest == null ? null : (dest, result);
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

TextPainter layoutText(
  Section section,
  TextStyle style,
  double width, [
  double height = 600,
]) {
  final dims = <PlaceholderDimensions>[];
  final spans = <InlineSpan>[], text = section.text;
  int i = 0;
  for (final range in section.styles) {
    final a = range.integer('start'), b = range.integer('end');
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
      textDirection: TextDirection.ltr,
    )
    ..setPlaceholderDimensions(dims)
    ..layout(maxWidth: width);
}

List<Leaf> paginate(Section section, int number, Size size, TextStyle style) {
  if (section.text.isEmpty) return [Leaf(number)];
  final painter = layoutText(section, style, size.width, size.height);
  try {
    final lines = painter.computeLineMetrics();
    final result = <Leaf>[];
    double top = 0;
    int start = 0;
    for (final line in lines) {
      final y = line.baseline - line.ascent;
      if (line.baseline + line.descent > top + size.height &&
          y > top + .1 &&
          line.lineNumber > 0) {
        final p = painter
            .getPositionForOffset(Offset(0, line.baseline - line.ascent / 2))
            .offset;
        if (p > start) {
          result.add(Leaf(number, start, p, top, y));
          start = p;
          top = y;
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
    final pages = <Leaf>[];
    // Measure the resume section first. Only lightweight line boundaries
    // survive once a section has been measured.
    final visible = <int, List<Leaf>>{};
    List<Leaf> layout(int j) =>
        visible.putIfAbsent(j, () => paginate(doc.sections[j], j, size, style));
    if (doc.measuring) doc.measure = layout;
    if (doc.flow &&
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
    for (int i = 0; i < doc.sections.length; i++) {
      if (!mounted || doc.closed || serial != id) return;
      if (doc.flow) {
        pages.addAll(layout(i));
      } else {
        pages.add(Leaf(i));
      }
      if (budget.elapsedMilliseconds >= 6) {
        if (s.speech.book != null && s.linked)
          await Future<void>.delayed(const Duration(milliseconds: 40));
        await WidgetsBinding.instance.endOfFrame;
        budget.reset();
      }
    }
    if (!mounted || doc.closed || serial != id) return;
    doc.measuring = false;
    doc.measure = null;
    doc.pages = pages;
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
    if (d == null) return const Center(child: CircularProgressIndicator());
    final white = s.prefs.flag('whitePage'), warm = s.prefs.flag('night');
    final bg = white
        ? Colors.white
        : warm
        ? const Color(0xff241c16)
        : colors(context).surface;
    final fg = white
        ? Colors.black
        : warm
        ? const Color(0xffeddbbb)
        : colors(context).onSurface;
    final style = TextStyle(
      fontFamily: switch (r['readingFont']) {
        'sans' => 'DM Sans',
        'serif' => 'serif',
        _ => s.prefs.str('bookFont', 'serif'),
      },
      height: r.number('readingLeading', 1.65),
      fontSize: r.number('readingSize', 100) * .195,
      color: fg,
    );
    final spread = r['layout'] == 'spread';
    final mx = d.flow ? r.number('readingMarginX', 20) : 0.0,
        my = d.flow ? r.number('readingMarginY', 36) : 0.0;
    return ColoredBox(
      color: bg,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (c, bounds) {
            final size = Size(
              math.max(30, bounds.maxWidth / (spread ? 2 : 1) - 2 * mx),
              math.max(40, bounds.maxHeight - 2 * my),
            );
            final key = (d, d.revision, size, style);
            if (fingerprint != key) {
              fingerprint = key;
              final id = ++serial;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                flow(d, size, style, id);
              });
            }
            if (d.pages.isEmpty)
              return const Center(child: CircularProgressIndicator());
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
              child: Row(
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
            );
          },
        ),
      ),
    );
  }
}

class LeafView extends StatefulWidget {
  const LeafView(this.s, this.d, this.page, this.style, this.size, {super.key});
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
  TextPainter? text;
  pdf.PdfPageRawText? raw;
  ui.Image? image;
  Object? failure;
  Offset? second;
  Rect target = Rect.zero;
  Data? stroke;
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

  final illustrations = <(ui.Image, Rect)>[];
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
    final p = e.localPosition;
    final xy = [p.dx / size.width, p.dy / size.height];
    final pos = position(p);
    if (e is PointerDownEvent) {
      anchor = pos;
      stroke = {
        'tool': s.reader['tool'],
        'color': s.reader['color'],
        'width': s.reader.number('width') / size.shortestSide,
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
      s.persist();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (failure != null) return Center(child: Text(failure.toString()));
    if (text == null && image == null)
      return const Center(child: CircularProgressIndicator());
    final size = widget.size;
    var canvas = size;
    if (image != null) {
      final ratio = image!.height / image!.width;
      if (!d.flow && s.reader['layout'] == 'width')
        canvas = Size(size.width, math.max(size.height, size.width * ratio));
      final w = math.min(
        d.flow
            ? math.min(
                image!.width.toDouble(),
                canvas.width * section.imageFraction,
              )
            : canvas.width,
        canvas.height / ratio,
      );
      target = Rect.fromCenter(
        center: canvas.center(Offset.zero),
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
          child: CustomPaint(size: canvas, painter: LeafPainter(this)),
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
    return ClipRect(child: leaf);
  }
}

class LeafPainter extends CustomPainter {
  LeafPainter(this.view)
    : super(
        repaint: Listenable.merge([view.s.highlight, view.s.paintRevision]),
      );
  final _LeafState view;
  @override
  bool shouldRepaint(LeafPainter old) => true;
  @override
  void paint(Canvas canvas, Size size) {
    final s = view.s, page = view.page;
    final length = view.section.text.length;
    final text = view.text, image = view.image;
    canvas.save();
    canvas.clipRect(
      Offset.zero &
          Size(size.width, math.min(size.height, page.bottom - page.top)),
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
      emphasize(
        track.starts[i] - base,
        track.ends[i] - base,
        estimated ? const Color(0x44e4aa59) : const Color(0xa6ecb23f),
        estimated: estimated,
      );
    }
    text?.paint(canvas, Offset(0, -page.top));
    for (final (img, box) in view.illustrations) {
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        box,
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
        final brush = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth =
              (width > 1 ? width : width * size.shortestSide) *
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
          final x = pt[0] * size.width, y = pt[1] * size.height;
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
