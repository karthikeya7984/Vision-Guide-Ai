import 'dart:math' as math;

import '../../models/detection.dart';
import '../../core/utils/geometry.dart';

/// Real world heights used by the pinhole distance estimate.
class ObjectDimensions {
  const ObjectDimensions._();

  static const Map<String, double> heights = {
    'person': 1.7,
    'chair': 0.9,
    'dining table': 0.75,
    'table': 0.75,
    'bench': 0.85,
    'couch': 0.85,
    'bed': 0.6,
    'door': 2.0,
    'car': 1.5,
    'truck': 3.0,
    'bus': 3.2,
    'motorcycle': 1.1,
    'bicycle': 1.0,
    'dog': 0.5,
    'cat': 0.3,
    'backpack': 0.5,
    'handbag': 0.3,
    'suitcase': 0.6,
    'bottle': 0.25,
    'cup': 0.12,
    'potted plant': 0.8,
    'tv': 0.7,
    'laptop': 0.3,
    'book': 0.25,
    'stop sign': 0.75,
    'umbrella': 0.9,
  };

  static double heightFor(String label) => heights[label] ?? 0.8;
}

class DistanceEstimate {
  const DistanceEstimate({required this.meters, required this.isApproximate});

  final double meters;
  final bool isApproximate;
}

/// Distance from the camera.
///
/// Two independent estimates are combined and the closer one is kept, because
/// a missed obstacle is worse than a cautious warning:
/// 1. pinhole model with an assumed real height for the object class;
/// 2. ground plane model that uses where the object touches the floor.
///
/// The result is an approximation. It is not a depth sensor measurement and the
/// app must never present it as exact.
DistanceEstimate estimateDistance({
  required NormalizedRect box,
  required String label,
  required double focalPx,
  required int frameHeight,
  double cameraHeightMeters = 1.35,
}) {
  final boxHeightPx = math.max(1.0, box.height * frameHeight);
  final objectHeight = ObjectDimensions.heightFor(label);
  final pinhole = objectHeight * focalPx / boxHeightPx;

  final bottomPx = box.bottom * frameHeight;
  final horizonPx = frameHeight * 0.5;
  double groundPlane = double.infinity;
  if (bottomPx > horizonPx + 1) {
    groundPlane = cameraHeightMeters * focalPx / (bottomPx - horizonPx);
  }

  final meters = math.min(pinhole, groundPlane).clamp(0.3, 20.0);
  return DistanceEstimate(meters: meters, isApproximate: true);
}

/// Adds priority information to detections.
List<Obstacle> analyzeObstacles(
  List<Detection> detections, {
  required double focalPx,
  required int frameWidth,
  required int frameHeight,
}) {
  final obstacles = <Obstacle>[];
  for (final detection in detections) {
    final estimate = estimateDistance(
      box: detection.box,
      label: detection.label,
      focalPx: focalPx,
      frameHeight: frameHeight,
    );
    obstacles.add(Obstacle(
      detection: detection,
      distanceMeters: estimate.meters,
      priority: _priorityFor(detection, estimate.meters),
      isApproximate: estimate.isApproximate,
    ));
  }
  obstacles.sort((a, b) {
    final priority = b.priority.rank.compareTo(a.priority.rank);
    if (priority != 0) return priority;
    return a.distanceMeters.compareTo(b.distanceMeters);
  });
  return obstacles;
}

ObstaclePriority _priorityFor(Detection detection, double meters) {
  final isHazard = const {'person', 'car', 'truck', 'bus', 'motorcycle', 'bicycle'}
      .contains(detection.label);
  final inPath = detection.box.centerX > 0.25 && detection.box.centerX < 0.75;

  if (meters < 1.0 && (inPath || detection.box.area > 0.18)) {
    return ObstaclePriority.urgent;
  }
  if (meters < 0.8) return ObstaclePriority.urgent;
  if (meters < 2.3 && (inPath || isHazard)) return ObstaclePriority.high;
  if (meters < 2.0) return ObstaclePriority.high;
  if (meters < 4.5) return ObstaclePriority.medium;
  return ObstaclePriority.low;
}
