import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/utils/geometry.dart';
import '../../models/detection.dart';

/// Pure post-processing for YOLOv8 TFLite output. Kept separate from the
/// interpreter so that it can be tested on a desktop machine.
///
/// Supported output layouts:
/// * `[1, 84, 8400]` (channels first, Ultralytics default)
/// * `[1, 8400, 84]` (channels last)
///
/// The first four values of each anchor are `cx, cy, width, height`, the
/// remaining 80 values are class scores (sigmoid already applied).
List<Detection> decodeYoloOutput({
  required Float32List output,
  required List<int> shape,
  required List<String> labels,
  required int imageWidth,
  required int imageHeight,
  required int inputSize,
  required double confidenceThreshold,
  required double iouThreshold,
}) {
  if (shape.length < 3) return const [];
  final attributes = labels.length + 4;

  final channelsFirst = shape[1] == attributes;
  final anchors = channelsFirst ? shape[2] : shape[1];
  if (anchors <= 0) return const [];

  var coordinatesAreNormalized = true;
  final candidates = <Detection>[];

  for (var anchor = 0; anchor < anchors; anchor++) {
    double value(int attribute) => channelsFirst
        ? output[attribute * anchors + anchor]
        : output[anchor * attributes + attribute];

    var bestScore = 0.0;
    var bestClass = -1;
    for (var classIndex = 0; classIndex < labels.length; classIndex++) {
      final score = value(4 + classIndex);
      if (score > bestScore) {
        bestScore = score;
        bestClass = classIndex;
      }
    }
    if (bestClass < 0 || bestScore < confidenceThreshold) continue;

    final cx = value(0);
    final cy = value(1);
    final width = value(2);
    final height = value(3);
    if (cx > 1.5 || cy > 1.5 || width > 1.5 || height > 1.5) {
      coordinatesAreNormalized = false;
    }

    final x1 = cx - width / 2;
    final y1 = cy - height / 2;
    final x2 = cx + width / 2;
    final y2 = cy + height / 2;

    if (x2 <= 0 || y2 <= 0 || x1 >= inputSize || y1 >= inputSize) continue;

    candidates.add(Detection(
      label: labels[bestClass],
      classId: bestClass,
      confidence: bestScore,
      box: NormalizedRect(left: x1, top: y1, right: x2, bottom: y2),
    ));
  }

  if (candidates.isEmpty) return const [];

  final geometry = letterboxGeometry(
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    inputSize: inputSize,
  );

  final scaleToInput = coordinatesAreNormalized ? inputSize.toDouble() : 1.0;
  final mapped = candidates.map((candidate) {
    final box = candidate.box;
    final normalized = unletterbox(
      x1: box.left * scaleToInput,
      y1: box.top * scaleToInput,
      x2: box.right * scaleToInput,
      y2: box.bottom * scaleToInput,
      scale: geometry.scale,
      padX: geometry.padX,
      padY: geometry.padY,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
    );
    return Detection(
      label: candidate.label,
      classId: candidate.classId,
      confidence: candidate.confidence,
      box: normalized,
    );
  }).where((detection) => detection.box.width > 0.01 && detection.box.height > 0.01).toList();

  return nonMaxSuppression(mapped, iouThreshold: iouThreshold);
}

/// Class-wise non maximum suppression.
List<Detection> nonMaxSuppression(
  List<Detection> detections, {
  required double iouThreshold,
  int maxDetections = 25,
}) {
  final byClass = <int, List<Detection>>{};
  for (final detection in detections) {
    byClass.putIfAbsent(detection.classId, () => []).add(detection);
  }

  final kept = <Detection>[];
  for (final group in byClass.values) {
    group.sort((a, b) => b.confidence.compareTo(a.confidence));
    final selected = <Detection>[];
    for (final candidate in group) {
      var overlaps = false;
      for (final chosen in selected) {
        if (candidate.box.iou(chosen.box) > iouThreshold) {
          overlaps = true;
          break;
        }
      }
      if (!overlaps) selected.add(candidate);
    }
    kept.addAll(selected);
  }

  kept.sort((a, b) => b.confidence.compareTo(a.confidence));
  return kept.take(maxDetections).toList();
}

/// Approximate focal length in pixels from the horizontal field of view.
double estimateFocalPx(int frameWidth, {double horizontalFovDegrees = 65}) {
  final halfAngle = degreesToRadians(horizontalFovDegrees) / 2;
  return (frameWidth / 2) / math.tan(halfAngle);
}
