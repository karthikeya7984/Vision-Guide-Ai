/// Execution profile of the adaptive AI runtime.
enum ProcessingMode { lite, balanced, advanced }

extension ProcessingModeX on ProcessingMode {
  String get key => name;

  String get spokenName {
    switch (this) {
      case ProcessingMode.lite:
        return 'lite mode';
      case ProcessingMode.balanced:
        return 'balanced mode';
      case ProcessingMode.advanced:
        return 'advanced mode';
    }
  }

  String get description {
    switch (this) {
      case ProcessingMode.lite:
        return 'Small quantised model, low resolution, CPU only. Saves battery and memory.';
      case ProcessingMode.balanced:
        return 'Optimised model, normal resolution. Suits most phones.';
      case ProcessingMode.advanced:
        return 'Highest resolution and fastest analysis the device can support.';
    }
  }

  static ProcessingMode fromKey(String? key) {
    switch (key) {
      case 'lite':
        return ProcessingMode.lite;
      case 'advanced':
        return ProcessingMode.advanced;
      default:
        return ProcessingMode.balanced;
    }
  }
}

/// Concrete settings chosen by the adaptive runtime for one device.
class RuntimeProfile {
  const RuntimeProfile({
    required this.mode,
    required this.modelAsset,
    required this.inputSize,
    required this.inferenceIntervalMs,
    required this.requestedCameraWidth,
    required this.useNnApi,
    required this.useMetal,
    required this.enableDepthEstimation,
    required this.maxFps,
    this.reason = '',
  });

  final ProcessingMode mode;
  final String modelAsset;
  final int inputSize;
  final int inferenceIntervalMs;
  final int requestedCameraWidth;
  final bool useNnApi;
  final bool useMetal;
  final bool enableDepthEstimation;
  final int maxFps;
  final String reason;

  Duration get inferenceInterval => Duration(milliseconds: inferenceIntervalMs);

  RuntimeProfile copyWith({
    ProcessingMode? mode,
    String? modelAsset,
    int? inputSize,
    int? inferenceIntervalMs,
    int? requestedCameraWidth,
    bool? useNnApi,
    bool? useMetal,
    bool? enableDepthEstimation,
    int? maxFps,
    String? reason,
  }) =>
      RuntimeProfile(
        mode: mode ?? this.mode,
        modelAsset: modelAsset ?? this.modelAsset,
        inputSize: inputSize ?? this.inputSize,
        inferenceIntervalMs: inferenceIntervalMs ?? this.inferenceIntervalMs,
        requestedCameraWidth: requestedCameraWidth ?? this.requestedCameraWidth,
        useNnApi: useNnApi ?? this.useNnApi,
        useMetal: useMetal ?? this.useMetal,
        enableDepthEstimation: enableDepthEstimation ?? this.enableDepthEstimation,
        maxFps: maxFps ?? this.maxFps,
        reason: reason ?? this.reason,
      );

  Map<String, Object?> toJson() => {
        'mode': mode.key,
        'model': modelAsset,
        'input_size': inputSize,
        'interval_ms': inferenceIntervalMs,
        'camera_width': requestedCameraWidth,
        'nnapi': useNnApi,
        'metal': useMetal,
        'depth': enableDepthEstimation,
        'max_fps': maxFps,
        'reason': reason,
      };
}
