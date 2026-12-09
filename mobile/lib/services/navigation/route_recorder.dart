import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../../core/utils/fingerprint.dart';
import '../../models/route_model.dart';
import 'localization_engine.dart';

/// Builds a route while the user walks it.
///
/// A landmark is stored when the view changed enough (fingerprint distance) or
/// when the user walked at least two meters. Images are never stored: only the
/// 64 bit fingerprint and the position.
class RouteRecorder {
  RouteRecorder({String? routeId, Uuid? uuid})
      : id = routeId ?? (uuid ?? const Uuid()).v4();

  final String id;
  final List<RouteLandmark> _landmarks = [];
  double _distance = 0;
  Pose _lastPose = const Pose();
  FrameFingerprint _lastFingerprint = FrameFingerprint.empty;
  DateTime _startedAt = DateTime.now();
  DateTime _lastCapture = DateTime.now();
  bool _active = false;

  bool get isActive => _active;
  int get landmarkCount => _landmarks.length;
  double get distanceMeters => _distance;

  List<RouteLandmark> get landmarks => List.unmodifiable(_landmarks);

  void start(Pose pose, FrameFingerprint fingerprint) {
    _active = true;
    _landmarks.clear();
    _distance = 0;
    _lastPose = pose;
    _lastFingerprint = fingerprint;
    _startedAt = DateTime.now();
    _lastCapture = DateTime.now();
    _addLandmark('Start point', pose, fingerprint);
  }

  /// Returns true when a new landmark was stored.
  bool capture(Pose pose, FrameFingerprint fingerprint, {String reference = ''}) {
    if (!_active) return false;
    final moved = math.sqrt(
      math.pow(pose.x - _lastPose.x, 2) + math.pow(pose.y - _lastPose.y, 2),
    );
    final viewChanged = _lastFingerprint.hash.isEmpty ||
        fingerprint.distanceTo(_lastFingerprint) >= 12;
    final enoughTime = DateTime.now().difference(_lastCapture) > const Duration(seconds: 2);

    if (!(moved >= 2.0 || (viewChanged && enoughTime))) return false;

    _distance += moved;
    _lastPose = pose;
    _addLandmark(reference.isEmpty ? 'Landmark ${_landmarks.length + 1}' : reference, pose, fingerprint);
    return true;
  }

  void _addLandmark(String reference, Pose pose, FrameFingerprint fingerprint) {
    _landmarks.add(RouteLandmark(
      routeId: id,
      reference: reference,
      sequenceNumber: _landmarks.length,
      x: pose.x,
      y: pose.y,
      heading: pose.heading,
      fingerprint: fingerprint.hash,
    ));
    _lastFingerprint = fingerprint;
    _lastCapture = DateTime.now();
  }

  /// Adds a named landmark at the latest estimated position, which the user can
  /// speak or type ("kitchen door").
  void labelLastLandmark(String name) {
    if (_landmarks.isEmpty) return;
    final last = _landmarks.removeLast();
    _landmarks.add(RouteLandmark(
      routeId: last.routeId,
      reference: name,
      sequenceNumber: last.sequenceNumber,
      x: last.x,
      y: last.y,
      heading: last.heading,
      fingerprint: last.fingerprint,
    ));
  }

  SavedRoute finish({required String name, String startingPoint = ''}) {
    _active = false;
    final now = DateTime.now();
    return SavedRoute(
      id: id,
      name: name.trim().isEmpty ? 'Route ${now.hour}:${now.minute.toString().padLeft(2, '0')}' : name.trim(),
      startingPoint: startingPoint,
      createdAt: _startedAt,
      updatedAt: now,
      distanceMeters: _distance,
      landmarks: List.unmodifiable(_landmarks),
    );
  }

  void discard() {
    _active = false;
    _landmarks.clear();
    _distance = 0;
  }
}
