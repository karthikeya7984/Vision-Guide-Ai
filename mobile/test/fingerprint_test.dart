import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:visionguide_ai/core/utils/fingerprint.dart';

Uint8List _gradient({required int width, required int height, required int step}) {
  final bytes = Uint8List(width * height * 3);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final offset = (y * width + x) * 3;
      final value = ((x * step) + y * 3) % 256;
      bytes[offset] = value;
      bytes[offset + 1] = value;
      bytes[offset + 2] = value;
    }
  }
  return bytes;
}

void main() {
  test('identical frames produce identical fingerprints', () {
    final frame = _gradient(width: 90, height: 80, step: 2);
    final a = fingerprintFromRgb(frame, 90, 80);
    final b = fingerprintFromRgb(frame, 90, 80);
    expect(a.hash, b.hash);
    expect(a.distanceTo(b), 0);
  });

  test('different views produce a different fingerprint', () {
    final a = fingerprintFromRgb(_gradient(width: 90, height: 80, step: 1), 90, 80);
    final b = fingerprintFromRgb(_gradient(width: 90, height: 80, step: 9), 90, 80);
    expect(a.hash, isNot(b.hash));
    expect(a.distanceTo(b), greaterThan(4));
  });

  test('hamming distance is symmetric and bounded', () {
    expect(hammingDistance('0', 'ffffffffffffffff'), 64);
    expect(hammingDistance('ff00ff00ff00ff00', 'ff00ff00ff00ff00'), 0);
    expect(hammingDistance('a', 'b'), 2);
  });

  test('similarity score maps distance to 0..1', () {
    expect(similarityScore(0), 1);
    expect(similarityScore(64), 0);
    expect(fingerprintSimilarityPercent(
      const FrameFingerprint(hash: '0', brightness: 0),
      const FrameFingerprint(hash: '0', brightness: 0),
    ), 100);
  });

  test('tiny frames are rejected instead of crashing', () {
    final fingerprint = fingerprintFromRgb(Uint8List(12), 2, 2);
    expect(fingerprint.hash, '0');
  });

  test('speakable distance is human friendly', () {
    expect(speakableDistance(0.5), 'less than one meter');
    expect(speakableDistance(3.2), 'about 3 meters');
    expect(speakableDistance(12), 'about 10 meters');
  });
}
