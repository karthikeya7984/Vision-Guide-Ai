import '../../core/utils/fingerprint.dart';
import '../../core/utils/geometry.dart';
import '../../models/detection.dart';

/// One spoken alert produced by the vision loop.
class VisionAlert {
  const VisionAlert({
    required this.text,
    required this.priority,
    required this.key,
    required this.distanceMeters,
  });

  final String text;
  final ObstaclePriority priority;
  final String key;
  final double distanceMeters;
}

/// Decides which obstacle is announced and how often.
///
/// Rules:
/// * only one alert per evaluation, most urgent first;
/// * the same object in the same part of the frame is not repeated within its
///   cool-down period;
/// * an urgent alert interrupts lower priority speech;
/// * the policy never announces that the path is clear.
class AlertPolicy {
  AlertPolicy({
    this.urgentCooldown = const Duration(seconds: 3),
    this.highCooldown = const Duration(seconds: 6),
    this.mediumCooldown = const Duration(seconds: 10),
    this.lowCooldown = const Duration(seconds: 16),
  });

  final Duration urgentCooldown;
  final Duration highCooldown;
  final Duration mediumCooldown;
  final Duration lowCooldown;

  final Map<String, DateTime> _lastSpoken = {};
  final Map<String, double> _lastDistance = {};

  Duration _cooldownFor(ObstaclePriority priority) {
    switch (priority) {
      case ObstaclePriority.urgent:
        return urgentCooldown;
      case ObstaclePriority.high:
        return highCooldown;
      case ObstaclePriority.medium:
        return mediumCooldown;
      case ObstaclePriority.low:
        return lowCooldown;
    }
  }

  VisionAlert? evaluate(List<Obstacle> obstacles, DateTime now) {
    for (final obstacle in obstacles) {
      if (obstacle.priority == ObstaclePriority.low) continue;
      final key = '${obstacle.label}:${obstacle.zone.name}${_directionSuffix(obstacle)}';
      final last = _lastSpoken[key];
      final cooldown = _cooldownFor(obstacle.priority);
      final closeEnoughToRepeat = last == null || now.difference(last) >= cooldown;
      final distanceChangedALot =
          ((_lastDistance[key] ?? obstacle.distanceMeters) - obstacle.distanceMeters).abs() > 1.2;
      final enoughTimeSinceLast =
          last == null || now.difference(last) > const Duration(milliseconds: 1200);

      if (closeEnoughToRepeat || (distanceChangedALot && enoughTimeSinceLast)) {
        return VisionAlert(
          text: buildAlertText(obstacle),
          priority: obstacle.priority,
          key: key,
          distanceMeters: obstacle.distanceMeters,
        );
      }
    }
    return null;
  }

  void markSpoken(VisionAlert alert, DateTime now) {
    _lastSpoken[alert.key] = now;
    _lastDistance[alert.key] = alert.distanceMeters;
  }

  void reset() {
    _lastSpoken.clear();
    _lastDistance.clear();
  }

  String _directionSuffix(Obstacle obstacle) {
    // Objects at the very edge of the frame are announced less often; small
    // sideways movements must not trigger a new sentence.
    return obstacle.detection.box.centerX < 0.2 || obstacle.detection.box.centerX > 0.8
        ? ':edge'
        : '';
  }
}

String buildAlertText(Obstacle obstacle) {
  final label = _articleFor(obstacle.label);
  final zone = switch (obstacle.zone) {
    HorizontalZone.left => 'on your left',
    HorizontalZone.right => 'on your right',
    HorizontalZone.center => 'directly ahead',
  };

  switch (obstacle.priority) {
    case ObstaclePriority.urgent:
      return 'Stop. $label very close $zone.';
    case ObstaclePriority.high:
      return '$label $zone, ${obstacle.distancePhrase}.';
    case ObstaclePriority.medium:
      return '$label $zone, ${obstacle.distancePhrase}.';
    case ObstaclePriority.low:
      return '$label $zone.';
  }
}

String _articleFor(String label) {
  if (label.isEmpty) return 'Obstacle';
  const vowels = {'a', 'e', 'i', 'o', 'u'};
  final startsWithVowel = vowels.contains(label[0].toLowerCase());
  final formatted = label[0].toUpperCase() + label.substring(1);
  return '${startsWithVowel ? 'An' : 'A'} $formatted';
}

/// Optional spoken summary for the Smart Vision screen. It never reports that
/// an area is safe, only what was detected.
String describeSceneSummary(List<Obstacle> obstacles) {
  if (obstacles.isEmpty) {
    return 'No obstacles were recognised in this frame. Stay alert; the camera does not see everything.';
  }
  final top = obstacles.take(3).map((obstacle) {
    final zone = switch (obstacle.zone) {
      HorizontalZone.left => 'on your left',
      HorizontalZone.right => 'on your right',
      HorizontalZone.center => 'ahead',
    };
    return '${obstacle.label} $zone at ${speakableDistance(obstacle.distanceMeters)}';
  }).join('; ');
  return 'Detected: $top.';
}
