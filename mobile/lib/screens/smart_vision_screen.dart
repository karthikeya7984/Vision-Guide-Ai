import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../core/app_services.dart';
import '../core/utils/geometry.dart';
import '../models/detection.dart';
import '../models/runtime_profile.dart';
import '../providers/runtime_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/vision_provider.dart';
import '../services/vision/alert_policy.dart';
import '../widgets/camera_view.dart';
import '../widgets/status_chip.dart';
import 'settings_screen.dart';

/// Brain 1: live obstacle detection with spoken alerts.
class SmartVisionScreen extends StatefulWidget {
  const SmartVisionScreen({super.key, this.autoStart = false});

  final bool autoStart;

  @override
  State<SmartVisionScreen> createState() => _SmartVisionScreenState();
}

class _SmartVisionScreenState extends State<SmartVisionScreen> {
  bool _startedAutomatically = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_startedAutomatically) return;
    _startedAutomatically = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.autoStart) await _start();
    });
  }

  Future<void> _start() async {
    final runtime = context.read<RuntimeProvider>();
    final settings = context.read<SettingsProvider>();
    if (runtime.profile == null) {
      await runtime.detect(overrideMode: settings.settings.processingModeOverride);
    }
    final profile = runtime.profile;
    if (profile == null) return;
    await context.read<VisionProvider>().start(
          profile: profile,
          settings: settings.settings,
        );
  }

  Future<void> _stopAndLeave() async {
    await context.read<VisionProvider>().stop();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vision = context.watch<VisionProvider>();
    final runtime = context.watch<RuntimeProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Vision'),
        actions: [
          IconButton(
            tooltip: 'Vision settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: A11y.screenPadding,
          children: [
            Semantics(
              label: vision.isRunning
                  ? 'Camera is running. ${vision.obstacles.isEmpty ? 'No objects recognised yet.' : '${vision.obstacles.length} objects recognised.'}'
                  : 'Camera is not running.',
              child: CameraView(
                controller: vision.camera,
                detections: vision.isRunning ? vision.obstacles.map((o) => o.detection).toList() : const [],
                isBusy: vision.isStarting || vision.cloudBusy,
                placeholder: const _CameraPlaceholder(),
              ),
            ),
            const SizedBox(height: 16),
            StatusChipRow(
              children: [
                StatusChip(
                  icon: Icons.speed,
                  label: runtime.mode.name.toUpperCase(),
                  semanticLabel: runtime.mode.spokenName,
                ),
                StatusChip(
                  icon: Icons.timer_outlined,
                  label: '${vision.inferenceMs} ms',
                  semanticLabel: 'Inference time ${vision.inferenceMs} milliseconds',
                ),
                StatusChip(
                  icon: Icons.visibility_outlined,
                  label: '${vision.framesProcessed} frames',
                  semanticLabel: '${vision.framesProcessed} frames analysed',
                ),
                if (runtime.degraded)
                  const StatusChip(
                    icon: Icons.trending_down,
                    label: 'Rate reduced',
                    semanticLabel: 'The analysis rate was reduced to keep the app fast',
                  ),
              ],
            ),
            if (vision.error != null) ...[
              const SizedBox(height: 12),
              _MessageBox(message: vision.error!, isError: true),
            ],
            if (vision.lastAlert != null) ...[
              const SizedBox(height: 12),
              _MessageBox(message: vision.lastAlert!),
            ],
            const SizedBox(height: 16),
            if (!vision.isRunning)
              FilledButton.icon(
                onPressed: vision.isStarting ? null : _start,
                icon: const Icon(Icons.play_arrow),
                label: Text(vision.isStarting ? 'Starting...' : 'Start vision'),
              )
            else
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                ),
                onPressed: _stopAndLeave,
                icon: const Icon(Icons.stop),
                label: const Text('Stop vision'),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: vision.isRunning
                        ? () async {
                            final text = describeSceneSummary(vision.obstacles);
                            await context.read<AppServices>().tts.speak(text, force: true);
                          }
                        : null,
                    icon: const Icon(Icons.summarize_outlined),
                    label: const Text('List objects'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: vision.isRunning ? vision.repeatLastAlert : null,
                    icon: const Icon(Icons.replay),
                    label: const Text('Repeat alert'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: vision.isRunning && !vision.cloudBusy ? vision.describeSurroundings : null,
              icon: const Icon(Icons.cloud_outlined),
              label: Text(vision.cloudBusy ? 'Asking the AI...' : 'Describe surroundings (cloud)'),
            ),
            if (vision.lastDescription != null) ...[
              const SizedBox(height: 12),
              _MessageBox(message: vision.lastDescription!),
            ],
            const SizedBox(height: 16),
            Text('Detected objects', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (vision.obstacles.isEmpty)
              Text(
                'The camera has not recognised an object in the last frame. '
                'Objects outside the field of view or without a trained category are not shown.',
                style: theme.textTheme.bodyMedium,
              )
            else
              for (final obstacle in vision.obstacles)
                _ObstacleTile(obstacle: obstacle),
            const SizedBox(height: 20),
            Text(
              'Distance is an estimate from the size of the object in the image. '
              'It is not a depth sensor measurement.',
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

class _CameraPlaceholder extends StatelessWidget {
  const _CameraPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.camera_alt_outlined, size: 48),
        const SizedBox(height: 8),
        Text(
          'Press start to open the camera.\nKeep the phone at chest height and point it forward.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isError ? scheme.errorContainer : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: isError ? scheme.onErrorContainer : scheme.onPrimaryContainer,
            ),
      ),
    );
  }
}

class _ObstacleTile extends StatelessWidget {
  const _ObstacleTile({required this.obstacle});

  final Obstacle obstacle;

  @override
  Widget build(BuildContext context) {
    final zone = switch (obstacle.zone) {
      HorizontalZone.left => 'left',
      HorizontalZone.center => 'ahead',
      HorizontalZone.right => 'right',
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          obstacle.priority == ObstaclePriority.urgent
              ? Icons.warning_amber_rounded
              : Icons.crop_square,
        ),
        title: Text(obstacle.label),
        subtitle: Text('${obstacle.distancePhrase}, $zone'),
        trailing: Text('${(obstacle.detection.confidence * 100).round()}%'),
      ),
    );
  }
}
