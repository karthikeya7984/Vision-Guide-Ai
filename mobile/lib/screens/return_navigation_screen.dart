import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../models/route_model.dart';
import '../providers/navigation_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/camera_view.dart';
import '../widgets/status_chip.dart';

class ReturnNavigationScreen extends StatefulWidget {
  const ReturnNavigationScreen({super.key, required this.route});

  final SavedRoute route;

  @override
  State<ReturnNavigationScreen> createState() => _ReturnNavigationScreenState();
}

class _ReturnNavigationScreenState extends State<ReturnNavigationScreen> {
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final navigation = context.read<NavigationProvider>();
      final settings = context.read<SettingsProvider>().settings;
      await navigation.initialize(settings);
      await navigation.beginSession();
      await navigation.startReturnNavigation(widget.route);
    });
  }

  Future<void> _stop() async {
    await context.read<NavigationProvider>().stopNavigation();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final navigation = context.watch<NavigationProvider>();
    final guidance = navigation.guidance;
    final confidence = guidance?.confidence ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text('Return: ${widget.route.name}'),
        actions: [
          IconButton(
            tooltip: 'Stop navigation',
            icon: const Icon(Icons.stop_circle_outlined),
            onPressed: _stop,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: A11y.screenPadding,
          children: [
            Semantics(
              liveRegion: true,
              label: guidance?.text ?? 'Waiting for the first position estimate.',
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      guidance?.text ?? 'Finding your position. Move the phone slowly to see the saved landmarks.',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      guidance == null
                          ? 'Waiting for camera and sensors.'
                          : '${guidance.distanceToTargetMeters.toStringAsFixed(1)} meters to the next point. '
                              'Deviation ${guidance.deviationMeters.toStringAsFixed(1)} meters.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('Position confidence', style: theme.textTheme.titleMedium),
                const Spacer(),
                Text('${(confidence * 100).round()}%'),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: confidence,
                minHeight: 12,
                color: confidence >= 0.5 ? theme.colorScheme.primary : theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              confidence >= 0.5
                  ? 'A saved landmark matches the current view.'
                  : 'Low confidence. Position comes from motion sensors only. Do not rely on it for exact directions.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            StatusChipRow(
              children: [
                StatusChip(
                  icon: Icons.explore_outlined,
                  label: 'Heading ${navigation.pose.heading.round()}°',
                  semanticLabel: 'Heading ${navigation.pose.heading.round()} degrees',
                ),
                StatusChip(
                  icon: Icons.directions_walk,
                  label: '${navigation.pose.steps} steps',
                ),
                StatusChip(
                  icon: navigation.landmarkMatch != null ? Icons.check_circle_outline : Icons.help_outline,
                  label: navigation.landmarkMatch != null ? 'Landmark found' : 'No landmark',
                  semanticLabel: navigation.landmarkMatch != null
                      ? 'A saved landmark is recognised'
                      : 'No saved landmark is recognised',
                ),
              ],
            ),
            const SizedBox(height: 16),
            CameraView(
              controller: navigation.camera,
              placeholder: const Text('Camera starts when this screen opens.'),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: navigation.repeatGuidance,
              icon: const Icon(Icons.replay),
              label: const Text('Repeat instruction'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _stop,
              icon: const Icon(Icons.stop),
              label: const Text('Stop navigation'),
            ),
            const SizedBox(height: 20),
            Text(
              'Indoor tracking is not exact and it can lose the route. '
              'If the app says that confidence is low, stop, orient yourself with your cane '
              'or ask a person nearby.',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
