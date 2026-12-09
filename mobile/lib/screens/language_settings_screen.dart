import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../models/user_settings.dart';
import '../providers/settings_provider.dart';

class LanguageSettingsScreen extends StatelessWidget {
  const LanguageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsProvider>();
    final current = settings.settings.language;

    return Scaffold(
      appBar: AppBar(title: const Text('Language')),
      body: ListView(
        padding: A11y.screenPadding,
        children: [
          Text(
            'The phone speech engine and speech recognition use this language. '
            'If the engine does not have a voice for a language, the test below tells you.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          for (final language in UserSettings.languages)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: RadioListTile<String>(
                value: language.tag,
                groupValue: current,
                title: Text(language.name),
                subtitle: Text(language.tag),
                onChanged: (value) async {
                  if (value == null) return;
                  await settings.setLanguage(value);
                  await settings.announce(
                    'Language changed to ${language.name}.',
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => settings.announce(
              'This is a sample instruction in the selected language.',
            ),
            icon: const Icon(Icons.volume_up_outlined),
            label: const Text('Test the selected voice'),
          ),
          const SizedBox(height: 20),
          Text(
            'Object names in alerts come from the detection model and are in English. '
            'Positions, distances and instructions are spoken in the selected language.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
