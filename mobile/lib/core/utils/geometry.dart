import 'dart:math' as math;

/// A normalised rectangle in camera image coordinates (0..1 on both axes).
class NormalizedRect {
  const NormalizedRect({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => (right - left).abs();
  double get height => (bottom - top).abs();
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
  double get area => width * height;

  double get aspectRatio => height == 0 ? 0 : width / height;

  double iou(NormalizedRect other) {
    final overlapLeft = math.max(left, other.left);
    final overlapTop = math.max(top, other.top);
    final overlapRight = math.min(right, other.right);
    final overlapBottom = math.min(bottom, other.bottom);
    final overlapWidth = math.max(0.0, overlapRight - overlapLeft);
    final overlapHeight = math.max(0.0, overlapBottom - overlapTop);
    final intersection = overlapWidth * overlapHeight;
    final union = area + other.area - intersection;
    return union <= 0 ? 0 : intersection / union;
  }

  @override
  String toString() =>
      'NormalizedRect(${left.toStringAsFixed(2)}, ${top.toStringAsFixed(2)}, '
      '${right.toStringAsFixed(2)}, ${bottom.toStringAsFixed(2)})';
}

/// Horizontal third of the frame in which an object appears.
enum HorizontalZone { left, center, right }

HorizontalZone zoneForCenterX(double centerX) {
  if (centerX < 1 / 3) return HorizontalZone.left;
  if (centerX > 2 / 3) return HorizontalZone.right;
  return HorizontalZone.center;
}

/// Maps a letterboxed model coordinate back to the original image.
NormalizedRect unletterbox({
  required double x1,
  required double y1,
  required double x2,
  required double y2,
  required double scale,
  required double padX,
  required double padY,
  required int imageWidth,
  required int imageHeight,
}) {
  final left = ((x1 - padX) / scale).clamp(0.0, imageWidth.toDouble());
  final top = ((y1 - padY) / scale).clamp(0.0, imageHeight.toDouble());
  final right = ((x2 - padX) / scale).clamp(0.0, imageWidth.toDouble());
  final bottom = ((y2 - padY) / scale).clamp(0.0, imageHeight.toDouble());
  return NormalizedRect(
    left: left / imageWidth,
    top: top / imageHeight,
    right: right / imageWidth,
    bottom: bottom / imageHeight,
  );
}

/// Geometry of one letterbox resize: scale plus padding in pixels.
class LetterboxResult {
  const LetterboxResult({required this.scale, required this.padX, required this.padY});

  final double scale;
  final double padX;
  final double padY;
}

LetterboxResult letterboxGeometry({
  required int imageWidth,
  required int imageHeight,
  required int inputSize,
}) {
  final scale = math.min(inputSize / imageWidth, inputSize / imageHeight);
  final padX = (inputSize - imageWidth * scale) / 2;
  final padY = (inputSize - imageHeight * scale) / 2;
  return LetterboxResult(scale: scale, padX: padX, padY: padY);
}

/// Bearing from one point to another in a local metric frame (x east, y north).
double bearingDegrees({required double fromX, required double fromY, required double toX, required double toY}) {
  final radians = math.atan2(toX - fromX, toY - fromY);
  return (radians * 180 / math.pi + 360) % 360;
}

/// Shortest signed difference between two headings, in the range -180..180.
double angleDifference(double a, double b) {
  var difference = (a - b) % 360;
  if (difference > 180) difference -= 360;
  if (difference < -180) difference += 360;
  return difference;
}

double degreesToRadians(double value) => value * math.pi / 180;
