import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Difference hash (dHash) of a camera frame. This is a compact, privacy safe
/// representation of a visual landmark: no image is stored, only a 64 bit
/// fingerprint and the average brightness.
class FrameFingerprint {
  const FrameFingerprint({required this.hash, required this.brightness});

  /// 64 bit hash as an unsigned hexadecimal string.
  final String hash;
  final double brightness;

  /// Hamming distance to another fingerprint (0 = identical, 64 = no similarity).
  int distanceTo(FrameFingerprint other) => hammingDistance(hash, other.hash);

  bool isSimilarTo(FrameFingerprint other, {int threshold = 16}) =>
      distanceTo(other) <= threshold;

  Map<String, Object> toJson() => {'hash': hash, 'brightness': brightness};

  static FrameFingerprint fromJson(Map<String, Object?> json) => FrameFingerprint(
        hash: json['hash'] as String? ?? '',
        brightness: (json['brightness'] as num?)?.toDouble() ?? 0,
      );

  static const FrameFingerprint empty = FrameFingerprint(hash: '0', brightness: 0);
}

/// Compute a 9x8 luminance grid from RGBA pixels and compare neighbouring
/// pixels, which gives 64 bits insensitive to small lighting changes.
FrameFingerprint fingerprintFromRgba(Uint8List rgba, int width, int height) {
  if (width < 9 || height < 8) return FrameFingerprint.empty;

  const gridWidth = 9;
  const gridHeight = 8;
  final luminance = List<double>.filled(gridWidth * gridHeight, 0);
  final cellPixelCount = List<int>.filled(gridWidth * gridHeight, 0);

  for (var y = 0; y < height; y += 2) {
    final cellY = (y * gridHeight ~/ height).clamp(0, gridHeight - 1);
    for (var x = 0; x < width; x += 2) {
      final offset = (y * width + x) * 4;
      if (offset + 2 >= rgba.length) continue;
      // Rec. 601 luminance.
      final value = 0.299 * rgba[offset] + 0.587 * rgba[offset + 1] + 0.114 * rgba[offset + 2];
      final cellX = (x * gridWidth ~/ width).clamp(0, gridWidth - 1);
      final index = cellY * gridWidth + cellX;
      luminance[index] += value;
      cellPixelCount[index] += 1;
    }
  }

  var sum = 0.0;
  for (var i = 0; i < luminance.length; i++) {
    if (cellPixelCount[i] > 0) luminance[i] /= cellPixelCount[i];
    sum += luminance[i];
  }
  final average = sum / luminance.length;

  var hash = 0;
  for (var y = 0; y < gridHeight; y++) {
    for (var x = 0; x < gridWidth - 1; x++) {
      final left = luminance[y * gridWidth + x];
      final right = luminance[y * gridWidth + x + 1];
      hash = (hash << 1) | (left > right ? 1 : 0);
    }
  }

  return FrameFingerprint(
    hash: hash.toUnsigned(64).toRadixString(16).padLeft(16, '0'),
    brightness: average,
  );
}

/// Same as [fingerprintFromRgba] but for tightly packed RGB bytes.
FrameFingerprint fingerprintFromRgb(Uint8List rgb, int width, int height) {
  if (width < 9 || height < 8) return FrameFingerprint.empty;

  const gridWidth = 9;
  const gridHeight = 8;
  final luminance = List<double>.filled(gridWidth * gridHeight, 0);
  final counts = List<int>.filled(gridWidth * gridHeight, 0);

  for (var y = 0; y < height; y += 2) {
    final cellY = (y * gridHeight ~/ height).clamp(0, gridHeight - 1);
    for (var x = 0; x < width; x += 2) {
      final offset = (y * width + x) * 3;
      if (offset + 2 >= rgb.length) continue;
      final value = 0.299 * rgb[offset] + 0.587 * rgb[offset + 1] + 0.114 * rgb[offset + 2];
      final cellX = (x * gridWidth ~/ width).clamp(0, gridWidth - 1);
      luminance[cellY * gridWidth + cellX] += value;
      counts[cellY * gridWidth + cellX] += 1;
    }
  }

  var sum = 0.0;
  for (var i = 0; i < luminance.length; i++) {
    if (counts[i] > 0) luminance[i] /= counts[i];
    sum += luminance[i];
  }
  final average = sum / luminance.length;

  var hash = 0;
  for (var y = 0; y < gridHeight; y++) {
    for (var x = 0; x < gridWidth - 1; x++) {
      hash = (hash << 1) | (luminance[y * gridWidth + x] > luminance[y * gridWidth + x + 1] ? 1 : 0);
    }
  }
  return FrameFingerprint(
    hash: hash.toUnsigned(64).toRadixString(16).padLeft(16, '0'),
    brightness: average,
  );
}

int hammingDistance(String a, String b) {
  if (a.isEmpty || b.isEmpty) return 64;
  final valueA = int.tryParse(a, radix: 16) ?? 0;
  final valueB = int.tryParse(b, radix: 16) ?? 0;
  var xor = valueA ^ valueB;
  var count = 0;
  while (xor != 0) {
    count += xor & 1;
    xor >>= 1;
  }
  return count;
}

/// Normalised matching score in 0..1 from a hamming distance.
double similarityScore(int hamming) => (1 - hamming / 64).clamp(0.0, 1.0);

/// Capture the current preview as an RGBA byte buffer, downscaled by the
/// hardware renderer. The UI overlay is not included (it is a separate layer).
Future<FrameFingerprint> fingerprintFromImage(ui.Image image) async {
  final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (byteData == null) return FrameFingerprint.empty;
  return fingerprintFromRgba(
    byteData.buffer.asUint8List(),
    image.width,
    image.height,
  );
}

/// Small helper for tests and for averaging repeated fingerprints.
double fingerprintSimilarityPercent(FrameFingerprint a, FrameFingerprint b) =>
    similarityScore(a.distanceTo(b)) * 100;

/// Average hash of a route: helps report "same place" without keeping images.
String averageHashOf(List<FrameFingerprint> fingerprints) {
  if (fingerprints.isEmpty) return '0';
  final values = List<int>.filled(16, 0);
  for (final fingerprint in fingerprints) {
    final parsed = int.tryParse(fingerprint.hash, radix: 16) ?? 0;
    for (var bit = 0; bit < 64; bit++) {
      if ((parsed >> bit) & 1 == 1) {
        final index = bit ~/ 4;
        values[index] += 1 << (bit % 4);
      }
    }
  }
  final half = fingerprints.length / 2;
  final buffer = StringBuffer();
  for (final value in values) {
    buffer.write((value > half ? value : 0).toRadixString(16));
  }
  return buffer.toString();
}

/// Converts degrees to a human readable compass point.
String compassLabel(double heading) {
  const labels = ['north', 'north east', 'east', 'south east', 'south', 'south west', 'west', 'north west'];
  final index = (((heading % 360) / 45).round()) % 8;
  return labels[index];
}

/// Rounded distance phrase used by spoken guidance.
String speakableDistance(double meters) {
  if (meters < 1) return 'less than one meter';
  if (meters < 2) return 'about one meter';
  if (meters < 10) return 'about ${meters.round()} meters';
  final rounded = (meters / 5).round() * 5;
  return 'about $rounded meters';
}

/// Utility for computing a smoothed heading from a circular mean.
double circularMean(List<double> headings) {
  if (headings.isEmpty) return 0;
  var sinSum = 0.0;
  var cosSum = 0.0;
  for (final heading in headings) {
    final radians = heading * math.pi / 180;
    sinSum += math.sin(radians);
    cosSum += math.cos(radians);
  }
  final degrees = math.atan2(sinSum, cosSum) * 180 / math.pi;
  return (degrees + 360) % 360;
}
