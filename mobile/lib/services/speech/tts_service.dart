import 'package:flutter_tts/flutter_tts.dart';

import '../../core/errors/app_failure.dart';
import '../../core/utils/app_log.dart';

/// Spoken output with a priority rule: an urgent obstacle alert stops the
/// current sentence, a normal message waits its turn.
class TtsService {
  TtsService({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;

  bool _initialized = false;
  bool _available = true;
  String _language = 'en-US';
  double _rate = 0.5;
  double _volume = 1.0;
  String? _lastSpoken;
  DateTime? _lastSpokenAt;

  bool get isAvailable => _available;
  String? get lastSpoken => _lastSpoken;

  Future<void> initialize({
    String language = 'en-US',
    double rate = 0.5,
    double volume = 1.0,
  }) async {
    _language = language;
    _rate = rate;
    _volume = volume;
    if (_initialized) {
      await updateSettings(language: language, rate: rate, volume: volume);
      return;
    }
    try {
      await _tts.setLanguage(language);
      await _tts.setSpeechRate(rate);
      await _tts.setVolume(volume);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(true);
      _tts.setErrorHandler((message) {
        AppLog.warn('Text to speech error: $message');
        _available = false;
      });
      _initialized = true;
    } catch (error) {
      AppLog.error('Text to speech could not start', error: error);
      _available = false;
      throw AppFailures.speechUnavailable;
    }
  }

  Future<void> updateSettings({
    String? language,
    double? rate,
    double? volume,
  }) async {
    if (!_available) return;
    try {
      if (language != null && language != _language) {
        _language = language;
        await _tts.setLanguage(language);
      }
      if (rate != null) {
        _rate = rate.clamp(0.2, 1.0);
        await _tts.setSpeechRate(_rate);
      }
      if (volume != null) {
        _volume = volume.clamp(0.0, 1.0);
        await _tts.setVolume(_volume);
      }
    } catch (error) {
      AppLog.warn('Text to speech settings were not applied', error: error);
      _available = false;
    }
  }

  Future<void> speak(String text, {bool urgent = false, bool force = false}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !_available) return;

    final now = DateTime.now();
    if (!force &&
        _lastSpoken == trimmed &&
        _lastSpokenAt != null &&
        now.difference(_lastSpokenAt!) < const Duration(seconds: 2)) {
      return;
    }

    try {
      if (urgent) {
        await _tts.stop();
      }
      _lastSpoken = trimmed;
      _lastSpokenAt = now;
      await _tts.speak(trimmed);
    } catch (error) {
      AppLog.warn('Speech failed', error: error);
      _available = false;
    }
  }

  /// True when the phone speech engine has a voice for this language.
  Future<bool> isLanguageAvailable(String language) async {
    if (!_available) return false;
    try {
      final result = await _tts.isLanguageAvailable(language);
      return result == true || result == 1;
    } catch (error) {
      AppLog.warn('Language availability check failed', error: error);
      return false;
    }
  }

  Future<void> repeatLast() async {
    final text = _lastSpoken;
    if (text == null) {
      await speak('There is no earlier instruction to repeat.');
      return;
    }
    await speak(text, force: true);
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (error) {
      AppLog.warn('Speech stop failed', error: error);
    }
  }
}
