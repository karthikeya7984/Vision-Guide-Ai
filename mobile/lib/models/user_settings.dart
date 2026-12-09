import 'package:flutter/material.dart';

import '../config/app_config.dart';

/// Persisted application settings. Defaults are safe: offline detection on,
/// cloud scene understanding off until the user enables it.
class UserSettings {
  const UserSettings({
    this.userName = 'Guest',
    this.language = 'en-US',
    this.speechSpeed = 0.5,
    this.speechVolume = 1.0,
    this.processingModeOverride,
    this.themeMode = ThemeMode.dark,
    this.highContrast = true,
    this.textScale = 1.0,
    this.cloudAiEnabled = false,
    this.saveLandmarkImages = false,
    this.routeSyncEnabled = false,
    this.hapticAlerts = true,
    this.voiceCommandsEnabled = true,
    this.emergencyContact = '',
    this.alertsEnabled = true,
  });

  final String userName;

  /// BCP-47 language tag for speech and recognition.
  final String language;
  final double speechSpeed;
  final double speechVolume;

  /// Null means "choose automatically from the device profile".
  final String? processingModeOverride;
  final ThemeMode themeMode;
  final bool highContrast;
  final double textScale;
  final bool cloudAiEnabled;
  final bool saveLandmarkImages;
  final bool routeSyncEnabled;
  final bool hapticAlerts;
  final bool voiceCommandsEnabled;
  final String emergencyContact;
  final bool alertsEnabled;

  UserSettings copyWith({
    String? userName,
    String? language,
    double? speechSpeed,
    double? speechVolume,
    String? processingModeOverride,
    bool clearProcessingModeOverride = false,
    ThemeMode? themeMode,
    bool? highContrast,
    double? textScale,
    bool? cloudAiEnabled,
    bool? saveLandmarkImages,
    bool? routeSyncEnabled,
    bool? hapticAlerts,
    bool? voiceCommandsEnabled,
    String? emergencyContact,
    bool? alertsEnabled,
  }) =>
      UserSettings(
        userName: userName ?? this.userName,
        language: language ?? this.language,
        speechSpeed: speechSpeed ?? this.speechSpeed,
        speechVolume: speechVolume ?? this.speechVolume,
        processingModeOverride: clearProcessingModeOverride
            ? null
            : (processingModeOverride ?? this.processingModeOverride),
        themeMode: themeMode ?? this.themeMode,
        highContrast: highContrast ?? this.highContrast,
        textScale: textScale ?? this.textScale,
        cloudAiEnabled: cloudAiEnabled ?? this.cloudAiEnabled,
        saveLandmarkImages: saveLandmarkImages ?? this.saveLandmarkImages,
        routeSyncEnabled: routeSyncEnabled ?? this.routeSyncEnabled,
        hapticAlerts: hapticAlerts ?? this.hapticAlerts,
        voiceCommandsEnabled: voiceCommandsEnabled ?? this.voiceCommandsEnabled,
        emergencyContact: emergencyContact ?? this.emergencyContact,
        alertsEnabled: alertsEnabled ?? this.alertsEnabled,
      );

  Map<String, Object?> toMap() => {
        'speech_speed': speechSpeed,
        'speech_volume': speechVolume,
        'processing_mode': processingModeOverride,
        'preferred_language': language,
        'user_name': userName,
        'theme_mode': themeMode.name,
        'high_contrast': highContrast ? 1 : 0,
        'text_scale': textScale,
        'cloud_ai_enabled': cloudAiEnabled ? 1 : 0,
        'save_landmark_images': saveLandmarkImages ? 1 : 0,
        'route_sync_enabled': routeSyncEnabled ? 1 : 0,
        'haptic_alerts': hapticAlerts ? 1 : 0,
        'voice_commands_enabled': voiceCommandsEnabled ? 1 : 0,
        'emergency_contact': emergencyContact,
        'alerts_enabled': alertsEnabled ? 1 : 0,
      };

  factory UserSettings.fromMap(Map<String, Object?> map) {
    final themeName = map['theme_mode'] as String?;
    return UserSettings(
      speechSpeed: (map['speech_speed'] as num?)?.toDouble() ?? 0.5,
      speechVolume: (map['speech_volume'] as num?)?.toDouble() ?? 1.0,
      processingModeOverride: map['processing_mode'] as String?,
      language: map['preferred_language'] as String? ?? 'en-US',
      userName: map['user_name'] as String? ?? 'Guest',
      themeMode: switch (themeName) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      highContrast: (map['high_contrast'] as int?) == 1,
      textScale: (map['text_scale'] as num?)?.toDouble() ?? 1.0,
      cloudAiEnabled: (map['cloud_ai_enabled'] as int?) == 1,
      saveLandmarkImages: (map['save_landmark_images'] as int?) == 1,
      routeSyncEnabled: (map['route_sync_enabled'] as int?) == 1,
      hapticAlerts: (map['haptic_alerts'] as int?) != 0,
      voiceCommandsEnabled: (map['voice_commands_enabled'] as int?) != 0,
      emergencyContact: map['emergency_contact'] as String? ?? '',
      alertsEnabled: (map['alerts_enabled'] as int?) != 0,
    );
  }

  static const List<({String tag, String name})> languages = [
    (tag: 'en-US', name: 'English (United States)'),
    (tag: 'en-GB', name: 'English (United Kingdom)'),
    (tag: 'es-ES', name: 'Español'),
    (tag: 'fr-FR', name: 'Français'),
    (tag: 'de-DE', name: 'Deutsch'),
    (tag: 'pt-BR', name: 'Português (Brasil)'),
    (tag: 'it-IT', name: 'Italiano'),
    (tag: 'hi-IN', name: 'हिन्दी'),
    (tag: 'ar-SA', name: 'العربية'),
    (tag: 'zh-CN', name: '中文'),
    (tag: 'ja-JP', name: '日本語'),
  ];

  static String languageName(String tag) =>
      languages.firstWhere((item) => item.tag == tag, orElse: () => languages.first).name;

  static String get defaultBackendUrl => AppConfig.apiBaseUrl;
}
