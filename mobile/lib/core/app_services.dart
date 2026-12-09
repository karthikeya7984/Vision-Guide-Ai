import '../database/app_database.dart';
import '../database/route_repository.dart';
import '../database/settings_repository.dart';
import '../services/ai/backend_client.dart';
import '../services/capabilities/capability_service.dart';
import '../services/navigation/localization_engine.dart';
import '../services/runtime/model_manager.dart';
import '../services/speech/stt_service.dart';
import '../services/speech/tts_service.dart';
import '../services/vision/ocr_service.dart';

/// Holds the long living services of the app. Widgets receive this object and
/// must not create duplicate camera or speech engines.
class AppServices {
  AppServices({
    AppDatabase? database,
    BackendClient? backend,
    TtsService? tts,
    SttService? stt,
    CapabilityService? capabilities,
  })  : database = database ?? AppDatabase(),
        backend = backend ?? BackendClient(),
        tts = tts ?? TtsService(),
        stt = stt ?? SttService(),
        capabilities = capabilities ?? CapabilityService() {
    settingsRepository = SettingsRepository(this.database);
    routeRepository = RouteRepository(this.database);
  }

  final AppDatabase database;
  final BackendClient backend;
  final TtsService tts;
  final SttService stt;
  final CapabilityService capabilities;

  late final SettingsRepository settingsRepository;
  late final RouteRepository routeRepository;

  final ModelManager modelManager = ModelManager();
  final OcrService ocr = OcrService();
  final LocalizationEngine localization = LocalizationEngine();

  Future<void> dispose() async {
    modelManager.unload();
    await ocr.dispose();
    await localization.stop();
    await database.close();
    backend.dispose();
  }
}
