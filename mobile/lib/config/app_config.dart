/// Compile-time and asset paths for VisionGuide AI.
///
/// The backend URL is supplied at build time, for example:
/// `flutter run --dart-define=VISIONGUIDE_API_BASE_URL=http://10.0.2.2:8000`
class AppConfig {
  const AppConfig._();

  static const String appName = 'VisionGuide AI';
  static const String tagline = 'See Beyond Limits. Navigate with Confidence.';
  static const String version = '1.0.0';

  static const String apiBaseUrl = String.fromEnvironment(
    'VISIONGUIDE_API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );
  static const String apiV1Prefix = '/api/v1';
  static const Duration apiTimeout = Duration(seconds: 30);

  /// Object detection models. The `.tflite` files are not shipped with the
  /// source tree because of their size; see ml_models/README.md.
  static const String yoloFloatModel = 'assets/models/yolov8n_float16.tflite';
  static const String yoloInt8Model = 'assets/models/yolov8n_int8.tflite';
  static const String cocoLabels = 'assets/models/coco_labels.txt';

  static const int defaultInputSize = 640;

  /// How many frames may wait for inference before new frames are dropped.
  static const int maxQueuedFrames = 1;

  static const double confidenceThreshold = 0.35;
  static const double nmsIouThreshold = 0.45;

  /// Speech keys used to persist the acknowledgement flag.
  static const String onboardedKey = 'vg_onboarded';
  static const String guestUserId = 'guest';
}
