import ARKit
import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerCapabilityChannel(engineBridge)
  }

  /// Device hints for the adaptive AI runtime. AR support is reported only when
  /// ARKit world tracking really exists on this device.
  private func registerCapabilityChannel(_ engineBridge: FlutterImplicitEngineBridge) {
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DeviceCapabilities")
    else { return }

    let channel = FlutterMethodChannel(
      name: "com.visionguide/device",
      binaryMessenger: registrar.messenger()
    )

    channel.setMethodCallHandler { call, result in
      guard call.method == "capabilities" else {
        result(FlutterMethodNotImplemented)
        return
      }

      let discovery = AVCaptureDevice.DiscoverySession(
        deviceTypes: [.builtInWideAngleCamera],
        mediaType: .video,
        position: .unspecified
      )

      result([
        "arSupported": ARWorldTrackingConfiguration.isSupported,
        "gpuSupported": true,
        "nnapiSupported": false,
        "totalMemoryMb": Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024)),
        "cameraCount": discovery.devices.count,
      ])
    }
  }
}
