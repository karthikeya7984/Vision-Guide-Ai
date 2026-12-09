import 'package:flutter/foundation.dart';

import '../core/app_services.dart';
import '../core/errors/app_failure.dart';
import '../core/platform/device_capability.dart';
import '../core/utils/app_log.dart';
import '../models/runtime_profile.dart';
import '../services/runtime/adaptive_runtime.dart';

/// Detects the device capabilities and picks the execution profile.
class RuntimeProvider extends ChangeNotifier {
  RuntimeProvider(this._services, {AdaptiveRuntime? runtime})
      : _runtime = runtime ?? AdaptiveRuntime(modelManager: _services.modelManager);

  final AppServices _services;
  final AdaptiveRuntime _runtime;

  DeviceCapability? _capability;
  RuntimeProfile? _profile;
  String _explanation = '';
  bool _detecting = true;
  bool _modelReady = false;
  bool _degraded = false;
  String? _error;

  DeviceCapability? get capability => _capability;
  RuntimeProfile? get profile => _profile;
  ProcessingMode get mode => _profile?.mode ?? ProcessingMode.lite;
  String get explanation => _explanation;
  bool get isDetecting => _detecting;
  bool get modelReady => _modelReady;
  bool get degraded => _degraded;
  String? get error => _error;
  AdaptiveRuntime get runtime => _runtime;
  int get effectiveIntervalMs => _profile == null ? 0 : _runtime.intervalFor(_profile!);

  Future<void> detect({String? overrideMode, bool refresh = false}) async {
    _detecting = true;
    notifyListeners();
    try {
      final capability = await _services.capabilities.detect(refresh: refresh);
      _capability = capability;
      final decision = selectRuntimeProfile(capability, overrideMode: overrideMode);
      _profile = decision.profile;
      _explanation = decision.explanation;
      _error = null;
    } on AppFailure catch (failure) {
      _error = failure.spokenMessage;
      _profile = selectRuntimeProfile(
        conservativeCapability(),
        overrideMode: overrideMode,
      ).profile;
    } catch (error) {
      AppLog.error('Capability detection failed', error: error);
      _error = 'Device details could not be read. Lite mode is used.';
      _profile = selectRuntimeProfile(conservativeCapability()).profile;
    } finally {
      _detecting = false;
      notifyListeners();
    }
  }

  Future<void> applyOverride(String? mode) async {
    await detect(overrideMode: mode);
  }

  /// Loads the model ahead of time and reports the outcome on the screen.
  Future<void> warmUp() async {
    final profile = _profile;
    if (profile == null) return;
    try {
      await _runtime.prepare(profile);
      _modelReady = true;
      _error = null;
    } on AppFailure catch (failure) {
      _modelReady = false;
      _error = failure.spokenMessage;
    } catch (error) {
      _modelReady = false;
      _error = AppFailures.modelLoadFailed.spokenMessage;
      AppLog.error('Model warm-up failed', error: error);
    }
    notifyListeners();
  }

  void markDegraded(bool value) {
    if (_degraded == value) return;
    _degraded = value;
    notifyListeners();
  }

  /// Called by the vision loop after each inference.
  void recordLatency(int milliseconds) {
    final profile = _profile;
    if (profile == null) return;
    final next = _runtime.recordLatency(milliseconds, profile);
    if (next != null) {
      _degraded = _runtime.isDegraded;
      notifyListeners();
    }
  }

  void releaseModel() {
    _services.modelManager.unload();
    _modelReady = false;
    notifyListeners();
  }
}
