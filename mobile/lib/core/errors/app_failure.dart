/// Errors that the user can hear. Every message is a complete, actionable
/// sentence so that a screen reader or the speech engine can read it directly.
class AppFailure implements Exception {
  const AppFailure(this.code, this.spokenMessage, {this.detail});

  final String code;
  final String spokenMessage;
  final String? detail;

  @override
  String toString() => 'AppFailure($code): $spokenMessage';
}

class AppFailures {
  const AppFailures._();

  static const cameraUnavailable = AppFailure(
    'CAMERA_UNAVAILABLE',
    'The camera is not available. Close other apps that use the camera and try again.',
  );

  static const cameraPermissionDenied = AppFailure(
    'CAMERA_PERMISSION_DENIED',
    'Camera permission is needed to detect obstacles. Open the settings of the app to allow the camera.',
  );

  static const microphonePermissionDenied = AppFailure(
    'MICROPHONE_PERMISSION_DENIED',
    'Microphone permission is needed for voice commands. Open the settings of the app to allow the microphone.',
  );

  static const speechUnavailable = AppFailure(
    'SPEECH_UNAVAILABLE',
    'Speech output is not available on this device. Visual alerts are still shown.',
  );

  static const microphoneUnavailable = AppFailure(
    'MICROPHONE_UNAVAILABLE',
    'Voice input is not available on this device.',
  );

  static const modelMissing = AppFailure(
    'MODEL_MISSING',
    'The object detection model is missing. Install the model file as described in the project documentation.',
  );

  static const modelLoadFailed = AppFailure(
    'MODEL_LOAD_FAILED',
    'The object detection model could not start on this device. Vision guidance is stopped.',
  );

  static const modelUnsupported = AppFailure(
    'MODEL_UNSUPPORTED',
    'The object detection model file has a format the app cannot use. Install the model file described in the project documentation.',
  );

  static const inferenceFailed = AppFailure(
    'INFERENCE_FAILED',
    'Obstacle detection failed on this frame. Point the phone forward and try again.',
  );

  static const lowMemory = AppFailure(
    'LOW_MEMORY',
    'There is not enough free memory. Close other apps or select the lite processing mode.',
  );

  static const networkUnavailable = AppFailure(
    'NETWORK_UNAVAILABLE',
    'There is no internet connection. Cloud scene description is not available. Offline obstacle detection still works.',
  );

  static const cloudAiDisabled = AppFailure(
    'CLOUD_AI_DISABLED',
    'Cloud scene understanding is turned off. You can turn it on in the privacy settings.',
  );

  static const cloudAiFailed = AppFailure(
    'CLOUD_AI_FAILED',
    'The cloud scene understanding service did not answer. Try again later.',
  );

  static const cloudAiNotConfigured = AppFailure(
    'CLOUD_AI_NOT_CONFIGURED',
    'Cloud scene understanding is not configured on the server. Ask the administrator to set the AI provider.',
  );

  static const localizationUnavailable = AppFailure(
    'LOCALIZATION_UNAVAILABLE',
    'Reliable position estimation is not available. I cannot guide you accurately. Move the phone slowly and try again.',
  );

  static const noRouteSelected = AppFailure(
    'NO_ROUTE_SELECTED',
    'No saved route is selected. Record a route first.',
  );

  static const ocrFailed = AppFailure(
    'OCR_FAILED',
    'Text recognition failed. Hold the phone steady and try again.',
  );

  static const batteryLow = AppFailure(
    'BATTERY_LOW',
    'The battery is low. Vision may stop soon.',
  );
}
