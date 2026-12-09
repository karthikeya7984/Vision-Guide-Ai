import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../providers/ocr_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/camera_view.dart';

class OcrScreen extends StatefulWidget {
  const OcrScreen({super.key, this.autoStart = false});

  final bool autoStart;

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final settings = context.read<SettingsProvider>().settings;
      final ocr = context.read<OcrProvider>();
      await ocr.initializeCamera(settings);
      if (widget.autoStart) {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (mounted) await ocr.readText();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ocr = context.watch<OcrProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Read Text')),
      body: SafeArea(
        child: ListView(
          padding: A11y.screenPadding,
          children: [
            CameraView(
              controller: ocr.camera,
              isBusy: ocr.isReading || ocr.isStarting,
              placeholder: const Text('Point the camera at printed text.'),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: ocr.isCameraReady && !ocr.isReading ? ocr.readText : null,
              icon: const Icon(Icons.document_scanner_outlined),
              label: Text(ocr.isReading ? 'Reading...' : 'Read the text'),
            ),
            if (ocr.error != null) ...[
              const SizedBox(height: 12),
              Text(
                ocr.error!,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
              ),
            ],
            if (ocr.text.isNotEmpty) ...[
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: SelectableText(
                    ocr.text,
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: ocr.speakAgain,
                      icon: const Icon(Icons.volume_up_outlined),
                      label: const Text('Read again'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: ocr.text));
                        if (!context.mounted) return;
                        await A11y.announce('Text copied');
                      },
                      icon: const Icon(Icons.copy),
                      label: const Text('Copy'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            Text(
              'Text recognition runs fully on the phone. No photo is uploaded. '
              'The accuracy depends on light, focus and the language pack installed.',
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
