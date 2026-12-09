import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/app_services.dart';
import '../core/errors/app_failure.dart';
import '../core/utils/app_log.dart';
import '../models/assistant_message.dart';
import '../models/user_settings.dart';

/// The conversational scene description module. Images are captured on request
/// only; nothing is uploaded while the camera preview runs.
class AssistantProvider extends ChangeNotifier {
  AssistantProvider(this._services);

  final AppServices _services;

  CameraController? _camera;
  bool _startingCamera = false;
  bool _thinking = false;
  bool _disposed = false;
  String? _error;
  UserSettings _settings = const UserSettings();
  final List<AssistantMessage> _messages = [];

  CameraController? get camera => _camera;
  bool get isCameraReady => _camera?.value.isInitialized ?? false;
  bool get isStartingCamera => _startingCamera;
  bool get isThinking => _thinking;
  String? get error => _error;
  List<AssistantMessage> get messages => List.unmodifiable(_messages);

  Future<void> configure(UserSettings settings) async {
    _settings = settings;
    if (settings.cloudAiEnabled) {
      await _services.backend.health();
    }
  }

  Future<void> initializeCamera() async {
    if (_startingCamera || isCameraReady) return;
    _startingCamera = true;
    _error = null;
    _safeNotify();
    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) throw AppFailures.cameraPermissionDenied;
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw AppFailures.cameraUnavailable;
      final description = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        description,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      _camera = controller;
    } on AppFailure catch (failure) {
      _error = failure.spokenMessage;
    } catch (error) {
      AppLog.error('Assistant camera failed', error: error);
      _error = AppFailures.cameraUnavailable.spokenMessage;
    } finally {
      _startingCamera = false;
      _safeNotify();
    }
  }

  Future<void> ask(String question) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty) return;
    _messages.add(AssistantMessage(author: MessageAuthor.user, text: trimmed));
    _safeNotify();
    await _captureAndAsk(question: trimmed);
  }

  Future<void> describeScene() async {
    _messages.add(AssistantMessage(
      author: MessageAuthor.user,
      text: 'Describe what is in front of me.',
    ));
    _safeNotify();
    await _captureAndAsk(question: null);
  }

  Future<void> _captureAndAsk({required String? question}) async {
    if (!_settings.cloudAiEnabled) {
      _addError(AppFailures.cloudAiDisabled.spokenMessage);
      return;
    }
    if (!isCameraReady) {
      _addError('The camera is not ready. Wait a moment and try again.');
      return;
    }
    _thinking = true;
    _error = null;
    _safeNotify();
    File? photo;
    try {
      final file = await _camera!.takePicture();
      photo = File(file.path);
      final bytes = await photo.readAsBytes();
      final reply = await _services.backend.describeScene(
        jpeg: bytes,
        question: question,
        language: _settings.language,
        detail: 'normal',
      );
      _messages.add(AssistantMessage(author: MessageAuthor.assistant, text: reply.text));
      await _services.tts.speak(reply.text, force: true);
    } on AppFailure catch (failure) {
      _addError(failure.spokenMessage);
    } catch (error) {
      AppLog.error('Assistant request failed', error: error);
      _addError(AppFailures.cloudAiFailed.spokenMessage);
    } finally {
      if (photo != null && photo.existsSync()) {
        try {
          await photo.delete();
        } catch (_) {
          // Cached photo; not part of the user's gallery.
        }
      }
      _thinking = false;
      _safeNotify();
    }
  }

  void _addError(String message) {
    _error = message;
    _messages.add(AssistantMessage(
      author: MessageAuthor.system,
      text: message,
      isError: true,
    ));
    _services.tts.speak(message);
    _safeNotify();
  }

  Future<void> askByVoice() async {
    final granted = await Permission.microphone.request();
    if (!granted.isGranted) {
      _addError(AppFailures.microphonePermissionDenied.spokenMessage);
      return;
    }
    final available = await _services.stt.initialize(
      onResult: (_, __) {},
      onError: (message) => _addError(message),
    );
    if (!available) {
      _addError(AppFailures.microphoneUnavailable.spokenMessage);
      return;
    }
    await _services.tts.stop();
    String lastWords = '';
    await _services.stt.listen(
      language: _settings.language,
      onResult: (words, isFinal) {
        lastWords = words;
        if (isFinal) {
          _services.stt.stop();
        }
      },
    );
    // Wait for the engine to send a final result, with a limit.
    for (var i = 0; i < 30 && lastWords.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await _services.stt.stop();
    if (lastWords.isEmpty) {
      _addError('I did not hear a question. Try again.');
      return;
    }
    await ask(lastWords);
  }

  void clearConversation() {
    _messages.clear();
    _error = null;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _camera?.dispose();
    _camera = null;
    super.dispose();
  }
}
