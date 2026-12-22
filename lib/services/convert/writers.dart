import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'doc_model.dart';

const pdfMargin = 48.0;
const pdfBodySize = 11.0;
const _maxTableColumns = 12;
const _longCell = 600;

double headingSize(int level) =>
    const [pdfBodySize, 22.0, 18.0, 15.0, 13.0, 12.0, 11.5][level];

class PdfFonts {
  final ByteData regular;
  final ByteData bold;
  const PdfFonts(this.regular, this.bold);
}

bool isWideDocument(List<Block> blocks) {
  final tables = blocks.whereType<TableBlock>();
  return tables.any((t) => t.columns > 6);
}

double pdfContentWidth({required bool wide}) =>
    (wide ? PdfPageFormat.a4.height : PdfPageFormat.a4.width) - pdfMargin * 2;

List<Block> splitTables(List<Block> blocks) => [
  for (final block in blocks)
    if (block is TableBlock) ..._splitTable(block) else block,
];

Iterable<Block> _splitTable(TableBlock table) sync* {
  if (table.name != null) {
    yield TextBlock([Span(table.name!)], heading: 3);
  }
  if (table.rows.any((row) => row.any((cell) => cell.length > _longCell))) {
    for (final row in table.rows) {
      for (final cell in row.where((c) => c.trim().isNotEmpty)) {
        yield TextBlock([Span(cell)]);
      }
    }
    return;
  }
  final columns = table.columns;
  for (var start = 0; start < columns; start += _maxTableColumns) {
    final end = math.min(start + _maxTableColumns, columns);
    yield TableBlock([
      for (final row in table.rows)
        [for (var i = start; i < end; i++) i < row.length ? row[i] : ''],
    ]);
  }
}

double tableFontSize(int columns) => columns <= 6
    ? 9.5
    : columns <= 9
    ? 8
    : 7;

List<double> tableColumnWidths(TableBlock table, double available) {
  final weights = List.filled(table.columns, 4.0);
  for (final row in table.rows) {
    for (var i = 0; i < row.length; i++) {
      final longest = row[i]
          .split('\n')
          .fold(0, (n, l) => math.max(n, l.length));
      weights[i] = math.max(weights[i], math.min(longest, 36).toDouble());
    }
  }
  final total = weights.fold(0.0, (sum, w) => sum + w);
  return [for (final weight in weights) available * weight / total];
}

Future<Uint8List> writePdf(
  List<Block> blocks,
  PdfFonts fonts, {
  required bool wide,
}) {
  final document = pw.Document(
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(fonts.regular),
      bold: pw.Font.ttf(fonts.bold),
      italic: pw.Font.ttf(fonts.regular),
      boldItalic: pw.Font.ttf(fonts.bold),
    ),
  );
  final format = wide ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
  final width = pdfContentWidth(wide: wide);
  final maxImageHeight = format.height - pdfMargin * 2 - 12;

  pw.Widget picture(ImageBlock image, {double? maxWidth}) {
    final scale = math.min(
      1.0,
      math.min(
        (maxWidth ?? width) / image.width,
        maxImageHeight / image.height,
      ),
    );
    return pw.Image(
      pw.MemoryImage(image.bytes),
      width: image.width * scale,
      height: image.height * scale,
    );
  }

  pw.Widget paragraph(TextBlock block) {
    final size = headingSize(block.heading);
    final spans = [
      if (block.marker != null) pw.TextSpan(text: '${block.marker}  '),
      for (final span in block.spans)
        pw.TextSpan(
          text: _printable(span.text),
          style: span.bold || block.heading > 0
              ? pw.TextStyle(fontWeight: pw.FontWeight.bold)
              : null,
        ),
    ];
    return pw.Padding(
      padding: pw.EdgeInsets.only(
        left: block.indent * 14.0,
        top: block.heading > 0 ? 10 : 0,
        bottom: block.marker != null ? 4 : 8,
      ),
      child: pw.RichText(
        overflow: pw.TextOverflow.span,
        text: pw.TextSpan(
          style: pw.TextStyle(fontSize: size, lineSpacing: 2.5),
          children: spans,
        ),
      ),
    );
  }

  pw.Widget grid(TableBlock table, Map<(int, int), ImageBlock> cells) {
    final widths = tableColumnWidths(table, width);
    final size = tableFontSize(table.columns);
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      columnWidths: {
        for (var i = 0; i < widths.length; i++)
          i: pw.FixedColumnWidth(widths[i]),
      },
      children: [
        for (var r = 0; r < table.rows.length; r++)
          pw.TableRow(
            repeat: r == 0,
            decoration: r == 0
                ? const pw.BoxDecoration(color: PdfColors.grey200)
                : null,
            children: [
              for (var c = 0; c < table.columns; c++)
                pw.Padding(
                  padding: const pw.EdgeInsets.all(tableCellPadding),
                  child: cells[(r, c)] != null
                      ? picture(cells[(r, c)]!)
                      : pw.Text(
                          c < table.rows[r].length
                              ? _printable(table.rows[r][c])
                              : '',
                          style: pw.TextStyle(
                            fontSize: size,
                            fontWeight: r == 0 ? pw.FontWeight.bold : null,
                          ),
                        ),
                ),
            ],
          ),
      ],
    );
  }

  final children = <pw.Widget>[];
  for (final block in blocks) {
    switch (block) {
      case TextBlock():
        children.add(paragraph(block));
      case RasterText(:final lines, :final indent):
        for (final line in lines) {
          children.add(
            pw.Padding(
              padding: pw.EdgeInsets.only(left: indent),
              child: picture(line, maxWidth: width - indent),
            ),
          );
        }
        children.add(pw.SizedBox(height: 8));
      case TableBlock():
        children
          ..add(grid(block, const {}))
          ..add(pw.SizedBox(height: 14));
      case RasterTable(:final table, :final cells):
        children
          ..add(grid(table, cells))
          ..add(pw.SizedBox(height: 14));
      case ImageBlock():
        children
          ..add(picture(block))
          ..add(pw.SizedBox(height: 12));
      case PageBreak():
        children.add(pw.NewPage());
    }
  }

  document.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(pdfMargin),
      maxPages: 5000,
      build: (_) => children,
    ),
  );
  return document.save();
}

const tableCellPadding = 4.0;

String _printable(String text) => text
    .replaceAll('\u00A0', ' ')
    .replaceAll('\t', '    ')
    .replaceAll(RegExp(r'[\u0000-\u0009\u000B-\u001F\u200B-\u200F\uFEFF]'), '');

Future<Uint8List> writeImagesPdf(List<ImageBlock> images) {
  const margin = 18.0;
  final document = pw.Document();
  for (final image in images) {
    document.addPage(
      pw.Page(
        pageFormat: image.width > image.height
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(margin),
        build: (_) => pw.Center(
          child: pw.Image(pw.MemoryImage(image.bytes), fit: pw.BoxFit.contain),
        ),
      ),
    );
  }
  return document.save();
}

String writeText(List<Block> blocks) {
  final out = StringBuffer();
  for (final block in blocks) {
    switch (block) {
      case TextBlock(:final text, :final marker, :final indent):
        if (marker != null) out.write('${'  ' * (indent - 1)}$marker ');
        out.writeln(text);
        if (marker == null) out.writeln();
      case TableBlock(:final rows, :final name):
        if (name != null) out.writeln('$name\n');
        for (final row in rows) {
          out.writeln(row.map((c) => c.replaceAll('\n', ' ')).join('\t'));
        }
        out.writeln();
      default:
        break;
    }
  }
  return '${out.toString().trimRight()}\n';
}

final _formula = RegExp(r'^[=+\-@\t\r]');
final _number = RegExp(r'^[+-]?[\d\s.,()%-]+$');

String _csvCell(String text) {
  final cell = _formula.hasMatch(text) && !_number.hasMatch(text)
      ? "'$text"
      : text;
  return cell.contains(RegExp(r'[",\r\n]'))
      ? '"${cell.replaceAll('"', '""')}"'
      : cell;
}

String writeCsv(TableBlock table) =>
    table.rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');

String _escape(String text) => text
    .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _imageExtension(Uint8List bytes) =>
    switch (img.findFormatForData(bytes)) {
      img.ImageFormat.jpg => 'jpeg',
      img.ImageFormat.gif => 'gif',
      img.ImageFormat.webp => 'webp',
      img.ImageFormat.bmp => 'bmp',
      img.ImageFormat.tiff => 'tiff',
      _ => 'png',
    };

String writeHtml(String title, List<Block> blocks) {
  final out = StringBuffer()
    ..write(
      '<!DOCTYPE html>\n<html>\n<head>\n<meta charset="utf-8">\n'
      '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
      '<title>${_escape(title)}</title>\n<style>\n'
      'body{font-family:system-ui,sans-serif;line-height:1.55;max-width:820px;'
      'margin:auto;padding:24px}\n'
      'table{border-collapse:collapse;margin:16px 0}\n'
      'td,th{border:1px solid #bbb;padding:6px 10px;text-align:start}\n'
      'img{max-width:100%;height:auto}\np{white-space:pre-wrap}\n'
      '</style>\n</head>\n<body>\n',
    );
  for (final block in blocks) {
    switch (block) {
      case TextBlock(:final spans, :final heading, :final marker):
        final tag = heading > 0 ? 'h$heading' : 'p';
        final style = block.indent > 0
            ? ' style="margin-inline-start:${block.indent * 20}px"'
            : '';
        out.write('<$tag dir="auto"$style>');
        if (marker != null) out.write('${_escape(marker)} ');
        for (final span in spans) {
          var text = _escape(span.text);
          if (span.italic) text = '<em>$text</em>';
          if (span.bold) text = '<strong>$text</strong>';
          out.write(text);
        }
        out.write('</$tag>\n');
      case TableBlock(:final rows, :final name):
        if (name != null) out.write('<h2>${_escape(name)}</h2>\n');
        out.write('<table>\n');
        for (var i = 0; i < rows.length; i++) {
          final tag = i == 0 ? 'th' : 'td';
          final cells = rows[i].map((c) => '<$tag>${_escape(c)}</$tag>').join();
          out.write('<tr>$cells</tr>\n');
        }
        out.write('</table>\n');
      case ImageBlock(:final bytes):
        out.write(
          '<p><img alt="" src="data:image/${_imageExtension(bytes)};base64,'
          '${base64Encode(bytes)}"></p>\n',
        );
      default:
        break;
    }
  }
  out.write('</body>\n</html>\n');
  return out.toString();
}

const _xmlHeader = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
const _officeRelations =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _packageRelations =
    'http://schemas.openxmlformats.org/package/2006/relationships';
const _contentTypes =
    'http://schemas.openxmlformats.org/package/2006/content-types';

Uint8List _zip(Map<String, List<int>> files) {
  final archive = Archive();
  files.forEach(
    (name, data) => archive.addFile(ArchiveFile(name, data.length, data)),
  );
  return ZipEncoder().encodeBytes(archive);
}

String _rootRelations(String target) =>
    '$_xmlHeader<Relationships xmlns="$_packageRelations">'
    '<Relationship Id="rId1" Type="$_officeRelations/officeDocument" '
    'Target="$target"/></Relationships>';

Uint8List writeDocx(List<Block> blocks) {
  const maxWidth = 468.0;
  const maxHeight = 660.0;
  const wordMain =
      'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  final body = StringBuffer();
  final media = <String, List<int>>{};
  final relations = StringBuffer(
    '<Relationship Id="rIdStyles" Type="$_officeRelations/styles" '
    'Target="styles.xml"/>',
  );

  String run(String text, {bool bold = false, bool italic = false}) {
    final properties = '${bold ? '<w:b/>' : ''}${italic ? '<w:i/>' : ''}';
    final lines = text.split('\n');
    return '<w:r>${properties.isEmpty ? '' : '<w:rPr>$properties</w:rPr>'}'
        '${[for (final line in lines) '<w:t xml:space="preserve">${_escape(line)}</w:t>'].join('<w:br/>')}'
        '</w:r>';
  }

  void picture(ImageBlock image) {
    var bytes = image.bytes;
    var extension = _imageExtension(bytes);
    if (extension == 'webp') {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return;
      bytes = img.encodePng(decoded);
      extension = 'png';
    }
    final id = media.length + 1;
    media['word/media/image$id.$extension'] = bytes;
    relations.write(
      '<Relationship Id="rIdImage$id" Type="$_officeRelations/image" '
      'Target="media/image$id.$extension"/>',
    );
    final scale = math.min(
      1.0,
      math.min(maxWidth / image.width, maxHeight / image.height),
    );
    final cx = (image.width * scale * 12700).round();
    final cy = (image.height * scale * 12700).round();
    body.write(
      '<w:p><w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" '
      'distR="0"><wp:extent cx="$cx" cy="$cy"/><wp:docPr id="$id" '
      'name="Picture $id"/><a:graphic><a:graphicData '
      'uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
      '<pic:pic><pic:nvPicPr><pic:cNvPr id="$id" name="Picture $id"/>'
      '<pic:cNvPicPr/></pic:nvPicPr><pic:blipFill>'
      '<a:blip r:embed="rIdImage$id"/><a:stretch><a:fillRect/></a:stretch>'
      '</pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/>'
      '<a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/>'
      '</a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic>'
      '</wp:inline></w:drawing></w:r></w:p>',
    );
  }

  for (final block in blocks) {
    switch (block) {
      case TextBlock(:final spans, :final heading, :final marker):
        final properties = StringBuffer();
        if (heading > 0) {
          properties.write('<w:pStyle w:val="Heading$heading"/>');
        }
        if (block.indent > 0) {
          final left = block.indent * 360;
          properties.write(
            '<w:ind w:left="$left"${marker != null ? ' w:hanging="360"' : ''}/>',
          );
        }
        body.write('<w:p><w:pPr>$properties</w:pPr>');
        if (marker != null) {
          body.write(
            '<w:r><w:t xml:space="preserve">${_escape(marker)}</w:t>'
            '<w:tab/></w:r>',
          );
        }
        for (final span in spans) {
          body.write(run(span.text, bold: span.bold, italic: span.italic));
        }
        body.write('</w:p>');
      case TableBlock(:final rows, :final name):
        if (name != null) {
          body.write(
            '<w:p><w:pPr><w:pStyle w:val="Heading2"/></w:pPr>${run(name)}</w:p>',
          );
        }
        final columns = block.columns;
        final width = 9360 ~/ math.max(columns, 1);
        body.write(
          '<w:tbl><w:tblPr><w:tblW w:w="5000" w:type="pct"/><w:tblBorders>'
          '${[
            for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) '<w:$side w:val="single" w:sz="4" w:space="0" w:color="BBBBBB"/>',
          ].join()}'
          '</w:tblBorders></w:tblPr><w:tblGrid>'
          '${'<w:gridCol w:w="$width"/>' * columns}</w:tblGrid>',
        );
        for (var r = 0; r < rows.length; r++) {
          body.write('<w:tr>');
          for (var c = 0; c < columns; c++) {
            final text = c < rows[r].length ? rows[r][c] : '';
            body.write(
              '<w:tc><w:tcPr><w:tcW w:w="$width" w:type="dxa"/></w:tcPr>'
              '<w:p>${run(text, bold: r == 0)}</w:p></w:tc>',
            );
          }
          body.write('</w:tr>');
        }
        body.write('</w:tbl><w:p/>');
      case ImageBlock():
        picture(block);
      case PageBreak():
        body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
      default:
        break;
    }
  }

  final styles = StringBuffer(
    '$_xmlHeader<w:styles xmlns:w="$wordMain"><w:docDefaults><w:rPrDefault>'
    '<w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri"/>'
    '<w:sz w:val="22"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr>'
    '<w:spacing w:after="140" w:line="264" w:lineRule="auto"/></w:pPr>'
    '</w:pPrDefault></w:docDefaults><w:style w:type="paragraph" '
    'w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>',
  );
  for (var level = 1; level <= 6; level++) {
    styles.write(
      '<w:style w:type="paragraph" w:styleId="Heading$level">'
      '<w:name w:val="heading $level"/><w:basedOn w:val="Normal"/>'
      '<w:pPr><w:keepNext/><w:spacing w:before="240" w:after="100"/>'
      '<w:outlineLvl w:val="${level - 1}"/></w:pPr><w:rPr><w:b/>'
      '<w:sz w:val="${(headingSize(level) * 2).round()}"/></w:rPr></w:style>',
    );
  }
  styles.write('</w:styles>');

  return _zip({
    '[Content_Types].xml': utf8.encode(
      '$_xmlHeader<Types xmlns="$_contentTypes">'
      '<Default Extension="rels" '
      'ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '${[
        for (final type in ['png', 'jpeg', 'gif', 'bmp', 'tiff']) '<Default Extension="$type" ContentType="image/$type"/>',
      ].join()}'
      '<Override PartName="/word/document.xml" ContentType="application/'
      'vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/'
      'vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '</Types>',
    ),
    '_rels/.rels': utf8.encode(_rootRelations('word/document.xml')),
    'word/document.xml': utf8.encode(
      '$_xmlHeader<w:document xmlns:w="$wordMain" '
      'xmlns:r="$_officeRelations" xmlns:wp="http://schemas.openxmlformats.org/'
      'drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
      '<w:body>$body<w:sectPr><w:pgSz w:w="12240" w:h="15840"/>'
      '<w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" '
      'w:header="720" w:footer="720" w:gutter="0"/></w:sectPr></w:body>'
      '</w:document>',
    ),
    'word/_rels/document.xml.rels': utf8.encode(
      '$_xmlHeader<Relationships xmlns="$_packageRelations">$relations'
      '</Relationships>',
    ),
    'word/styles.xml': utf8.encode(styles.toString()),
    ...media,
  });
}

String _columnName(int index) {
  var name = '';
  for (var n = index + 1; n > 0; n = (n - 1) ~/ 26) {
    name = String.fromCharCode(65 + (n - 1) % 26) + name;
  }
  return name;
}

final _plainNumber = RegExp(r'^-?(0|[1-9]\d{0,14})(\.\d{1,14})?$');

Uint8List writeXlsx(List<TableBlock> tables) {
  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const type = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final files = <String, List<int>>{};
  final sheets = StringBuffer();
  final relations = StringBuffer();
  final overrides = StringBuffer();
  final names = <String>{};

  for (var i = 0; i < tables.length; i++) {
    final id = i + 1;
    final base = (tables[i].name ?? 'Sheet$id').replaceAll(
      RegExp(r'[\\/*?:\[\]]'),
      ' ',
    );
    var name = base.length > 28 ? base.substring(0, 28) : base;
    if (name.trim().isEmpty || !names.add(name.toLowerCase())) {
      name = 'Sheet$id';
      names.add(name.toLowerCase());
    }
    final data = StringBuffer();
    for (var r = 0; r < tables[i].rows.length; r++) {
      data.write('<row r="${r + 1}">');
      final row = tables[i].rows[r];
      for (var c = 0; c < row.length; c++) {
        if (row[c].isEmpty) continue;
        final reference = '${_columnName(c)}${r + 1}';
        data.write(
          _plainNumber.hasMatch(row[c])
              ? '<c r="$reference"><v>${row[c]}</v></c>'
              : '<c r="$reference" t="inlineStr"><is>'
                    '<t xml:space="preserve">${_escape(row[c])}</t></is></c>',
        );
      }
      data.write('</row>');
    }
    files['xl/worksheets/sheet$id.xml'] = utf8.encode(
      '$_xmlHeader<worksheet xmlns="$main"><sheetData>$data</sheetData>'
      '</worksheet>',
    );
    sheets.write(
      '<sheet name="${_escape(name)}" sheetId="$id" r:id="rId$id"/>',
    );
    relations.write(
      '<Relationship Id="rId$id" Type="$_officeRelations/worksheet" '
      'Target="worksheets/sheet$id.xml"/>',
    );
    overrides.write(
      '<Override PartName="/xl/worksheets/sheet$id.xml" '
      'ContentType="$type.worksheet+xml"/>',
    );
  }

  return _zip({
    '[Content_Types].xml': utf8.encode(
      '$_xmlHeader<Types xmlns="$_contentTypes"><Default Extension="rels" '
      'ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" '
      'ContentType="$type.sheet.main+xml"/>$overrides</Types>',
    ),
    '_rels/.rels': utf8.encode(_rootRelations('xl/workbook.xml')),
    'xl/workbook.xml': utf8.encode(
      '$_xmlHeader<workbook xmlns="$main" xmlns:r="$_officeRelations">'
      '<sheets>$sheets</sheets></workbook>',
    ),
    'xl/_rels/workbook.xml.rels': utf8.encode(
      '$_xmlHeader<Relationships xmlns="$_packageRelations">$relations'
      '</Relationships>',
    ),
    ...files,
  });
}
