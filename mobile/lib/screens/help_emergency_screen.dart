import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../accessibility/app_accessibility.dart';
import '../core/app_services.dart';
import '../providers/settings_provider.dart';
import '../providers/vision_provider.dart';
import '../widgets/settings_tile.dart';

class HelpEmergencyScreen extends StatefulWidget {
  const HelpEmergencyScreen({super.key});

  @override
  State<HelpEmergencyScreen> createState() => _HelpEmergencyScreenState();
}

class _HelpEmergencyScreenState extends State<HelpEmergencyScreen> {
  late final TextEditingController _contact;

  @override
  void initState() {
    super.initState();
    _contact = TextEditingController(
      text: context.read<SettingsProvider>().settings.emergencyContact,
    );
  }

  @override
  void dispose() {
    _contact.dispose();
    super.dispose();
  }

  Future<void> _callContact() async {
    final number = _contact.text.trim();
    if (number.isEmpty) {
      await context.read<AppServices>().tts.speak('Enter an emergency contact first.');
      return;
    }
    await context.read<SettingsProvider>().setEmergencyContact(number);
    try {
      final opened = await launchUrl(Uri(scheme: 'tel', path: number));
      if (!opened) throw Exception('No dialler');
    } catch (_) {
      await context.read<AppServices>().tts.speak(
            'The phone app could not be opened. The saved number is $number.',
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Help and Emergency')),
      body: ListView(
        padding: A11y.screenPadding,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Emergency contact', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _contact,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone number',
                      hintText: 'For example: +1 555 0100',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => settings.setEmergencyContact(_contact.text),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _callContact,
                    icon: const Icon(Icons.call),
                    label: const Text('Call the emergency contact'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'The app does not call emergency services automatically. '
                    'Use your normal emergency number if you are in danger.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: () async {
              await context.read<VisionProvider>().stop();
              await context.read<AppServices>().tts.stop();
              await context.read<AppServices>().tts.speak('Assistance stopped.');
            },
            icon: const Icon(Icons.stop),
            label: const Text('Stop all assistance'),
          ),
          SettingsSection(
            title: 'Permissions',
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Camera'),
                subtitle: const Text('Needed for obstacle detection and reading text'),
                trailing: IconButton(
                  tooltip: 'Request camera permission',
                  icon: const Icon(Icons.open_in_new),
                  onPressed: () async {
                    final status = await Permission.camera.request();
                    if (!context.mounted) return;
                    await context.read<AppServices>().tts.speak(
                          status.isGranted
                              ? 'Camera permission is granted.'
                              : 'Camera permission is not granted. Open the phone settings to allow it.',
                        );
                  },
                ),
              ),
              ListTile(
                leading: const Icon(Icons.mic_none),
                title: const Text('Microphone'),
                subtitle: const Text('Needed for voice commands'),
                trailing: IconButton(
                  tooltip: 'Request microphone permission',
                  icon: const Icon(Icons.open_in_new),
                  onPressed: () async {
                    final status = await Permission.microphone.request();
                    if (!context.mounted) return;
                    await context.read<AppServices>().tts.speak(
                          status.isGranted
                              ? 'Microphone permission is granted.'
                              : 'Microphone permission is not granted.',
                        );
                  },
                ),
              ),
              ListTile(
                leading: const Icon(Icons.settings_outlined),
                title: const Text('All app permissions'),
                subtitle: const Text('Open the permission settings of this app'),
                onTap: openAppSettings,
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 20),
            child: ExpansionTile(
              title: Text('The camera does not start'),
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                    'Close other apps that use the camera. Check the camera permission in the phone settings. '
                    'If the phone is very low on memory, choose lite mode in device performance settings.',
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: ExpansionTile(
              title: Text('No obstacles are announced'),
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                    'The model file must be installed as described in the project documentation. '
                    'Check that alerts are on in voice settings. A plain wall or an object without a '
                    'trained category is not detected.',
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: ExpansionTile(
              title: Text('Return navigation loses the route'),
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                    'Indoor tracking drifts. Stop and turn slowly so the camera can recognise a saved landmark. '
                    'If confidence stays low, the app will tell you. Do not rely on exact directions.',
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: ExpansionTile(
              title: Text('Cloud description is not available'),
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                    'Check the internet connection and that cloud scene understanding is on. '
                    'The server needs an AI provider key. Offline obstacle detection keeps working.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
