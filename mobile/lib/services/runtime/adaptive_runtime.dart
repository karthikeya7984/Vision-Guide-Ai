import 'dart:math' as math;

import '../../core/errors/app_failure.dart';
import '../../models/runtime_profile.dart';
import 'model_manager.dart';

/// Watches inference latency and memory pressure and lowers the load before
/// the operating system kills the app.
class AdaptiveRuntime {
  AdaptiveRuntime({ModelManager? modelManager}) : manager = modelManager ?? ModelManager();

  final ModelManager manager;
  final List<int> _latencies = [];
  int? _effectiveIntervalMs;
  bool _degraded = false;

  bool get isDegraded => _degraded;
  double get averageLatencyMs => _latencies.isEmpty
      ? 0
      : _latencies.reduce((a, b) => a + b) / _latencies.length;

  int intervalFor(RuntimeProfile profile) => _effectiveIntervalMs ?? profile.inferenceIntervalMs;

  /// Returns the new interval when the frame rate must change, otherwise null.
  int? recordLatency(int latencyMs, RuntimeProfile profile) {
    _latencies.add(latencyMs);
    if (_latencies.length > 10) _latencies.removeAt(0);
    final average = averageLatencyMs;
    final next = nextInferenceInterval(
      baseIntervalMs: profile.inferenceIntervalMs,
      currentIntervalMs: intervalFor(profile),
      averageLatencyMs: average,
    );
    if (next != intervalFor(profile)) {
      _effectiveIntervalMs = next;
      _degraded = next > profile.inferenceIntervalMs;
      return next;
    }
    return null;
  }

  void reset(RuntimeProfile profile) {
    _latencies.clear();
    _effectiveIntervalMs = profile.inferenceIntervalMs;
    _degraded = false;
  }

  Future<void> prepare(RuntimeProfile profile) async {
    try {
      await manager.ensureLoaded(profile);
    } on AppFailure {
      rethrow;
    }
    reset(profile);
  }

  /// Slow inference reduces the analysis rate; fast inference recovers it, but
  /// never faster than the profile allows.
  static int nextInferenceInterval({
    required int baseIntervalMs,
    required int currentIntervalMs,
    required double averageLatencyMs,
  }) {
    if (averageLatencyMs > 600) {
      return math.min(2000, math.max(currentIntervalMs + 100, (currentIntervalMs * 1.5).round()));
    }
    if (averageLatencyMs < 180 && currentIntervalMs > baseIntervalMs) {
      return math.max(baseIntervalMs, currentIntervalMs - 150);
    }
    return currentIntervalMs;
  }
}
