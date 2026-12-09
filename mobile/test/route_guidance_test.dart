import 'package:flutter_test/flutter_test.dart';
import 'package:visionguide_ai/core/utils/fingerprint.dart';
import 'package:visionguide_ai/models/route_model.dart';
import 'package:visionguide_ai/services/navigation/localization_engine.dart';
import 'package:visionguide_ai/services/navigation/route_guidance.dart';

SavedRoute _route() {
  final now = DateTime(2026, 1, 1);
  return SavedRoute(
    id: 'r1',
    name: 'Test route',
    startingPoint: 'Kitchen',
    createdAt: now,
    updatedAt: now,
    distanceMeters: 8,
    landmarks: const [
      RouteLandmark(
        routeId: 'r1',
        reference: 'Start point',
        sequenceNumber: 0,
        x: 0,
        y: 0,
        heading: 0,
        fingerprint: '0000000000000000',
      ),
      RouteLandmark(
        routeId: 'r1',
        reference: 'Door',
        sequenceNumber: 1,
        x: 0,
        y: 4,
        heading: 0,
        fingerprint: 'ffffffffffffffff',
      ),
    ],
  );
}

void main() {
  group('findLandmarkMatch', () {
    test('matches an identical fingerprint', () {
      final match = findLandmarkMatch(
        _route().landmarks,
        const FrameFingerprint(hash: 'ffffffffffffffff', brightness: 120),
      );
      expect(match, isNotNull);
      expect(match!.index, 1);
      expect(match.similarity, 1.0);
    });

    test('rejects a very different view', () {
      final match = findLandmarkMatch(
        _route().landmarks,
        const FrameFingerprint(hash: '0f0f0f0f0f0f0f0f', brightness: 40),
      );
      expect(match, isNull);
    });

    test('empty fingerprints are ignored', () {
      final route = _route().copyWith(landmarks: [
        const RouteLandmark(
          routeId: 'r1',
          reference: 'No fingerprint',
          sequenceNumber: 0,
          x: 0,
          y: 0,
          heading: 0,
          fingerprint: '',
        )
      ]);
      expect(findLandmarkMatch(route.landmarks, const FrameFingerprint(hash: '0', brightness: 1)), isNull);
    });
  });

  group('buildReturnGuidance', () {
    test('asks the user to scan when no landmark matches', () {
      final result = buildReturnGuidance(
        pose: const Pose(x: 0, y: 3, heading: 0, confidence: 0.3),
        route: _route(),
        match: null,
      );
      expect(result.text.toLowerCase(), contains('cannot see a saved landmark'));
      expect(result.confidence, lessThan(0.5));
      expect(result.hasLandmarkMatch, isFalse);
    });

    test('guides towards the start with a matched landmark', () {
      final match = const LandmarkMatch(
        index: 1,
        similarity: 0.9,
        landmark: RouteLandmark(
          routeId: 'r1',
          reference: 'Door',
          sequenceNumber: 1,
          x: 0,
          y: 4,
          heading: 0,
          fingerprint: 'ffffffffffffffff',
        ),
      );
      final result = buildReturnGuidance(
        pose: const Pose(x: 0, y: 4, heading: 0, confidence: 0.8),
        route: _route(),
        match: match,
      );
      expect(result.hasLandmarkMatch, isTrue);
      expect(result.confidence, greaterThan(0.5));
      expect(result.text, contains('Turn around'));
      expect(result.distanceToTargetMeters, closeTo(4, 0.1));
    });

    test('reports a route deviation above four meters', () {
      final match = const LandmarkMatch(
        index: 1,
        similarity: 0.9,
        landmark: RouteLandmark(
          routeId: 'r1',
          reference: 'Door',
          sequenceNumber: 1,
          x: 0,
          y: 4,
          heading: 0,
          fingerprint: 'ffffffffffffffff',
        ),
      );
      final result = buildReturnGuidance(
        pose: const Pose(x: 8, y: 4, heading: 90, confidence: 0.7),
        route: _route(),
        match: match,
      );
      expect(result.deviationMeters, greaterThan(4));
      expect(result.text, contains('away from the recorded path'));
    });

    test('a route without landmarks reports low confidence instead of guessing', () {
      final route = _route().copyWith(landmarks: const []);
      final result = buildReturnGuidance(
        pose: const Pose(x: 1, y: 1, heading: 0, confidence: 0.9),
        route: route,
        match: null,
      );
      expect(result.confidence, lessThan(0.2));
      expect(result.text, contains('no saved landmarks'));
    });
  });
}
