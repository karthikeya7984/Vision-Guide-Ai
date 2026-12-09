import '../core/utils/fingerprint.dart';
import '../core/utils/geometry.dart';

/// One detected object from the object detection model.
class Detection {
  const Detection({
    required this.label,
    required this.classId,
    required this.confidence,
    required this.box,
    this.trackId,
  });

  final String label;
  final int classId;
  final double confidence;
  final NormalizedRect box;
  final int? trackId;

  Detection copyWith({int? trackId}) => Detection(
        label: label,
        classId: classId,
        confidence: confidence,
        box: box,
        trackId: trackId,
      );

  HorizontalZone get zone => zoneForCenterX(box.centerX);

  @override
  String toString() => '$label ${(confidence * 100).round()}% at $box';
}

/// A detection enriched with estimated distance and threat information.
class Obstacle {
  const Obstacle({
    required this.detection,
    required this.distanceMeters,
    required this.priority,
    required this.isApproximate,
  });

  final Detection detection;
  final double distanceMeters;
  final ObstaclePriority priority;
  final bool isApproximate;

  String get label => detection.label;
  HorizontalZone get zone => detection.zone;

  String get distancePhrase => speakableDistance(distanceMeters);
}

enum ObstaclePriority { urgent, high, medium, low }

extension ObstaclePriorityX on ObstaclePriority {
  String get spokenWord {
    switch (this) {
      case ObstaclePriority.urgent:
        return 'very close';
      case ObstaclePriority.high:
        return 'close';
      case ObstaclePriority.medium:
        return 'nearby';
      case ObstaclePriority.low:
        return 'far';
    }
  }

  int get rank {
    switch (this) {
      case ObstaclePriority.urgent:
        return 3;
      case ObstaclePriority.high:
        return 2;
      case ObstaclePriority.medium:
        return 1;
      case ObstaclePriority.low:
        return 0;
    }
  }
}
