import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../../config/app_config.dart';
import '../../core/errors/app_failure.dart';
import '../../core/utils/app_log.dart';
import '../../core/utils/geometry.dart';
import '../../models/detection.dart';
import '../../models/runtime_profile.dart';
import 'tensor_codec.dart';
import 'yolo_postprocess.dart';

/// Runs a YOLOv8 model exported to TFLite with float32 or int8/uint8
/// (quantised) input and output.
///
/// The tensor types and shapes are read from the model when it loads, and an
/// unexpected format is rejected with `AppFailures.modelUnsupported`. Input and
/// output are exchanged as raw byte buffers, so no reshape to nested lists is
/// needed.
///
/// The model files are not in the repository (size). See
/// `visionguide_ai/ml_models/README.md` for the exact export command and the
/// expected file names. When a file is missing the app reports it instead of
/// pretending that detection works.
class YoloDetector {
  YoloDetector._(this._model, this.profile);

  final _Model _model;
  final RuntimeProfile profile;

  List<String> get labels => List.unmodifiable(_model.labels);

  bool get isReady => true;

  static Future<YoloDetector> load({
    required RuntimeProfile profile,
    String? labelsAsset,
  }) async {
    final List<String> labels;
    final Uint8List modelBytes;
    try {
      labels = (await rootBundle.loadString(labelsAsset ?? AppConfig.cocoLabels))
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();
    } catch (error) {
      AppLog.error('Label file could not be read', error: error);
      throw AppFailures.modelMissing;
    }
    if (labels.isEmpty) {
      AppLog.error('Label file is empty: ${labelsAsset ?? AppConfig.cocoLabels}');
      throw AppFailures.modelMissing;
    }

    try {
      final data = await rootBundle.load(profile.modelAsset);
      modelBytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (error) {
      AppLog.warn('Model asset missing: ${profile.modelAsset}');
      throw AppFailures.modelMissing;
    }
    if (modelBytes.isEmpty) {
      AppLog.error('Model file is empty: ${profile.modelAsset}');
      throw AppFailures.modelMissing;
    }

    final interpreter = _openInterpreter(modelBytes, profile);
    try {
      final input = interpreter.getInputTensor(0);
      final output = interpreter.getOutputTensor(0);
      final inputSize = _checkedInputSize(input.shape);
      _checkOutputShape(output.shape, labels.length);
      final model = _Model(
        interpreter: interpreter,
        labels: labels,
        inputSize: inputSize,
        inputTensor: input,
        outputTensor: output,
        outputShape: output.shape,
        inputSpec: _checkedSpec(input),
        outputSpec: _checkedSpec(output),
      );

      if (inputSize != profile.inputSize) {
        AppLog.warn(
          'Model input is ${inputSize}px but the profile expects ${profile.inputSize}px. '
          'The model size is used.',
        );
      }
      AppLog.debug(
        'Model ready: ${profile.modelAsset} input $inputSize '
        '(${model.inputSpec.kind.name}), output ${model.outputShape} '
        '(${model.outputSpec.kind.name})',
      );

      return YoloDetector._(model, profile);
    } catch (error) {
      interpreter.close();
      if (error is AppFailure) rethrow;
      AppLog.error('Model has an unexpected format', error: error);
      throw AppFailures.modelUnsupported;
    }
  }

  static Interpreter _openInterpreter(Uint8List modelBytes, RuntimeProfile profile) {
    try {
      final options = InterpreterOptions()..threads = _threadsFor(profile.mode);
      if (profile.useNnApi) {
        options.useNnApiForAndroid = true;
      }
      if (profile.useMetal) {
        options.useMetalDelegateForIOS = true;
      }
      return Interpreter.fromBuffer(modelBytes, options: options);
    } catch (error) {
      AppLog.warn('Accelerated load failed, retrying on the CPU', error: error);
      try {
        return Interpreter.fromBuffer(modelBytes, options: InterpreterOptions()..threads = 2);
      } catch (fallbackError) {
        AppLog.error('Model could not be loaded', error: fallbackError);
        throw AppFailures.modelLoadFailed;
      }
    }
  }

  static int _threadsFor(ProcessingMode mode) {
    switch (mode) {
      case ProcessingMode.lite:
        return 2;
      case ProcessingMode.balanced:
      case ProcessingMode.advanced:
        return 4;
    }
  }

  /// The model must take one square RGB image: `[1, size, size, 3]`.
  static int _checkedInputSize(List<int> shape) {
    final valid = shape.length == 4 &&
        shape[0] == 1 &&
        shape[1] > 0 &&
        shape[1] == shape[2] &&
        shape[3] == 3;
    if (!valid) {
      AppLog.error('Unsupported input shape $shape. Expected [1, size, size, 3].');
      throw AppFailures.modelUnsupported;
    }
    return shape[1];
  }

  /// The output must hold one box per anchor: `[1, 4 + classes, anchors]` or
  /// `[1, anchors, 4 + classes]`.
  static void _checkOutputShape(List<int> shape, int labelCount) {
    final attributes = labelCount + 4;
    final valid = shape.length == 3 &&
        shape[0] == 1 &&
        (shape[1] == attributes || shape[2] == attributes);
    if (!valid) {
      AppLog.error(
        'Unsupported output shape $shape for $labelCount labels. '
        'Expected [1, $attributes, anchors] or [1, anchors, $attributes].',
      );
      throw AppFailures.modelUnsupported;
    }
  }

  /// Maps the tensor type to a kind that the codec can handle, and checks the
  /// quantisation parameters of a quantised tensor.
  static _TensorSpec _checkedSpec(Tensor tensor) {
    final TensorDataKind kind;
    switch (tensor.type) {
      case TensorType.float32:
        kind = TensorDataKind.float32;
      case TensorType.int8:
        kind = TensorDataKind.int8;
      case TensorType.uint8:
        kind = TensorDataKind.uint8;
      default:
        AppLog.error('Unsupported tensor type ${tensor.type} for ${tensor.name}');
        throw AppFailures.modelUnsupported;
    }

    if (kind == TensorDataKind.float32) {
      return const _TensorSpec(kind: TensorDataKind.float32, scale: 0, zeroPoint: 0);
    }

    final params = tensor.params;
    if (!isValidQuantisationScale(params.scale)) {
      AppLog.error('Tensor ${tensor.name} has an invalid scale: ${params.scale}');
      throw AppFailures.modelUnsupported;
    }
    final signed = kind == TensorDataKind.int8;
    if (params.zeroPoint < (signed ? -128 : 0) || params.zeroPoint > (signed ? 127 : 255)) {
      AppLog.error('Tensor ${tensor.name} has an invalid zero point: ${params.zeroPoint}');
      throw AppFailures.modelUnsupported;
    }
    return _TensorSpec(kind: kind, scale: params.scale, zeroPoint: params.zeroPoint);
  }

  /// Runs inference on tightly packed RGB bytes.
  ///
  /// This is CPU bound. Callers must throttle frames (the adaptive runtime
  /// supplies the interval) and must not queue frames.
  List<Detection> detect({
    required Uint8List rgb,
    required int width,
    required int height,
  }) {
    if (width <= 0 || height <= 0 || rgb.length != width * height * 3) {
      AppLog.warn('RGB buffer size does not match the frame size');
      return const [];
    }

    final inputBytes = encodeImageInput(
      _letterboxedPixels(rgb, width, height),
      kind: _model.inputSpec.kind,
      scale: _model.inputSpec.scale,
      zeroPoint: _model.inputSpec.zeroPoint,
    );

    final Float32List output;
    try {
      _model.inputTensor.data = inputBytes;
      _model.interpreter.invoke();
      output = decodeOutputBuffer(
        _model.outputTensor.data,
        kind: _model.outputSpec.kind,
        count: _model.outputTensor.numElements(),
        scale: _model.outputSpec.scale,
        zeroPoint: _model.outputSpec.zeroPoint,
      );
    } catch (error) {
      AppLog.error('Inference failed', error: error);
      throw AppFailures.inferenceFailed;
    }

    return decodeYoloOutput(
      output: output,
      shape: _model.outputShape,
      labels: _model.labels,
      imageWidth: width,
      imageHeight: height,
      inputSize: _model.inputSize,
      confidenceThreshold: AppConfig.confidenceThreshold,
      iouThreshold: AppConfig.nmsIouThreshold,
    );
  }

  /// Fits the frame into the model input with grey padding, then returns the
  /// pixels as tightly packed RGB bytes.
  Uint8List _letterboxedPixels(Uint8List rgb, int width, int height) {
    final inputSize = _model.inputSize;
    final source = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgb.buffer,
      numChannels: 3,
      order: img.ChannelOrder.rgb,
    );

    final geometry = letterboxGeometry(
      imageWidth: width,
      imageHeight: height,
      inputSize: inputSize,
    );
    final resized = img.copyResize(
      source,
      width: (width * geometry.scale).round().clamp(1, inputSize),
      height: (height * geometry.scale).round().clamp(1, inputSize),
      interpolation: img.Interpolation.linear,
    );
    final canvas = img.Image(width: inputSize, height: inputSize, numChannels: 3);
    img.fill(canvas, color: img.ColorRgb8(114, 114, 114));
    img.compositeImage(canvas, resized, dstX: geometry.padX.round(), dstY: geometry.padY.round());

    return canvas.getBytes(order: img.ChannelOrder.rgb);
  }

  void dispose() {
    _model.interpreter.close();
  }
}

/// Tensor details read once from the model, after the checks in `load`.
class _Model {
  _Model({
    required this.interpreter,
    required this.labels,
    required this.inputSize,
    required this.inputTensor,
    required this.outputTensor,
    required this.outputShape,
    required this.inputSpec,
    required this.outputSpec,
  });

  final Interpreter interpreter;
  final List<String> labels;
  final int inputSize;
  final Tensor inputTensor;
  final Tensor outputTensor;
  final List<int> outputShape;
  final _TensorSpec inputSpec;
  final _TensorSpec outputSpec;
}

class _TensorSpec {
  const _TensorSpec({required this.kind, required this.scale, required this.zeroPoint});

  final TensorDataKind kind;
  final double scale;
  final int zeroPoint;
}
