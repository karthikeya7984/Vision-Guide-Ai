import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../accessibility/app_accessibility.dart';
import '../config/app_config.dart';
import '../core/app_services.dart';
import '../core/utils/app_log.dart';
import '../models/runtime_profile.dart';
import '../providers/connectivity_provider.dart';
import '../providers/runtime_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/vision_provider.dart';
import '../providers/voice_provider.dart';
import '../services/speech/command_parser.dart';
import '../widgets/mode_card.dart';
import '../widgets/status_chip.dart';
import 'ai_assistant_screen.dart';
import 'camera_assistance_screen.dart';
import 'help_emergency_screen.dart';
import 'indoor_navigation_screen.dart';
import 'ocr_screen.dart';
import 'route_recording_screen.dart';
import 'saved_routes_screen.dart';
import 'settings_screen.dart';
import 'smart_vision_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _bootstrapped = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bootstrapped) return;
    _bootstrapped = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    final settings = context.read<SettingsProvider>();
    final runtime = context.read<RuntimeProvider>();
    final voice = context.read<VoiceProvider>();
    voice.onCommand = _handleVoiceCommand;
    await runtime.detect(overrideMode: settings.settings.processingModeOverride);
    if (!mounted) return;
    final profile = runtime.profile;
    if (profile != null) {
      await context.read<AppServices>().tts.speak(
            '${AppConfig.appName} is ready. ${profile.mode.spokenName}. '
            'Three tools are available: smart vision, indoor navigation and ask AI.',
          );
    }
  }

  @override
  void dispose() {
    final voice = context.read<VoiceProvider>();
    voice.onCommand = null;
    super.dispose();
  }

  Future<void> _startVoice() async {
    final settings = context.read<SettingsProvider>().settings;
    if (!settings.voiceCommandsEnabled) {
      await context.read<AppServices>().tts.speak(
            'Voice commands are turned off in the voice settings.',
          );
      return;
    }
    await context.read<VoiceProvider>().listenOnce(language: settings.language);
  }

  Future<void> _handleVoiceCommand(VoiceCommandMatch match) async {
    if (!mounted) return;
    final tts = context.read<AppServices>().tts;
    switch (match.command) {
      case VoiceCommand.startVision:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const SmartVisionScreen(autoStart: true)),
        );
      case VoiceCommand.stopVision:
        await context.read<VisionProvider>().stop();
      case VoiceCommand.startNavigation:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const IndoorNavigationScreen()),
        );
      case VoiceCommand.rememberRoute:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const RouteRecordingScreen()),
        );
      case VoiceCommand.returnHome:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const SavedRoutesScreen(selectForReturn: true)),
        );
      case VoiceCommand.describeSurroundings:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const AiAssistantScreen(autoDescribe: true)),
        );
      case VoiceCommand.readText:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const OcrScreen(autoStart: true)),
        );
      case VoiceCommand.repeatLast:
        await tts.repeatLast();
      case VoiceCommand.stopAssistance:
        await context.read<VisionProvider>().stop();
        await tts.speak('Assistance stopped.');
      case VoiceCommand.emergency:
        await _callEmergency();
      case VoiceCommand.openSettings:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
        );
      case VoiceCommand.unknown:
        await tts.speak('That command is not supported.');
    }
  }

  Future<void> _callEmergency() async {
    final contact = context.read<SettingsProvider>().settings.emergencyContact;
    if (contact.isEmpty) {
      await context.read<AppServices>().tts.speak(
            'No emergency contact is saved. Add one in the help and emergency screen.',
          );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const HelpEmergencyScreen()),
      );
      return;
    }
    final uri = Uri(scheme: 'tel', path: contact);
    try {
      final opened = await launchUrl(uri);
      if (!opened) throw Exception('Could not open the phone app');
    } catch (error) {
      AppLog.warn('Emergency call failed', error: error);
      await context.read<AppServices>().tts.speak(
            'The phone app could not be opened. Your emergency contact is $contact.',
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsProvider>();
    final runtime = context.watch<RuntimeProvider>();
    final connectivity = context.watch<ConnectivityProvider>();
    final voice = context.watch<VoiceProvider>();
    final profile = runtime.profile;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/logo.png',
                width: 36,
                height: 36,
                semanticLabel: 'VisionGuide AI logo',
                errorBuilder: (_, __, ___) => const Icon(Icons.visibility_outlined),
              ),
            ),
            const SizedBox(width: 12),
            const Text(AppConfig.appName),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: A11y.screenPadding,
              children: [
                Text(
                  'Hello, ${settings.settings.userName}',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  AppConfig.tagline,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 16),
                StatusChipRow(
                  children: [
                    StatusChip(
                      icon: connectivity.isOnline ? Icons.wifi : Icons.wifi_off,
                      label: connectivity.label,
                      semanticLabel: 'Connection: ${connectivity.label}',
                    ),
                    StatusChip(
                      icon: Icons.speed,
                      label: profile?.mode.name.toUpperCase() ?? 'Detecting',
                      semanticLabel:
                          'Processing mode: ${profile?.mode.spokenName ?? 'detecting device'}',
                    ),
                    StatusChip(
                      icon: settings.settings.cloudAiEnabled ? Icons.cloud_outlined : Icons.offline_bolt_outlined,
                      label: settings.settings.cloudAiEnabled ? 'Cloud AI on' : 'Local only',
                      semanticLabel: settings.settings.cloudAiEnabled
                          ? 'Cloud scene understanding is on'
                          : 'All processing stays on the phone',
                    ),
                  ],
                ),
                if (runtime.error != null) ...[
                  const SizedBox(height: 12),
                  _NoticeCard(message: runtime.error!),
                ],
                if (voice.error != null) ...[
                  const SizedBox(height: 12),
                  _NoticeCard(message: voice.error!),
                ],
                const SizedBox(height: 20),
                ModeCard(
                  icon: Icons.camera_alt_outlined,
                  title: 'Smart Vision',
                  subtitle: 'Detect obstacles and nearby objects.',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const SmartVisionScreen()),
                  ),
                  trailing: profile == null
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: StatusChip(
                            icon: Icons.memory,
                            label: profile.mode.name.toUpperCase(),
                          ),
                        ),
                ),
                const SizedBox(height: 12),
                ModeCard(
                  icon: Icons.route_outlined,
                  title: 'Indoor Navigation',
                  subtitle: 'Remember routes and navigate indoors.',
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const IndoorNavigationScreen()),
                    );
                  },
                ),
                const SizedBox(height: 12),
                ModeCard(
                  icon: Icons.question_answer_outlined,
                  title: 'Ask AI',
                  subtitle: 'Understand your surroundings.',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const AiAssistantScreen()),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: voice.isBusy ? null : _startVoice,
                  icon: voice.isListening
                      ? const Icon(Icons.graphic_eq)
                      : const Icon(Icons.mic_none),
                  label: Text(voice.isListening ? 'Listening...' : 'Start Voice Assistant'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => context.read<AppServices>().tts.repeatLast(),
                        icon: const Icon(Icons.replay),
                        label: const Text('Repeat'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _callEmergency,
                        icon: const Icon(Icons.emergency_outlined),
                        label: const Text('Emergency'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const CameraAssistanceScreen()),
                  ),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Camera Assistance'),
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Safety reminder', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Text(
                          'VisionGuide AI does not replace your cane, guide dog or escort. '
                          'It cannot see every obstacle and it never announces that a path is safe.',
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          profile?.reason ?? 'Checking the capabilities of this phone...',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: scheme.onErrorContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
