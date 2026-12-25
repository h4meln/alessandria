import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

typedef Json = Map<String, dynamic>;
const textFormats = [
  'txt',
  'md',
  'html',
  'htm',
  'doc',
  'docx',
  'ppt',
  'pptx',
  'odt',
  'fb2',
  'fb3',
  'azw3',
  'azw',
  'kf8',
  'mobi',
];
const audioFormats = [
  'mp3',
  'm4a',
  'm4b',
  'aac',
  'flac',
  'ogg',
  'opus',
  'wav',
  'mp4',
  '3gp',
  'webm',
];
const images = ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp', 'avif'];
String ext(String name) =>
    p.extension(name).toLowerCase().replaceFirst('.', '');
String? fileKind(String name) {
  final e = ext(name);
  if (e == 'pdf' || e == 'epub') return e;
  if (textFormats.contains(e)) return 'text';
  if (audioFormats.contains(e)) return 'audio';
  if (images.contains(e) || ['cbz', 'cbr'].contains(e)) return 'manga';
  if (['zip', 'rar'].contains(e)) return 'archive';
  return null;
}

// A paragraph is a range in the unchanged book text. Layout never edits
// that string because bookmarks, annotation ranges and narration share it.
class BookParagraph {
  const BookParagraph(
    this.start,
    this.end,
    this.format, {
    this.space = 0,
    this.reflow = false,
  });
  final int start, end;
  final ParagraphFormat format;
  final double space;
  final bool reflow;

  String displayText(String source) {
    final value = source.substring(start, end);
    // Both replacement runs have exactly the original UTF-16 length.
    // The soft hyphen only paints when the word actually wraps.
    return reflow
        ? value
              .replaceAll(
                RegExp(r'-\n\n(?=\p{Ll})', unicode: true),
                '\u00ad\u2060\u2060',
              )
              .replaceAll('\n\n', ' \u200b')
        : value;
  }
}

class ParagraphFormat {
  const ParagraphFormat({
    this.align = 'start',
    this.indent = 0,
    this.left = 0,
    this.right = 0,
    this.before = 0,
    this.after = 0,
    this.verse = false,
    this.quote = false,
    this.credit = false,
  });
  final String align;
  final double indent, left, right, before, after;
  final bool verse, quote, credit;
}

// Bound publisher dimensions relative to the reader's chosen text size.
final _length = RegExp(r'^(-?(?:\d+(?:\.\d*)?|\.\d+))(em|rem|px|pt|%)?$');
double? _ems(String? value) {
  final m = value == null ? null : _length.firstMatch(value);
  if (m == null) return null;
  final n = double.tryParse(m[1]!);
  if (n == null || !n.isFinite) return null;
  return switch (m[2]) {
    'px' => n / 16,
    'pt' => n / 12,
    '%' => n / 100,
    _ => n,
  };
}

final _declarations = RegExp(
  r'(?:^|;)\s*(text-align|text-indent|font-size|width|margin(?:-left|-right|-top|-bottom)?)\s*:\s*([^;!]+)',
);
Map<String, String> _typeRules(String css) {
  final values = <String, String>{};
  for (final m in _declarations.allMatches(css)) {
    final prop = m[1]!, value = m[2]!.trim();
    if (prop != 'margin') {
      values[prop] = value;
      continue;
    }
    final sides = value.split(RegExp(r'\s+'));
    if (sides.isEmpty || sides.length > 4) continue;
    values['margin-top'] = sides.first;
    values['margin-right'] = sides.length > 1 ? sides[1] : sides[0];
    values['margin-bottom'] = sides.length > 2 ? sides[2] : sides[0];
    values['margin-left'] = sides.length == 4
        ? sides.last
        : values['margin-right']!;
  }
  return values;
}

// Text stays untouched. Ranges refer to the same UTF-16 offsets used by
// bookmarks, text selection and the audio clock.
class ChapterOpening {
  const ChapterOpening(this.start, this.end, {required this.confirmed});
  final int start, end;
  final bool confirmed;
}

// Only a display label is normalized. Keep exact source boundaries even
// when an ordinal contracts, as in "PARTE PRIMA" -> "PARTE I".
const _labelWords =
    r'^((?:parte|libro|sezione|capitolo|part|book|chapter|section|chapitre|partie|livre|kapitel|teil|capítulo|sección|livro|hoofdstuk|глава|часть)[^\S\r\n]+'
    r'(?:\d{1,4}[º°ª]?|[ivxlcdm]{1,9}|prim[oa]|second[oa]|terz[ao]|quart[oa]|quint[ao]|sest[ao]|settim[oa]|ottav[oa]|non[ao]|decim[oa]|one|two|three|four|five|six|seven|eight|nine|ten))';
final _partLabel = RegExp(
  _labelWords + r'(?:\s*(?:[.:–—-]|\r?\n)\s*|$)',
  caseSensitive: false,
  unicode: true,
);
// An inline prefix without punctuation is only split inside a heading
// that is already known. Do not use this expression to classify prose.
final _inlineLabel = RegExp(
  _labelWords + r'[^\S\r\n]+(?=\S)',
  caseSensitive: false,
  unicode: true,
);
final _bareNumber = RegExp(
  r'^(\d{1,4}|[IVXLCDM]{1,9})(?:[ \t]*[.)—–:-]\s+|\s*\n\s*)',
);
typedef ChapterCaption = ({
  String label,
  String title,
  int labelEnd,
  int titleStart,
});
ChapterCaption chapterCaption(String text) {
  final lineBreak = text.indexOf('\n');
  if (lineBreak > 0 && _namedOpening.hasMatch(text.substring(0, lineBreak))) {
    final title = text.substring(lineBreak).trimLeft();
    if (title.isNotEmpty)
      return (
        label: text.substring(0, lineBreak).toUpperCase(),
        title: title,
        labelEnd: lineBreak,
        titleStart: text.length - title.length,
      );
  }
  final m =
      _partLabel.firstMatch(text) ??
      _bareNumber.firstMatch(text) ??
      _inlineLabel.firstMatch(text);
  if (m == null) return (label: '', title: text, labelEnd: 0, titleStart: 0);
  final original = m[1]!;
  var label = original.toUpperCase();
  const ordinal = {
    'PRIMA': 'I',
    'SECONDA': 'II',
    'TERZA': 'III',
    'QUARTA': 'IV',
    'QUINTA': 'V',
    'SESTA': 'VI',
    'SETTIMA': 'VII',
    'OTTAVA': 'VIII',
    'NONA': 'IX',
    'DECIMA': 'X',
  };
  final parts = label.split(RegExp(r'\s+'));
  if (parts.first == 'PARTE' &&
      parts.length == 2 &&
      ordinal.containsKey(parts.last)) {
    label = 'PARTE ' + ordinal[parts.last]!;
  }
  if (m.end == text.length)
    return (label: '', title: label, labelEnd: 0, titleStart: 0);
  return (
    label: label,
    title: text.substring(m.end),
    labelEnd: original.length,
    titleStart: m.end,
  );
}

final _frontHeading = RegExp(
  r'^(?:indice|sommario|contents|table of contents|copertina|cover|copyright|frontespizio|title page|note|notes|appendice|appendici|appendix|appendices|annessi|glossario|glossary|bibliografia|ringraziamenti)(?:\s|$)',
  caseSensitive: false,
);

final _namedOpening = RegExp(
  r"^(?:premessa|prefazione|introduzione|prologo|epilogo|postfazione|foreword|preface|prologue|epilogue|introduction)(?:\s+(?:dell['’]autore|dell['’]autrice|by .{1,40}))?$",
  caseSensitive: false,
);
final _continued = RegExp(r'\p{Ll}', unicode: true);
final _dialogue = RegExp(r'^[–—«“"•*]|^-\s|^\d+[.)]\s');
final _endOfThought = RegExp(r'''[.?!…]["'»”’)]*$''');

// Some conversions use a <p> for every line of a fixed-width printing.
// Recognize the pattern across the resource, not a few lines of dialogue.
// Group only presentation ranges. Never change section boundaries, styles,
// source offsets, notes or text used by the speech matcher.
void _restoreProse(List<Section> sections) {
  int total = 0, lines = 0, continued = 0;
  for (final section in sections) {
    for (final p in section.paragraphs) {
      if (p.format.verse || p.format.align == 'center') continue;
      total++;
      if (p.end - p.start >= 46 && p.end - p.start <= 100) lines++;
      if (_continued.matchAsPrefix(section.text, p.start) != null) continued++;
    }
  }
  if (total < 9 || lines * 2 < total || continued * 4 < total) return;
  for (final section in sections) {
    final source = section.text, blocks = section.paragraphs;
    if (blocks.isEmpty) continue;
    final joined = <BookParagraph>[];
    final styles = {for (final r in section.styles) r['start']: r};
    String value(BookParagraph p) => source.substring(p.start, p.end);
    bool prose(BookParagraph p) {
      final f = p.format, run = styles[p.start];
      return !f.verse &&
          !f.quote &&
          !f.credit &&
          f.align != 'center' &&
          f.align != 'right' &&
          run?['pre'] != true &&
          run?['heading'] != true &&
          run?['chapterTarget'] != true &&
          run?['noChapter'] != true &&
          !value(p).contains(RegExp(r'[\n\uFFFC]')) &&
          !_namedOpening.hasMatch(value(p)) &&
          !_partLabel.hasMatch(value(p));
    }

    for (int j = 0; j < blocks.length; j++) {
      final p = blocks[j];
      if (!prose(p)) {
        joined.add(p);
        continue;
      }
      var last = p;
      while (j + 1 < blocks.length) {
        final next = blocks[j + 1], a = value(last), b = value(next);
        if (!prose(next) ||
            next.space > 0 ||
            _dialogue.hasMatch(b) ||
            next.format.align != p.format.align ||
            a.length < 36 ||
            (_endOfThought.hasMatch(a) || a.length < 54) &&
                _continued.matchAsPrefix(b) == null ||
            b.startsWith('(') && b.endsWith(')'))
          break;
        last = next;
        j++;
      }
      final f = p.format;
      joined.add(
        BookParagraph(
          p.start,
          last.end,
          ParagraphFormat(
            align: f.align,
            left: f.left,
            right: f.right,
            indent: f.indent,
            before: f.before.clamp(0, .35),
            after: f.after.clamp(0, .35),
          ),
          space: p.space,
          reflow: last != p,
        ),
      );
    }
    // A separate typographic dash after an italic passage is a source
    // credit. A dash inside an italic dialogue line is not.
    for (int i = 1; i < joined.length; i++) {
      final p = joined[i], prev = joined[i - 1], dash = styles[p.start];
      final label = value(p);
      if (prev.format.verse ||
          p.end - p.start > 160 ||
          !(RegExp(
                r'^\((?:tratto|da |from )',
                caseSensitive: false,
              ).hasMatch(label) ||
              RegExp(r'^[–—-]\s').hasMatch(label) &&
                  dash?['italic'] == true &&
                  (dash!['end'] as int) <= p.start + 3 &&
                  styles[prev.start]?['italic'] == true))
        continue;
      joined[i] = BookParagraph(
        p.start,
        p.end,
        const ParagraphFormat(credit: true, align: 'right', after: .75),
        reflow: p.reflow,
      );
      if (styles[prev.start]?['italic'] == true) {
        joined[i - 1] = BookParagraph(
          prev.start,
          prev.end,
          const ParagraphFormat(quote: true, left: 1.25, right: .6, before: .7),
          reflow: prev.reflow,
        );
      }
    }
    blocks
      ..clear()
      ..addAll(joined);
  }
}

void _findOpenings(List<Section> sections) {
  // Look past storage breaks for evidence of body text. Never label every
  // split file or every paragraph that happens to begin a page.
  final rows =
      <({Section section, BookParagraph p, String text, Json style})>[];
  for (final section in sections) {
    var j = 0;
    for (final p in section.paragraphs) {
      while (j < section.styles.length &&
          (section.styles[j]['end'] as int) <= p.start) {
        j++;
      }
      final first =
          j < section.styles.length && section.styles[j]['start'] == p.start
          ? section.styles[j]
          : <String, dynamic>{};
      rows.add((
        section: section,
        p: p,
        text: section.text.substring(p.start, p.end),
        style: first,
      ));
    }
  }
  bool excluded(int i) {
    final r = rows[i];
    return r.p.format.verse ||
        r.p.format.quote ||
        r.p.format.credit ||
        r.style['noChapter'] == true ||
        r.style['note'] != null ||
        r.text.length > 130 ||
        r.text.contains('\uFFFC') ||
        _frontHeading.hasMatch(r.text);
  }

  for (var i = 0; i < rows.length; i++) {
    final row = rows[i], style = row.style;
    if (excluded(i)) continue;
    final lines = row.text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty || lines.length > 3) continue;
    final numbered = _partLabel.hasMatch(lines[0]);
    final marked = style['heading'] == true || style['chapterRole'] == true;
    final toc = style['chapterTarget'] == true;
    final centered = row.p.format.align == 'center';
    final named =
        _namedOpening.hasMatch(row.text) &&
        (centered ||
            row.text == row.text.toUpperCase() ||
            style['bold'] == true ||
            toc ||
            row.p.start == 0);
    if (!(marked || toc || numbered || named)) continue;
    if (marked &&
        !numbered &&
        !named &&
        !toc &&
        i > 0 &&
        rows[i - 1].section == row.section &&
        row.section.openings.lastOrNull?.end == rows[i - 1].p.end &&
        !_bareNumber.hasMatch(row.text))
      continue;
    if (!marked &&
        !named &&
        !numbered &&
        (!toc ||
            !centered &&
                style['bold'] != true &&
                row.text != row.text.toUpperCase()))
      continue;
    if (!numbered && RegExp(r'[.!?…;,]$').hasMatch(row.text) && !marked)
      continue;
    var end = row.p.end;
    var after = i + 1;
    if ((numbered && _partLabel.firstMatch(row.text)?.end == row.text.length ||
            named) &&
        lines.length == 1 &&
        after < rows.length) {
      final next = rows[after];
      if (next.section == row.section &&
          !excluded(after) &&
          next.text.length <= 90 &&
          !RegExp(r'[.!?…;,:]$').hasMatch(next.text) &&
          !_partLabel.hasMatch(next.text) &&
          (named &&
                  next.text.length <= 52 &&
                  !next.p.reflow &&
                  next.style['heading'] != true &&
                  !_namedOpening.hasMatch(next.text) &&
                  after + 1 < rows.length &&
                  rows[after + 1].text.length > 60 ||
              !named &&
                  (next.p.format.align == 'center' ||
                      next.style['heading'] == true ||
                      next.style['bold'] == true ||
                      next.text.toUpperCase() == next.text))) {
        end = next.p.end;
        after++;
      }
    }
    final confirmed = marked || toc;
    if (!confirmed &&
        !named &&
        !centered &&
        lines.length == 1 &&
        end == row.p.end)
      continue;
    if (!rows
            .skip(after)
            .take(6)
            .any(
              (n) =>
                  n.style['noChapter'] != true &&
                  n.style['heading'] != true &&
                  n.p.format.align != 'center' &&
                  !n.p.format.verse &&
                  n.text.trim().isNotEmpty,
            ) &&
        !(toc && (numbered || marked)))
      continue;
    row.section.openings.add(
      ChapterOpening(row.p.start, end, confirmed: confirmed),
    );
    i = after - 1;
  }
}

class Section {
  final String text;
  final List<Json> styles;
  final List<BookParagraph> paragraphs;
  final String? image;
  final double imageFraction;
  String? language;
  final openings = <ChapterOpening>[];
  bool get hasOpeningHeading =>
      openings.isNotEmpty && openings.first.start == 0;
  Section(
    this.text, {
    this.styles = const [],
    this.paragraphs = const [],
    this.image,
    this.imageFraction = 1,
  });
}

List<Section> plain(String value) {
  final result = RegExp(
    r'[\s\S]{1,3500}(?:\s|$)|[\s\S]{1,3500}',
    unicode: true,
  ).allMatches(value).map((m) => Section(m[0]!)).toList();
  return result.isEmpty ? [Section('')] : result;
}

int natural(String a, String b) {
  String norm(String input) => input.toLowerCase().replaceAllMapped(
    RegExp(r'\d+'),
    (m) => m[0]!.padLeft(12, '0'),
  );
  return norm(a).compareTo(norm(b));
}

T withZip<T>(String file, T Function(Archive) work) {
  final stream = InputFileStream(file);
  try {
    final archive = ZipDecoder().decodeStream(stream);
    try {
      return work(archive);
    } finally {
      archive.clearSync();
    }
  } finally {
    stream.closeSync();
  }
}

Uint8List entry(Archive zip, String name, {int max = 16 << 20}) {
  final file = zip.findFile(name);
  if (file == null || file.size > max)
    throw FormatException('Missing or oversized entry $name');
  return file.content;
}

// HTML5 parses SVG xlink:href as a namespaced AttributeName, not a
// string key. Never send the containing XHTML file to an image decoder.
String? _imageRef(dom.Element element) {
  for (final attr in element.attributes.entries) {
    if (const {
          'src',
          'href',
          'xlink:href',
        }.contains(attr.key.toString().toLowerCase()) ||
        attr.key is dom.AttributeName &&
            (attr.key as dom.AttributeName).name == 'href') {
      final value = attr.value.trim();
      if (value.isNotEmpty && !value.startsWith('#')) return value;
    }
  }
  return null;
}

String _resolve(String base, String href) {
  final ref = Uri.tryParse(href);
  if (ref == null || ref.hasScheme || ref.hasAuthority) return '';
  if (ref.path.isEmpty) return base;
  return p.posix
      .normalize(
        p.posix.join(p.posix.dirname(base), Uri.decodeComponent(ref.path)),
      )
      .replaceFirst(RegExp('^/'), '');
}

String _read(Archive zip, String name) =>
    utf8.decode(entry(zip, name), allowMalformed: true);
Iterable<XmlElement> nodes(XmlDocument doc, String name) => doc.descendants
    .whereType<XmlElement>()
    .where((node) => node.name.local == name);

class EpubPackage {
  final Archive archive;
  late String opf;
  late XmlDocument package;
  late Map<String, String> items;
  EpubPackage(this.archive) {
    final doc = XmlDocument.parse(_read(archive, 'META-INF/container.xml'));
    opf = nodes(doc, 'rootfile').first.getAttribute('full-path')!;
    package = XmlDocument.parse(_read(archive, opf));
    items = {
      for (final n in nodes(package, 'item'))
        n.getAttribute('id')!: _resolve(opf, n.getAttribute('href')!),
    };
  }
  Json metadata(String coverPath) {
    final result = <String, dynamic>{};
    for (final pair in {
      'title': 'title',
      'creator': 'author',
      'language': 'language',
      'publisher': 'publisher',
      'date': 'year',
    }.entries) {
      final v = nodes(package, pair.key).firstOrNull?.innerText.trim();
      if (v != null && v.isNotEmpty)
        result[pair.value] = pair.key == 'date' ? v.split('-').first : v;
    }
    String? name;
    for (final n in nodes(package, 'meta')) {
      if (n.getAttribute('name') == 'cover')
        name = items[n.getAttribute('content')];
    }
    for (final n in nodes(package, 'item')) {
      if ((n.getAttribute('properties') ?? '').contains('cover-image'))
        name = items[n.getAttribute('id')];
    }
    // Older books often declare a cover page in the guide, or put a
    // single image on a text-free opening page instead of cover-image.
    // Never use an arbitrary illustration from the middle of the book.
    if (name == null || archive.findFile(name) == null) {
      try {
        final guide = nodes(package, 'reference')
            .where((e) => e.getAttribute('type') == 'cover')
            .firstOrNull
            ?.getAttribute('href');
        final first =
            items[nodes(package, 'itemref').firstOrNull?.getAttribute('idref')];
        final page = guide == null ? first : _resolve(opf, guide);
        if (page != null && archive.findFile(page) != null) {
          if (images.contains(ext(page))) {
            name = page;
          } else if (archive.findFile(page)!.size <= 512 << 10) {
            final body = html.parse(_read(archive, page)).body;
            final pictures = body?.querySelectorAll('img, image') ?? [];
            if (pictures.length == 1 &&
                (guide != null || body!.text.trim().isEmpty)) {
              final src = _imageRef(pictures.single);
              if (src != null && src.isNotEmpty) {
                final link = _resolve(page, src);
                if (images.contains(ext(link))) name = link;
              }
            }
          }
        }
      } on Exception {
        /* Metadata is still usable without a jacket. */
      }
    }
    if (name != null &&
        archive.findFile(name) != null &&
        archive.findFile(name)!.size <= 4 << 20) {
      File(coverPath).writeAsBytesSync(entry(archive, name));
      result['cover'] = 1;
    }
    return result;
  }

  Map<String, Set<String>> _navigation() {
    final links = <String, Set<String>>{};
    void add(String file, String? href) {
      if (href == null || href.isEmpty) return;
      final ref = Uri.tryParse(href);
      if (ref == null || ref.hasScheme || ref.hasAuthority) return;
      final target = _resolve(file, href);
      if (!items.containsValue(target)) return;
      links
          .putIfAbsent(target, () => {})
          .add(Uri.decodeComponent(ref.fragment));
    }

    for (final item in nodes(package, 'item')) {
      final name = items[item.getAttribute('id')];
      if (name == null) continue;
      try {
        if (item.getAttribute('media-type') == 'application/x-dtbncx+xml') {
          final tree = XmlDocument.parse(_read(archive, name));
          for (final node in nodes(tree, 'content')) {
            if (node.parentElement?.name.local == 'navPoint')
              add(name, node.getAttribute('src'));
          }
        } else if ((item.getAttribute('properties') ?? '')
            .split(' ')
            .contains('nav')) {
          final doc = html.parse(_read(archive, name));
          for (final nav in doc.querySelectorAll('nav')) {
            if (!((nav.attributes['epub:type'] ?? '')
                    .split(' ')
                    .contains('toc') ||
                nav.attributes['role'] == 'doc-toc'))
              continue;
            for (final link in nav.querySelectorAll('a[href]')) {
              add(name, link.attributes['href']);
            }
          }
        }
      } on Exception {
        // A broken optional contents file must not prevent opening the book.
      }
    }
    return links;
  }

  List<Section> chapters({bool legacy = false, bool enhanced = true}) {
    final navigation = enhanced && !legacy
        ? _navigation()
        : const <String, Set<String>>{};
    final result = <Section>[];
    for (final n in nodes(package, 'itemref')) {
      final name = items[n.getAttribute('idref')];
      if (name == null) continue;
      final doc = html.parse(_read(archive, name));
      final css = doc.querySelectorAll('style').map((e) => e.text).toList();
      for (final link in doc.querySelectorAll('link[rel=stylesheet]')) {
        final key = _resolve(name, link.attributes['href'] ?? '');
        if (archive.findFile(key) != null) css.add(_read(archive, key));
      }
      final notes = <String, dom.Document>{name: doc};
      String? note(dom.Element anchor) {
        final href = anchor.attributes['href'] ?? '';
        if (!href.contains('#')) return null;
        final file = _resolve(name, href);
        if (file.isEmpty || archive.findFile(file) == null) return null;
        final ref = Uri.tryParse(href);
        if (ref == null || ref.fragment.isEmpty) return null;
        final fragment = Uri.decodeComponent(ref.fragment);
        final explicit =
            RegExp(
              r'noteref|footnote|endnote|nota|foot-link',
              caseSensitive: false,
            ).hasMatch(anchor.outerHtml) ||
            RegExp(r'^[\[(]?\s*[\d*†‡]+\s*[\])]?$')
                .hasMatch(anchor.text.trim()) ||
            RegExp(
              r'notes?|notas?|endnotes?',
              caseSensitive: false,
            ).hasMatch(file.split('/').last) ||
            anchor.parent?.localName == 'sup' ||
            anchor.querySelector('sup') != null ||
            RegExp(
              r'^(fn|nt|note|nota|footnote|endnote)',
              caseSensitive: false,
            ).hasMatch(fragment);
        if (!explicit && file != name) return null;
        final source = notes.putIfAbsent(
          file,
          () => html.parse(_read(archive, file)),
        );
        var target =
            source.getElementById(fragment) ??
            source
                .querySelectorAll('a[name]')
                .where((e) => e.attributes['name'] == fragment)
                .firstOrNull;
        if (target == null) return null;
        while (target!.parent != null &&
            ['span', 'a', 'sup'].contains(target.localName)) {
          target = target.parent;
        }
        if (target.localName == 'body' || target.localName == 'html')
          return null;
        if (!explicit &&
            !['li', 'aside'].contains(target.localName) &&
            !target.outerHtml.contains('footnote'))
          return null;
        final copy = target.clone(true);
        for (final el in copy.querySelectorAll(
          'script,style,[role=doc-backlink],a[href]',
        )) {
          if (el.localName != 'a' ||
              el.outerHtml.contains('backlink') ||
              RegExp(r'^[↩↵↑⤴]+$').hasMatch(el.text.trim()))
            el.remove();
        }
        final paragraphs = copy.querySelectorAll('p');
        return (paragraphs.isEmpty
                ? copy.text
                : paragraphs.map((e) => e.text).join('\n'))
            .trim();
      }

      result.addAll(
        chapter(
          doc,
          css.join('\n'),
          note,
          (href) {
            final file = _resolve(name, href);
            return archive.findFile(file) != null ? file : null;
          },
          legacy: legacy,
          enhanced: enhanced && !legacy,
          anchors: navigation[name] ?? const {},
        ),
      );
    }
    if (result.isNotEmpty)
      result.first.language = nodes(
        package,
        'language',
      ).firstOrNull?.innerText.trim();
    return result;
  }
}

List<Section> chapter(
  dom.Document doc,
  String css,
  String? Function(dom.Element) lookup,
  String? Function(String) image, {
  bool legacy = false,
  bool enhanced = true,
  Set<String> anchors = const {},
}) {
  const blocks = {
    'address',
    'article',
    'aside',
    'blockquote',
    'body',
    'caption',
    'dd',
    'div',
    'dl',
    'dt',
    'figcaption',
    'figure',
    'footer',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'header',
    'li',
    'main',
    'ol',
    'p',
    'pre',
    'section',
    'td',
    'th',
    'table',
    'tbody',
    'thead',
    'tfoot',
    'tr',
    'ul',
    'verse',
    'stanza',
    'v',
  };
  final output = <Section>[];
  final typography = <dom.Element, Map<String, String>>{};
  final styled = <dom.Element>{},
      preLines = <dom.Element>{},
      emphasis = <dom.Element>{},
      heavy = <dom.Element>{};
  if (enhanced) {
    for (final rule in RegExp(
      r'([^{}]+)\{([^{}]*)\}',
    ).allMatches(css.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), ''))) {
      final declaration = rule[2]!.toLowerCase();
      void apply(String pattern, Set<dom.Element> group) {
        if (!RegExp(pattern).hasMatch(declaration)) return;
        try {
          group.addAll(doc.querySelectorAll(rule[1]!.trim()));
        } catch (_) {}
      }

      apply(r'white-space\s*:\s*pre', preLines);
      apply(r'font-style\s*:\s*(italic|oblique)', emphasis);
      apply(r'font-weight\s*:\s*(bold|[6-9]00)', heavy);
      final properties = _typeRules(declaration);
      if (properties.isNotEmpty) {
        try {
          for (final element in doc.querySelectorAll(rule[1]!.trim())) {
            final prior = typography[element];
            typography[element] = prior == null
                ? properties
                : {...prior, ...properties};
          }
        } catch (_) {
          // Ignore unsupported selectors without dropping their contents.
        }
      }
    }
  }
  final prose = doc.body?.text.trim().isNotEmpty == true;
  final spaces = RegExp(r'[ \t\r\n\f]+');
  for (final rule in RegExp(
    r'([^{}]+)\{[^{}]*display\s*:\s*block\b[^{}]*\}',
    caseSensitive: false,
  ).allMatches(css)) {
    try {
      styled.addAll(doc.querySelectorAll(rule[1]!.trim()));
    } catch (_) {}
  }
  for (final e in doc.querySelectorAll('script,style,nav,template')) {
    e.remove();
  }
  final targets = <dom.Element>{}, roles = <dom.Element>{};
  if (enhanced) {
    const labels = 'h1,h2,h3,h4,h5,h6,p,[role=heading]';
    bool isLabel(dom.Element e) =>
        const {'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6'}.contains(e.localName) ||
        e.attributes['role'] == 'heading';
    void firstLabel(dom.Element? item, Set<dom.Element> output) {
      if (item == null) return;
      var label = item;
      if (!isLabel(label)) {
        final parent = label.parent;
        if (parent != null && isLabel(parent)) {
          label = parent;
        } else {
          final first = label
              .querySelectorAll(labels)
              .where((e) => e.text.trim().isNotEmpty)
              .firstOrNull;
          final next = label.nextElementSibling;
          if (first != null) {
            label = first;
          } else if (next != null && isLabel(next)) {
            label = next;
          } else {
            return;
          }
        }
      }
      output.add(label);
    }

    for (final ref in anchors) {
      firstLabel(ref.isEmpty ? doc.body : doc.getElementById(ref), targets);
    }
    for (final block in doc.querySelectorAll(
      'section,article,div,body,header,h1,h2,h3,p',
    )) {
      if ((block.attributes['epub:type'] ?? '')
              .split(' ')
              .any((v) => v == 'chapter' || v == 'part') ||
          block.attributes['role'] == 'doc-chapter')
        firstLabel(block, roles);
    }
  }
  final hasChapterStyle =
      enhanced && doc.querySelector('.title-chapter') != null;
  final section = StringBuffer(), run = StringBuffer();
  int raw = 0;
  var styles = <Json>[], inline = <Json>[];
  var paragraphs = <BookParagraph>[];
  var active = const ParagraphFormat();
  double space = 0;
  void flush() {
    if (section.isNotEmpty)
      output.add(
        Section(section.toString(), styles: styles, paragraphs: paragraphs),
      );
    section.clear();
    styles = [];
    paragraphs = [];
    raw = 0;
  }

  void paragraph() {
    final all = run.toString(), value = all.trim();
    if (value.isNotEmpty) {
      if (section.isNotEmpty) section.write('\n\n');
      final start = section.length;
      final shift = start - (all.length - all.trimLeft().length);
      for (final s in inline) {
        final a = (s['start'] as int) + shift, b = (s['end'] as int) + shift;
        if (b <= start || a >= start + value.length) continue;
        styles.add({
          ...s,
          'start': a.clamp(start, start + value.length),
          'end': b.clamp(start, start + value.length),
        });
      }
      section.write(value);
      if (enhanced) {
        paragraphs.add(
          BookParagraph(start, section.length, active, space: space),
        );
        space = 0;
      }
      raw += all.length;
      if (raw >= 3500) flush();
    }
    run.clear();
    inline = [];
  }

  void walk(
    dom.Node node,
    Json style, [
    ParagraphFormat format = const ParagraphFormat(),
  ]) {
    if (node is dom.Text) {
      final start = run.length;
      var value = node.data;
      if (enhanced && style['pre'] != true) {
        value = value.replaceAll(spaces, ' ');
        if (value.startsWith(' ') &&
            (run.isEmpty ||
                run.toString().endsWith(' ') ||
                run.toString().endsWith('\n')))
          value = value.substring(1);
      }
      if (run.isEmpty && value.isNotEmpty) active = format;
      run.write(value);
      if (style.isNotEmpty)
        inline.add({...style, 'start': start, 'end': run.length});
      return;
    }
    if (node is! dom.Element) return;
    final tag = node.localName;
    if (tag == 'br') {
      if (!legacy) run.write('\n');
      return;
    }
    if (tag == 'img' || tag == 'image') {
      final ref = _imageRef(node);
      final source = ref == null ? null : image(ref);
      final width =
          node.attributes['width'] ??
          RegExp(r'width\s*:\s*([\d.]+%?)')
              .firstMatch(node.attributes['style'] ?? '')?[1] ??
          typography[node]?['width'] ??
          '';
      final fraction = width.endsWith('%')
          ? ((double.tryParse(width.replaceAll('%', '')) ?? 100) / 100).clamp(
              .05,
              1.0,
            )
          : 1.0;
      final pixels = double.tryParse(width.replaceAll('px', ''));
      final small =
          enhanced &&
          (node.parent?.localName == 'p' || node.parent?.localName == 'span') &&
          node.parent!.text.trim().isNotEmpty;
      if (source != null && enhanced && prose) {
        if (!small) paragraph();
        if (run.isEmpty)
          active = small ? format : const ParagraphFormat(align: 'center');
        inline.add({
          'image': source,
          'width': pixels,
          'fraction': fraction,
          'inline': small,
          'start': run.length,
          'end': run.length + 1,
        });
        run.write('\uFFFC');
        if (!small) paragraph();
      } else {
        paragraph();
        if (source != null) {
          flush();
          output.add(Section('', image: source, imageFraction: fraction));
        } else if (enhanced) {
          run.write(node.attributes['alt'] ?? '');
        }
      }
      return;
    }
    final attributes =
        (node.className +
                ' ' +
                (node.attributes['role'] ?? '') +
                ' ' +
                (node.attributes['epub:type'] ?? ''))
            .toLowerCase();
    final line =
        enhanced &&
        (tag == 'v' ||
            RegExp(r'(^|[\s_-])(line|verso|verse|lyric|riga)\d*($|[\s_-])')
                .hasMatch(attributes));
    final block =
        !legacy &&
        (line ||
            blocks.contains(tag) ||
            styled.contains(node) ||
            node.classes.contains('line') ||
            RegExp(r'display\s*:\s*block')
                .hasMatch(node.attributes['style'] ?? ''));
    if (block && !line) paragraph();
    if (line && run.isNotEmpty && !run.toString().endsWith('\n'))
      run.write('\n');
    // Publishers often use the same h1 element at several outline levels.
    final subsection =
        !roles.contains(node) &&
        (node.classes.contains('subtitle-chapter') ||
            hasChapterStyle &&
                RegExp(r'(^|\s)title-chapter\d+(\s|$)').hasMatch(attributes));
    final heading =
        !subsection &&
        (tag == 'h1' ||
            RegExp(
              r'(^|[\s_-])(title|titolo|chapter-title|chaptertitle|tit1)\d*($|[\s_-])',
            ).hasMatch(attributes));
    final sub =
        subsection ||
        tag == 'h2' ||
        tag == 'h3' ||
        RegExp(r'subtitle|sotto.?titolo|subhead').hasMatch(attributes);
    final note = tag == 'a' ? lookup(node) : null;
    final inlineCss = node.attributes['style'];
    final rules = inlineCss == null
        ? typography[node]
        : <String, String>{
            ...?typography[node],
            ..._typeRules(inlineCss.toLowerCase()),
          };
    final scale = _ems(rules?['font-size']);
    final quotation =
        tag == 'blockquote' ||
        RegExp(
          r'(^|[\s_-])(epigraph|epigrafe|citazione|blockquote|blocktext|quotation|quote)\d*($|[\s_-])',
        ).hasMatch(attributes);
    final poem = RegExp(
      r'(^|[\s_-])(lyrics|song|canto|poem|poesia|stanza|poetry|verse)\d*($|[\s_-])',
    ).hasMatch(attributes);
    if (enhanced && block) {
      final verse =
          format.verse ||
          line ||
          tag == 'v' ||
          tag == 'verse' ||
          tag == 'stanza' ||
          poem ||
          tag == 'blockquote' && node.parent?.localName == 'blockquote';
      final quote = quotation || format.quote;
      final source =
          tag == 'cite' ||
          format.credit ||
          tag == 'footer' && quote ||
          tag == 'p' &&
              (rules?['text-align'] ?? node.attributes['align']) == 'right' &&
              paragraphs.lastOrNull?.format.quote == true ||
          tag == 'p' &&
              node.children.length == 1 &&
              node.children.first.localName == 'cite' &&
              node.text.trim() == node.children.first.text.trim() ||
          RegExp(
            r'(^|[\s_-])(attribution|source|signature|credit|autore|firma|fonte|cite)($|[\s_-])',
          ).hasMatch(attributes);
      final body = tag == 'body';
      final alignment = source
          ? 'right'
          : heading || sub
          ? 'center'
          : rules?['text-align'] ?? node.attributes['align'] ?? format.align;
      final left = body
          ? 0.0
          : (_ems(rules?['margin-left']) ??
                (quote && !format.quote || verse && !format.verse
                    ? 1.25
                    : 0.0));
      final right = body ? 0.0 : (_ems(rules?['margin-right']) ?? 0.0);
      final indent = _ems(rules?['text-indent']) ?? format.indent;
      format = ParagraphFormat(
        align: verse && alignment == 'justify' ? 'start' : alignment,
        indent: verse || alignment == 'center' || alignment == 'right'
            ? 0
            : indent,
        left: alignment == 'center' ? 0 : (format.left + left).clamp(0, 4),
        right: alignment == 'center' ? 0 : (format.right + right).clamp(0, 3),
        before:
            (_ems(rules?['margin-top']) ??
                    (heading
                        ? 1.5
                        : sub
                        ? .3
                        : 0.0))
                .clamp(0, 3),
        after: (_ems(rules?['margin-bottom']) ?? (heading || sub ? .6 : 0.0))
            .clamp(0, 2),
        verse: verse,
        quote: quote,
        credit: source,
      );
      if (tag == 'p' &&
          (node.text.contains('\u00a0') ||
              inlineCss?.contains('height') == true) &&
          node.text.trim().isEmpty) {
        space = (space + .65).clamp(0, 1.3);
      }
    }
    final next = <String, dynamic>{
      ...style,
      if (targets.contains(node)) 'chapterTarget': true,
      if (roles.contains(node)) 'chapterRole': true,
      if (enhanced &&
          (subsection ||
              ['aside', 'li', 'blockquote', 'footer', 'pre'].contains(tag) ||
              tag == 'a' && node.attributes.containsKey('href') ||
              RegExp(
                r'(^|[\s_-])(footnote|endnote|toc|bibliography|index|titlepage|dedication|epigraph)([\s_-]|$)',
              ).hasMatch(attributes)))
        'noChapter': true,
      if (enhanced && scale != null && scale > 0)
        'scale': ((style['scale'] as num? ?? 1) * scale).clamp(.84, 1.75),
      if (enhanced && (heading || sub)) 'scale': sub ? 1.19 : 1.55,
      if (enhanced &&
          block &&
          (tag == 'h1' ||
              tag == 'h2' ||
              RegExp(
                r'(^|[\s_-])(chapter-title|chaptertitle|titolo-capitolo)($|[\s_-])',
              ).hasMatch(attributes)))
        'heading': true,
      if (enhanced && (heading || sub || heavy.contains(node))) 'bold': true,
      if (enhanced &&
          (preLines.contains(node) ||
              tag == 'pre' ||
              RegExp(r'white-space\s*:\s*pre')
                  .hasMatch(node.attributes['style'] ?? '')))
        'pre': true,
      if (enhanced &&
          (emphasis.contains(node) ||
              quotation ||
              poem ||
              RegExp(r'font-style\s*:\s*(italic|oblique)')
                  .hasMatch(inlineCss ?? '')))
        'italic': true,
      if ([
        'i',
        'em',
        'blockquote',
        'cite',
        'q',
        'v',
        'verse',
        'stanza',
      ].contains(tag))
        'italic': true,
      if (['b', 'strong', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6'].contains(tag))
        'bold': true,
      if (['pre', 'code'].contains(tag)) 'code': true,
      if (note != null && note.isNotEmpty) 'note': note,
    };
    for (final child in node.nodes) {
      walk(child, next, format);
    }
    if (block && !line) paragraph();
    if (line && run.isNotEmpty && !run.toString().endsWith('\n'))
      run.write('\n');
  }

  if (legacy) {
    for (final element in doc.querySelectorAll(
      'p,h1,h2,h3,h4,li,pre,img,image',
    )) {
      walk(element, {});
      paragraph();
    }
  } else if (doc.body != null) {
    walk(doc.body!, {});
  }
  paragraph();
  flush();
  if (enhanced) {
    _restoreProse(output);
    _findOpenings(output);
  }
  return output.isEmpty ? [Section(doc.body?.text.trim() ?? '')] : output;
}

List<Section> readDocument(
  String file,
  String name,
  bool legacy, [
  bool enhanced = true,
]) {
  final e = ext(name);
  if (e == 'epub')
    return withZip(
      file,
      (zip) => EpubPackage(zip).chapters(legacy: legacy, enhanced: enhanced),
    );
  if (['docx', 'odt', 'pptx', 'fb3'].contains(e)) {
    return withZip(file, (zip) {
      final names =
          zip.files
              .map((f) => f.name)
              .where(
                (n) =>
                    [
                      'word/document.xml',
                      'content.xml',
                      'fb3/body.xml',
                    ].contains(n) ||
                    RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(n),
              )
              .toList()
            ..sort(natural);
      final result = <Section>[];
      for (final n in names) {
        final doc = XmlDocument.parse(_read(zip, n));
        final text = doc.descendants
            .whereType<XmlElement>()
            .where((x) => ['p', 'h', 'v'].contains(x.name.local))
            .map((x) => x.innerText.trim())
            .where((t) => t.isNotEmpty)
            .join('\n\n');
        if (e == 'pptx') {
          result.add(Section(text));
        } else {
          result.addAll(plain(text));
        }
      }
      return result;
    });
  }
  final input = File(file);
  if (input.lengthSync() > 96 << 20)
    throw const FormatException('Text document is too large to load safely');
  if (['mobi', 'azw', 'azw3', 'kf8'].contains(e))
    return kindle(input.readAsBytesSync());
  if (['doc', 'ppt'].contains(e)) return office(input.readAsBytesSync(), e);
  final text = utf8.decode(input.readAsBytesSync(), allowMalformed: true);
  if (e == 'fb2') {
    final doc = XmlDocument.parse(text);
    return plain(
      doc.descendants
          .whereType<XmlElement>()
          .where(
            (x) => ['p', 'v', 'subtitle', 'text-author'].contains(x.name.local),
          )
          .map((x) => x.innerText.trim())
          .where((t) => t.isNotEmpty)
          .join('\n\n'),
    );
  }
  if (e == 'htm' || e == 'html') {
    return plain(
      chapter(
        html.parse(text),
        '',
        (_) => null,
        (_) => null,
      ).map((s) => s.text).join('\n\n'),
    );
  }
  return plain(text);
}

List<Section> kindle(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  int u16(int at) => data.getUint16(at);
  int u32(int at) => data.getUint32(at);
  int record(int i) => u32(78 + i * 8);
  final base = record(0), mode = u16(base), count = u16(base + 8);
  if (u16(base + 12) != 0 || !{1, 2}.contains(mode))
    throw const FormatException('Encrypted or unsupported Kindle compression');
  final text = BytesBuilder(copy: false);
  for (int i = 1; i <= count; i++) {
    final data = bytes.sublist(
      record(i),
      i + 1 < u16(76) ? record(i + 1) : bytes.length,
    );
    if (mode == 1) {
      text.add(data);
      continue;
    }
    final out = <int>[];
    for (int j = 0; j < data.length; j++) {
      final n = data[j];
      if (n >= 1 && n <= 8) {
        for (int k = 0; k < n && j + 1 < data.length; k++) {
          out.add(data[++j]);
        }
      } else if (n < 128) {
        out.add(n);
      } else if (n >= 192) {
        out.add(32);
        out.add(n ^ 128);
      } else if (j + 1 < data.length) {
        final pair = ((n & 63) << 8) | data[++j], distance = pair >> 3;
        if (distance > 0 && out.length >= distance) {
          for (int k = 0; k < (pair & 7) + 3; k++) {
            out.add(out[out.length - distance]);
          }
        }
      }
      if (out.length > 65536)
        throw const FormatException('Invalid PalmDOC record');
    }
    text.add(out);
  }
  final content = text.takeBytes();
  final markup = utf8.decode(
    content.sublist(0, u32(base + 4).clamp(0, content.length)),
    allowMalformed: true,
  );
  return chapter(html.parse(markup), '', (_) => null, (_) => null);
}

List<Section> office(Uint8List data, String kind) {
  // OLE compound streams. Only the Word and PowerPoint text streams are used.
  final h = ByteData.sublistView(data);
  final size = 1 << h.getUint16(30, Endian.little);
  if (![512, 4096].contains(size))
    throw const FormatException('Invalid compound document');
  int get(int p) => h.getUint32(p, Endian.little);
  final fat = <int>[];
  for (int i = 0; i < 109 && i < get(44); i++) {
    final pos = (get(76 + 4 * i) + 1) * size;
    for (int k = 0; k < size; k += 4) {
      fat.add(get(pos + k));
    }
  }
  Uint8List chain(int sector, int length) {
    final result = BytesBuilder(copy: false);
    final seen = <int>{};
    while (sector < fat.length && seen.add(sector) && result.length < length) {
      final p = (sector + 1) * size;
      result.add(Uint8List.sublistView(data, p, p + size));
      sector = fat[sector];
    }
    final bytes = result.takeBytes();
    return Uint8List.sublistView(bytes, 0, length.clamp(0, bytes.length));
  }

  String wide(Uint8List b) => String.fromCharCodes([
    for (int p = 0; p + 1 < b.length; p += 2) b[p] | (b[p + 1] << 8),
  ]);
  final dirs = chain(get(48), data.length), d = ByteData.sublistView(dirs);
  for (int i = 0; i + 128 <= dirs.length; i += 128) {
    final name = wide(dirs.sublist(i, i + 64)).split('\u0000').first;
    if (name != (kind == 'doc' ? 'WordDocument' : 'PowerPoint Document'))
      continue;
    final bytes = chain(
      d.getUint32(i + 116, Endian.little),
      d.getUint32(i + 120, Endian.little),
    );
    final v = ByteData.sublistView(bytes);
    if (kind == 'doc') {
      final start = v.getUint32(24, Endian.little),
          end = v.getUint32(28, Endian.little);
      final raw = bytes.sublist(start, end.clamp(start, bytes.length));
      final text = raw.take(128).where((c) => c == 0).length > 20
          ? wide(raw)
          : latin1.decode(raw);
      return plain(
        text
            .replaceAll(RegExp(r'[\x00-\x08\x0e-\x1f]'), '')
            .replaceAll('\r', '\n'),
      );
    }
    final slides = <Section>[];
    for (int j = 0; j + 8 <= bytes.length; j++) {
      final type = v.getUint16(j + 2, Endian.little),
          n = v.getUint32(j + 4, Endian.little);
      if ((type == 4000 || type == 4008) &&
          n > 0 &&
          j + 8 + n <= bytes.length) {
        final part = bytes.sublist(j + 8, j + 8 + n);
        slides.add(Section(type == 4000 ? wide(part) : latin1.decode(part)));
        j += 7 + n;
      }
    }
    if (slides.isNotEmpty) return slides;
  }
  throw const FormatException('No readable Office text stream');
}
