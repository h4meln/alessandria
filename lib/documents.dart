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
  const BookParagraph(this.start, this.end, this.format, {this.space = 0});
  final int start, end;
  final ParagraphFormat format;
  final double space;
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
  });
  final String align;
  final double indent, left, right, before, after;
  final bool verse;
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

class Section {
  final String text;
  final List<Json> styles;
  final List<BookParagraph> paragraphs;
  final String? image;
  final double imageFraction;
  String? language;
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
    if (name != null &&
        archive.findFile(name) != null &&
        archive.findFile(name)!.size <= 4 << 20) {
      File(coverPath).writeAsBytesSync(entry(archive, name));
      result['cover'] = 1;
    }
    return result;
  }

  List<Section> chapters({bool legacy = false, bool enhanced = true}) {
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
      final source = image(
        node.attributes['src'] ??
            node.attributes['href'] ??
            node.attributes['xlink:href'] ??
            '',
      );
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
    final heading =
        tag == 'h1' ||
        RegExp(
          r'(^|[\s_-])(title|titolo|chapter-title|chaptertitle|tit1)\d*($|[\s_-])',
        ).hasMatch(attributes);
    final sub =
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
    if (enhanced && block) {
      final verse =
          format.verse ||
          line ||
          tag == 'v' ||
          tag == 'verse' ||
          tag == 'stanza' ||
          RegExp(r'lyrics|song|canto|poem|poesia|stanza|poetry|verse')
              .hasMatch(attributes) ||
          tag == 'blockquote' && node.parent?.localName == 'blockquote';
      final quote = tag == 'blockquote' || attributes.contains('epigraph');
      final source =
          tag == 'cite' ||
          RegExp(
            r'(^|[\s_-])(attribution|source|signature|credit|autore)($|[\s_-])',
          ).hasMatch(attributes);
      final body = tag == 'body';
      final alignment = heading || sub
          ? 'center'
          : rules?['text-align'] ??
                node.attributes['align'] ??
                (source ? 'right' : format.align);
      final left = body
          ? 0.0
          : (_ems(rules?['margin-left']) ??
                (quote || verse && !format.verse ? 1.25 : 0.0));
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
      if (enhanced && scale != null && scale > 0)
        'scale': ((style['scale'] as num? ?? 1) * scale).clamp(.84, 1.75),
      if (enhanced && (heading || sub)) 'scale': sub ? 1.19 : 1.55,
      if (enhanced && (heading || sub || heavy.contains(node))) 'bold': true,
      if (enhanced &&
          (preLines.contains(node) ||
              tag == 'pre' ||
              RegExp(r'white-space\s*:\s*pre')
                  .hasMatch(node.attributes['style'] ?? '')))
        'pre': true,
      if (enhanced &&
          (emphasis.contains(node) ||
              RegExp('lyrics|song|canto|epigraph|poem').hasMatch(attributes)))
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
          ].contains(tag) ||
          RegExp('poem|verse|poesia|stanza|poetry').hasMatch(node.className))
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
