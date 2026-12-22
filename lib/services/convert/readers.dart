import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:image/image.dart' as img;
import 'package:markdown/markdown.dart' as md;
import 'package:xml/xml.dart';

import 'doc_model.dart';

const _maxUnpackedBytes = 400 * 1024 * 1024;
const _maxPixels = 100 * 1000 * 1000;

List<Block> readDocument(String extension, Uint8List bytes) =>
    switch (extension) {
      'docx' || 'docm' => _DocxReader(bytes).read(),
      'pptx' || 'pptm' => _readSlides(_Package(bytes)),
      'xlsx' || 'xlsm' => _readWorkbook(_Package(bytes)),
      'csv' || 'tsv' => [TableBlock(parseCsv(decodeText(bytes)))],
      'html' || 'htm' => readHtml(decodeText(bytes)),
      'md' || 'markdown' => readHtml(
        md.markdownToHtml(
          decodeText(bytes),
          extensionSet: md.ExtensionSet.gitHubWeb,
        ),
      ),
      _ => readPlainText(decodeText(bytes)),
    };

String decodeText(Uint8List bytes) {
  if (bytes.length >= 2) {
    final little = bytes[0] == 0xFF && bytes[1] == 0xFE;
    final big = bytes[0] == 0xFE && bytes[1] == 0xFF;
    if (little || big) {
      final data = ByteData.sublistView(bytes);
      final endian = little ? Endian.little : Endian.big;
      return String.fromCharCodes([
        for (var i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, endian),
      ]);
    }
  }
  try {
    final text = utf8.decode(bytes);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  } on FormatException {
    return latin1.decode(bytes);
  }
}

List<Block> readPlainText(String text) {
  const maxLines = 40;
  final blocks = <Block>[];
  final pending = <String>[];
  void flush() {
    if (pending.isEmpty) return;
    blocks.add(TextBlock([Span(pending.join('\n'))]));
    pending.clear();
  }

  for (final line in const LineSplitter().convert(text)) {
    if (line.trim().isEmpty) {
      flush();
    } else {
      pending.add(line.replaceAll('\t', '    '));
      if (pending.length >= maxLines) flush();
    }
  }
  flush();
  return blocks;
}

List<List<String>> parseCsv(String text) {
  final delimiter = _csvDelimiter(text);
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;

  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    if (row.length > 1 || row.first.isNotEmpty) rows.add(row);
    row = <String>[];
  }

  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (quoted) {
      if (char != '"') {
        cell.write(char);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (char == '"' && cell.isEmpty) {
      quoted = true;
    } else if (char == delimiter) {
      endCell();
    } else if (char == '\n') {
      endRow();
    } else if (char == '\r') {
      if (i + 1 >= text.length || text[i + 1] != '\n') endRow();
    } else {
      cell.write(char);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

String _csvDelimiter(String text) {
  final counts = {',': 0, ';': 0, '\t': 0};
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (char == '"') quoted = !quoted;
    if (quoted) continue;
    if (char == '\n' && counts.values.any((n) => n > 0)) break;
    if (counts.containsKey(char)) counts[char] = counts[char]! + 1;
  }
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

ImageBlock? imageBlock(Uint8List bytes, {double? width, double? height}) {
  final info = img.findDecoderForData(bytes)?.startDecode(bytes);
  if (info == null || info.width == 0 || info.height == 0) return null;
  if (info.width * info.height > _maxPixels) return null;
  if (width != null && height != null && width > 0 && height > 0) {
    return ImageBlock(bytes, width, height);
  }
  return ImageBlock(bytes, info.width * 0.75, info.height * 0.75);
}

List<Block> readHtml(String source) {
  final body = html.parse(source).body;
  if (body == null) return const [];
  final reader = _HtmlReader()..walk(body, const _Style());
  reader.flush();
  return reader.blocks;
}

class _Style {
  final bool bold, italic, pre;
  final int heading, indent;
  final String? marker;
  const _Style({
    this.bold = false,
    this.italic = false,
    this.pre = false,
    this.heading = 0,
    this.indent = 0,
    this.marker,
  });

  _Style copyWith({
    bool? bold,
    bool? italic,
    bool? pre,
    int? heading,
    int? indent,
    String? marker,
  }) => _Style(
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    pre: pre ?? this.pre,
    heading: heading ?? this.heading,
    indent: indent ?? this.indent,
    marker: marker,
  );
}

class _HtmlReader {
  static const _skipped = {
    'script',
    'style',
    'noscript',
    'template',
    'head',
    'svg',
  };
  static const _blockTags = {
    'p',
    'div',
    'section',
    'article',
    'header',
    'footer',
    'main',
    'aside',
    'nav',
    'blockquote',
    'figure',
    'figcaption',
    'address',
    'dl',
    'dt',
    'dd',
    'form',
    'hr',
    'pre',
  };

  final blocks = <Block>[];
  final _spans = <Span>[];
  _Style _blockStyle = const _Style();
  String? _marker;

  void flush() {
    while (_spans.isNotEmpty && _spans.last.text.trim().isEmpty) {
      _spans.removeLast();
    }
    if (_spans.isEmpty) return;
    blocks.add(
      TextBlock(
        List.of(_spans),
        heading: _blockStyle.heading,
        marker: _marker,
        indent: _blockStyle.indent,
      ),
    );
    _marker = null;
    _spans.clear();
  }

  void _text(String raw, _Style style) {
    var text = style.pre ? raw : raw.replaceAll(RegExp(r'[ \t\r\n\f]+'), ' ');
    final atStart = _spans.isEmpty || _spans.last.text.endsWith('\n');
    final afterSpace = _spans.isNotEmpty && _spans.last.text.endsWith(' ');
    if (!style.pre && (atStart || afterSpace)) text = text.trimLeft();
    if (text.isEmpty) return;
    if (_spans.isEmpty) _blockStyle = style;
    _spans.add(
      Span(text, bold: style.bold && style.heading == 0, italic: style.italic),
    );
  }

  void walk(dom.Node node, _Style style) {
    for (final child in node.nodes) {
      if (child is dom.Text) {
        _text(child.text, style);
      } else if (child is dom.Element) {
        _element(child, style);
      }
    }
  }

  void _element(dom.Element element, _Style style) {
    final tag = element.localName ?? '';
    if (_skipped.contains(tag)) return;
    final heading = RegExp(r'^h([1-6])$').firstMatch(tag);
    if (heading != null) {
      flush();
      walk(element, style.copyWith(heading: int.parse(heading[1]!)));
      flush();
    } else if (tag == 'ul' || tag == 'ol') {
      flush();
      final inner = style.copyWith(indent: style.indent + 1);
      var number = int.tryParse(element.attributes['start'] ?? '') ?? 1;
      for (final item in element.children) {
        if (item.localName != 'li') {
          _element(item, inner);
          continue;
        }
        _marker = tag == 'ol' ? '${number++}.' : '•';
        walk(item, inner);
        flush();
        _marker = null;
      }
    } else if (tag == 'table') {
      flush();
      final rows = [
        for (final row in element.querySelectorAll('tr'))
          [
            for (final cell in row.children)
              cell.text.trim().replaceAll(RegExp(r'\s+'), ' '),
          ],
      ]..removeWhere((row) => row.isEmpty);
      if (rows.isNotEmpty) blocks.add(TableBlock(rows));
    } else if (tag == 'img') {
      final source = element.attributes['src'] ?? '';
      if (!source.startsWith('data:image')) return;
      try {
        final bytes = UriData.parse(source).contentAsBytes();
        final image = imageBlock(bytes);
        if (image != null) {
          flush();
          blocks.add(image);
        }
      } on FormatException {
        return;
      }
    } else if (tag == 'br') {
      if (_spans.isNotEmpty) _spans.add(const Span('\n'));
    } else if (_blockTags.contains(tag)) {
      flush();
      walk(element, tag == 'pre' ? style.copyWith(pre: true) : style);
      flush();
    } else {
      walk(
        element,
        style.copyWith(
          bold: tag == 'b' || tag == 'strong' ? true : null,
          italic: tag == 'i' || tag == 'em' ? true : null,
        ),
      );
    }
  }
}

class _Package {
  final Archive _archive;
  _Package(Uint8List bytes) : _archive = ZipDecoder().decodeBytes(bytes) {
    final unpacked = _archive.files.fold<int>(0, (sum, f) => sum + f.size);
    if (unpacked > _maxUnpackedBytes) {
      throw const FormatException('Document is too large');
    }
  }

  Uint8List? bytes(String path) => _archive.findFile(path)?.readBytes();

  XmlElement? xml(String path) {
    final data = bytes(path);
    return data == null
        ? null
        : XmlDocument.parse(decodeText(data)).rootElement;
  }

  Map<String, String> relations(String part) {
    final slash = part.lastIndexOf('/');
    final folder = part.substring(0, slash);
    final root = xml('$folder/_rels/${part.substring(slash + 1)}.rels');
    if (root == null) return const {};
    return {
      for (final rel in root.childElements)
        if (rel.getAttribute('TargetMode') != 'External')
          rel.getAttribute('Id') ?? '': _resolve(
            folder,
            rel.getAttribute('Target') ?? '',
          ),
    };
  }

  static String _resolve(String folder, String target) {
    if (target.startsWith('/')) return target.substring(1);
    final parts = folder.split('/');
    for (final part in target.split('/')) {
      if (part == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else if (part != '.') {
        parts.add(part);
      }
    }
    return parts.join('/');
  }
}

extension on XmlElement {
  Iterable<XmlElement> kids(String local) =>
      childElements.where((e) => e.name.local == local);

  XmlElement? kid(String local) => kids(local).firstOrNull;

  Iterable<XmlElement> all(String local) =>
      descendantElements.where((e) => e.name.local == local);

  String? attr(String local) =>
      attributes.where((a) => a.name.local == local).firstOrNull?.value;
}

const _emuPerPoint = 12700;

class _DocxReader {
  static const _part = 'word/document.xml';

  final _Package _package;
  late final Map<String, String> _relations = _package.relations(_part);
  final _headings = <String, int>{};
  final _listStyles = <String, (String, int)>{};
  final _formats = <String, Map<String, String>>{};
  final _counters = <String, int>{};
  final _blocks = <Block>[];

  _DocxReader(Uint8List bytes) : _package = _Package(bytes);

  List<Block> read() {
    final body = _package.xml(_part)?.kid('body');
    if (body == null) throw const FormatException('Not a Word document');
    _readStyles();
    _readNumbering();
    _readBlocks(body);
    return _blocks;
  }

  void _readStyles() {
    final root = _package.xml('word/styles.xml');
    if (root == null) return;
    for (final style in root.kids('style')) {
      final id = style.attr('styleId');
      final name = style.kid('name')?.attr('val')?.toLowerCase() ?? '';
      if (id == null) continue;
      final match = RegExp(r'^heading (\d)').firstMatch(name);
      if (match != null) {
        _headings[id] = int.parse(match[1]!).clamp(1, 6);
      } else if (name == 'title') {
        _headings[id] = 1;
      }
      final list = _listOf(style.kid('pPr'));
      if (list != null) _listStyles[id] = list;
    }
  }

  static (String, int)? _listOf(XmlElement? properties) {
    final numbering = properties?.kid('numPr');
    final id = numbering?.kid('numId')?.attr('val');
    if (id == null) return null;
    return (id, int.tryParse(numbering?.kid('ilvl')?.attr('val') ?? '') ?? 0);
  }

  void _readNumbering() {
    final root = _package.xml('word/numbering.xml');
    if (root == null) return;
    final abstracts = {
      for (final item in root.kids('abstractNum'))
        item.attr('abstractNumId') ?? '': {
          for (final level in item.kids('lvl'))
            level.attr('ilvl') ?? '0':
                level.kid('numFmt')?.attr('val') ?? 'decimal',
        },
    };
    for (final item in root.kids('num')) {
      final formats = abstracts[item.kid('abstractNumId')?.attr('val')];
      if (formats != null) _formats[item.attr('numId') ?? ''] = formats;
    }
  }

  void _readBlocks(XmlElement parent) {
    for (final element in parent.childElements) {
      switch (element.name.local) {
        case 'p':
          _readParagraph(element);
        case 'tbl':
          _readTable(element);
        case 'sdt':
          final content = element.kid('sdtContent');
          if (content != null) _readBlocks(content);
      }
    }
  }

  void _readTable(XmlElement table) {
    final rows = [
      for (final row in table.kids('tr'))
        [
          for (final cell in row.kids('tc')) ...[
            cell.all('p').map(_plainText).join('\n').trim(),
            for (var i = 1; i < _columnSpan(cell); i++) '',
          ],
        ],
    ];
    if (rows.isNotEmpty) _blocks.add(TableBlock(rows));
    for (final drawing in table.all('blip')) {
      _addImage(drawing.attr('embed'), null);
    }
  }

  static int _columnSpan(XmlElement cell) =>
      (int.tryParse(cell.kid('tcPr')?.kid('gridSpan')?.attr('val') ?? '') ?? 1)
          .clamp(1, 60);

  static String _plainText(XmlElement paragraph) => paragraph.descendantElements
      .map(
        (e) => switch (e.name.local) {
          't' => e.innerText,
          'tab' when e.parentElement?.name.local == 'r' => ' ',
          'br' => '\n',
          _ => '',
        },
      )
      .join();

  void _readParagraph(XmlElement paragraph) {
    final properties = paragraph.kid('pPr');
    final style = properties?.kid('pStyle')?.attr('val');
    final (numId, level) =
        _listOf(properties) ?? _listStyles[style] ?? ('0', 0);
    final heading = _headings[style] ?? 0;
    final marker = numId == '0' || heading > 0 ? null : _marker(numId, level);
    final spans = <Span>[];

    void flush({bool last = false}) {
      if (spans.any((s) => s.text.trim().isNotEmpty)) {
        _blocks.add(
          TextBlock(
            List.of(spans),
            heading: heading,
            marker: marker,
            indent: marker == null ? 0 : level + 1,
          ),
        );
      }
      spans.clear();
    }

    void runs(XmlElement parent) {
      for (final element in parent.childElements) {
        switch (element.name.local) {
          case 'r':
            _readRun(element, spans, flush);
          case 'hyperlink' || 'ins' || 'smartTag' || 'fldSimple':
            runs(element);
          case 'sdt':
            final content = element.kid('sdtContent');
            if (content != null) runs(content);
        }
      }
    }

    runs(paragraph);
    flush();
  }

  String _marker(String numId, int level) {
    final format = _formats[numId]?['$level'] ?? 'bullet';
    if (format == 'bullet' || format == 'none') return '•';
    final key = '$numId/$level';
    _counters.removeWhere(
      (k, _) => k.startsWith('$numId/') && int.parse(k.split('/').last) > level,
    );
    final number = _counters.update(key, (n) => n + 1, ifAbsent: () => 1);
    return switch (format) {
      'lowerLetter' => '${String.fromCharCode(97 + (number - 1) % 26)}.',
      'upperLetter' => '${String.fromCharCode(65 + (number - 1) % 26)}.',
      _ => '$number.',
    };
  }

  static bool _enabled(XmlElement? flag) =>
      flag != null && !const {'0', 'false', 'off'}.contains(flag.attr('val'));

  void _readRun(XmlElement run, List<Span> spans, void Function() flush) {
    final properties = run.kid('rPr');
    if (_enabled(properties?.kid('vanish'))) return;
    final bold = _enabled(properties?.kid('b'));
    final italic = _enabled(properties?.kid('i'));

    void content(XmlElement element) {
      switch (element.name.local) {
        case 't':
          spans.add(Span(element.innerText, bold: bold, italic: italic));
        case 'tab':
          spans.add(const Span('    '));
        case 'noBreakHyphen':
          spans.add(const Span('-'));
        case 'cr':
          spans.add(const Span('\n'));
        case 'br':
          if (element.attr('type') == 'page') {
            flush();
            _blocks.add(const PageBreak());
          } else {
            spans.add(const Span('\n'));
          }
        case 'AlternateContent':
          element.kid('Choice')?.childElements.forEach(content);
        case 'drawing' || 'pict' || 'object':
          flush();
          for (final blip in element.all('blip')) {
            _addImage(blip.attr('embed'), element.all('extent').firstOrNull);
          }
          for (final data in element.all('imagedata')) {
            _addImage(data.attr('id'), null);
          }
          element.all('txbxContent').take(1).forEach(_readBlocks);
      }
    }

    run.childElements.forEach(content);
  }

  void _addImage(String? relation, XmlElement? extent) {
    final path = _relations[relation];
    final data = path == null ? null : _package.bytes(path);
    if (data == null) return;
    double? points(String name) {
      final emu = int.tryParse(extent?.attr(name) ?? '');
      return emu == null ? null : emu / _emuPerPoint;
    }

    final image = imageBlock(data, width: points('cx'), height: points('cy'));
    if (image != null) _blocks.add(image);
  }
}

List<Block> _readSlides(_Package package) {
  const part = 'ppt/presentation.xml';
  final root = package.xml(part);
  if (root == null) throw const FormatException('Not a presentation');
  final relations = package.relations(part);
  final blocks = <Block>[];
  for (final entry
      in root.kid('sldIdLst')?.kids('sldId') ?? const <XmlElement>[]) {
    final path = entry.attributes
        .where((a) => a.name.local == 'id')
        .map((a) => relations[a.value])
        .nonNulls
        .firstOrNull;
    final slide = path == null ? null : package.xml(path);
    if (slide == null) continue;
    if (blocks.isNotEmpty) blocks.add(const PageBreak());
    final media = package.relations(path!);

    for (final shape in slide.descendantElements) {
      switch (shape.name.local) {
        case 'sp':
          final kind = shape.all('ph').firstOrNull?.attr('type');
          final title = kind == 'title' || kind == 'ctrTitle';
          if (const {'sldNum', 'dt', 'ftr'}.contains(kind)) continue;
          for (final paragraph
              in shape.kid('txBody')?.kids('p') ?? const <XmlElement>[]) {
            final spans = _slideSpans(paragraph);
            if (spans.every((s) => s.text.trim().isEmpty)) continue;
            blocks.add(TextBlock(spans, heading: title ? 2 : 0));
          }
        case 'tbl':
          blocks.add(
            TableBlock([
              for (final row in shape.kids('tr'))
                [
                  for (final cell in row.kids('tc'))
                    cell
                        .all('p')
                        .map((p) => _slideSpans(p).map((s) => s.text).join())
                        .join('\n'),
                ],
            ]),
          );
        case 'pic':
          final target = media[shape.all('blip').firstOrNull?.attr('embed')];
          final data = target == null ? null : package.bytes(target);
          if (data == null) continue;
          final size = shape.kid('spPr')?.kid('xfrm')?.kid('ext');
          final image = imageBlock(
            data,
            width: (int.tryParse(size?.attr('cx') ?? '') ?? 0) / _emuPerPoint,
            height: (int.tryParse(size?.attr('cy') ?? '') ?? 0) / _emuPerPoint,
          );
          if (image != null) blocks.add(image);
      }
    }
  }
  return blocks;
}

List<Span> _slideSpans(XmlElement paragraph) => [
  for (final run in paragraph.childElements)
    if (run.name.local == 'br')
      const Span('\n')
    else if (run.name.local == 'r' || run.name.local == 'fld')
      Span(
        run.kid('t')?.innerText ?? '',
        bold: run.kid('rPr')?.attr('b') == '1',
        italic: run.kid('rPr')?.attr('i') == '1',
      ),
];

List<Block> _readWorkbook(_Package package) {
  const part = 'xl/workbook.xml';
  final root = package.xml(part);
  if (root == null) throw const FormatException('Not a workbook');
  final relations = package.relations(part);
  final shared = [
    for (final item
        in package.xml('xl/sharedStrings.xml')?.kids('si') ??
            const <XmlElement>[])
      item
          .all('t')
          .where((t) => t.parentElement?.name.local != 'rPh')
          .map((t) => t.innerText)
          .join(),
  ];
  final dateStyles = _dateStyles(package.xml('xl/styles.xml'));
  final epoch = root.kid('workbookPr')?.attr('date1904') == '1'
      ? DateTime.utc(1904)
      : DateTime.utc(1899, 12, 30);

  final blocks = <Block>[];
  for (final entry in root.kid('sheets')?.kids('sheet') ?? <XmlElement>[]) {
    final relation = entry.attributes
        .where((a) => a.name.local == 'id')
        .firstOrNull;
    final path = relations[relation?.value];
    final sheet = path == null ? null : package.xml(path);
    final rows = <List<String>>[];
    for (final row in sheet?.kid('sheetData')?.kids('row') ?? <XmlElement>[]) {
      final cells = <String>[];
      for (final cell in row.kids('c')) {
        final column = _columnIndex(cell.attr('r')) ?? cells.length;
        while (cells.length < column) {
          cells.add('');
        }
        cells.add(_cellText(cell, shared, dateStyles, epoch));
      }
      while (cells.isNotEmpty && cells.last.isEmpty) {
        cells.removeLast();
      }
      final index = (int.tryParse(row.attr('r') ?? '') ?? 0) - 1;
      if (cells.isNotEmpty) {
        while (rows.length < index && index - rows.length < 200) {
          rows.add(const []);
        }
        rows.add(cells);
      }
    }
    if (rows.isNotEmpty) {
      blocks.add(TableBlock(rows, name: entry.attr('name')));
    }
  }
  return blocks;
}

int? _columnIndex(String? reference) {
  if (reference == null) return null;
  var index = 0;
  for (final unit in reference.codeUnits) {
    if (unit < 65 || unit > 90) break;
    index = index * 26 + unit - 64;
  }
  return index == 0 || index > 16384 ? null : index - 1;
}

Set<int> _dateStyles(XmlElement? styles) {
  if (styles == null) return const {};
  final custom = {
    for (final format
        in styles.kid('numFmts')?.kids('numFmt') ?? <XmlElement>[])
      if (RegExp(r'[ydhs]', caseSensitive: false).hasMatch(
        (format.attr('formatCode') ?? '').replaceAll(
          RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'),
          '',
        ),
      ))
        int.tryParse(format.attr('numFmtId') ?? '') ?? -1,
  };
  final result = <int>{};
  var index = 0;
  for (final format in styles.kid('cellXfs')?.kids('xf') ?? <XmlElement>[]) {
    final id = int.tryParse(format.attr('numFmtId') ?? '') ?? 0;
    if ((id >= 14 && id <= 22) ||
        (id >= 45 && id <= 47) ||
        custom.contains(id)) {
      result.add(index);
    }
    index++;
  }
  return result;
}

String _cellText(
  XmlElement cell,
  List<String> shared,
  Set<int> dateStyles,
  DateTime epoch,
) {
  final value = cell.kid('v')?.innerText ?? '';
  switch (cell.attr('t')) {
    case 's':
      final index = int.tryParse(value) ?? -1;
      return index >= 0 && index < shared.length ? shared[index] : '';
    case 'inlineStr':
      return cell.all('t').map((t) => t.innerText).join();
    case 'b':
      return value == '1' ? 'TRUE' : 'FALSE';
    case 'str' || 'e' || 'd':
      return value;
  }
  final number = double.tryParse(value);
  if (number == null) return value;
  if (dateStyles.contains(int.tryParse(cell.attr('s') ?? '0'))) {
    if (number < 0 || number > 2958465) return value;
    final date = epoch.add(Duration(seconds: (number * 86400).round()));
    final text = date.toIso8601String();
    final time = text.substring(11, 16);
    if (number < 1) return time;
    return number == number.truncateToDouble()
        ? text.substring(0, 10)
        : '${text.substring(0, 10)} $time';
  }
  if (number == number.truncateToDouble() && number.abs() < 1e15) {
    return number.toInt().toString();
  }
  return double.parse(number.toStringAsPrecision(15)).toString();
}
