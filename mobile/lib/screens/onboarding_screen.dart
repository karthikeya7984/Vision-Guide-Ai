import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../config/app_config.dart';
import '../core/app_services.dart';
import '../models/user_settings.dart';
import '../providers/settings_provider.dart';
import 'home_screen.dart';

/// First run: introduction, accessibility setup, permissions, voice language.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _page = 0;
  bool _cameraGranted = false;
  bool _microphoneGranted = false;
  String _language = 'en-US';

  static const int _pageCount = 5;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>();
    _language = settings.settings.language;
    _cameraGranted = false;
    _microphoneGranted = false;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final settings = context.read<SettingsProvider>();
    await settings.setLanguage(_language);
    await settings.completeOnboarding();
    await context.read<AppServices>().tts.speak(
          'Welcome to VisionGuide AI. You can start smart vision from the home screen.',
        );
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
    );
  }

  Future<void> _requestPermission(Permission permission, bool microphone) async {
    final status = await permission.request();
    setState(() {
      if (microphone) {
        _microphoneGranted = status.isGranted;
      } else {
        _cameraGranted = status.isGranted;
      }
    });
    if (!status.isGranted) {
      await A11y.announce(
        'Permission is not granted. You can allow it later in the settings of the phone.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text(_page == 0 ? AppConfig.appName : 'Setup ${_page} of ${_pageCount - 1}'),
        actions: [
          TextButton(
            onPressed: _finish,
            child: const Text('Skip'),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView(
              controller: _controller,
              onPageChanged: (index) => setState(() => _page = index),
              children: [
                _WelcomePage(tagline: AppConfig.tagline),
                const _IntroductionPage(),
                _AccessibilityPage(settings: settings),
                _PermissionsPage(
                  cameraGranted: _cameraGranted,
                  microphoneGranted: _microphoneGranted,
                  onCamera: () => _requestPermission(Permission.camera, false),
                  onMicrophone: () => _requestPermission(Permission.microphone, true),
                  onOpenSettings: openAppSettings,
                ),
                _VoicePage(
                  language: _language,
                  onLanguage: (value) => setState(() => _language = value),
                  onTest: (text) async {
                    await settings.setLanguage(_language);
                    await settings.announce(text);
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: A11y.screenPadding,
            child: Row(
              children: [
                if (_page > 0)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _controller.previousPage(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                      ),
                      child: const Text('Back'),
                    ),
                  ),
                if (_page > 0) const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () {
                      if (_page == _pageCount - 1) {
                        _finish();
                      } else {
                        _controller.nextPage(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOut,
                        );
                      }
                    },
                    child: Text(_page == _pageCount - 1 ? 'Start using the app' : 'Continue'),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'Guest mode. No account is needed for offline obstacle detection.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({required this.tagline});

  final String tagline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: A11y.screenPadding,
      child: Column(
        children: [
          const SizedBox(height: 20),
          Image.asset(
            'assets/images/logo.png',
            width: 180,
            height: 180,
            semanticLabel: 'VisionGuide AI logo: an eye shaped like a navigation arrow',
            errorBuilder: (_, __, ___) => Icon(
              Icons.visibility_outlined,
              size: 140,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            AppConfig.appName,
            style: theme.textTheme.displaySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            tagline,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          Text(
            'VisionGuide AI uses the camera of your phone to find obstacles, '
            'remember indoor routes and describe your surroundings. '
            'It speaks short instructions and works offline for obstacle detection.',
            style: theme.textTheme.bodyLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          Semantics(
            readOnly: true,
            label: 'Safety notice',
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'This app supports you. It does not replace a cane, a guide dog or '
                  'an escort. It cannot see everything and it never says that a path is safe.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IntroductionPage extends StatelessWidget {
  const _IntroductionPage();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = const [
      ('Smart vision', 'Detects people, chairs, doors, vehicles and other obstacles, and speaks their position.'),
      ('Indoor navigation', 'Records a route with visual landmarks and guides you back to the start point.'),
      ('Ask AI', 'Takes a photo on your request and describes the scene, signs and text.'),
      ('Voice first', 'Say start vision, describe my surroundings or read this text.'),
    ];
    return SingleChildScrollView(
      padding: A11y.screenPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('What the app does', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 16),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Card(
                child: ListTile(
                  leading: Icon(
                    switch (item.$1) {
                      'Smart vision' => Icons.camera_alt_outlined,
                      'Indoor navigation' => Icons.route_outlined,
                      'Ask AI' => Icons.question_answer_outlined,
                      _ => Icons.mic_none,
                    },
                    size: 32,
                  ),
                  title: Text(item.$1, style: theme.textTheme.titleMedium),
                  subtitle: Text(item.$2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AccessibilityPage extends StatelessWidget {
  const _AccessibilityPage({required this.settings});

  final SettingsProvider settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = settings.settings;
    return SingleChildScrollView(
      padding: A11y.screenPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Make the app comfortable', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            'You can change these settings at any time.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          Text('Text size', style: theme.textTheme.titleMedium),
          Slider(
            value: current.textScale,
            min: 0.9,
            max: 1.6,
            divisions: 7,
            label: '${(current.textScale * 100).round()} percent',
            semanticFormatterCallback: (value) => '${(value * 100).round()} percent',
            onChanged: (value) => settings.setTextScale(value),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            title: const Text('High contrast theme'),
            subtitle: const Text('Dark background with bright text'),
            value: current.highContrast,
            onChanged: settings.setHighContrast,
          ),
          ListTile(
            title: const Text('Theme'),
            subtitle: Text(switch (current.themeMode) {
              ThemeMode.light => 'Light',
              ThemeMode.dark => 'Dark',
              ThemeMode.system => 'Follow the phone',
            }),
            trailing: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                ButtonSegment(value: ThemeMode.system, label: Text('Auto')),
              ],
              selected: {current.themeMode},
              onSelectionChanged: (value) => settings.setThemeMode(value.first),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            settings.textScale >= 1.3
                ? 'Large text is on. Buttons grow with the text.'
                : 'Drag the slider to enlarge all text.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionsPage extends StatelessWidget {
  const _PermissionsPage({
    required this.cameraGranted,
    required this.microphoneGranted,
    required this.onCamera,
    required this.onMicrophone,
    required this.onOpenSettings,
  });

  final bool cameraGranted;
  final bool microphoneGranted;
  final VoidCallback onCamera;
  final VoidCallback onMicrophone;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: A11y.screenPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Permissions', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            'The camera is required for obstacle detection. The microphone is required '
            'for voice commands. Speech output needs no permission. Location is not used '
            'because indoor navigation does not depend on GPS.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          _PermissionRow(
            icon: Icons.photo_camera_outlined,
            title: 'Camera',
            description: 'Find obstacles and read text. Images stay on the phone unless you ask for a description.',
            granted: cameraGranted,
            onPressed: onCamera,
          ),
          const SizedBox(height: 12),
          _PermissionRow(
            icon: Icons.mic_none,
            title: 'Microphone',
            description: 'Voice commands such as start vision and return home.',
            granted: microphoneGranted,
            onPressed: onMicrophone,
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: onOpenSettings,
            icon: const Icon(Icons.settings_outlined),
            label: const Text('Open phone settings'),
          ),
        ],
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.title,
    required this.description,
    required this.granted,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool granted;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(title, style: Theme.of(context).textTheme.titleMedium),
                ),
                Icon(
                  granted ? Icons.check_circle : Icons.radio_button_unchecked,
                  semanticLabel: granted ? 'Granted' : 'Not granted',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(description, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onPressed,
              child: Text(granted ? 'Allow again' : 'Allow $title'),
            ),
          ],
        ),
      ),
    );
  }
}

class _VoicePage extends StatelessWidget {
  const _VoicePage({
    required this.language,
    required this.onLanguage,
    required this.onTest,
  });

  final String language;
  final ValueChanged<String> onLanguage;
  final Future<void> Function(String text) onTest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: A11y.screenPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Voice and language', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            'The phone speech engine reads alerts in this language. '
            'The available languages depend on the engine installed on the phone.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            initialValue: language,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Language for speech and recognition',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final item in UserSettings.languages)
                DropdownMenuItem(value: item.tag, child: Text(item.name)),
            ],
            onChanged: (value) {
              if (value != null) onLanguage(value);
            },
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => onTest(
              'This is how VisionGuide AI speaks. Obstacle on your left, about two meters ahead.',
            ),
            child: const Text('Test the voice'),
          ),
          const SizedBox(height: 24),
          Text(
            'Commands: start vision, stop vision, start navigation, remember this route, '
            'return home, describe my surroundings, read this text, repeat last instruction, '
            'stop assistance.',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
