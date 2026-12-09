import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/app_services.dart';
import '../core/errors/app_failure.dart';
import '../core/utils/app_log.dart';
import '../models/user_settings.dart';

/// Reads printed text with the on-device OCR engine.
class OcrProvider extends ChangeNotifier {
  OcrProvider(this._services);

  final AppServices _services;

  CameraController? _camera;
  bool _starting = false;
  bool _reading = false;
  bool _disposed = false;
  String? _error;
  String _text = '';
  UserSettings _settings = const UserSettings();

  CameraController? get camera => _camera;
  bool get isCameraReady => _camera?.value.isInitialized ?? false;
  bool get isStarting => _starting;
  bool get isReading => _reading;
  String? get error => _error;
  String get text => _text;

  Future<void> initializeCamera(UserSettings settings) async {
    _settings = settings;
    if (_starting || isCameraReady) return;
    _starting = true;
    _safeNotify();
    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) throw AppFailures.cameraPermissionDenied;
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw AppFailures.cameraUnavailable;
      final controller = CameraController(
        cameras.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first,
        ),
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      _camera = controller;
      _error = null;
    } on AppFailure catch (failure) {
      _error = failure.spokenMessage;
      await _services.tts.speak(failure.spokenMessage);
    } catch (error) {
      AppLog.error('OCR camera failed', error: error);
      _error = AppFailures.cameraUnavailable.spokenMessage;
    } finally {
      _starting = false;
      _safeNotify();
    }
  }

  Future<void> readText() async {
    if (!isCameraReady) {
      _error = 'The camera is not ready yet.';
      _safeNotify();
      return;
    }
    _reading = true;
    _error = null;
    _safeNotify();
    File? photo;
    try {
      final file = await _camera!.takePicture();
      photo = File(file.path);
      final result = await _services.ocr.readImageFile(file.path, language: _settings.language);
      if (result.isEmpty) {
        _text = '';
        _error = 'No text was found. Move closer to the text and hold the phone steady.';
        await _services.tts.speak(_error!);
      } else {
        _text = result.text;
        await _services.tts.speak(_text, force: true);
      }
    } on AppFailure catch (failure) {
      _error = failure.spokenMessage;
      await _services.tts.speak(failure.spokenMessage);
    } catch (error) {
      AppLog.error('OCR failed', error: error);
      _error = AppFailures.ocrFailed.spokenMessage;
      await _services.tts.speak(_error!);
    } finally {
      if (photo != null && photo.existsSync()) {
        try {
          await photo.delete();
        } catch (_) {
          // Cache file, best effort.
        }
      }
      _reading = false;
      _safeNotify();
    }
  }

  Future<void> speakAgain() async {
    if (_text.isNotEmpty) await _services.tts.speak(_text, force: true);
  }

  void clear() {
    _text = '';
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
