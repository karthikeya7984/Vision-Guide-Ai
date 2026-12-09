import '../utils/app_log.dart';
import '../../models/runtime_profile.dart';

/// Everything the adaptive runtime needs to know about this phone.
class DeviceCapability {
  const DeviceCapability({
    required this.platform,
    required this.manufacturer,
    required this.model,
    required this.osVersion,
    required this.cpuCores,
    required this.totalMemoryMb,
    required this.is64Bit,
    required this.arSupported,
    required this.gpuAccelerationSupported,
    required this.nnapiSupported,
    required this.cameraCount,
  });

  final String platform;
  final String manufacturer;
  final String model;
  final String osVersion;
  final int cpuCores;
  final int totalMemoryMb;
  final bool is64Bit;
  final bool arSupported;
  final bool gpuAccelerationSupported;
  final bool nnapiSupported;
  final int cameraCount;

  bool get isAndroid => platform == 'android';
  bool get isIos => platform == 'ios';

  String get summary =>
      '$manufacturer $model, $platform $osVersion, ${totalMemoryMb}MB RAM, $cpuCores cores';

  String get accelerationLabel {
    if (isAndroid && nnapiSupported) return 'NNAPI (CPU/GPU/NPU as available)';
    if (isIos && gpuAccelerationSupported) return 'Metal / Core ML backend';
    return 'CPU only';
  }
}

/// Result of the profile decision, including why it was chosen.
class ProfileDecision {
  const ProfileDecision({required this.profile, required this.explanation});

  final RuntimeProfile profile;
  final String explanation;
}

/// Chooses a runtime profile from a capability report. Pure function so that it
/// can be tested without a device.
ProfileDecision selectRuntimeProfile(
  DeviceCapability capability, {
  String? overrideMode,
}) {
  final requested = ProcessingModeX.fromKey(overrideMode);
  final hasOverride = overrideMode == 'lite' ||
      overrideMode == 'balanced' ||
      overrideMode == 'advanced';

  final lowMemory = capability.totalMemoryMb < 3000 || capability.cpuCores <= 4;
  final highEnd = capability.totalMemoryMb >= 6000 && capability.cpuCores >= 8;

  ProcessingMode mode;
  String explanation;
  if (hasOverride) {
    mode = requested;
    explanation = 'Manual selection: ${mode.spokenName}.';
  } else if (lowMemory) {
    mode = ProcessingMode.lite;
    explanation =
        'Automatic lite mode: ${capability.totalMemoryMb} MB RAM and ${capability.cpuCores} CPU cores.';
  } else if (highEnd) {
    mode = ProcessingMode.advanced;
    explanation =
        'Automatic advanced mode: ${capability.totalMemoryMb} MB RAM and ${capability.cpuCores} CPU cores.';
  } else {
    mode = ProcessingMode.balanced;
    explanation =
        'Automatic balanced mode: ${capability.totalMemoryMb} MB RAM and ${capability.cpuCores} CPU cores.';
  }

  // A phone without enough memory must not run the heavy profile, even if
  // the user selected it. Say so instead of crashing later.
  if (mode == ProcessingMode.advanced && lowMemory) {
    mode = ProcessingMode.lite;
    explanation =
        'Lite mode forced: this device has ${capability.totalMemoryMb} MB RAM, too little for advanced mode.';
  }

  final useNnApi = capability.isAndroid &&
      capability.nnapiSupported &&
      mode != ProcessingMode.lite;
  final useMetal = capability.isIos &&
      capability.gpuAccelerationSupported &&
      mode != ProcessingMode.lite;

  final RuntimeProfile profile;
  switch (mode) {
    case ProcessingMode.lite:
      profile = RuntimeProfile(
        mode: mode,
        modelAsset: 'assets/models/yolov8n_int8.tflite',
        inputSize: 320,
        inferenceIntervalMs: 700,
        requestedCameraWidth: 640,
        useNnApi: false,
        useMetal: false,
        enableDepthEstimation: false,
        maxFps: 12,
        reason: explanation,
      );
    case ProcessingMode.balanced:
      profile = RuntimeProfile(
        mode: mode,
        modelAsset: 'assets/models/yolov8n_float16.tflite',
        inputSize: 640,
        inferenceIntervalMs: 400,
        requestedCameraWidth: 960,
        useNnApi: useNnApi,
        useMetal: useMetal,
        enableDepthEstimation: false,
        maxFps: 20,
        reason: explanation,
      );
    case ProcessingMode.advanced:
      profile = RuntimeProfile(
        mode: mode,
        modelAsset: 'assets/models/yolov8n_float16.tflite',
        inputSize: 640,
        inferenceIntervalMs: 250,
        requestedCameraWidth: 1280,
        useNnApi: useNnApi,
        useMetal: useMetal,
        enableDepthEstimation: true,
        maxFps: 30,
        reason: explanation,
      );
  }
  return ProfileDecision(profile: profile, explanation: explanation);
}

/// Fallback report used when platform details cannot be read. It selects the
/// safest profile instead of failing.
DeviceCapability conservativeCapability({String platform = 'android'}) => DeviceCapability(
      platform: platform,
      manufacturer: 'Unknown',
      model: 'Unknown device',
      osVersion: 'unknown',
      cpuCores: 2,
      totalMemoryMb: 2048,
      is64Bit: true,
      arSupported: false,
      gpuAccelerationSupported: false,
      nnapiSupported: false,
      cameraCount: 1,
    );

void logCapability(DeviceCapability capability) =>
    AppLog.debug('Device capability: ${capability.summary}');
