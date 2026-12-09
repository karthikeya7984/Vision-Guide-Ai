import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';

import '../../core/platform/device_capability.dart';
import '../../core/utils/app_log.dart';

/// Reads device details and asks the native side for AR and acceleration
/// support. Every native call has a safe fallback: an unsupported device must
/// still be able to use obstacle detection.
class CapabilityService {
  CapabilityService({DeviceInfoPlugin? deviceInfo, MethodChannel? channel})
      : _deviceInfo = deviceInfo ?? DeviceInfoPlugin(),
        _channel = channel ?? const MethodChannel('com.visionguide/device');

  final DeviceInfoPlugin _deviceInfo;
  final MethodChannel _channel;

  DeviceCapability? _cached;

  Future<DeviceCapability> detect({bool refresh = false}) async {
    if (_cached != null && !refresh) return _cached!;

    final native = await _nativeCapabilities();
    try {
      if (Platform.isAndroid) {
        final info = await _deviceInfo.androidInfo;
        _cached = DeviceCapability(
          platform: 'android',
          manufacturer: info.manufacturer,
          model: info.model,
          osVersion: 'Android ${info.version.release} (API ${info.version.sdkInt})',
          cpuCores: Platform.numberOfProcessors,
          totalMemoryMb: native.totalMemoryMb ?? _processLimitMb(),
          is64Bit: info.supported64BitAbis.isNotEmpty,
          arSupported: native.arSupported,
          gpuAccelerationSupported: native.gpuSupported,
          nnapiSupported: native.nnapiSupported,
          cameraCount: native.cameraCount ?? 1,
        );
      } else if (Platform.isIOS) {
        final info = await _deviceInfo.iosInfo;
        _cached = DeviceCapability(
          platform: 'ios',
          manufacturer: 'Apple',
          model: info.utsname.machine,
          osVersion: '${info.systemName} ${info.systemVersion}',
          cpuCores: Platform.numberOfProcessors,
          totalMemoryMb: native.totalMemoryMb ?? _processLimitMb(),
          is64Bit: true,
          arSupported: native.arSupported,
          gpuAccelerationSupported: native.gpuSupported,
          nnapiSupported: false,
          cameraCount: native.cameraCount ?? 2,
        );
      } else {
        _cached = conservativeCapability(
          platform: Platform.operatingSystem,
        );
      }
    } catch (error) {
      AppLog.warn('Could not read device info', error: error);
      _cached = conservativeCapability(
        platform: Platform.isIOS ? 'ios' : 'android',
      );
    }
    logCapability(_cached!);
    return _cached!;
  }

  Future<_NativeCapabilities> _nativeCapabilities() async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>('capabilities');
      if (result == null) return const _NativeCapabilities();
      return _NativeCapabilities(
        arSupported: result['arSupported'] == true,
        gpuSupported: result['gpuSupported'] == true,
        nnapiSupported: result['nnapiSupported'] == true,
        totalMemoryMb: (result['totalMemoryMb'] as num?)?.toInt(),
        cameraCount: (result['cameraCount'] as num?)?.toInt(),
      );
    } on MissingPluginException {
      AppLog.debug('Native capability channel not available (desktop or tests)');
      return const _NativeCapabilities();
    } on PlatformException catch (error) {
      AppLog.warn('Native capability error: ${error.code}');
      return const _NativeCapabilities();
    }
  }

  int _processLimitMb() {
    // maxRss is the total memory the process may use on most platforms.
    final bytes = ProcessInfo.maxRss;
    if (bytes <= 0) return 2048;
    return (bytes / (1024 * 1024)).round();
  }
}

class _NativeCapabilities {
  const _NativeCapabilities({
    this.arSupported = false,
    this.gpuSupported = false,
    this.nnapiSupported = false,
    this.totalMemoryMb,
    this.cameraCount,
  });

  final bool arSupported;
  final bool gpuSupported;
  final bool nnapiSupported;
  final int? totalMemoryMb;
  final int? cameraCount;
}
