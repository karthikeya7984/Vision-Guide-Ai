import 'dart:typed_data';

/// Tensor element types that a YOLOv8 TFLite export can use for input and
/// output. Other types are rejected by the detector with a clear error.
enum TensorDataKind { float32, int8, uint8 }

/// Converts tightly packed 0..255 RGB bytes to the raw input tensor buffer.
///
/// Float models take values in 0..1. Quantised models take integers:
/// `value / scale + zeroPoint`, clamped to the range of the type. The result is
/// a byte buffer in native order, which is little endian on Android and iOS.
Uint8List encodeImageInput(
  Uint8List rgb, {
  required TensorDataKind kind,
  double scale = 0,
  int zeroPoint = 0,
}) {
  switch (kind) {
    case TensorDataKind.float32:
      final values = Float32List(rgb.length);
      for (var i = 0; i < rgb.length; i++) {
        values[i] = rgb[i] / 255.0;
      }
      return values.buffer.asUint8List();
    case TensorDataKind.int8:
      _checkQuantisation(scale);
      final values = Int8List(rgb.length);
      for (var i = 0; i < rgb.length; i++) {
        values[i] = _quantize(rgb[i] / 255.0, scale, zeroPoint, -128, 127);
      }
      return values.buffer.asUint8List();
    case TensorDataKind.uint8:
      _checkQuantisation(scale);
      final values = Uint8List(rgb.length);
      for (var i = 0; i < rgb.length; i++) {
        values[i] = _quantize(rgb[i] / 255.0, scale, zeroPoint, 0, 255);
      }
      return values;
  }
}

/// Reads the raw output tensor buffer as float32 values.
///
/// Quantised output is dequantised with `(value - zeroPoint) * scale`, so the
/// post-processing code only ever sees floats.
Float32List decodeOutputBuffer(
  Uint8List bytes, {
  required TensorDataKind kind,
  required int count,
  double scale = 0,
  int zeroPoint = 0,
}) {
  if (count < 0) {
    throw ArgumentError.value(count, 'count', 'Must not be negative.');
  }
  final needed = kind == TensorDataKind.float32 ? count * 4 : count;
  if (bytes.length < needed) {
    throw ArgumentError(
      'Output tensor buffer is too small: expected $needed bytes for $count values, got ${bytes.length}.',
    );
  }

  final values = Float32List(count);
  switch (kind) {
    case TensorDataKind.float32:
      final data = ByteData.view(bytes.buffer, bytes.offsetInBytes, bytes.lengthInBytes);
      for (var i = 0; i < count; i++) {
        values[i] = data.getFloat32(i * 4, Endian.little);
      }
      return values;
    case TensorDataKind.int8:
      _checkQuantisation(scale);
      for (var i = 0; i < count; i++) {
        final raw = bytes[i] > 127 ? bytes[i] - 256 : bytes[i];
        values[i] = (raw - zeroPoint) * scale;
      }
      return values;
    case TensorDataKind.uint8:
      _checkQuantisation(scale);
      for (var i = 0; i < count; i++) {
        values[i] = (bytes[i] - zeroPoint) * scale;
      }
      return values;
  }
}

/// True when [scale] can be used to quantise or dequantise without producing
/// NaN or infinity.
bool isValidQuantisationScale(double scale) => scale.isFinite && scale > 0;

int _quantize(double value, double scale, int zeroPoint, int low, int high) {
  final scaled = value / scale + zeroPoint;
  if (scaled <= low) return low;
  if (scaled >= high) return high;
  return scaled.round();
}

void _checkQuantisation(double scale) {
  if (!isValidQuantisationScale(scale)) {
    throw ArgumentError.value(scale, 'scale', 'Quantisation scale must be positive.');
  }
}
