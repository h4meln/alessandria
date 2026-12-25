import 'dart:convert';

import 'package:alessandria/documents.dart';
import 'package:alessandria/main.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html;
import 'package:material_ui/material_ui.dart';

Section parse(String markup) =>
    chapter(html.parse(markup), '', (_) => null, (_) => null).first;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'printed lines reflow without changing bookmark and selection offsets',
    () {
      final lines = [
        for (int i = 0; i < 12; i++)
          'these are the words that continue onto another printed line $i',
      ];
      final section = parse(
        '<p>${lines.join('</p><p>')}</p><p>— A new voice.</p>'
        '<p class="verse">two<br>lines</p><p class="p-indent-inverse">End.</p>',
      );
      expect(section.text, startsWith(lines.join('\n\n')));
      final first = section.paragraphs.first;
      expect(first.reflow, isTrue);
      final display = first.displayText(section.text);
      expect(display, isNot(contains('\n')));
      expect(display.length, first.end);
      expect(display.indexOf(lines[8]), section.text.indexOf(lines[8]));
      expect(section.paragraphs, hasLength(4));
      expect(section.paragraphs[2].format.verse, isTrue);
      expect(section.paragraphs.last.format.verse, isFalse);
      final at = section.text.indexOf(lines[8]);
      final layout = layoutText(section, const TextStyle(fontSize: 16), 340);
      addTearDown(layout.dispose);
      final box = layout
          .getBoxesForSelection(
            TextSelection(baseOffset: at, extentOffset: at + 5),
          )
          .first
          .toRect();
      expect(
        layout.getPositionForOffset(box.center).offset,
        inInclusiveRange(at, at + 5),
      );
    },
  );
  test('ordinary short paragraphs and verse keep their own boundaries', () {
    final section = parse(
      '<p>First line.</p><p>Second paragraph.</p>'
      '<blockquote><p>A quotation.</p><p><cite>A writer</cite></p></blockquote>',
    );
    expect(section.paragraphs, hasLength(4));
    expect(section.paragraphs[2].format.quote, true);
    expect(section.paragraphs.last.format.credit, true);
    expect(section.paragraphs.last.format.align, 'right');
    expect(section.openings, isEmpty);
  });
  test('named openings start a new page and never consume prose', () {
    final s = parse(
      '<p>By the author.</p><p>PREMESSA</p><p>Il vento</p>'
      '<p>${'This is a longer introductory paragraph. ' * 2}</p>'
      '<p>EPILOGO</p><p>Last words.</p>',
    );
    expect(s.openings, hasLength(2));
    final intro = s.openings.first;
    final caption = chapterCaption(s.text.substring(intro.start, intro.end));
    expect(caption.label, 'PREMESSA');
    expect(caption.title, 'Il vento');
    final leaves = paginate(
      s,
      1,
      const Size(350, 720),
      const TextStyle(fontSize: 16),
    );
    expect(leaves.map((l) => l.start), [0, intro.start, s.openings.last.start]);
    expect(leaves.last.end, s.text.length);
  });
  test('an illustration reserves space before the last line is placed', () {
    final section = parse(
      '<h1>PREMESSA</h1><p>${'Across the river the rain fell quietly. ' * 45}</p>',
    );
    const style = TextStyle(fontSize: 16, height: 1.4);
    const size = Size(340, 580);
    final plain = paginate(section, 0, size, style);
    final art = paginate(section, 0, size, style, illustrationHeight: 128);
    expect(art.first.end, lessThan(plain.first.end));
    final layout = layoutText(section, style, size.width, size.height);
    addTearDown(layout.dispose);
    layout.placeChapterHeading(128, size.width, page: art.first);
    expect(
      art.first.bottom + layout.chapterInset,
      lessThanOrEqualTo(size.height + 1),
    );
    for (var i = 1; i < art.length; i++) {
      expect(art[i].start, art[i - 1].end);
    }
    expect(art.last.end, section.text.length);
    expect(
      paginate(
        section,
        0,
        size,
        style,
        illustrationHeight: 128,
        skipped: {'0:0'},
      ).first.end,
      plain.first.end,
    );
  });
  test('same-level chapter and first subheading receive one illustration', () {
    final s = parse(
      '<h1 class="title-chapter">1<br>The first tide</h1>'
      '<h1 class="title-chapter1"><i>A small wave</i></h1><p>Shore.</p>'
      '<h1 class="title-chapter1">Later</h1><p>Another wave.</p>',
    );
    expect(s.openings, hasLength(1));
    expect(s.text.substring(0, s.openings.single.end), '1\nThe first tide');
    expect(s.text, contains('A small wave'));
    expect(s.paragraphs, hasLength(5));
  });
  test('numbered publisher styles alone still identify actual chapters', () {
    final s = parse(
      '<h1 class="title-chapter1">First tide</h1><p>Shore.</p>'
      '<p class="p-blocktext1">A quotation.</p>'
      '<p style="text-align:right">Its author</p>'
      '<h1 class="title-chapter2">Second tide</h1><p>Another wave.</p>',
    );
    expect(s.openings, hasLength(2));
    expect(s.paragraphs[2].format.quote, isTrue);
    expect(s.paragraphs[3].format.credit, isTrue);
  });
  test('separate a printed number only when the boundary is known', () {
    for (final (text, number, title) in [
      (
        'PARTE PRIMA\n\nIL PIANETA DELLE DUNE',
        'PARTE I',
        'IL PIANETA DELLE DUNE',
      ),
      ('Parte seconda — Nel deserto', 'PARTE II', 'Nel deserto'),
      ('CHAPTER 12: The Crossing', 'CHAPTER 12', 'The Crossing'),
      ('Sezione IV\nLa notte', 'SEZIONE IV', 'La notte'),
      ('IX. Solstice', 'IX', 'Solstice'),
      ('3\nThe view', '3', 'The view'),
      ('A day: a night', '', 'A day: a night'),
      ('Capitolo 12 Fuori dal tempo', 'CAPITOLO 12', 'Fuori dal tempo'),
      ('Chapter 7', '', 'CHAPTER 7'),
      ('The sound of rain', '', 'The sound of rain'),
    ]) {
      final v = chapterCaption(text);
      expect(v.label, number, reason: text);
      expect(v.title, title, reason: text);
      if (number.isNotEmpty) expect(text.substring(v.titleStart), title);
    }
  });
  test(
    'caption shares the top right margin and preserves book and ink offsets',
    () {
      final s = parse(
        '<p align="center">PARTE PRIMA</p><p align="center">IL PIANETA DELLE DUNE</p><p>First line.</p>',
      );
      final l = layoutText(s, const TextStyle(fontSize: 18), 316);
      addTearDown(l.dispose);
      final start = s.text.indexOf('IL PIANETA'), end = s.text.indexOf('First');
      List<Rect> bounds(int a, int b) => l
          .getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: b))
          .map((box) => box.toRect())
          .toList();
      final initial = bounds(0, s.text.length);
      l.placeChapterHeading(110, 316, page: Leaf(0, 0, s.text.length));
      final number = bounds(0, 11),
          title = bounds(start, s.openings.single.end);
      expect(number.first.top, lessThan(16));
      expect(number.last.right, closeTo(316, 2));
      expect(title.first.top, greaterThan(number.last.bottom));
      expect(title.first.height, greaterThan(number.first.height));
      expect(title.first.left, greaterThan(116));
      expect(title.last.right, closeTo(316, 2));
      expect(
        bounds(end, s.text.length).first.top,
        greaterThan(title.last.bottom),
      );
      expect(bounds(6, 11), isNotEmpty);
      expect(
        l.getPositionForOffset(title.first.center).offset,
        inInclusiveRange(start, end - 1),
      );
      for (final y in [0.0, 12.0, 51.2, 100.0, 224.5]) {
        final drawn = l.inkY(y, toSource: false);
        expect(l.inkY(drawn, toSource: true), closeTo(y, 1e-6));
      }
      l.placeChapterHeading(0, 316);
      expect(bounds(0, s.text.length), initial);
      expect(s.text, startsWith('PARTE PRIMA'));
    },
  );
  test('long titles wrap without covering body text and adjacent chapters stay separate', () {
    final s = parse(
      '<h2>CAPITOLO 1</h2><h2>CAPITOLO 2 — Una storia tanto lunga da dover occupare molte righe anche su uno schermo stretto</h2><p>Body</p>',
    );
    expect(s.openings, hasLength(2));
    final l = layoutText(s, const TextStyle(fontSize: 24), 240);
    addTearDown(l.dispose);
    l.placeChapterHeading(92, 240);
    final title = l.getBoxesForSelection(
      TextSelection(
        baseOffset: s.openings.last.start,
        extentOffset: s.openings.last.end,
      ),
    );
    final body = l.getBoxesForSelection(
      TextSelection(
        baseOffset: s.text.indexOf('Body'),
        extentOffset: s.text.length,
      ),
    );
    expect(title.last.bottom, lessThan(body.first.top));
    expect(l.illustrationTops.last + 92, lessThan(body.first.top));
  });
  test('SVG cover, NCX and EPUB 3 fragment targets', () {
    final zip = Archive();
    void add(String name, String text) {
      final data = utf8.encode(text);
      zip.addFile(ArchiveFile(name, data.length, data));
    }

    add(
      'META-INF/container.xml',
      '<container><rootfile full-path="Book/package.opf"/></container>',
    );
    add(
      'Book/package.opf',
      '''<package><manifest>
       <item id="cover" href="titlepage.xhtml"/>
       <item id="one" href="one.xhtml"/>
       <item id="nav" href="nav.xhtml" properties="nav"/>
       <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
       </manifest><spine><itemref idref="cover"/><itemref idref="one"/></spine></package>''',
    );
    add('Book/cover.jpeg', 'image bytes');
    add(
      'Book/titlepage.xhtml',
      '''<div><svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
       <image width="480" height="751" xlink:href="cover.jpeg"/></svg></div>''',
    );
    add(
      'Book/one.xhtml',
      '''<p><b>PARTE PRIMA</b><br/><b>ORIZZONTE</b></p><p>Some prose.</p>
         <p id="later" style="text-align:center">Brezza</p><p>Following body text.</p>''',
    );
    add(
      'Book/nav.xhtml',
      '<nav epub:type="toc"><a href="one.xhtml#later">Brezza</a></nav>',
    );
    add(
      'Book/toc.ncx',
      '<ncx><navMap><navPoint><content src="one.xhtml"/></navPoint></navMap></ncx>',
    );
    final result = EpubPackage(zip).chapters();
    expect(result.first.image, 'Book/cover.jpeg');
    final page = result.last;
    expect(page.openings.map((o) => page.text.substring(o.start, o.end)), [
      'PARTE PRIMA\nORIZZONTE',
      'Brezza',
    ]);
    expect(page.openings.every((e) => e.confirmed), isTrue);
  });
  test('two-part titles within a resource use actual offsets', () {
    final section = parse(
      '<p>Before.</p><p>SEZIONE&nbsp;IV</p><p align="center">Cielo</p><p>Body text.</p><h2>Second</h2><p>More.</p>',
    );
    final range = section.openings.first;
    expect(section.openings.length, 2);
    expect(section.hasOpeningHeading, isFalse);
    expect(
      section.text.substring(range.start, range.end),
      'SEZIONE\u00a0IV\n\nCielo',
    );
    final layout = layoutText(section, const TextStyle(fontSize: 15), 320);
    addTearDown(layout.dispose);
    final full = Leaf(1, 0, section.text.length);
    layout.placeChapterHeading(110, 320, page: full);
    expect(layout.illustrationTops.length, 2);
    expect(layout.illustrationTops.first, greaterThan(0));
    expect(
      layout.illustrationTops.last,
      greaterThan(layout.illustrationTops.first + 110),
    );
    layout.placeChapterHeading(110, 320, page: full, confirmedOnly: true);
    expect(layout.illustrationTops, hasLength(1));
    layout.placeChapterHeading(
      110,
      320,
      page: full,
      skipped: {'1:' + range.start.toString()},
    );
    expect(layout.illustrationTops, hasLength(1));
    layout.placeChapterHeading(
      110,
      320,
      page: Leaf(1, range.end, section.openings.last.start),
    );
    expect(layout.illustrationTops, isEmpty);
    expect(layout.chapterInset, 0);
  });
  test('excludes navigation, quotes, inline mentions and endnotes', () {
    for (final input in [
      '<p>La sezione quadrata.</p>',
      '<p align="center"><a href="go">PARTE PRIMA</a></p>',
      '<aside><h2>Notes</h2><p>Something.</p></aside>',
      '<blockquote><h1>Poem</h1></blockquote>',
      '<p class="verse">SEZIONE I</p>',
      '<h1>Indice</h1>',
      '<h1>APPENDICI</h1>',
      '<p>SEZIONE I</p><p>ordinary text.</p>',
    ]) {
      expect(parse('$input<p>Last.</p>').openings, isEmpty, reason: input);
    }
  });
  test('pagination keeps title with following lines', () {
    final section = parse(
      '<p>' +
          ('Body. ' * 24) +
          '</p><h2>New</h2><p>First line.<br>Second line.</p>',
    );
    final leaves = paginate(
      section,
      4,
      const Size(214, 221),
      const TextStyle(fontSize: 18, height: 1.35),
    );
    expect(leaves.length, greaterThan(1));
    expect(leaves.last.start, lessThanOrEqualTo(section.openings.single.start));
    expect(leaves.last.end, section.text.length);
    for (var i = 1; i < leaves.length; i++) {
      expect(leaves[i].start, leaves[i - 1].end);
    }
  });
}
