import 'dart:async';
import 'dart:io';

import '../../core/errors/app_failure.dart';
import '../../core/utils/app_log.dart';
import '../../models/runtime_profile.dart';
import '../vision/yolo_detector.dart';

/// Owns the detector lifetime.
///
/// Only one detector is loaded at a time. On low-memory devices the manager
/// unloads the model when the app leaves the vision screen and after repeated
/// inference failures, which keeps the app alive instead of letting the
/// operating system kill it.
class ModelManager {
  ModelManager();

  YoloDetector? _detector;
  RuntimeProfile? _profile;
  bool _loading = false;
  int _consecutiveFailures = 0;

  YoloDetector? get detector => _detector;
  RuntimeProfile? get loadedProfile => _profile;
  bool get isLoading => _loading;

  Future<YoloDetector> ensureLoaded(RuntimeProfile profile) async {
    final current = _detector;
    if (current != null && _profile?.modelAsset == profile.modelAsset) {
      return current;
    }
    if (_loading) {
      throw const AppFailure(
        'MODEL_BUSY',
        'The vision model is still starting. Wait a moment and try again.',
      );
    }
    _loading = true;
    try {
      unload();
      if (_isMemoryTight(profile)) {
        throw AppFailures.lowMemory;
      }
      final detector = await YoloDetector.load(profile: profile);
      _detector = detector;
      _profile = profile;
      _consecutiveFailures = 0;
      AppLog.debug('Model loaded: ${profile.modelAsset} in ${profile.mode.name} mode');
      return detector;
    } finally {
      _loading = false;
    }
  }

  bool _isMemoryTight(RuntimeProfile profile) {
    final maxRss = ProcessInfo.maxRss;
    if (maxRss <= 0) return false;
    final usedMb = ProcessInfo.currentRss / (1024 * 1024);
    final limitMb = maxRss / (1024 * 1024);
    // Do not start a 640 px model when almost all of the process memory is used.
    return profile.mode != ProcessingMode.lite && usedMb > limitMb * 0.9;
  }

  void reportInferenceFailure() {
    _consecutiveFailures += 1;
    if (_consecutiveFailures >= 3) {
      AppLog.warn('Three inference failures in a row; unloading the model');
      unload();
    }
  }

  void reportInferenceSuccess() {
    _consecutiveFailures = 0;
  }

  void unload() {
    _detector?.dispose();
    _detector = null;
    _profile = null;
  }
}
