import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ai_life_utility/services/convert/converter.dart';
import 'package:ai_life_utility/services/convert/doc_model.dart';
import 'package:ai_life_utility/services/convert/readers.dart';
import 'package:ai_life_utility/services/convert/writers.dart';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;

  setUpAll(() async {
    root = Directory.systemTemp.createTempSync('auvia_convert');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => root.path,
    );
    final manrope = FontLoader('Manrope')
      ..addFont(rootBundle.load('assets/fonts/Manrope-Regular.ttf'));
    await manrope.load();
  });

  tearDownAll(() {
    try {
      root.deleteSync(recursive: true);
    } on FileSystemException {
      return;
    }
  });

  SourceFile source(String name, List<int> bytes) {
    final file = File('${root.path}/$name')..writeAsBytesSync(bytes);
    return SourceFile(file.path, name);
  }

  SourceFile picture(String name, int width, int height) {
    final image = img.Image(width: width, height: height, numChannels: 4);
    img.fill(image, color: img.ColorRgba8(200, 60, 160, 255));
    return source(name, img.encodePng(image));
  }

  Future<ConvertedItem> convert(List<SourceFile> files, ConvertTarget target) =>
      Converter(files: files, target: target).run();

  Future<List<String>> pageTexts(File file) async {
    final document = await PdfDocument.openData(
      file.readAsBytesSync(),
      sourceName: file.path,
    );
    final texts = [
      for (final page in document.pages) (await page.loadText())!.fullText,
    ];
    await document.dispose();
    return texts;
  }

  test('formats offered depend on the files picked', () {
    final photo = picture('a.png', 4, 4);
    final notes = source('n.txt', utf8.encode('x'));
    final other = source('m.xyz', [1]);
    expect(targetsFor([photo]).first, ConvertTarget.pdf);
    expect(targetsFor([photo, photo]).first, ConvertTarget.merge);
    expect(targetsFor([photo, notes]), [
      ConvertTarget.merge,
      ConvertTarget.pdf,
      ConvertTarget.docx,
      ConvertTarget.zip,
    ]);
    expect(targetsFor([photo, other]), [ConvertTarget.zip]);
    expect(targetsFor([source('a.csv', [])]), contains(ConvertTarget.xlsx));
  });

  test('photos become one PDF, with a page each', () async {
    final item = await convert([
      picture('wide.png', 300, 200),
      picture('tall.png', 200, 300),
    ], ConvertTarget.merge);
    final document = await PdfDocument.openData(
      item.files.single.readAsBytesSync(),
    );
    expect(document.pages, hasLength(2));
    final preview = await Converter.thumbnail(item.files.single);
    expect(img.decodeImage(preview!)!.width, greaterThan(500));
    expect(document.pages[0].width, greaterThan(document.pages[0].height));
    expect(document.pages[1].width, lessThan(document.pages[1].height));
    await document.dispose();
  });

  test('photos convert between image formats', () async {
    final photo = picture('photo.png', 120, 80);
    for (final (target, format) in [
      (ConvertTarget.jpg, img.ImageFormat.jpg),
      (ConvertTarget.png, img.ImageFormat.png),
      (ConvertTarget.webp, img.ImageFormat.webp),
    ]) {
      final item = await convert([photo], target);
      final bytes = item.files.single.readAsBytesSync();
      expect(img.findFormatForData(bytes), format);
      final pixel = img.decodeImage(bytes)!.getPixel(60, 40);
      expect(pixel.r, closeTo(200, 12));
      expect(pixel.g, closeTo(60, 12));
      expect(pixel.b, closeTo(160, 12));
    }
  });

  test('transparent areas turn white in JPG', () async {
    final clear = img.Image(width: 20, height: 20, numChannels: 4);
    final item = await convert([
      source('clear.png', img.encodePng(clear)),
    ], ConvertTarget.jpg);
    final pixel = img
        .decodeImage(item.files.single.readAsBytesSync())!
        .getPixel(10, 10);
    expect(pixel.r, greaterThan(250));
  });

  test('large photos shrink to the chosen quality', () async {
    final item = await Converter(
      files: [picture('large.png', 3000, 1500)],
      target: ConvertTarget.jpg,
      quality: ConvertQuality.small,
    ).run();
    final image = img.decodeImage(item.files.single.readAsBytesSync())!;
    expect((image.width, image.height), (1280, 640));
  });

  const markdown = '''
# Trip plan

Pack **light** clothes and *read* the guide.

- Tickets
- Passport
  - Visa copy

1. Book hotel
2. Rent car

| Item | Cost |
|------|------|
| Hotel | 1200 |
| Car | 300.5 |

यात्रा की योजना बनाएं 🎒

مرحبا بالعالم
''';

  test('Markdown becomes a PDF in any script', () async {
    final item = await convert([
      source('plan.md', utf8.encode(markdown)),
    ], ConvertTarget.pdf);
    final text = (await pageTexts(item.files.single)).join();
    expect(text, contains('Trip plan'));
    expect(text, contains('Passport'));
    expect(text, contains('1200'));
  });

  test('Word files keep headings, lists, tables and pictures', () async {
    final photo = img.encodePng(img.Image(width: 40, height: 20));
    final blocks = [
      ...readDocument('md', utf8.encode(markdown)),
      imageBlock(photo)!,
    ];
    final word = source('plan.docx', writeDocx(blocks));
    final restored = readDocument('docx', File(word.path).readAsBytesSync());
    final texts = restored.whereType<TextBlock>().toList();
    expect(texts.first.heading, 1);
    expect(texts.first.text, 'Trip plan');
    expect(
      texts.expand((t) => t.spans).firstWhere((s) => s.bold).text,
      'light',
    );
    expect(restored.whereType<TableBlock>().single.rows[1], ['Hotel', '1200']);
    expect(restored.whereType<ImageBlock>(), hasLength(1));

    final pdf = await convert([word], ConvertTarget.pdf);
    expect((await pageTexts(pdf.files.single)).join(), contains('Rent car'));
    final web = await convert([word], ConvertTarget.html);
    expect(web.files.single.readAsStringSync(), contains('<h1 dir="auto">'));
  });

  test('Word numbering, page breaks and hidden text are read', () {
    final archive = Archive();
    void add(String name, String text) {
      final bytes = utf8.encode(text);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    const w = 'xmlns:w="urn:w"';
    add(
      'word/numbering.xml',
      '<w:numbering $w><w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0">'
          '<w:numFmt w:val="decimal"/></w:lvl></w:abstractNum>'
          '<w:num w:numId="5"><w:abstractNumId w:val="0"/></w:num></w:numbering>',
    );
    const list =
        '<w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="5"/></w:numPr></w:pPr>';
    add(
      'word/document.xml',
      '<w:document $w><w:body>'
          '<w:p>$list<w:r><w:t>One</w:t></w:r></w:p>'
          '<w:p>$list<w:r><w:t>Two</w:t></w:r></w:p>'
          '<w:p><w:r><w:rPr><w:vanish/></w:rPr><w:t>secret</w:t></w:r>'
          '<w:r><w:br w:type="page"/><w:t>Next &amp; last</w:t></w:r></w:p>'
          '</w:body></w:document>',
    );
    final blocks = readDocument('docx', ZipEncoder().encodeBytes(archive));
    final texts = blocks.whereType<TextBlock>().toList();
    expect(texts.map((t) => t.marker), ['1.', '2.', null]);
    expect(texts.last.text, 'Next & last');
    expect(blocks[2], isA<PageBreak>());
  });

  test('lists defined by a Word style keep their bullets', () {
    final archive = Archive();
    void add(String name, String text) {
      final bytes = utf8.encode(text);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add(
      'word/styles.xml',
      '<w:styles xmlns:w="urn:w"><w:style w:styleId="Bul"><w:name w:val="List"/>'
          '<w:pPr><w:numPr><w:numId w:val="3"/></w:numPr></w:pPr></w:style>'
          '</w:styles>',
    );
    add(
      'word/document.xml',
      '<w:document xmlns:w="urn:w"><w:body><w:p><w:pPr><w:pStyle w:val="Bul"/>'
          '</w:pPr><w:r><w:t>North</w:t></w:r></w:p></w:body></w:document>',
    );
    final block =
        readDocument('docx', ZipEncoder().encodeBytes(archive)).single
            as TextBlock;
    expect((block.marker, block.text), ('•', 'North'));
  });

  test('CSV survives a round trip through Excel', () async {
    const csv =
        'Name,Amount,Code\r\n"Rao, Asha",12.5,007\r\n"He said ""hi""",3,x';
    final sheet = await convert([
      source('data.csv', utf8.encode(csv)),
    ], ConvertTarget.xlsx);
    final table =
        readDocument('xlsx', sheet.files.single.readAsBytesSync()).single
            as TableBlock;
    expect(table.rows, [
      ['Name', 'Amount', 'Code'],
      ['Rao, Asha', '12.5', '007'],
      ['He said "hi"', '3', 'x'],
    ]);
    final back = await convert([
      SourceFile(sheet.files.single.path, 'data.xlsx'),
    ], ConvertTarget.csv);
    expect(back.files.single.readAsStringSync(), contains('"Rao, Asha",12.5'));
  });

  test('delimiters and old text encodings are detected', () {
    expect(parseCsv('a;b\n1,5;2'), [
      ['a', 'b'],
      ['1,5', '2'],
    ]);
    expect(decodeText(Uint8List.fromList([0x63, 0xE9])), 'cé');
    expect(decodeText(Uint8List.fromList([0xFF, 0xFE, 0x41, 0])), 'A');
  });

  test('long and wide sheets fit on PDF pages', () async {
    final rows = [
      for (var r = 0; r < 600; r++)
        [for (var c = 0; c < 15; c++) 'R$r C$c'].join(','),
    ];
    final item = await convert([
      source('big.csv', utf8.encode(rows.join('\n'))),
    ], ConvertTarget.pdf);
    final text = (await pageTexts(item.files.single)).join();
    expect(text, contains('R599 C0'));
    expect(text, contains('R599 C14'));
  });

  test('PDFs split, merge and turn into images, text and Word', () async {
    final pages = [
      for (var i = 1; i <= 3; i++) ...[
        if (i > 1) const PageBreak(),
        TextBlock([Span('Chapter $i')], heading: 1),
        TextBlock([Span('This is the body of page $i. ' * 12)]),
      ],
    ];
    final made = await convert([
      source('book.docx', writeDocx(pages)),
    ], ConvertTarget.pdf);
    final book = SourceFile(made.files.single.path, 'book.pdf');
    expect(await pageTexts(made.files.single), hasLength(3));

    final split = await convert([book], ConvertTarget.split);
    expect(split.files, hasLength(3));
    expect(split.isGroup, isTrue);
    expect((await pageTexts(split.files[1])).single, contains('Chapter 2'));

    final merged = await convert([
      book,
      picture('cover.png', 50, 50),
      source('end.txt', utf8.encode('The end')),
    ], ConvertTarget.merge);
    expect(await pageTexts(merged.files.single), hasLength(5));

    final images = await convert([book], ConvertTarget.jpg);
    expect(images.files, hasLength(3));
    final first = img.decodeImage(images.files.first.readAsBytesSync())!;
    expect(first.height, greaterThan(2000));

    final text = await convert([book], ConvertTarget.txt);
    expect(text.files.single.readAsStringSync(), contains('Chapter 3'));

    final word = await convert([book], ConvertTarget.docx);
    final blocks = readDocument('docx', word.files.single.readAsBytesSync());
    final headings = blocks.whereType<TextBlock>().where((b) => b.heading > 0);
    expect(headings.map((h) => h.text), [
      'Chapter 1',
      'Chapter 2',
      'Chapter 3',
    ]);
    expect(blocks.whereType<TextBlock>(), hasLength(6));
  });

  test('scanned PDFs say there is no text but still convert to Word', () async {
    final scan = await convert([
      picture('scan.png', 60, 80),
    ], ConvertTarget.pdf);
    final file = SourceFile(scan.files.single.path, 'scan.pdf');
    await expectLater(
      convert([file], ConvertTarget.txt),
      throwsA(
        isA<ConvertException>().having(
          (e) => e.reason,
          'reason',
          ConvertFailure.noText,
        ),
      ),
    );
    final word = await convert([file], ConvertTarget.docx);
    final blocks = readDocument('docx', word.files.single.readAsBytesSync());
    expect(blocks.single, isA<ImageBlock>());
  });

  test('damaged files fail by name and leave nothing behind', () async {
    final before = (await Converter.history()).length;
    for (final (name, target) in [
      ('bad.pdf', ConvertTarget.jpg),
      ('bad.docx', ConvertTarget.pdf),
      ('bad.png', ConvertTarget.jpg),
    ]) {
      await expectLater(
        convert([source(name, utf8.encode('not really'))], target),
        throwsA(
          isA<ConvertException>()
              .having((e) => e.fileName, 'fileName', name)
              .having((e) => e.reason, 'reason', ConvertFailure.unreadable),
        ),
      );
    }
    expect(await Converter.history(), hasLength(before));
  });

  test('any files can be zipped, and results can be deleted', () async {
    final item = await convert([
      source('one.xyz', [1, 2, 3]),
      source('two.txt', utf8.encode('two')),
    ], ConvertTarget.zip);
    final archive = ZipDecoder().decodeBytes(
      item.files.single.readAsBytesSync(),
    );
    expect(archive.files.map((f) => f.name), ['one.xyz', 'two.txt']);
    await Converter.delete(item);
    expect(item.files.single.existsSync(), isFalse);
  });

  test('a cancelled conversion saves nothing', () async {
    final before = (await Converter.history()).length;
    late Converter converter;
    converter = Converter(
      files: [picture('c1.png', 40, 40), picture('c2.png', 40, 40)],
      target: ConvertTarget.jpg,
      onProgress: (_) => converter.cancel(),
    );
    await expectLater(converter.run(), throwsA(isA<ConvertCancelled>()));
    expect(await Converter.history(), hasLength(before));
  });

  test('a table file cannot run formulas in a spreadsheet app', () {
    expect(
      writeCsv(
        TableBlock([
          [
            '=HYPERLINK("x")',
            '@SUM(A1)',
            '-cmd',
            '+91 98765 43210',
            '-4.5',
            'a',
          ],
        ]),
      ),
      '"\'=HYPERLINK(""x"")",\'@SUM(A1),\'-cmd,+91 98765 43210,-4.5,a',
    );
  });

  test('a picture with an enormous size is skipped', () {
    final header = ByteData(26)
      ..setUint16(0, 0x424D)
      ..setUint32(10, 54, Endian.little)
      ..setUint32(14, 40, Endian.little)
      ..setInt32(18, 60000, Endian.little)
      ..setInt32(22, 60000, Endian.little);
    final bytes = Uint8List(200)..setAll(0, header.buffer.asUint8List());
    bytes[26] = 1;
    bytes[28] = 24;
    expect(img.findDecoderForData(bytes)?.startDecode(bytes)?.width, 60000);
    expect(imageBlock(bytes), isNull);
  });
}
