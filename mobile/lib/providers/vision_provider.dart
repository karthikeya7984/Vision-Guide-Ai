import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/app_services.dart';
import '../core/errors/app_failure.dart';
import '../core/utils/app_log.dart';
import '../core/utils/fingerprint.dart';
import '../models/detection.dart';
import '../models/runtime_profile.dart';
import '../models/user_settings.dart';
import '../services/vision/alert_policy.dart';
import '../services/vision/distance_estimator.dart';
import '../services/vision/frame_converter.dart';
import '../services/vision/simple_tracker.dart';
import '../services/vision/yolo_postprocess.dart';

/// Owns the camera and the obstacle detection loop for Smart Vision.
class VisionProvider extends ChangeNotifier {
  VisionProvider(this._services);

  final AppServices _services;

  CameraController? _camera;
  bool _running = false;
  bool _busy = false;
  bool _disposed = false;
  bool _starting = false;
  String? _error;
  String? _lastAlert;
  List<Obstacle> _obstacles = const [];
  RuntimeProfile? _profile;
  UserSettings _settings = const UserSettings();

  final AlertPolicy _alertPolicy = AlertPolicy();
  final SimpleTracker _tracker = SimpleTracker();
  DateTime _lastFrameAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _inferenceMs = 0;
  int _framesProcessed = 0;
  int _alertsSpoken = 0;
  double _focalPx = 0;
  int _frameWidth = 0;
  int _frameHeight = 0;
  bool _cloudBusy = false;
  String? _lastDescription;

  CameraController? get camera => _camera;
  bool get isRunning => _running;
  bool get isStarting => _starting;
  bool get isBusy => _busy;
  String? get error => _error;
  String? get lastAlert => _lastAlert;
  String? get lastDescription => _lastDescription;
  bool get cloudBusy => _cloudBusy;
  List<Obstacle> get obstacles => _obstacles;
  int get inferenceMs => _inferenceMs;
  int get framesProcessed => _framesProcessed;
  int get alertsSpoken => _alertsSpoken;
  double get focalPx => _focalPx;
  int get frameWidth => _frameWidth;
  int get frameHeight => _frameHeight;
  bool get isDegraded => _services.modelManager.loadedProfile == null;

  Future<void> start({
    required RuntimeProfile profile,
    required UserSettings settings,
  }) async {
    if (_starting || _running) return;
    _starting = true;
    _error = null;
    _settings = settings;
    _profile = profile;
    _safeNotify();
    try {
      final permission = await Permission.camera.request();
      if (!permission.isGranted) {
        throw AppFailures.cameraPermissionDenied;
      }
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw AppFailures.cameraUnavailable;
      final description = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        description,
        _presetFor(profile),
        enableAudio: false,
        imageFormatGroup:
            Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      _camera = controller;

      await _services.modelManager.ensureLoaded(profile);
      _alertPolicy.reset();
      _tracker.reset();
      _framesProcessed = 0;
      _alertsSpoken = 0;

      await controller.startImageStream(_handleFrame);
      _running = true;
      await _services.tts.speak(
        'Vision started. I will announce nearby obstacles. Always use your cane or guide dog.',
        force: true,
      );
    } on AppFailure catch (failure) {
      _error = failure.spokenMessage;
      await _services.tts.speak(failure.spokenMessage, urgent: true);
      await _disposeCamera();
    } catch (error) {
      AppLog.error('Vision start failed', error: error);
      _error = AppFailures.cameraUnavailable.spokenMessage;
      await _services.tts.speak(AppFailures.cameraUnavailable.spokenMessage, urgent: true);
      await _disposeCamera();
    } finally {
      _starting = false;
      _safeNotify();
    }
  }

  ResolutionPreset _presetFor(RuntimeProfile profile) {
    switch (profile.mode) {
      case ProcessingMode.lite:
        return ResolutionPreset.low;
      case ProcessingMode.balanced:
        return ResolutionPreset.medium;
      case ProcessingMode.advanced:
        return ResolutionPreset.high;
    }
  }

  void _handleFrame(CameraImage image) {
    final profile = _profile;
    if (!_running || profile == null || _busy) return;
    final now = DateTime.now();
    final interval = _services.modelManager.loadedProfile?.inferenceIntervalMs ??
        profile.inferenceIntervalMs;
    if (now.difference(_lastFrameAt).inMilliseconds < interval) return;
    _lastFrameAt = now;

    _busy = true;
    final started = DateTime.now();
    try {
      _frameWidth = image.width;
      _frameHeight = image.height;
      _focalPx = estimateFocalPx(image.width);

      final rgb = cameraImageToRgb(image);
      if (rgb == null) {
        _error = 'The camera frame format is not supported on this device.';
        _safeNotify();
        return;
      }
      final detector = _services.modelManager.detector;
      if (detector == null) {
        _error = AppFailures.modelLoadFailed.spokenMessage;
        _safeNotify();
        return;
      }
      final raw = detector.detect(rgb: rgb, width: image.width, height: image.height);
      final tracked = _tracker.update(raw);
      final obstacles = analyzeObstacles(
        tracked,
        focalPx: _focalPx,
        frameWidth: image.width,
        frameHeight: image.height,
      );

      _obstacles = obstacles;
      _framesProcessed += 1;
      _inferenceMs = DateTime.now().difference(started).inMilliseconds;
      _services.modelManager.reportInferenceSuccess();

      if (_settings.alertsEnabled) {
        final alert = _alertPolicy.evaluate(obstacles, now);
        if (alert != null) {
          _alertPolicy.markSpoken(alert, now);
          _lastAlert = alert.text;
          _alertsSpoken += 1;
          _services.tts.speak(
            alert.text,
            urgent: alert.priority == ObstaclePriority.urgent,
          );
          if (_settings.hapticAlerts && alert.priority == ObstaclePriority.urgent) {
            HapticFeedback.heavyImpact();
          }
        }
      }
      _error = null;
    } catch (error) {
      AppLog.error('Frame processing failed', error: error);
      _services.modelManager.reportInferenceFailure();
      _error = 'A camera frame could not be analysed.';
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  /// Takes a photo and asks the backend for a scene description. The image is
  /// sent only after this explicit request and only when cloud AI is on.
  Future<void> describeSurroundings() async {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) {
      _error = 'Start vision first, then ask for a description.';
      _safeNotify();
      return;
    }
    if (!_settings.cloudAiEnabled) {
      _error = AppFailures.cloudAiDisabled.spokenMessage;
      await _services.tts.speak(_error!);
      _safeNotify();
      return;
    }
    _cloudBusy = true;
    _error = null;
    _safeNotify();
    File? photo;
    try {
      final file = await camera.takePicture();
      photo = File(file.path);
      final bytes = await photo.readAsBytes();
      final reply = await _services.backend.describeScene(
        jpeg: bytes,
        language: _settings.language,
      );
      _lastDescription = reply.text;
      await _services.tts.speak(reply.text, force: true);
    } on AppFailure catch (failure) {
      _error = failure.spokenMessage;
      await _services.tts.speak(failure.spokenMessage);
    } catch (error) {
      AppLog.error('Scene description failed', error: error);
      _error = AppFailures.cloudAiFailed.spokenMessage;
      await _services.tts.speak(_error!);
    } finally {
      if (photo != null && photo.existsSync()) {
        try {
          await photo.delete();
        } catch (_) {
          // Best effort: the temporary photo is in the app cache directory.
        }
      }
      _cloudBusy = false;
      _safeNotify();
    }
  }

  Future<void> repeatLastAlert() async {
    if (_lastAlert == null) {
      await _services.tts.speak('There is no earlier obstacle alert to repeat.');
      return;
    }
    await _services.tts.speak(_lastAlert!, force: true);
  }

  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    _obstacles = const [];
    try {
      await _camera?.stopImageStream();
    } catch (error) {
      AppLog.warn('Stopping the camera stream failed', error: error);
    }
    await _disposeCamera();
    await _services.tts.speak('Vision stopped.');
    _safeNotify();
  }

  Future<void> _disposeCamera() async {
    final controller = _camera;
    _camera = null;
    try {
      await controller?.dispose();
    } catch (error) {
      AppLog.warn('Camera dispose failed', error: error);
    }
  }

  Future<FrameFingerprint> captureFingerprint() async {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) return FrameFingerprint.empty;
    try {
      final file = await camera.takePicture();
      final bytes = await File(file.path).readAsBytes();
      final image = await decodeImageFromList(Uint8List.fromList(bytes));
      final fingerprint = await fingerprintFromImage(image);
      image.dispose();
      await File(file.path).delete();
      return fingerprint;
    } catch (error) {
      AppLog.warn('Fingerprint capture failed', error: error);
      return FrameFingerprint.empty;
    }
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _running = false;
    _camera?.dispose();
    _camera = null;
    super.dispose();
  }
}
