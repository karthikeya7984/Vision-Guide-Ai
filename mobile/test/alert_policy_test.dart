import 'package:flutter_test/flutter_test.dart';
import 'package:visionguide_ai/core/utils/geometry.dart';
import 'package:visionguide_ai/models/detection.dart';
import 'package:visionguide_ai/services/vision/alert_policy.dart';
import 'package:visionguide_ai/services/vision/distance_estimator.dart';

Detection _person({required double centerX, required double width, required double height}) =>
    Detection(
      label: 'person',
      classId: 0,
      confidence: 0.9,
      box: NormalizedRect(
        left: centerX - width / 2,
        top: 0.9 - height,
        right: centerX + width / 2,
        bottom: 0.9,
      ),
    );

void main() {
  group('distance and priority', () {
    test('a large person in the middle is urgent', () {
      final obstacles = analyzeObstacles(
        [_person(centerX: 0.5, width: 0.7, height: 0.95)],
        focalPx: 1000,
        frameWidth: 640,
        frameHeight: 480,
      );
      expect(obstacles, hasLength(1));
      expect(obstacles.first.priority, ObstaclePriority.urgent);
      expect(obstacles.first.distanceMeters, lessThan(1.2));
    });

    test('a small object far to the side is low priority', () {
      final obstacles = analyzeObstacles(
        [_person(centerX: 0.05, width: 0.02, height: 0.05)],
        focalPx: 1000,
        frameWidth: 640,
        frameHeight: 480,
      );
      expect(obstacles.first.priority, ObstaclePriority.low);
    });

    test('empty detections never produce a "safe" claim', () {
      final text = describeSceneSummary(const []);
      expect(text.toLowerCase(), contains('no obstacles'));
      expect(text.toLowerCase(), contains('does not see everything'));
      expect(text.toLowerCase(), isNot(contains('safe')));
    });
  });

  group('spoken alerts', () {
    test('urgent alert starts with stop', () {
      final obstacles = analyzeObstacles(
        [_person(centerX: 0.5, width: 0.7, height: 0.95)],
        focalPx: 1000,
        frameWidth: 640,
        frameHeight: 480,
      );
      final text = buildAlertText(obstacles.first);
      expect(text, startsWith('Stop.'));
      expect(text.toLowerCase(), contains('very close'));
    });

    test('side alert says on your right', () {
      final obstacles = analyzeObstacles(
        [
          Detection(
            label: 'chair',
            classId: 56,
            confidence: 0.8,
            box: const NormalizedRect(left: 0.75, top: 0.5, right: 0.95, bottom: 0.95),
          )
        ],
        focalPx: 1000,
        frameWidth: 640,
        frameHeight: 480,
      );
      expect(buildAlertText(obstacles.first), contains('on your right'));
    });

    test('the same obstacle is not repeated inside the cool-down', () {
      final obstacles = analyzeObstacles(
        [_person(centerX: 0.5, width: 0.4, height: 0.6)],
        focalPx: 1000,
        frameWidth: 640,
        frameHeight: 480,
      );
      final policy = AlertPolicy();
      final start = DateTime(2026, 1, 1, 10);
      final first = policy.evaluate(obstacles, start);
      expect(first, isNotNull);
      policy.markSpoken(first!, start);

      final second = policy.evaluate(obstacles, start.add(const Duration(seconds: 1)));
      expect(second, isNull);

      final later = policy.evaluate(obstacles, start.add(const Duration(seconds: 20)));
      expect(later, isNotNull);
    });

    test('an urgent alert is not blocked by a medium one', () {
      final policy = AlertPolicy();
      final start = DateTime(2026, 1, 1, 10);
      final medium = analyzeObstacles(
        [
          Detection(
            label: 'chair',
            classId: 56,
            confidence: 0.8,
            box: const NormalizedRect(left: 0.1, top: 0.65, right: 0.2, bottom: 0.8),
          )
        ],
        focalPx: 1000,
        frameWidth: 640,
        frameHeight: 480,
      );
      final urgent = analyzeObstacles(
        [_person(centerX: 0.5, width: 0.8, height: 1.0)],
        focalPx: 1000,
        frameWidth: 640,
        frameHeight: 480,
      );
      final alert = policy.evaluate([...medium, ...urgent], start);
      expect(alert, isNotNull);
      expect(alert!.priority, ObstaclePriority.urgent);
    });
  });
}
