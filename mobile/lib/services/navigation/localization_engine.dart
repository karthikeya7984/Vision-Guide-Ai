import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../core/utils/app_log.dart';

/// Estimated position in a local metric frame. X points east, Y points north,
/// both relative to the point where recording started.
class Pose {
  const Pose({
    this.x = 0,
    this.y = 0,
    this.heading = 0,
    this.confidence = 0,
    this.steps = 0,
  });

  final double x;
  final double y;
  final double heading;
  final double confidence;
  final int steps;

  Pose copyWith({
    double? x,
    double? y,
    double? heading,
    double? confidence,
    int? steps,
  }) =>
      Pose(
        x: x ?? this.x,
        y: y ?? this.y,
        heading: heading ?? this.heading,
        confidence: confidence ?? this.confidence,
        steps: steps ?? this.steps,
      );

  Map<String, Object> toJson() => {
        'x': x,
        'y': y,
        'heading': heading,
        'confidence': confidence,
      };
}

/// Dead reckoning with the phone sensors: step detection from the
/// accelerometer, heading from the magnetometer with gyroscope fallback.
///
/// This is not ARCore or ARKit. Accuracy drifts with every step, especially on
/// metal floors or near magnets, so confidence is reported and the navigation
/// screen warns when it is low. Visual landmark matching corrects the position
/// when a saved fingerprint is recognised.
class LocalizationEngine {
  LocalizationEngine({double stepLengthMeters = 0.68})
      : _stepLength = stepLengthMeters;

  final double _stepLength;
  final ValueNotifier<Pose> pose = ValueNotifier(const Pose());

  StreamSubscription<AccelerometerEvent>? _accelerometer;
  StreamSubscription<MagnetometerEvent>? _magnetometer;
  StreamSubscription<GyroscopeEvent>? _gyroscope;

  double _filteredMagnitude = 0;
  DateTime _lastStep = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastMagnetometer = DateTime.fromMillisecondsSinceEpoch(0);
  double _heading = 0;
  double _gyroHeading = 0;
  bool _running = false;
  bool _compassHealthy = false;

  bool get isRunning => _running;
  bool get compassHealthy => _compassHealthy;
  double get heading => _heading;

  Future<void> start() async {
    if (_running) return;
    _running = true;
    try {
      _accelerometer = accelerometerEventStream(
        samplingPeriod: const Duration(milliseconds: 50),
      ).listen(_onAccelerometer, onError: (Object error) {
        AppLog.warn('Accelerometer unavailable', error: error);
      });

      _magnetometer = magnetometerEventStream(
        samplingPeriod: const Duration(milliseconds: 100),
      ).listen(_onMagnetometer, onError: (Object error) {
        AppLog.warn('Magnetometer unavailable', error: error);
        _compassHealthy = false;
      });

      _gyroscope = gyroscopeEventStream(
        samplingPeriod: const Duration(milliseconds: 50),
      ).listen(_onGyroscope, onError: (Object error) {
        AppLog.debug('Gyroscope unavailable: $error');
      });
    } catch (error) {
      AppLog.error('Sensors could not start', error: error);
      _running = false;
    }
  }

  Future<void> stop() async {
    _running = false;
    await _accelerometer?.cancel();
    await _magnetometer?.cancel();
    await _gyroscope?.cancel();
    _accelerometer = null;
    _magnetometer = null;
    _gyroscope = null;
  }

  void reset() {
    _heading = 0;
    _gyroHeading = 0;
    _filteredMagnitude = 0;
    pose.value = const Pose();
  }

  /// Called when a visual landmark is recognised. The position is corrected
  /// towards the stored landmark position, which limits drift.
  void correctPosition({required double x, required double y, required double confidence}) {
    final current = pose.value;
    final weight = confidence.clamp(0.0, 0.9);
    pose.value = current.copyWith(
      x: current.x * (1 - weight) + x * weight,
      y: current.y * (1 - weight) + y * weight,
      confidence: math.max(current.confidence, confidence).clamp(0.0, 1.0),
    );
  }

  void _onAccelerometer(AccelerometerEvent event) {
    final magnitude = math.sqrt(
      event.x * event.x + event.y * event.y + event.z * event.z,
    );
    _filteredMagnitude = _filteredMagnitude * 0.8 + magnitude * 0.2;

    final now = DateTime.now();
    if (_filteredMagnitude > 12.2 &&
        now.difference(_lastStep) > const Duration(milliseconds: 320)) {
      _lastStep = now;
      _registerStep();
    }
  }

  void _registerStep() {
    final current = pose.value;
    final radians = _heading * math.pi / 180;
    final nextX = current.x + _stepLength * math.sin(radians);
    final nextY = current.y + _stepLength * math.cos(radians);
    final confidence = (_compassHealthy ? 0.62 : 0.3) - (current.steps / 5000).clamp(0.0, 0.25);
    pose.value = current.copyWith(
      x: nextX,
      y: nextY,
      steps: current.steps + 1,
      heading: _heading,
      confidence: confidence.clamp(0.05, 0.9),
    );
  }

  void _onMagnetometer(MagnetometerEvent event) {
    final strength = math.sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
    if (strength < 20 || strength > 80) {
      _compassHealthy = false;
      return;
    }
    _lastMagnetometer = DateTime.now();
    _compassHealthy = true;
    var azimuth = math.atan2(event.y, event.x) * 180 / math.pi;
    azimuth = (azimuth + 360) % 360;
    // Smooth the heading to keep the compass readable while walking.
    final delta = _shortestDelta(_heading, azimuth);
    _heading = (_heading + delta * 0.2 + 360) % 360;
    pose.value = pose.value.copyWith(heading: _heading);
  }

  void _onGyroscope(GyroscopeEvent event) {
    final compassAge = DateTime.now().difference(_lastMagnetometer);
    if (compassAge < const Duration(seconds: 2)) return;
    // Fallback: integrate rotation around the vertical axis (radians/second).
    _gyroHeading = (_gyroHeading + event.z * 0.05 * 180 / math.pi + 360) % 360;
    _heading = _gyroHeading;
    pose.value = pose.value.copyWith(
      heading: _heading,
      confidence: (pose.value.confidence - 0.001).clamp(0.05, 0.9),
    );
  }

  double _shortestDelta(double from, double to) {
    var delta = (to - from) % 360;
    if (delta > 180) delta -= 360;
    if (delta < -180) delta += 360;
    return delta;
  }

  void dispose() {
    stop();
    pose.dispose();
  }
}
