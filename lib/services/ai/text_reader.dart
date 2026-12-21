import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

typedef TextReader = Future<String> Function(String path, String language);

Future<String> readTextOnPhone(String path, String language) async {
  final script = switch (language) {
    'hi' => TextRecognitionScript.devanagiri,
    'zh' => TextRecognitionScript.chinese,
    'ja' => TextRecognitionScript.japanese,
    'ko' => TextRecognitionScript.korean,
    _ => TextRecognitionScript.latin,
  };
  final reader = TextRecognizer(script: script);
  try {
    final result = await reader.processImage(InputImage.fromFilePath(path));
    return result.text.trim();
  } catch (_) {
    return '';
  } finally {
    await reader.close();
  }
}
