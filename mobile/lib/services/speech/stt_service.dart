import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/errors/app_failure.dart';
import '../../core/utils/app_log.dart';

/// Microphone input. Recognition is done by the phone speech engine.
class SttService {
  SttService({SpeechToText? speech}) : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  bool _initialized = false;
  bool _available = false;
  Function(String error)? _onError;

  bool get isListening => _speech.isListening;
  bool get isAvailable => _available;

  Future<bool> initialize({
    required void Function(String words, bool isFinal) onResult,
    void Function(String message)? onError,
  }) async {
    _onError = onError;
    if (_initialized) return _available;
    try {
      _available = await _speech.initialize(
        onError: _handleError,
        onStatus: (status) => AppLog.debug('Speech status: $status'),
      );
      _initialized = true;
      return _available;
    } catch (error) {
      AppLog.error('Speech recognition could not start', error: error);
      _available = false;
      return false;
    }
  }

  void _handleError(SpeechRecognitionError error) {
    AppLog.warn('Speech recognition error: ${error.errorMsg}');
    final message = switch (error.errorMsg) {
      'error_no_match' => 'I did not catch that. Please repeat your command.',
      'error_speech_timeout' => 'I did not hear anything. Try again.',
      _ => 'Voice input stopped. You can use the buttons instead.',
    };
    _onError?.call(message);
  }

  Future<void> listen({
    required void Function(String words, bool isFinal) onResult,
    String language = 'en-US',
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (!_available) throw AppFailures.microphoneUnavailable;
    try {
      await _speech.listen(
        onResult: (result) => onResult(result.recognizedWords, result.finalResult),
        listenFor: timeout,
        pauseFor: const Duration(seconds: 3),
        localeId: language,
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
          listenFor: timeout,
          pauseFor: const Duration(seconds: 3),
          localeId: language,
        ),
      );
    } catch (error) {
      AppLog.error('Listen failed', error: error);
      throw AppFailures.microphoneUnavailable;
    }
  }

  Future<void> stop() async {
    try {
      if (_speech.isListening) {
        await _speech.stop();
      }
    } catch (error) {
      AppLog.warn('Stop listening failed', error: error);
    }
  }

  Future<void> cancel() async {
    try {
      if (_speech.isListening) {
        await _speech.cancel();
      }
    } catch (error) {
      AppLog.warn('Cancel listening failed', error: error);
    }
  }
}
