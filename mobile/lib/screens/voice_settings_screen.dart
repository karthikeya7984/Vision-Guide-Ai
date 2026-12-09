import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../providers/settings_provider.dart';
import '../widgets/settings_tile.dart';

class VoiceSettingsScreen extends StatelessWidget {
  const VoiceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final current = settings.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Voice Settings')),
      body: ListView(
        padding: A11y.screenPadding,
        children: [
          Text('Speech speed', style: Theme.of(context).textTheme.titleMedium),
          Slider(
            value: current.speechSpeed,
            min: 0.2,
            max: 1.0,
            divisions: 8,
            label: current.speechSpeed.toStringAsFixed(2),
            semanticFormatterCallback: (value) => 'Speed ${(value * 100).round()} percent',
            onChanged: (value) => settings.setSpeechSpeed(value),
            onChangeEnd: (_) => settings.announce(
              'This is the new speed. Obstacle on your left, about two meters ahead.',
            ),
          ),
          Text('Volume', style: Theme.of(context).textTheme.titleMedium),
          Slider(
            value: current.speechVolume,
            min: 0,
            max: 1,
            divisions: 10,
            label: '${(current.speechVolume * 100).round()}%',
            semanticFormatterCallback: (value) => 'Volume ${(value * 100).round()} percent',
            onChanged: (value) => settings.setSpeechVolume(value),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => settings.announce(
              'This is a sample alert. Chair on your right, about one meter ahead.',
            ),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Play a sample'),
          ),
          SettingsSection(
            title: 'Alerts',
            children: [
              SettingsSwitchTile(
                title: 'Obstacle alerts',
                subtitle: 'Speak an alert when a new obstacle is detected',
                value: current.alertsEnabled,
                onChanged: settings.setAlertsEnabled,
              ),
              SettingsSwitchTile(
                title: 'Vibration for urgent alerts',
                subtitle: 'A strong vibration when an obstacle is very close',
                value: current.hapticAlerts,
                onChanged: settings.setHapticAlerts,
              ),
              SettingsSwitchTile(
                title: 'Voice commands',
                subtitle: 'Allow the microphone button to start voice commands',
                value: current.voiceCommandsEnabled,
                onChanged: settings.setVoiceCommandsEnabled,
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Urgent obstacle alerts interrupt a scene description. '
            'The same alert is not repeated for several seconds so that you hear the newest information.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
