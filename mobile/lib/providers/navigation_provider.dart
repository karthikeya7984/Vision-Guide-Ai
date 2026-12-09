import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/app_services.dart';
import '../core/errors/app_failure.dart';
import '../core/utils/app_log.dart';
import '../core/utils/fingerprint.dart';
import '../models/route_model.dart';
import '../models/user_settings.dart';
import '../services/navigation/localization_engine.dart';
import '../services/navigation/route_guidance.dart';
import '../services/navigation/route_recorder.dart';
import '../services/vision/frame_converter.dart';

/// Indoor navigation, route recording and return guidance.
///
/// Camera frames provide visual fingerprints, the motion sensors provide the
/// step estimate. Neither is a substitute for a real AR session; the screen
/// always shows the confidence level so the user knows what to trust.
class NavigationProvider extends ChangeNotifier {
  NavigationProvider(this._services);

  final AppServices _services;

  List<SavedRoute> _routes = const [];
  bool _loadingRoutes = true;
  String? _error;
  SavedRoute? _selectedRoute;
  SavedRoute? _navigationRoute;
  RouteRecorder? _recorder;
  bool _navigating = false;
  bool _cameraReady = false;
  bool _startingCamera = false;
  UserSettings _settings = const UserSettings();
  Pose _pose = const Pose();
  LandmarkMatch? _match;
  GuidanceResult? _guidance;
  FrameFingerprint _lastFingerprint = FrameFingerprint.empty;
  CameraController? _camera;
  DateTime _lastFingerprintAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastGuidanceSpoken = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _guidanceTimer;
  bool _frameBusy = false;
  int _landmarkCount = 0;
  double _recordedDistance = 0;

  List<SavedRoute> get routes => _routes;
  bool get loadingRoutes => _loadingRoutes;
  String? get error => _error;
  SavedRoute? get selectedRoute => _selectedRoute;
  SavedRoute? get navigationRoute => _navigationRoute;
  bool get isRecording => _recorder?.isActive ?? false;
  bool get isNavigating => _navigating;
  bool get isCameraReady => _cameraReady;
  bool get isStartingCamera => _startingCamera;
  CameraController? get camera => _camera;
  Pose get pose => _pose;
  LandmarkMatch? get landmarkMatch => _match;
  GuidanceResult? get guidance => _guidance;
  FrameFingerprint get fingerprint => _lastFingerprint;
  bool get sensorsRunning => _services.localization.isRunning;
  int get recordedLandmarkCount => _landmarkCount;
  double get recordedDistance => _recordedDistance;

  Future<void> initialize(UserSettings settings) async {
    _settings = settings;
    await loadRoutes();
    _services.localization.pose.addListener(_onPose);
  }

  Future<void> loadRoutes() async {
    _loadingRoutes = true;
    notifyListeners();
    try {
      _routes = await _services.routeRepository.listRoutes();
    } catch (error) {
      AppLog.error('Routes could not be loaded', error: error);
      _error = 'Saved routes could not be read from the phone.';
    } finally {
      _loadingRoutes = false;
      notifyListeners();
    }
  }

  Future<void> refreshRoutes() => loadRoutes();

  void selectRoute(SavedRoute? route) {
    _selectedRoute = route;
    notifyListeners();
  }

  Future<SavedRoute?> routeDetails(String id) => _services.routeRepository.getRoute(id);

  Future<void> renameRoute(String id, String name) async {
    if (name.trim().isEmpty) return;
    await _services.routeRepository.renameRoute(id, name.trim());
    await loadRoutes();
  }

  Future<void> deleteRoute(String id) async {
    await _services.routeRepository.deleteRoute(id);
    if (_selectedRoute?.id == id) _selectedRoute = null;
    await loadRoutes();
  }

  /// Starts the camera stream (fingerprints) and the motion sensors.
  Future<void> beginSession() async {
    if (_startingCamera) return;
    _startingCamera = true;
    _error = null;
    notifyListeners();
    try {
      await _services.localization.start();
      _services.localization.reset();
      final status = await Permission.camera.request();
      if (!status.isGranted) throw AppFailures.cameraPermissionDenied;
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw AppFailures.cameraUnavailable;
      final controller = CameraController(
        cameras.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first,
        ),
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      _camera = controller;
      await controller.startImageStream(_onFrame);
      _cameraReady = true;
      _guidanceTimer ??= Timer.periodic(const Duration(seconds: 2), (_) => _tickGuidance());
    } on AppFailure catch (failure) {
      _error = failure.spokenMessage;
      await _services.tts.speak(failure.spokenMessage);
    } catch (error) {
      AppLog.error('Navigation session failed', error: error);
      _error = AppFailures.cameraUnavailable.spokenMessage;
    } finally {
      _startingCamera = false;
      notifyListeners();
    }
  }

  void startRecording({String startingPoint = ''}) {
    _recorder = RouteRecorder();
    _recorder!.start(_pose, _lastFingerprint);
    _landmarkCount = _recorder!.landmarkCount;
    _recordedDistance = 0;
    _services.tts.speak(
      'Route recording started at the current position. Walk the route. I save landmarks as you move.',
      force: true,
    );
    notifyListeners();
  }

  void labelLandmark(String name) {
    _recorder?.labelLastLandmark(name);
    _services.tts.speak('Landmark saved as $name.');
    notifyListeners();
  }

  Future<SavedRoute?> stopRecording(String name) async {
    final recorder = _recorder;
    if (recorder == null || !recorder.isActive) return null;
    final route = recorder.finish(name: name);
    _recorder = null;
    try {
      await _services.routeRepository.saveRoute(route);
      await loadRoutes();
      await _services.tts.speak(
        'Route saved with ${route.landmarkCount} landmarks over ${route.distanceMeters.round()} meters.',
        force: true,
      );
      return route;
    } catch (error) {
      AppLog.error('Route could not be saved', error: error);
      _error = 'The route could not be saved. There may be no free storage space.';
      await _services.tts.speak(_error!);
      notifyListeners();
      return null;
    }
  }

  void discardRecording() {
    _recorder?.discard();
    _recorder = null;
    _landmarkCount = 0;
    _recordedDistance = 0;
    notifyListeners();
  }

  Future<void> startReturnNavigation(SavedRoute route) async {
    _navigationRoute = route;
    _navigating = true;
    _match = null;
    _guidance = null;
    _services.localization.reset();
    await _services.tts.speak(
      'Return navigation started for ${route.name}. I will compare what I see with the saved landmarks and warn you when my position is uncertain.',
      force: true,
    );
    notifyListeners();
  }

  Future<void> stopNavigation() async {
    _navigating = false;
    _navigationRoute = null;
    _match = null;
    _guidance = null;
    _guidanceTimer?.cancel();
    _guidanceTimer = null;
    await _endSession();
    notifyListeners();
  }

  Future<void> _endSession() async {
    try {
      await _camera?.stopImageStream();
    } catch (_) {
      // Stream may already be stopped.
    }
    await _camera?.dispose();
    _camera = null;
    _cameraReady = false;
    await _services.localization.stop();
    _services.localization.pose.removeListener(_onPose);
  }

  void _onPose() {
    _pose = _services.localization.pose.value;
    notifyListeners();
  }

  Future<void> _onFrame(CameraImage image) async {
    if (_frameBusy) return;
    final now = DateTime.now();
    if (now.difference(_lastFingerprintAt) < const Duration(milliseconds: 900)) return;
    _lastFingerprintAt = now;
    _frameBusy = true;
    try {
      final rgb = cameraImageToRgb(image);
      if (rgb != null) {
        final fingerprint = fingerprintFromRgb(rgb, image.width, image.height);
        if (fingerprint.hash != '0') {
          _lastFingerprint = fingerprint;
        }
      }
      if (isRecording) {
        final added = _recorder!.capture(_pose, _lastFingerprint);
        if (added) {
          _landmarkCount = _recorder!.landmarkCount;
          _recordedDistance = _recorder!.distanceMeters;
        }
      }
      if (_navigating && _navigationRoute != null) {
        _match = findLandmarkMatch(_navigationRoute!.landmarks, _lastFingerprint);
        if (_match != null) {
          final landmark = _match!.landmark;
          _services.localization.correctPosition(
            x: landmark.x,
            y: landmark.y,
            confidence: _match!.similarity * 0.6,
          );
        }
        _updateGuidance();
      }
      notifyListeners();
    } catch (error) {
      AppLog.warn('Navigation frame failed', error: error);
    } finally {
      _frameBusy = false;
    }
  }

  void _tickGuidance() {
    if (_navigating) _updateGuidance();
  }

  void _updateGuidance() {
    final route = _navigationRoute;
    if (route == null) return;
    final guidance = buildReturnGuidance(
      pose: _pose,
      route: route,
      match: _match,
      assumedConfidence: _pose.confidence,
    );
    _guidance = guidance;
    final now = DateTime.now();
    final changedEnough = _lastGuidanceSpoken == DateTime.fromMillisecondsSinceEpoch(0) ||
        now.difference(_lastGuidanceSpoken) > const Duration(seconds: 7);
    if (changedEnough) {
      _lastGuidanceSpoken = now;
      _services.tts.speak(guidance.text);
      if (_settings.hapticAlerts) {
        // A short vibration marks every new guidance sentence for deafblind users.
        HapticFeedback.mediumImpact();
      }
    }
    notifyListeners();
  }

  Future<void> repeatGuidance() async {
    final guidance = _guidance;
    if (guidance == null) {
      await _services.tts.speak('There is no navigation instruction yet.');
      return;
    }
    await _services.tts.speak(guidance.text, force: true);
  }

  Future<void> endSession() async {
    await stopNavigation();
  }

  @override
  void dispose() {
    _guidanceTimer?.cancel();
    _camera?.dispose();
    _services.localization.pose.removeListener(_onPose);
    _services.localization.stop();
    super.dispose();
  }
}
