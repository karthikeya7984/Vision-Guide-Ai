import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:visionguide_ai/core/utils/geometry.dart';
import 'package:visionguide_ai/models/detection.dart';
import 'package:visionguide_ai/services/vision/yolo_postprocess.dart';

Float32List _output({required int anchors, required int attributes}) =>
    Float32List(anchors * attributes);

void main() {
  group('decodeYoloOutput', () {
    test('decodes a channels-first [1,84,N] tensor and maps the box', () {
      const labels = ['person', 'bicycle'];
      // 84 attributes, 2 anchors, laid out as [1, 84, 2].
      final output = _output(anchors: 2, attributes: 84);
      for (var anchor = 0; anchor < 2; anchor++) {
        output[0 * 2 + anchor] = 320; // cx
        output[1 * 2 + anchor] = 320; // cy
        output[2 * 2 + anchor] = 100; // width
        output[3 * 2 + anchor] = 200; // height
      }
      // First anchor: person with high score. Second: low score.
      output[4 * 2 + 0] = 0.9;
      output[4 * 2 + 1] = 0.1;

      final detections = decodeYoloOutput(
        output: output,
        shape: const [1, 84, 2],
        labels: labels,
        imageWidth: 640,
        imageHeight: 640,
        inputSize: 640,
        confidenceThreshold: 0.35,
        iouThreshold: 0.45,
      );

      expect(detections, hasLength(1));
      final detection = detections.first;
      expect(detection.label, 'person');
      expect(detection.confidence, closeTo(0.9, 0.001));
      expect(detection.box.centerX, closeTo(0.5, 0.01));
      expect(detection.box.centerY, closeTo(0.5, 0.01));
      expect(detection.box.width, closeTo(100 / 640, 0.02));
      expect(detection.box.height, closeTo(200 / 640, 0.02));
    });

    test('decodes a channels-last [1,N,84] tensor', () {
      const labels = ['chair'];
      final output = _output(anchors: 2, attributes: 5);
      // channels last layout is detected when shape[1] != attributes (5 != 4+1? equal!)
      // Use 84 attributes so the layout test is explicit.
      final full = _output(anchors: 2, attributes: 84);
      full[0] = 320; // cx anchor 0
      full[1] = 320; // cy
      full[2] = 40; // w
      full[3] = 40; // h
      full[4] = 0.8; // chair score
      final detections = decodeYoloOutput(
        output: full,
        shape: const [1, 2, 84],
        labels: labels,
        imageWidth: 640,
        imageHeight: 640,
        inputSize: 640,
        confidenceThreshold: 0.35,
        iouThreshold: 0.45,
      );
      expect(output.length, isNot(0));
      expect(detections, hasLength(1));
      expect(detections.first.label, 'chair');
    });

    test('applies letterbox padding for a non square frame', () {
      const labels = ['person'];
      final output = _output(anchors: 1, attributes: 84);
      // The 640x640 input contains a 640x360 letterboxed 1280x720 frame.
      output[0] = 320;
      output[1] = 320;
      output[2] = 64;
      output[3] = 64;
      output[4] = 0.95;

      final detections = decodeYoloOutput(
        output: output,
        shape: const [1, 84, 1],
        labels: labels,
        imageWidth: 1280,
        imageHeight: 720,
        inputSize: 640,
        confidenceThreshold: 0.35,
        iouThreshold: 0.45,
      );
      expect(detections, hasLength(1));
      expect(detections.first.box.centerX, closeTo(0.5, 0.02));
      expect(detections.first.box.centerY, closeTo(0.5, 0.02));
    });

    test('normalised coordinates are scaled to the input size', () {
      const labels = ['person'];
      final output = _output(anchors: 1, attributes: 84);
      output[0] = 0.5;
      output[1] = 0.5;
      output[2] = 0.25;
      output[3] = 0.5;
      output[4] = 0.8;

      final detections = decodeYoloOutput(
        output: output,
        shape: const [1, 84, 1],
        labels: labels,
        imageWidth: 640,
        imageHeight: 640,
        inputSize: 640,
        confidenceThreshold: 0.35,
        iouThreshold: 0.45,
      );
      expect(detections.single.box.width, closeTo(0.25, 0.02));
      expect(detections.single.box.height, closeTo(0.5, 0.02));
    });
  });

  test('nonMaxSuppression keeps the most confident overlapping box', () {
    Detection detection(String label, int id, double x, double confidence) => Detection(
          label: label,
          classId: id,
          confidence: confidence,
          box: NormalizedRect(left: x, top: 0.2, right: x + 0.3, bottom: 0.8),
        );

    final kept = nonMaxSuppression(
      [detection('chair', 1, 0.1, 0.9), detection('chair', 1, 0.12, 0.6)],
      iouThreshold: 0.4,
    );
    expect(kept, hasLength(1));
    expect(kept.first.confidence, 0.9);
  });

  test('estimateFocalPx returns a plausible focal length', () {
    final focal = estimateFocalPx(1280);
    expect(focal, greaterThan(900));
    expect(focal, lessThan(1400));
  });
}
