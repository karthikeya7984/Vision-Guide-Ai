import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../providers/assistant_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/camera_view.dart';
import 'ocr_screen.dart';

/// One photo at a time: describe the scene or read text, then stop. This screen
/// never uploads continuously.
class CameraAssistanceScreen extends StatefulWidget {
  const CameraAssistanceScreen({super.key});

  @override
  State<CameraAssistanceScreen> createState() => _CameraAssistanceScreenState();
}

class _CameraAssistanceScreenState extends State<CameraAssistanceScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final settings = context.read<SettingsProvider>().settings;
      final assistant = context.read<AssistantProvider>();
      await assistant.configure(settings);
      await assistant.initializeCamera();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final assistant = context.watch<AssistantProvider>();
    final settings = context.watch<SettingsProvider>().settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Camera Assistance')),
      body: SafeArea(
        child: ListView(
          padding: A11y.screenPadding,
          children: [
            CameraView(
              controller: assistant.camera,
              isBusy: assistant.isThinking || assistant.isStartingCamera,
              placeholder: const Text('The camera is starting.'),
            ),
            const SizedBox(height: 16),
            if (!settings.cloudAiEnabled)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Cloud scene understanding is off, so descriptions are not available. '
                    'You can turn it on in the privacy settings. Text reading works offline.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: assistant.isCameraReady && !assistant.isThinking
                  ? assistant.describeScene
                  : null,
              icon: const Icon(Icons.visibility_outlined),
              label: const Text('Describe the scene'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const OcrScreen(autoStart: true)),
              ),
              icon: const Icon(Icons.text_fields),
              label: const Text('Read text'),
            ),
            if (assistant.error != null) ...[
              const SizedBox(height: 12),
              Text(
                assistant.error!,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
              ),
            ],
            if (assistant.messages.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Latest description', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final message in assistant.messages.reversed.take(3))
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      message.text,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 20),
            Text(
              'The photo is sent to the server only when you press describe. '
              'It is deleted from the phone cache after the request.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
