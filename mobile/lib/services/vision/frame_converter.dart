import 'dart:typed_data';

import 'package:camera/camera.dart';

/// Converts a CameraImage into tightly packed RGB bytes for the detector.
///
/// Android delivers YUV420 (three planes), iOS delivers BGRA8888 (one plane).
/// Unsupported formats return null so the caller can report the problem instead
/// of running inference on garbage data.
Uint8List? cameraImageToRgb(CameraImage image) {
  try {
    switch (image.format.group) {
      case ImageFormatGroup.yuv420:
        return _yuv420ToRgb(image);
      case ImageFormatGroup.bgra8888:
        return _bgra8888ToRgb(image);
      case ImageFormatGroup.nv21:
        return _nv21ToRgb(image);
      default:
        return null;
    }
  } catch (_) {
    return null;
  }
}

Uint8List _yuv420ToRgb(CameraImage image) {
  final width = image.width;
  final height = image.height;
  final yPlane = image.planes[0];
  final uPlane = image.planes[1];
  final vPlane = image.planes[2];
  final rgb = Uint8List(width * height * 3);

  for (var y = 0; y < height; y++) {
    final yRow = y * yPlane.bytesPerRow;
    final uvRow = (y >> 1) * uPlane.bytesPerRow;
    for (var x = 0; x < width; x++) {
      final yIndex = yRow + x;
      if (yIndex >= yPlane.bytes.length) continue;
      final uvIndex = uvRow + (x >> 1);
      if (uvIndex >= uPlane.bytes.length || uvIndex >= vPlane.bytes.length) continue;

      final yValue = yPlane.bytes[yIndex];
      final uValue = uPlane.bytes[uvIndex] - 128;
      final vValue = vPlane.bytes[uvIndex] - 128;

      final r = yValue + 1.402 * vValue;
      final g = yValue - 0.344136 * uValue - 0.714136 * vValue;
      final b = yValue + 1.772 * uValue;

      final offset = (y * width + x) * 3;
      rgb[offset] = r.clamp(0, 255).toInt();
      rgb[offset + 1] = g.clamp(0, 255).toInt();
      rgb[offset + 2] = b.clamp(0, 255).toInt();
    }
  }
  return rgb;
}

Uint8List _bgra8888ToRgb(CameraImage image) {
  final plane = image.planes.first;
  final width = image.width;
  final height = image.height;
  final rgb = Uint8List(width * height * 3);
  for (var y = 0; y < height; y++) {
    final rowStart = y * plane.bytesPerRow;
    for (var x = 0; x < width; x++) {
      final source = rowStart + x * 4;
      if (source + 2 >= plane.bytes.length) continue;
      final target = (y * width + x) * 3;
      rgb[target] = plane.bytes[source + 2];
      rgb[target + 1] = plane.bytes[source + 1];
      rgb[target + 2] = plane.bytes[source];
    }
  }
  return rgb;
}

Uint8List _nv21ToRgb(CameraImage image) {
  final width = image.width;
  final height = image.height;
  final yPlane = image.planes[0];
  final vuPlane = image.planes[1];
  final rgb = Uint8List(width * height * 3);

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final yIndex = y * yPlane.bytesPerRow + x;
      final vuIndex = (y >> 1) * vuPlane.bytesPerRow + (x & ~1);
      if (yIndex >= yPlane.bytes.length || vuIndex + 1 >= vuPlane.bytes.length) continue;
      final yValue = yPlane.bytes[yIndex];
      final vValue = vuPlane.bytes[vuIndex] - 128;
      final uValue = vuPlane.bytes[vuIndex + 1] - 128;
      final offset = (y * width + x) * 3;
      rgb[offset] = (yValue + 1.402 * vValue).clamp(0, 255).toInt();
      rgb[offset + 1] = (yValue - 0.344136 * uValue - 0.714136 * vValue).clamp(0, 255).toInt();
      rgb[offset + 2] = (yValue + 1.772 * uValue).clamp(0, 255).toInt();
    }
  }
  return rgb;
}
