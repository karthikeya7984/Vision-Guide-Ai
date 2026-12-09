import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../providers/settings_provider.dart';
import '../widgets/settings_tile.dart';
import 'about_screen.dart';
import 'help_emergency_screen.dart';
import 'language_settings_screen.dart';
import 'performance_settings_screen.dart';
import 'privacy_settings_screen.dart';
import 'voice_settings_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: A11y.screenPadding,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(settings.settings.userName, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Guest profile. Everything works without an account.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          SettingsSection(
            title: 'Accessibility',
            children: [
              SettingsNavTile(
                icon: Icons.volume_up_outlined,
                title: 'Voice settings',
                subtitle: 'Speech speed, volume, alerts and haptics',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const VoiceSettingsScreen()),
                ),
              ),
              SettingsNavTile(
                icon: Icons.translate,
                title: 'Language',
                subtitle: 'Speech and recognition language',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const LanguageSettingsScreen()),
                ),
              ),
            ],
          ),
          SettingsSection(
            title: 'Device',
            children: [
              SettingsNavTile(
                icon: Icons.memory,
                title: 'Device performance',
                subtitle: 'Processing mode, memory and model status',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PerformanceSettingsScreen()),
                ),
              ),
              SettingsNavTile(
                icon: Icons.shield_outlined,
                title: 'Privacy and security',
                subtitle: 'Cloud AI, route sync, app key, data use',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PrivacySettingsScreen()),
                ),
              ),
            ],
          ),
          SettingsSection(
            title: 'Support',
            children: [
              SettingsNavTile(
                icon: Icons.help_outline,
                title: 'Help and emergency',
                subtitle: 'How to use the app, emergency contact, permissions',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const HelpEmergencyScreen()),
                ),
              ),
              SettingsNavTile(
                icon: Icons.info_outline,
                title: 'About VisionGuide AI',
                subtitle: 'Version, licences and safety limits',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
