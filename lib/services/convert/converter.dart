import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:archive/archive_io.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' show TtfParser;
import 'package:pdfrx/pdfrx.dart';

import 'doc_model.dart';
import 'readers.dart';
import 'writers.dart';

enum FileKind { image, pdf, word, sheet, slides, text, other }

enum ConvertTarget {
  merge('pdf'),
  pdf('pdf'),
  jpg('jpg'),
  png('png'),
  webp('webp'),
  docx('docx'),
  xlsx('xlsx'),
  csv('csv'),
  txt('txt'),
  html('html'),
  split('pdf'),
  zip('zip');

  final String extension;
  const ConvertTarget(this.extension);
}

enum ConvertQuality {
  high(3600, 92, 300),
  balanced(2200, 82, 200),
  small(1280, 65, 120);

  final int maxSide;
  final int jpeg;
  final int dpi;
  const ConvertQuality(this.maxSide, this.jpeg, this.dpi);
}

enum ConvertFailure { unreadable, locked, noText, tooLarge }

class ConvertException implements Exception {
  final ConvertFailure reason;
  final String fileName;
  const ConvertException(this.reason, this.fileName);
}

class ConvertCancelled implements Exception {
  const ConvertCancelled();
}

class SourceFile {
  final String path;
  final String name;
  final int size;
  SourceFile(this.path, this.name) : size = File(path).lengthSync();

  String get extension => fileExtension(name);
  FileKind get kind => kindOf(name);
  String get baseName => fileBaseName(name);
}

class ConvertedItem {
  final String path;
  final String name;
  final DateTime modified;
  final List<File> files;
  final int size;

  ConvertedItem._(this.path, this.name, this.modified, this.files)
    : size = files.fold(0, (sum, f) => sum + f.lengthSync());

  factory ConvertedItem.at(FileSystemEntity entity) {
    final files = entity is Directory
        ? (entity.listSync().whereType<File>().toList()
            ..sort((a, b) => a.path.compareTo(b.path)))
        : [File(entity.path)];
    return ConvertedItem._(
      entity.path,
      entity.path.split(RegExp(r'[\\/]')).last,
      entity.statSync().modified,
      files,
    );
  }

  bool get isGroup => files.length != 1 || files.first.path != path;
}

String fileExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
}

String fileBaseName(String name) {
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? name : name.substring(0, dot);
}

FileKind kindOf(String name) => switch (fileExtension(name)) {
  'jpg' ||
  'jpeg' ||
  'png' ||
  'webp' ||
  'gif' ||
  'bmp' ||
  'heic' ||
  'heif' ||
  'avif' ||
  'tif' ||
  'tiff' ||
  'ico' ||
  'tga' ||
  'psd' => FileKind.image,
  'pdf' => FileKind.pdf,
  'docx' || 'docm' => FileKind.word,
  'xlsx' || 'xlsm' || 'csv' || 'tsv' => FileKind.sheet,
  'pptx' || 'pptm' => FileKind.slides,
  'txt' || 'log' || 'md' || 'markdown' || 'html' || 'htm' => FileKind.text,
  _ => FileKind.other,
};

List<ConvertTarget> _targetsForFile(SourceFile file) {
  final extension = file.extension;
  final delimited = extension == 'csv' || extension == 'tsv';
  final web = extension == 'html' || extension == 'htm';
  final plain = extension == 'txt' || extension == 'log';
  return switch (file.kind) {
    FileKind.image => const [
      ConvertTarget.pdf,
      ConvertTarget.jpg,
      ConvertTarget.png,
      ConvertTarget.webp,
      ConvertTarget.docx,
    ],
    FileKind.pdf => const [
      ConvertTarget.docx,
      ConvertTarget.jpg,
      ConvertTarget.png,
      ConvertTarget.txt,
      ConvertTarget.split,
    ],
    FileKind.word => const [
      ConvertTarget.pdf,
      ConvertTarget.txt,
      ConvertTarget.html,
    ],
    FileKind.sheet => [
      ConvertTarget.pdf,
      delimited ? ConvertTarget.xlsx : ConvertTarget.csv,
      ConvertTarget.html,
    ],
    FileKind.slides => const [
      ConvertTarget.pdf,
      ConvertTarget.docx,
      ConvertTarget.txt,
    ],
    FileKind.text => [
      ConvertTarget.pdf,
      ConvertTarget.docx,
      if (!web) ConvertTarget.html,
      if (!plain) ConvertTarget.txt,
    ],
    FileKind.other => const [],
  };
}

List<ConvertTarget> targetsFor(List<SourceFile> files) {
  if (files.isEmpty) return const [];
  final shared = files
      .map((f) => _targetsForFile(f).toSet())
      .reduce((a, b) => a.intersection(b));
  return [
    if (files.length > 1 && files.every((f) => f.kind != FileKind.other))
      ConvertTarget.merge,
    ...shared,
    ConvertTarget.zip,
  ];
}

bool usesQuality(List<SourceFile> files, ConvertTarget target) {
  const pictures = {ConvertTarget.jpg, ConvertTarget.png, ConvertTarget.webp};
  if (pictures.contains(target)) return true;
  const documents = {
    ConvertTarget.merge,
    ConvertTarget.pdf,
    ConvertTarget.docx,
  };
  return documents.contains(target) &&
      files.any((f) => f.kind == FileKind.image);
}

bool simplifiesLayout(List<SourceFile> files, ConvertTarget target) {
  const documents = {FileKind.word, FileKind.slides, FileKind.text};
  if (target == ConvertTarget.docx) {
    return files.any((f) => f.kind != FileKind.image);
  }
  return (target == ConvertTarget.pdf || target == ConvertTarget.merge) &&
      files.any((f) => documents.contains(f.kind));
}

class Converter {
  static const _maxFileBytes = 100 * 1024 * 1024;
  static const _maxTotalBytes = 250 * 1024 * 1024;
  static const _rasterScale = 3.0;

  static Set<int>? _glyphs;
  static PdfFonts? _fonts;

  final List<SourceFile> files;
  final ConvertTarget target;
  final ConvertQuality quality;
  final void Function(double progress)? onProgress;

  bool _cancelled = false;
  final _outputs = <(String, Uint8List)>[];
  final _names = <String>{};

  Converter({
    required this.files,
    required this.target,
    this.quality = ConvertQuality.balanced,
    this.onProgress,
  });

  void cancel() => _cancelled = true;

  static Future<Directory> outputDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    return Directory('${documents.path}/converted').create(recursive: true);
  }

  static Future<List<ConvertedItem>> history() async {
    final directory = await outputDirectory();
    final items = directory.listSync().map(ConvertedItem.at).toList();
    items.removeWhere((item) => item.files.isEmpty);
    return items..sort((a, b) => b.modified.compareTo(a.modified));
  }

  static Future<void> delete(ConvertedItem item) async {
    final directory = await outputDirectory();
    if (!item.path.startsWith(directory.path)) return;
    await (item.isGroup ? Directory(item.path) : File(item.path)).delete(
      recursive: item.isGroup,
    );
  }

  static Future<Uint8List> archiveOf(List<File> files) {
    final paths = [for (final file in files) file.path];
    return Isolate.run(
      () => _zipFiles([
        for (final path in paths) (path, path.split(RegExp(r'[\\/]')).last),
      ]),
    );
  }

  static Uint8List _zipFiles(List<(String, String)> entries) {
    final archive = Archive();
    for (final (path, name) in entries) {
      archive.addFile(ArchiveFile.bytes(name, File(path).readAsBytesSync()));
    }
    return ZipEncoder().encodeBytes(archive);
  }

  Future<ConvertedItem> run() async {
    var total = 0;
    for (final file in files) {
      total += file.size;
      if (file.size > _maxFileBytes || total > _maxTotalBytes) {
        throw ConvertException(ConvertFailure.tooLarge, file.name);
      }
    }
    await pdfrxFlutterInitialize();
    switch (target) {
      case ConvertTarget.merge:
        await _merge();
      case ConvertTarget.zip:
        await _zip();
      default:
        for (var i = 0; i < files.length; i++) {
          _step(i / files.length);
          await _guard(files[i], () => _convert(files[i], i));
        }
    }
    _step(1);
    return _store();
  }

  void _step(double progress) {
    if (_cancelled) throw const ConvertCancelled();
    onProgress?.call(progress);
  }

  void _pageStep(int fileIndex, int page, int pages) =>
      _step((fileIndex + page / pages) / files.length);

  Future<T> _guard<T>(SourceFile file, Future<T> Function() action) async {
    try {
      return await action();
    } on ConvertCancelled {
      rethrow;
    } on ConvertException {
      rethrow;
    } on PdfPasswordException {
      throw ConvertException(ConvertFailure.locked, file.name);
    } catch (_) {
      throw ConvertException(ConvertFailure.unreadable, file.name);
    }
  }

  void _add(String baseName, Uint8List bytes, [String? extension]) {
    final suffix = extension ?? target.extension;
    var name = '$baseName.$suffix';
    for (var i = 2; !_names.add(name.toLowerCase()); i++) {
      name = '$baseName ($i).$suffix';
    }
    _outputs.add((name, bytes));
  }

  Future<ConvertedItem> _store() async {
    final directory = await outputDirectory();
    if (_outputs.length == 1) {
      final (name, bytes) = _outputs.single;
      final file = File(
        _freePath(directory, fileBaseName(name), '.${fileExtension(name)}'),
      );
      await file.writeAsBytes(bytes, flush: true);
      return ConvertedItem.at(file);
    }
    final label = target == ConvertTarget.split
        ? 'pages'
        : target.extension.toUpperCase();
    final folder = Directory(
      _freePath(directory, '${_safeName(files.first.baseName)} - $label', ''),
    );
    await folder.create();
    try {
      for (final (name, bytes) in _outputs) {
        await File('${folder.path}/$name').writeAsBytes(bytes, flush: true);
      }
    } catch (_) {
      await folder.delete(recursive: true);
      rethrow;
    }
    return ConvertedItem.at(folder);
  }

  static String _safeName(String name) {
    final clean = name
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
    if (clean.isEmpty) return 'file';
    return String.fromCharCodes(clean.runes.take(60));
  }

  static String _freePath(Directory directory, String base, String suffix) {
    var path = '${directory.path}/$base$suffix';
    for (
      var i = 2;
      FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;
      i++
    ) {
      path = '${directory.path}/$base ($i)$suffix';
    }
    return path;
  }

  Future<void> _zip() async {
    final used = <String>{};
    final entries = <(String, String)>[];
    for (final file in files) {
      final suffix = file.extension.isEmpty ? '' : '.${file.extension}';
      var name = '${_safeName(file.baseName)}$suffix';
      for (var i = 2; !used.add(name.toLowerCase()); i++) {
        name = '${_safeName(file.baseName)} ($i)$suffix';
      }
      entries.add((file.path, name));
    }
    final bytes = await _guard(
      files.first,
      () => Isolate.run(() => _zipFiles(entries)),
    );
    _add(_safeName(files.first.baseName), bytes);
  }

  Future<void> _merge() async {
    final base = _safeName(files.first.baseName);
    if (files.every((f) => f.kind == FileKind.image)) {
      final images = <ImageBlock>[];
      for (var i = 0; i < files.length; i++) {
        _step(i / files.length * 0.9);
        images.add(await _guard(files[i], () => _pictureOf(files[i])));
      }
      _add(base, await Isolate.run(() => writeImagesPdf(images)));
      return;
    }
    final sources = <PdfDocument>[];
    PdfDocument? merged;
    try {
      for (var i = 0; i < files.length; i++) {
        _step(i / files.length * 0.9);
        await _guard(files[i], () async {
          final bytes = files[i].kind == FileKind.pdf
              ? await File(files[i].path).readAsBytes()
              : await _pdfOf(files[i]);
          sources.add(await _openPdf(bytes, 'merge-$i'));
        });
      }
      await _guard(files.first, () async {
        merged = await PdfDocument.createNew(sourceName: 'merged');
        merged!.pages = [for (final source in sources) ...source.pages];
        _add(base, await merged!.encodePdf());
      });
    } finally {
      await merged?.dispose();
      for (final source in sources) {
        await source.dispose();
      }
    }
  }

  static Future<PdfDocument> _openPdf(Uint8List bytes, String name) =>
      PdfDocument.openData(
        bytes,
        sourceName: '$name-${DateTime.now().microsecondsSinceEpoch}',
      );

  Future<void> _convert(SourceFile file, int index) async {
    final base = _safeName(file.baseName);
    switch (file.kind) {
      case FileKind.image:
        await _convertImage(file, base);
      case FileKind.pdf:
        await _convertPdf(file, base, index);
      default:
        if (target == ConvertTarget.pdf) {
          _add(base, await _pdfOf(file));
        } else {
          await _writeBlocks(await _blocksOf(file), base);
        }
    }
  }

  static Future<List<Block>> _blocksOf(SourceFile file) {
    final path = file.path;
    final extension = file.extension;
    return Isolate.run(
      () => readDocument(extension, File(path).readAsBytesSync()),
    );
  }

  Future<void> _writeBlocks(List<Block> blocks, String base) async {
    switch (target) {
      case ConvertTarget.docx:
        _add(base, await Isolate.run(() => writeDocx(blocks)));
      case ConvertTarget.txt:
        _add(base, utf8.encode(writeText(blocks)));
      case ConvertTarget.html:
        _add(base, utf8.encode(writeHtml(base, blocks)));
      case ConvertTarget.xlsx:
        final tables = blocks.whereType<TableBlock>().toList();
        _add(base, await Isolate.run(() => writeXlsx(tables)));
      case ConvertTarget.csv:
        final tables = blocks.whereType<TableBlock>().toList();
        if (tables.isEmpty) throw const FormatException('Empty workbook');
        for (final table in tables) {
          final name = tables.length == 1 || table.name == null
              ? base
              : '$base - ${_safeName(table.name!)}';
          _add(name, utf8.encode('\uFEFF${writeCsv(table)}'));
        }
      default:
        throw UnsupportedError(target.name);
    }
  }

  Future<void> _convertImage(SourceFile file, String base) async {
    switch (target) {
      case ConvertTarget.pdf:
        _add(base, await _pdfOf(file));
      case ConvertTarget.docx:
        final image = await _pictureOf(file);
        _add(base, await Isolate.run(() => writeDocx([image])));
      default:
        final pixels = await _Pixels.decode(
          file.path,
          quality.maxSide,
          opaque: target == ConvertTarget.jpg,
        );
        _add(base, await pixels.encode(target, quality.jpeg));
    }
  }

  Future<ImageBlock> _pictureOf(SourceFile file) async {
    final pixels = await _Pixels.decode(
      file.path,
      quality.maxSide,
      opaque: true,
    );
    return ImageBlock(
      await pixels.encode(ConvertTarget.jpg, quality.jpeg),
      pixels.width.toDouble(),
      pixels.height.toDouble(),
    );
  }

  Future<Uint8List> _pdfOf(SourceFile file) async {
    if (file.kind == FileKind.image) {
      final image = await _pictureOf(file);
      return Isolate.run(() => writeImagesPdf([image]));
    }
    final source = await _blocksOf(file);
    final wide = isWideDocument(source);
    final fonts = await _loadFonts();
    final blocks = await _rasterise(splitTables(source), wide: wide);
    return Isolate.run(() => writePdf(blocks, fonts, wide: wide));
  }

  static Future<PdfFonts> _loadFonts() async {
    final cached = _fonts;
    if (cached != null) return cached;
    final fonts = PdfFonts(
      await rootBundle.load('assets/fonts/Manrope-Regular.ttf'),
      await rootBundle.load('assets/fonts/Manrope-Bold.ttf'),
    );
    _glyphs = TtfParser(fonts.regular).charToGlyphIndexMap.keys.toSet();
    return _fonts = fonts;
  }

  static bool _covered(String text) => text.runes.every(
    (rune) => rune < 0x20 || rune == 0xA0 || _glyphs!.contains(rune),
  );

  Future<List<Block>> _rasterise(
    List<Block> blocks, {
    required bool wide,
  }) async {
    final width = pdfContentWidth(wide: wide);
    final result = <Block>[];
    for (final block in blocks) {
      if (_cancelled) throw const ConvertCancelled();
      if (block is TextBlock &&
          !_covered('${block.marker ?? ''}${block.text}')) {
        final indent = block.indent * 14.0;
        final size = headingSize(block.heading);
        result.add(
          RasterText(
            await _drawText(
              [
                if (block.marker != null) Span('${block.marker}  '),
                for (final span in block.spans)
                  Span(
                    span.text,
                    bold: span.bold || block.heading > 0,
                    italic: span.italic,
                  ),
              ],
              size,
              width - indent,
            ),
            indent: indent,
          ),
        );
      } else if (block is TableBlock) {
        final widths = tableColumnWidths(block, width);
        final cells = <(int, int), ImageBlock>{};
        for (var r = 0; r < block.rows.length; r++) {
          for (var c = 0; c < block.rows[r].length; c++) {
            final text = block.rows[r][c];
            if (_covered(text)) continue;
            final lines = await _drawText(
              [Span(text, bold: r == 0)],
              tableFontSize(block.columns),
              widths[c] - tableCellPadding * 2,
              whole: true,
            );
            cells[(r, c)] = lines.single;
          }
        }
        result.add(cells.isEmpty ? block : RasterTable(block, cells));
      } else {
        result.add(block);
      }
    }
    return result;
  }

  static Future<List<ImageBlock>> _drawText(
    List<Span> spans,
    double size,
    double width, {
    bool whole = false,
  }) async {
    final text = spans.map((s) => s.text).join();
    final rtl = RegExp(
      r'^[^\p{L}]*[\u0590-\u08FF\uFB1D-\uFEFC]',
      unicode: true,
    ).hasMatch(text);
    final painter = TextPainter(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      text: TextSpan(
        style: TextStyle(
          fontFamily: 'Manrope',
          fontSize: size,
          height: 1.45,
          color: const Color(0xFF000000),
        ),
        children: [
          for (final span in spans)
            TextSpan(
              text: span.text,
              style: TextStyle(
                fontWeight: span.bold ? FontWeight.w700 : FontWeight.w400,
                fontStyle: span.italic ? FontStyle.italic : FontStyle.normal,
              ),
            ),
        ],
      ),
    )..layout(minWidth: width, maxWidth: width);

    final slices = <(double, double)>[];
    if (whole) {
      slices.add((0, painter.height));
    } else {
      var top = 0.0;
      for (final line in painter.computeLineMetrics()) {
        slices.add((top, line.height));
        top += line.height;
      }
    }
    final images = <ImageBlock>[];
    for (final (top, height) in slices) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(_rasterScale);
      canvas.translate(0, -top);
      painter.paint(canvas, Offset.zero);
      final picture = recorder.endRecording();
      final image = await picture.toImage(
        math.max(1, (width * _rasterScale).ceil()),
        math.max(1, (height * _rasterScale).ceil()),
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      image.dispose();
      images.add(ImageBlock(data!.buffer.asUint8List(), width, height));
    }
    painter.dispose();
    return images;
  }

  Future<void> _convertPdf(SourceFile file, String base, int index) async {
    final document = await _openPdf(
      await File(file.path).readAsBytes(),
      'source-$index',
    );
    try {
      final pages = document.pages;
      switch (target) {
        case ConvertTarget.split:
          for (final page in pages) {
            _pageStep(index, page.pageNumber, pages.length + 1);
            final single = await PdfDocument.createNew(
              sourceName: 'page-$index-${page.pageNumber}',
            );
            try {
              single.pages = [page];
              _add(
                _pageName(base, page, pages.length),
                await single.encodePdf(),
              );
            } finally {
              await single.dispose();
            }
          }
        case ConvertTarget.jpg || ConvertTarget.png:
          for (final page in pages) {
            _pageStep(index, page.pageNumber, pages.length + 1);
            final pixels = await _renderPage(page, quality);
            _add(
              _pageName(base, page, pages.length),
              await pixels.encode(target, quality.jpeg),
            );
          }
        default:
          final blocks = await _pdfBlocks(pages, index);
          if (target == ConvertTarget.txt &&
              blocks.whereType<TextBlock>().isEmpty) {
            throw ConvertException(ConvertFailure.noText, file.name);
          }
          await _writeBlocks(blocks, base);
      }
    } finally {
      await document.dispose();
    }
  }

  static String _pageName(String base, PdfPage page, int count) {
    if (count == 1) return base;
    final number = '${page.pageNumber}'.padLeft('$count'.length, '0');
    return '$base - $number';
  }

  static Future<_Pixels> _renderPage(
    PdfPage page,
    ConvertQuality quality,
  ) async {
    final longest = math.max(page.width, page.height);
    final scale = math.min(quality.dpi / 72, quality.maxSide / longest);
    final image = await page.render(
      fullWidth: page.width * scale,
      fullHeight: page.height * scale,
    );
    if (image == null) throw const FormatException('Page not rendered');
    final pixels = _Pixels(
      image.width,
      image.height,
      Uint8List.fromList(image.pixels),
      img.ChannelOrder.bgra,
    );
    image.dispose();
    return pixels;
  }

  Future<List<Block>> _pdfBlocks(List<PdfPage> pages, int index) async {
    final lines = <List<(String, double)>>[];
    final heights = <double>[];
    for (final page in pages) {
      _pageStep(index, page.pageNumber, pages.length + 1);
      final text = await page.loadText();
      final pageLines = <(String, double)>[];
      if (text != null) {
        var start = 0;
        for (final line in text.fullText.split('\n')) {
          final end = math.min(start + line.length, text.charRects.length);
          var height = 0.0;
          for (var i = start; i < end; i++) {
            height = math.max(height, text.charRects[i].height);
          }
          start += line.length + 1;
          final clean = line.replaceAll('\r', '').trim();
          if (clean.isEmpty) continue;
          pageLines.add((clean, height));
          heights.add(height);
        }
      }
      lines.add(pageLines);
    }
    heights.sort();
    final body = heights.isEmpty ? 0.0 : heights[heights.length ~/ 2];

    final blocks = <Block>[];
    for (var i = 0; i < pages.length; i++) {
      if (i > 0) blocks.add(const PageBreak());
      if (lines[i].isEmpty) {
        if (target == ConvertTarget.txt) continue;
        final pixels = await _renderPage(pages[i], ConvertQuality.balanced);
        blocks.add(
          ImageBlock(
            await pixels.encode(ConvertTarget.jpg, 82),
            pages[i].width,
            pages[i].height,
          ),
        );
      } else {
        blocks.addAll(joinPdfLines(lines[i], body));
      }
    }
    return blocks;
  }

  static Future<Uint8List> pageImage(
    PdfPage page, [
    ConvertQuality quality = ConvertQuality.balanced,
  ]) async =>
      (await _renderPage(page, quality)).encode(ConvertTarget.jpg, 80);

  static Future<Uint8List?> thumbnail(File file) async {
    await pdfrxFlutterInitialize();
    PdfDocument? document;
    try {
      document = await PdfDocument.openFile(file.path);
      return await pageImage(document.pages.first, ConvertQuality.small);
    } catch (_) {
      return null;
    } finally {
      await document?.dispose();
    }
  }
}

List<Block> joinPdfLines(List<(String, double)> lines, double bodyHeight) {
  final sentenceEnd = RegExp(r'[.!?:;।。！？؟]["”’)]?$');
  final listItem = RegExp(r'^([•●▪◦\-–]|\d{1,3}[.)])\s');
  final longest = lines.fold(0, (n, l) => math.max(n, l.$1.length));
  final blocks = <Block>[];
  final pending = StringBuffer();
  void flush() {
    if (pending.isEmpty) return;
    blocks.add(TextBlock([Span(pending.toString())]));
    pending.clear();
  }

  for (final (text, height) in lines) {
    if (bodyHeight > 0 && height > bodyHeight * 1.35 && text.length < 120) {
      flush();
      blocks.add(
        TextBlock([Span(text)], heading: height > bodyHeight * 1.7 ? 1 : 2),
      );
      continue;
    }
    if (listItem.hasMatch(text)) flush();
    if (pending.isNotEmpty) {
      final joined = pending.toString();
      if (joined.endsWith('-') &&
          RegExp(r'^\p{Ll}', unicode: true).hasMatch(text)) {
        pending
          ..clear()
          ..write(joined.substring(0, joined.length - 1));
      } else {
        pending.write(' ');
      }
    }
    pending.write(text);
    final short = text.length < longest * 0.7;
    if (short || (sentenceEnd.hasMatch(text) && text.length < longest * 0.9)) {
      flush();
    }
  }
  flush();
  return blocks;
}

class _Pixels {
  final int width;
  final int height;
  final Uint8List bytes;
  final img.ChannelOrder order;
  const _Pixels(this.width, this.height, this.bytes, this.order);

  static Future<_Pixels> decode(
    String path,
    int maxSide, {
    required bool opaque,
  }) async {
    final data = await File(path).readAsBytes();
    ui.Image image;
    try {
      image = await _decodeNative(data, maxSide);
    } catch (_) {
      final png = await Isolate.run(() {
        final decoded = img.decodeImage(data);
        return decoded == null
            ? null
            : img.encodePng(img.bakeOrientation(decoded), level: 1);
      });
      if (png == null) rethrow;
      image = await _decodeNative(png, maxSide);
    }
    if (opaque) {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
        ..drawColor(const Color(0xFFFFFFFF), BlendMode.src)
        ..drawImage(image, Offset.zero, Paint());
      final picture = recorder.endRecording();
      final flat = await picture.toImage(image.width, image.height);
      picture.dispose();
      image.dispose();
      image = flat;
    }
    try {
      final pixels = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      return _Pixels(
        image.width,
        image.height,
        pixels!.buffer.asUint8List(),
        img.ChannelOrder.rgba,
      );
    } finally {
      image.dispose();
    }
  }

  static Future<ui.Image> _decodeNative(Uint8List data, int maxSide) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(data);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final scale = maxSide / math.max(width, height);
        return scale >= 1
            ? ui.TargetImageSize(width: width, height: height)
            : ui.TargetImageSize(
                width: math.max(1, (width * scale).round()),
                height: math.max(1, (height * scale).round()),
              );
      },
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<Uint8List> encode(ConvertTarget target, int quality) {
    final (w, h, data, channels) = (width, height, bytes, order);
    return Isolate.run(() {
      final image = img.Image.fromBytes(
        width: w,
        height: h,
        bytes: data.buffer,
        bytesOffset: data.offsetInBytes,
        numChannels: 4,
        order: channels,
      );
      return switch (target) {
        ConvertTarget.png => img.encodePng(image),
        ConvertTarget.webp => img.encodeWebP(
          image,
          lossless: false,
          quality: quality,
          method: 2,
        ),
        _ => img.encodeJpg(
          image,
          quality: quality,
          chroma: img.JpegChroma.yuv420,
        ),
      };
    });
  }
}
