import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../../core/errors/app_failure.dart';
import '../../core/utils/app_log.dart';

class OcrResult {
  const OcrResult({required this.text, required this.lineCount});

  final String text;
  final int lineCount;

  bool get isEmpty => text.trim().isEmpty;
}

/// On-device text recognition with ML Kit (Android) and Apple Vision backed
/// ML Kit (iOS). No image leaves the phone.
class OcrService {
  OcrService();

  TextRecognizer? _recognizer;
  String _scriptKey = 'latin';

  TextRecognitionScript _scriptFor(String languageTag) {
    final language = languageTag.split('-').first.toLowerCase();
    switch (language) {
      case 'zh':
        return TextRecognitionScript.chinese;
      case 'ja':
        return TextRecognitionScript.japanese;
      case 'ko':
        return TextRecognitionScript.korean;
      case 'hi':
        return TextRecognitionScript.devanagiri;
      default:
        return TextRecognitionScript.latin;
    }
  }

  Future<OcrResult> readImageFile(String path, {String language = 'en-US'}) async {
    final file = File(path);
    if (!file.existsSync()) {
      throw const AppFailure('IMAGE_MISSING', 'The photo could not be read.');
    }
    try {
      final script = _scriptFor(language);
      final key = script.name;
      if (_recognizer == null || key != _scriptKey) {
        await _recognizer?.close();
        _recognizer = TextRecognizer(script: script);
        _scriptKey = key;
      }
      final recognized = await _recognizer!.processImage(InputImage.fromFilePath(path));
      final blocks = recognized.blocks;
      return OcrResult(text: recognized.text, lineCount: blocks.length);
    } catch (error) {
      AppLog.error('OCR failed', error: error);
      throw AppFailures.ocrFailed;
    }
  }

  Future<void> dispose() async {
    await _recognizer?.close();
    _recognizer = null;
  }
}
