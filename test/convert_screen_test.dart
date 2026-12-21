import 'dart:io';

import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/scope.dart';
import 'package:ai_life_utility/features/convert/convert.dart';
import 'package:ai_life_utility/services/convert/converter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePicker extends FilePicker {
  final List<String> paths;
  String? savedName;
  _FakePicker(this.paths);

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => FilePickerResult([
    for (final path in paths)
      PlatformFile(name: path.split('/').last, path: path, size: 1),
  ]);

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async => savedName = fileName;
}

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('auvia_convert_ui');
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => root.path,
        );
  });

  tearDown(() => root.deleteSync(recursive: true));

  Future<void> settle(WidgetTester tester, Finder target) async {
    for (var i = 0; i < 100 && target.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(target, findsWidgets);
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
  }

  Future<_FakePicker> open(
    WidgetTester tester,
    Map<String, String> files,
  ) async {
    final paths = <String>[];
    files.forEach((name, text) {
      final path = '${root.path.replaceAll(r'\', '/')}/$name';
      File(path).writeAsStringSync(text);
      paths.add(path);
    });
    final picker = _FakePicker(paths);
    FilePicker.platform = picker;
    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: const MaterialApp(home: ConvertScreen()),
      ),
    );
    await tap(tester, find.text('Files'));
    await settle(tester, find.text('Convert to'));
    return picker;
  }

  testWidgets('a picked file is converted, saved and listed', (tester) async {
    final picker = await open(tester, {'costs.csv': 'Item,Cost\nPen,2'});
    await tap(tester, find.text('Excel'));
    await tester.pump();
    await tap(tester, find.text('Convert'));
    await settle(tester, find.text('Save to phone'));

    await tap(tester, find.text('Save to phone'));
    await settle(tester, find.text('Saved'));
    expect(picker.savedName, 'costs.xlsx');
    final items = await tester.runAsync(Converter.history);
    expect(items!.single.name, 'costs.xlsx');
  });

  testWidgets('a damaged file is named and stays selected', (tester) async {
    await open(tester, {'broken.docx': 'nope'});
    await tap(tester, find.text('Convert'));
    await settle(tester, find.textContaining('broken.docx: Could not'));
    expect(find.text('Convert to'), findsOneWidget);
  });
}
