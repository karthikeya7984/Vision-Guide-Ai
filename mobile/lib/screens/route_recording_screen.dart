import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../providers/navigation_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/camera_view.dart';
import '../widgets/status_chip.dart';

class RouteRecordingScreen extends StatefulWidget {
  const RouteRecordingScreen({super.key});

  @override
  State<RouteRecordingScreen> createState() => _RouteRecordingScreenState();
}

class _RouteRecordingScreenState extends State<RouteRecordingScreen> {
  final TextEditingController _routeName = TextEditingController();
  final TextEditingController _landmarkName = TextEditingController();
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final settings = context.read<SettingsProvider>().settings;
      final navigation = context.read<NavigationProvider>();
      await navigation.initialize(settings);
      await navigation.beginSession();
    });
  }

  @override
  void dispose() {
    _routeName.dispose();
    _landmarkName.dispose();
    super.dispose();
  }

  Future<void> _stopAndSave() async {
    final navigation = context.read<NavigationProvider>();
    final controller = TextEditingController(text: _routeName.text);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Save route'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Route name',
            hintText: 'For example: kitchen to bedroom',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null) return;
    _routeName.text = name;
    await navigation.stopRecording(name);
    if (!mounted) return;
    await navigation.endSession();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final navigation = context.watch<NavigationProvider>();

    return PopScope(
      canPop: !navigation.isRecording,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Discard recording?'),
            content: const Text('The recorded route is not saved yet.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Keep recording'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Discard'),
              ),
            ],
          ),
        );
        if (leave == true && context.mounted) {
          navigation.discardRecording();
          await navigation.endSession();
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Record Route')),
        body: SafeArea(
          child: ListView(
            padding: A11y.screenPadding,
            children: [
              CameraView(
                controller: navigation.camera,
                placeholder: const Text('Camera starts when the screen opens.'),
                isBusy: navigation.isStartingCamera,
              ),
              const SizedBox(height: 16),
              StatusChipRow(
                children: [
                  StatusChip(
                    icon: Icons.place_outlined,
                    label: '${navigation.recordedDistance.toStringAsFixed(1)} m',
                    semanticLabel:
                        '${navigation.recordedDistance.toStringAsFixed(1)} meters walked',
                  ),
                  StatusChip(
                    icon: Icons.landscape_outlined,
                    label: '${navigation.recordedLandmarkCount} landmarks',
                  ),
                  StatusChip(
                    icon: Icons.explore_outlined,
                    label: 'Heading ${navigation.pose.heading.round()} degrees',
                  ),
                ],
              ),
              if (navigation.error != null) ...[
                const SizedBox(height: 12),
                Text(
                  navigation.error!,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              if (!navigation.isRecording)
                FilledButton.icon(
                  onPressed: navigation.isCameraReady ? navigation.startRecording : null,
                  icon: const Icon(Icons.fiber_manual_record),
                  label: const Text('Start recording'),
                )
              else ...[
                FilledButton.icon(
                  onPressed: _stopAndSave,
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.error,
                    foregroundColor: theme.colorScheme.onError,
                  ),
                  icon: const Icon(Icons.stop),
                  label: const Text('Stop and save route'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final name = await showDialog<String>(
                      context: context,
                      builder: (dialogContext) {
                        final controller = TextEditingController(text: _landmarkName.text);
                        return AlertDialog(
                          title: const Text('Name this landmark'),
                          content: TextField(
                            controller: controller,
                            autofocus: true,
                            decoration: const InputDecoration(
                              hintText: 'For example: kitchen door',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(dialogContext).pop(null),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
                              child: const Text('Save landmark'),
                            ),
                          ],
                        );
                      },
                    );
                    if (name != null && name.trim().isNotEmpty) {
                      navigation.labelLandmark(name.trim());
                    }
                  },
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Name the last landmark'),
                ),
              ],
              const SizedBox(height: 20),
              Text(
                'Walk slowly at a normal pace. The app stores one fingerprint about every two meters. '
                'No photos and no audio are stored.',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
