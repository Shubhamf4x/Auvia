import 'dart:io';

import 'package:pdfrx/pdfrx.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import 'ai/assistant.dart';
import 'ai/text_reader.dart';
import 'convert/converter.dart';

class ImportedDocument {
  final String? imagePath;
  final String? filePath;
  final ScanAnalysis analysis;
  final ItemType type;

  const ImportedDocument({
    this.imagePath,
    this.filePath,
    required this.analysis,
    required this.type,
  });
}

class DocumentImport {
  static const _maxPages = 100;
  static const _maxPhotographedPages = 20;
  static const _fewLetters = 40;
  static const _maxFileBytes = 100 * 1024 * 1024;

  final AppState state;
  final TextReader readText;

  const DocumentImport(this.state, {this.readText = readTextOnPhone});

  Future<ImportedDocument> images(
    List<String> pages, {
    String? pdf,
    ItemType type = ItemType.document,
  }) async {
    final cover = await state.persistFile(pages.first, 'jpg');
    final file = pdf == null || pages.length < 2
        ? null
        : await state.persistFile(pdf, 'pdf');
    final texts = [
      for (final page in pages) await readText(page, state.langCode),
    ];
    if (state.mediaFolder != null) {
      for (final copy in {...pages, ?pdf}) {
        await File(copy).delete();
      }
    }
    return _finish(texts, cover, file, type);
  }

  Future<ImportedDocument> pdf(String path) async {
    await pdfrxFlutterInitialize();
    final name = path.split(RegExp(r'[/\\]')).last;
    if (await File(path).length() > _maxFileBytes) {
      throw ConvertException(ConvertFailure.tooLarge, name);
    }
    final PdfDocument document;
    try {
      document = await PdfDocument.openFile(path);
    } on PdfPasswordException {
      throw ConvertException(ConvertFailure.locked, name);
    } on PdfException {
      throw ConvertException(ConvertFailure.unreadable, name);
    }
    final temporary = await Directory.systemTemp.createTemp('auvia_pdf');
    try {
      final texts = <String>[];
      var photographed = 0;
      File? cover;
      for (final page in document.pages.take(_maxPages)) {
        var text = (await page.loadText())?.fullText.trim() ?? '';
        final unreadable = text.length < _fewLetters;
        if (page.pageNumber == 1 ||
            (unreadable && photographed < _maxPhotographedPages)) {
          final picture = File('${temporary.path}/${page.pageNumber}.jpg');
          await picture.writeAsBytes(await Converter.pageImage(page));
          cover ??= picture;
          if (unreadable) {
            photographed++;
            final read = await readText(picture.path, state.langCode);
            if (read.length > text.length) text = read;
          }
        }
        texts.add(text);
      }
      return await _finish(
        texts,
        cover == null ? null : await state.persistFile(cover.path, 'jpg'),
        await state.persistFile(path, 'pdf'),
        ItemType.document,
      );
    } finally {
      await document.dispose();
      await temporary.delete(recursive: true);
    }
  }

  Future<ImportedDocument> _finish(
    List<String> texts,
    String? image,
    String? file,
    ItemType type,
  ) async {
    final all = texts.where((text) => text.isNotEmpty).join('\n\n');
    final text = all.length > AppState.maxTextLength
        ? all.substring(0, AppState.maxTextLength)
        : all;
    return ImportedDocument(
      imagePath: image,
      filePath: file,
      analysis: await Assistant(state).analyze(text),
      type: type,
    );
  }
}
