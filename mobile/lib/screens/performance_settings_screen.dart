import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../core/app_services.dart';
import '../models/runtime_profile.dart';
import '../providers/runtime_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/status_chip.dart';

class PerformanceSettingsScreen extends StatelessWidget {
  const PerformanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final runtime = context.watch<RuntimeProvider>();
    final settings = context.watch<SettingsProvider>();
    final capability = runtime.capability;
    final override = settings.settings.processingModeOverride;

    return Scaffold(
      appBar: AppBar(title: const Text('Device Performance')),
      body: ListView(
        padding: A11y.screenPadding,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('This phone', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(capability?.summary ?? 'Reading device details...'),
                  if (capability != null) ...[
                    const SizedBox(height: 6),
                    Text('Acceleration: ${capability.accelerationLabel}'),
                    Text('AR support: ${capability.arSupported ? 'yes' : 'no'}'),
                    Text('Cameras: ${capability.cameraCount}'),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          StatusChipRow(
            children: [
              StatusChip(icon: Icons.speed, label: runtime.mode.name.toUpperCase()),
              StatusChip(
                icon: Icons.timer_outlined,
                label: '${runtime.effectiveIntervalMs} ms interval',
              ),
              StatusChip(
                icon: runtime.modelReady ? Icons.check_circle_outline : Icons.download_outlined,
                label: runtime.modelReady ? 'Model ready' : 'Model idle',
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Processing mode', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          RadioListTile<String?>(
            value: null,
            groupValue: override,
            title: const Text('Automatic'),
            subtitle: const Text('Choose from memory and CPU of this phone. Recommended.'),
            onChanged: (value) => _apply(context, null),
          ),
          for (final mode in ProcessingMode.values)
            RadioListTile<String?>(
              value: mode.key,
              groupValue: override,
              title: Text(mode.spokenName),
              subtitle: Text(mode.description),
              onChanged: (value) => _apply(context, value),
            ),
          const SizedBox(height: 12),
          if (runtime.explanation.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  runtime.explanation,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
          if (runtime.error != null) ...[
            const SizedBox(height: 12),
            Text(
              runtime.error!,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () async {
              await runtime.warmUp();
              if (runtime.modelReady) {
                await context.read<AppServices>().tts.speak(
                      'The object detection model is ready.',
                    );
              }
            },
            icon: const Icon(Icons.download_outlined),
            label: const Text('Load the detection model now'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: runtime.releaseModel,
            icon: const Icon(Icons.memory),
            label: const Text('Free the model from memory'),
          ),
          const SizedBox(height: 20),
          Text(
            'The app lowers the analysis rate when inference is slow and unloads the model '
            'when memory is short. If a delegate such as NNAPI or Metal is unavailable, '
            'inference falls back to the CPU.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _apply(BuildContext context, String? mode) async {
    final settings = context.read<SettingsProvider>();
    final runtime = context.read<RuntimeProvider>();
    await settings.setProcessingMode(mode);
    await runtime.applyOverride(mode);
    await settings.announce(
      mode == null ? 'Automatic processing mode selected.' : 'Processing mode set.',
    );
  }
}
