import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../core/app_services.dart';
import '../providers/settings_provider.dart';
import '../widgets/settings_tile.dart';

class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  final TextEditingController _apiKey = TextEditingController();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final key = await context.read<AppServices>().backend.readApiKey();
      if (mounted && key != null) {
        setState(() => _apiKey.text = key);
      }
    });
  }

  @override
  void dispose() {
    _apiKey.dispose();
    super.dispose();
  }

  Future<void> _toggleCloud(bool value) async {
    final settings = context.read<SettingsProvider>();
    if (value) {
      final agreed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Send photos to the AI service?'),
          content: const Text(
            'When you press describe, one photo is sent to the configured server for analysis. '
            'No photo is sent while the camera preview runs. The server must be configured '
            'by the administrator. Obstacle detection stays on the phone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('I understand'),
            ),
          ],
        ),
      );
      if (agreed != true) return;
    }
    await settings.setCloudAiEnabled(value);
    await context.read<AppServices>().tts.speak(
          value ? 'Cloud scene understanding is on.' : 'Cloud scene understanding is off.',
        );
  }

  Future<void> _saveKey() async {
    await context.read<AppServices>().backend.saveApiKey(_apiKey.text.trim());
    if (!mounted) return;
    await context.read<AppServices>().tts.speak('The app key was saved securely.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsProvider>();
    final current = settings.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy and Security')),
      body: ListView(
        padding: A11y.screenPadding,
        children: [
          Text(
            'Obstacle detection, route memory and text reading work on this phone. '
            'The camera is opened only while a screen needs it. Images are not recorded.',
            style: theme.textTheme.bodyMedium,
          ),
          SettingsSection(
            title: 'Cloud features',
            children: [
              SettingsSwitchTile(
                title: 'Cloud scene understanding',
                subtitle: 'Send one photo when you ask for a description. Off by default.',
                value: current.cloudAiEnabled,
                onChanged: _toggleCloud,
              ),
              SettingsSwitchTile(
                title: 'Route synchronisation',
                subtitle: 'Copy saved routes to the server. Off by default.',
                value: current.routeSyncEnabled,
                onChanged: settings.setRouteSyncEnabled,
              ),
            ],
          ),
          SettingsSection(
            title: 'App key',
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'The server key is stored in the secure storage of the phone, '
                      'not in the database and not in the source code.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _apiKey,
                      obscureText: _obscure,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: 'Server API key',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: _obscure ? 'Show key' : 'Hide key',
                          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Server: ${context.read<AppServices>().backend.baseUrl}',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: _saveKey,
                      child: const Text('Save key'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SettingsSection(
            title: 'Data on this phone',
            children: const [
              ListTile(
                leading: Icon(Icons.photo_outlined),
                title: Text('Captured images'),
                subtitle: Text('Temporary photos are deleted after each request. No gallery writes.'),
              ),
              ListTile(
                leading: Icon(Icons.fingerprint),
                title: Text('Landmarks'),
                subtitle: Text(
                  'Each landmark is a 64 bit visual fingerprint with a position. '
                  'It cannot be turned back into a photo.',
                ),
              ),
              ListTile(
                leading: Icon(Icons.location_off_outlined),
                title: Text('Location'),
                subtitle: Text('The app does not use GPS and does not request location permission.'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Cloud requests are made over the network to the address shown above. '
            'The server must use HTTPS in production. Keys belong in the server environment, '
            'never in this app.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
