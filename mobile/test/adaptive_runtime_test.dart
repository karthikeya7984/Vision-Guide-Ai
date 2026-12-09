import 'package:flutter_test/flutter_test.dart';
import 'package:visionguide_ai/core/platform/device_capability.dart';
import 'package:visionguide_ai/models/runtime_profile.dart';
import 'package:visionguide_ai/services/runtime/adaptive_runtime.dart';

DeviceCapability _device({required int memoryMb, required int cores, bool ar = true}) =>
    DeviceCapability(
      platform: 'android',
      manufacturer: 'Test',
      model: 'Phone',
      osVersion: 'Android 14',
      cpuCores: cores,
      totalMemoryMb: memoryMb,
      is64Bit: true,
      arSupported: ar,
      gpuAccelerationSupported: true,
      nnapiSupported: true,
      cameraCount: 3,
    );

void main() {
  group('selectRuntimeProfile', () {
    test('low memory selects lite mode without acceleration', () {
      final decision = selectRuntimeProfile(_device(memoryMb: 2048, cores: 4));
      expect(decision.profile.mode, ProcessingMode.lite);
      expect(decision.profile.useNnApi, isFalse);
      expect(decision.profile.inputSize, 320);
      expect(decision.explanation, contains('lite'));
    });

    test('mid range selects balanced mode', () {
      final decision = selectRuntimeProfile(_device(memoryMb: 4096, cores: 6));
      expect(decision.profile.mode, ProcessingMode.balanced);
      expect(decision.profile.useNnApi, isTrue);
      expect(decision.profile.inferenceIntervalMs, 400);
    });

    test('high end selects advanced mode with depth estimation', () {
      final decision = selectRuntimeProfile(_device(memoryMb: 8192, cores: 8));
      expect(decision.profile.mode, ProcessingMode.advanced);
      expect(decision.profile.enableDepthEstimation, isTrue);
    });

    test('manual advanced on a low memory phone is reduced to lite', () {
      final decision = selectRuntimeProfile(
        _device(memoryMb: 2000, cores: 2),
        overrideMode: 'advanced',
      );
      expect(decision.profile.mode, ProcessingMode.lite);
      expect(decision.explanation, contains('forced'));
    });

    test('manual balanced is respected on a weak phone', () {
      final decision = selectRuntimeProfile(
        _device(memoryMb: 2048, cores: 4),
        overrideMode: 'balanced',
      );
      expect(decision.profile.mode, ProcessingMode.balanced);
    });
  });

  group('nextInferenceInterval', () {
    test('slow inference increases the interval', () {
      final next = AdaptiveRuntime.nextInferenceInterval(
        baseIntervalMs: 400,
        currentIntervalMs: 400,
        averageLatencyMs: 900,
      );
      expect(next, greaterThan(400));
    });

    test('fast inference recovers towards the base interval', () {
      final next = AdaptiveRuntime.nextInferenceInterval(
        baseIntervalMs: 400,
        currentIntervalMs: 900,
        averageLatencyMs: 120,
      );
      expect(next, 750);
    });

    test('fast inference never goes below the profile base', () {
      final next = AdaptiveRuntime.nextInferenceInterval(
        baseIntervalMs: 400,
        currentIntervalMs: 420,
        averageLatencyMs: 100,
      );
      expect(next, 420);
    });
  });
}
