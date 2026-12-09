import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../core/app_services.dart';
import '../core/utils/app_log.dart';
import '../models/user_settings.dart';
import '../services/runtime/adaptive_runtime.dart';

/// Loads and saves user settings. Every change is persisted immediately so a
/// crash never loses the accessibility setup.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._services, {AdaptiveRuntime? runtime})
      : runtime = runtime ?? AdaptiveRuntime(modelManager: _services.modelManager);

  final AppServices _services;
  final AdaptiveRuntime runtime;

  UserSettings _settings = const UserSettings();
  bool _loading = true;
  bool _onboarded = false;
  bool _persistFailed = false;
  String? _lastError;

  UserSettings get settings => _settings;
  bool get isLoading => _loading;
  bool get onboarded => _onboarded;
  bool get persistFailed => _persistFailed;
  String? get lastError => _lastError;

  ThemeMode get themeMode => _settings.themeMode;
  double get textScale => _settings.textScale;

  Future<void> load() async {
    try {
      await _services.settingsRepository.ensureGuestUser();
      _settings = await _services.settingsRepository.load();
      final prefs = await SharedPreferences.getInstance();
      _onboarded = prefs.getBool(AppConfig.onboardedKey) ?? false;
      await _services.tts.initialize(
        language: _settings.language,
        rate: _settings.speechSpeed,
        volume: _settings.speechVolume,
      );
    } catch (error) {
      AppLog.error('Settings could not be loaded', error: error);
      _lastError = 'Settings could not be loaded. Default settings are used.';
      _settings = const UserSettings();
      try {
        final prefs = await SharedPreferences.getInstance();
        _onboarded = prefs.getBool(AppConfig.onboardedKey) ?? false;
      } catch (_) {
        _onboarded = false;
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> completeOnboarding() async {
    _onboarded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AppConfig.onboardedKey, true);
    } catch (error) {
      AppLog.warn('Onboarding flag was not saved', error: error);
    }
    notifyListeners();
  }

  Future<void> update(UserSettings Function(UserSettings current) change) async {
    _settings = change(_settings);
    _persistFailed = false;
    notifyListeners();
    try {
      await _services.settingsRepository.save(_settings);
      await _services.tts.updateSettings(
        language: _settings.language,
        rate: _settings.speechSpeed,
        volume: _settings.speechVolume,
      );
    } catch (error) {
      AppLog.error('Settings could not be saved', error: error);
      _persistFailed = true;
      _lastError = 'Settings are active but could not be saved to the phone.';
      notifyListeners();
    }
  }

  Future<void> setLanguage(String tag) => update((current) => current.copyWith(language: tag));

  Future<void> setSpeechSpeed(double value) =>
      update((current) => current.copyWith(speechSpeed: value.clamp(0.2, 1.0)));

  Future<void> setSpeechVolume(double value) =>
      update((current) => current.copyWith(speechVolume: value.clamp(0.0, 1.0)));

  Future<void> setThemeMode(ThemeMode mode) =>
      update((current) => current.copyWith(themeMode: mode));

  Future<void> setHighContrast(bool value) =>
      update((current) => current.copyWith(highContrast: value));

  Future<void> setTextScale(double value) =>
      update((current) => current.copyWith(textScale: value.clamp(0.9, 1.6)));

  Future<void> setCloudAiEnabled(bool value) =>
      update((current) => current.copyWith(cloudAiEnabled: value));

  Future<void> setSaveLandmarkImages(bool value) =>
      update((current) => current.copyWith(saveLandmarkImages: value));

  Future<void> setRouteSyncEnabled(bool value) =>
      update((current) => current.copyWith(routeSyncEnabled: value));

  Future<void> setHapticAlerts(bool value) =>
      update((current) => current.copyWith(hapticAlerts: value));

  Future<void> setVoiceCommandsEnabled(bool value) =>
      update((current) => current.copyWith(voiceCommandsEnabled: value));

  Future<void> setProcessingMode(String? mode) => update(
        (current) => mode == null
            ? current.copyWith(clearProcessingModeOverride: true)
            : current.copyWith(processingModeOverride: mode),
      );

  Future<void> setEmergencyContact(String number) => update(
        (current) => current.copyWith(emergencyContact: number.trim()),
      );

  Future<void> setAlertsEnabled(bool value) =>
      update((current) => current.copyWith(alertsEnabled: value));

  /// Short spoken confirmation used by the settings screens.
  Future<void> announce(String text) => _services.tts.speak(text);

  Future<bool> isSpeechLanguageAvailable(String tag) async {
    final result = await _services.tts.isLanguageAvailable(tag);
    return result == 1 || result == true;
  }

  bool get isCameraPlatform => Platform.isAndroid || Platform.isIOS;
}
