import 'dart:math' as math;

import '../../core/utils/fingerprint.dart';
import '../../core/utils/geometry.dart';
import '../../models/route_model.dart';
import 'localization_engine.dart';

class LandmarkMatch {
  const LandmarkMatch({required this.index, required this.similarity, required this.landmark});

  final int index;
  final double similarity;
  final RouteLandmark landmark;
}

/// Finds the saved landmark that best matches the current camera fingerprint.
LandmarkMatch? findLandmarkMatch(
  List<RouteLandmark> landmarks,
  FrameFingerprint fingerprint, {
  int maxHammingDistance = 18,
}) {
  if (landmarks.isEmpty || fingerprint.hash == '0') return null;
  LandmarkMatch? best;
  for (var index = 0; index < landmarks.length; index++) {
    final landmark = landmarks[index];
    if (landmark.fingerprint.isEmpty) continue;
    final distance = hammingDistance(landmark.fingerprint, fingerprint.hash);
    if (distance > maxHammingDistance) continue;
    final similarity = similarityScore(distance);
    if (best == null || similarity > best.similarity) {
      best = LandmarkMatch(index: index, similarity: similarity, landmark: landmark);
    }
  }
  return best;
}

class GuidanceResult {
  const GuidanceResult({
    required this.text,
    required this.confidence,
    required this.deviationMeters,
    required this.distanceToTargetMeters,
    required this.hasLandmarkMatch,
    required this.progressPercent,
  });

  final String text;
  final double confidence;
  final double deviationMeters;
  final double distanceToTargetMeters;
  final bool hasLandmarkMatch;
  final double progressPercent;

  bool get isConfident => confidence >= 0.5;
}

/// Builds a spoken instruction that leads the user back to a recorded start
/// point. The instruction is deliberately conservative: without a landmark
/// match it tells the user that confidence is low instead of guessing.
GuidanceResult buildReturnGuidance({
  required Pose pose,
  required SavedRoute route,
  LandmarkMatch? match,
  double assumedConfidence = 0.35,
}) {
  final landmarks = route.landmarks;
  if (landmarks.isEmpty) {
    final distance = math.sqrt(pose.x * pose.x + pose.y * pose.y);
    return GuidanceResult(
      text:
          'This route has no saved landmarks, so I cannot check your position. '
          'Move slowly and use your cane as usual.',
      confidence: 0.1,
      deviationMeters: 0,
      distanceToTargetMeters: distance,
      hasLandmarkMatch: false,
      progressPercent: 0,
    );
  }

  final deviation = _distanceToRoute(pose, landmarks);
  final progress = match == null
      ? 0.0
      : ((1 - match.index / math.max(1, landmarks.length - 1)) * 100).clamp(0.0, 100.0);

  if (match == null) {
    final distance = math.sqrt(pose.x * pose.x + pose.y * pose.y);
    return GuidanceResult(
      text:
          'I cannot see a saved landmark, so my position estimate is uncertain. '
          'The start is about ${_directionToStart(pose)} of you. '
          'About ${speakableDistance(distance)} to the start. Scan slowly to the left and right.',
      confidence: (assumedConfidence * 0.6).clamp(0.05, 0.4),
      deviationMeters: deviation,
      distanceToTargetMeters: distance,
      hasLandmarkMatch: false,
      progressPercent: 0,
    );
  }

  final targetIndex = match.index <= 0 ? -1 : match.index - 1;
  final targetX = targetIndex < 0 ? 0.0 : landmarks[targetIndex].x;
  final targetY = targetIndex < 0 ? 0.0 : landmarks[targetIndex].y;
  final distance = math.sqrt(math.pow(targetX - pose.x, 2) + math.pow(targetY - pose.y, 2));
  final bearing = bearingDegrees(fromX: pose.x, fromY: pose.y, toX: targetX, toY: targetY);
  final turn = _directionLabel(bearing, pose.heading);
  final confidence = (0.65 * match.similarity + 0.35 * pose.confidence).clamp(0.0, 0.95);

  final offRouteWarning = deviation > 4
      ? ' You may be away from the recorded path. Move carefully.'
      : '';

  return GuidanceResult(
    text: '$turn for ${speakableDistance(distance)} to the start.$offRouteWarning',
    confidence: confidence,
    deviationMeters: deviation,
    distanceToTargetMeters: distance,
    hasLandmarkMatch: true,
    progressPercent: progress,
  );
}

String _directionLabel(double bearing, double heading) {
  final delta = angleDifference(bearing, heading);
  final absolute = delta.abs();
  if (absolute <= 20) return 'Continue straight';
  if (absolute <= 55) return delta > 0 ? 'Bear slightly right' : 'Bear slightly left';
  if (absolute <= 130) return delta > 0 ? 'Turn right' : 'Turn left';
  return 'Turn around';
}

String _directionToStart(Pose pose) {
  final bearing = bearingDegrees(fromX: pose.x, fromY: pose.y, toX: 0, toY: 0);
  return compassLabel(bearing);
}

double _distanceToRoute(Pose pose, List<RouteLandmark> landmarks) {
  if (landmarks.isEmpty) return 0;
  if (landmarks.length == 1) {
    return math.sqrt(
      math.pow(pose.x - landmarks.first.x, 2) + math.pow(pose.y - landmarks.first.y, 2),
    );
  }
  var best = double.infinity;
  for (var i = 0; i < landmarks.length - 1; i++) {
    final distance = _distanceToSegment(
      pose.x,
      pose.y,
      landmarks[i].x,
      landmarks[i].y,
      landmarks[i + 1].x,
      landmarks[i + 1].y,
    );
    if (distance < best) best = distance;
  }
  return best;
}

double _distanceToSegment(
  double px,
  double py,
  double ax,
  double ay,
  double bx,
  double by,
) {
  final dx = bx - ax;
  final dy = by - ay;
  final lengthSquared = dx * dx + dy * dy;
  if (lengthSquared == 0) {
    return math.sqrt(math.pow(px - ax, 2) + math.pow(py - ay, 2));
  }
  final t = (((px - ax) * dx + (py - ay) * dy) / lengthSquared).clamp(0.0, 1.0);
  final closestX = ax + t * dx;
  final closestY = ay + t * dy;
  return math.sqrt(math.pow(px - closestX, 2) + math.pow(py - closestY, 2));
}
