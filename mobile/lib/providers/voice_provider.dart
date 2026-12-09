import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/app_services.dart';
import '../core/errors/app_failure.dart';
import '../core/utils/app_log.dart';
import '../services/speech/command_parser.dart';

/// Listens for one voice command and hands the match to the active screen.
class VoiceProvider extends ChangeNotifier {
  VoiceProvider(this._services);

  final AppServices _services;

  bool _listening = false;
  bool _busy = false;
  bool _disposed = false;
  String? _error;
  String _lastHeard = '';
  VoiceCommandMatch? _lastCommand;
  void Function(VoiceCommandMatch match)? onCommand;

  bool get isListening => _listening;
  bool get isBusy => _busy;
  String? get error => _error;
  String get lastHeard => _lastHeard;
  VoiceCommandMatch? get lastCommand => _lastCommand;

  Future<void> listenOnce({required String language}) async {
    if (_busy || _listening) return;
    _busy = true;
    _error = null;
    _safeNotify();
    try {
      final permission = await Permission.microphone.request();
      if (!permission.isGranted) {
        throw AppFailures.microphonePermissionDenied;
      }
      final available = await _services.stt.initialize(
        onResult: (_, __) {},
        onError: (message) {
          _error = message;
          _listening = false;
          _safeNotify();
        },
      );
      if (!available) throw AppFailures.microphoneUnavailable;

      await _services.tts.stop();
      await _services.tts.speak('Listening.', force: true);
      String lastWords = '';
      var handled = false;
      _listening = true;
      _safeNotify();

      await _services.stt.listen(
        language: language,
        onResult: (words, isFinal) {
          _lastHeard = words;
          lastWords = words;
          final match = parseVoiceCommand(words);
          if (match.command != VoiceCommand.unknown && !handled) {
            handled = true;
            _lastCommand = match;
            _dispatch(match);
          }
          if (isFinal) {
            _services.stt.stop();
          }
          _safeNotify();
        },
      );

      // The recognition engine reports final results through a callback; wait
      // for it but never block the UI for more than the listen timeout.
      for (var i = 0; i < 60 && !handled && _lastHeard.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      await _services.stt.stop();
      _listening = false;

      if (!handled) {
        final match = parseVoiceCommand(lastWords);
        if (match.command != VoiceCommand.unknown) {
          _lastCommand = match;
          _dispatch(match);
        } else if (lastWords.trim().isEmpty) {
          _error = 'I did not hear a command.';
          await _services.tts.speak(_error!);
        } else {
          _error = 'That command is not supported. Try: start vision, describe my surroundings or read this text.';
          _lastCommand = VoiceCommandMatch(VoiceCommand.unknown, '', lastWords);
          await _services.tts.speak(_error!);
        }
      }
    } on AppFailure catch (failure) {
      _error = failure.spokenMessage;
      await _services.tts.speak(failure.spokenMessage);
    } catch (error) {
      AppLog.error('Voice command failed', error: error);
      _error = 'Voice input stopped unexpectedly.';
    } finally {
      _busy = false;
      _listening = false;
      _safeNotify();
    }
  }

  void _dispatch(VoiceCommandMatch match) {
    final handler = onCommand;
    if (handler == null) {
      AppLog.warn('No voice command handler is active');
      return;
    }
    handler(match);
  }

  Future<void> stopListening() async {
    await _services.stt.cancel();
    _listening = false;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _services.stt.cancel();
    super.dispose();
  }
}
