import 'package:flutter/material.dart';

import '../accessibility/app_accessibility.dart';
import '../config/app_config.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: A11y.screenPadding,
        children: [
          Center(
            child: Image.asset(
              'assets/images/logo.png',
              width: 140,
              height: 140,
              semanticLabel: 'VisionGuide AI logo',
              errorBuilder: (_, __, ___) => Icon(
                Icons.visibility_outlined,
                size: 120,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            AppConfig.appName,
            style: theme.textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            AppConfig.tagline,
            style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Version ${AppConfig.version}',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('What runs where', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    'Obstacle detection, route memory and text recognition run on the phone. '
                    'Scene understanding is the only cloud feature and it runs only when you ask for it.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Models and licensing', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    'The object detector is a YOLOv8n model exported to TensorFlow Lite. '
                    'Ultralytics YOLOv8 is available under the AGPL-3.0 licence or a commercial '
                    'Ultralytics licence. Review that licence before you distribute this app. '
                    'The model file is not included and must be added as described in the project documentation.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Safety limits', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    'Detection can miss obstacles. Distance is an estimate. '
                    'Indoor position drifts. The app does not replace a cane, a guide dog, '
                    'a personal assistant or your own attention.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Open source licences'),
            subtitle: const Text('Libraries used by this app'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: AppConfig.appName,
              applicationVersion: AppConfig.version,
              applicationLegalese: AppConfig.tagline,
            ),
          ),
        ],
      ),
    );
  }
}
