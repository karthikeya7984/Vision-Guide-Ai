import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../models/runtime_profile.dart';
import '../providers/navigation_provider.dart';
import '../providers/runtime_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/mode_card.dart';
import '../widgets/status_chip.dart';
import 'route_recording_screen.dart';
import 'saved_routes_screen.dart';

class IndoorNavigationScreen extends StatelessWidget {
  const IndoorNavigationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final runtime = context.watch<RuntimeProvider>();
    final navigation = context.watch<NavigationProvider>();
    final settings = context.watch<SettingsProvider>().settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Indoor Navigation')),
      body: SafeArea(
        child: ListView(
          padding: A11y.screenPadding,
          children: [
            Text(
              'No GPS is used. The app combines motion sensors with visual landmarks '
              'from the camera.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            StatusChipRow(
              children: [
                StatusChip(
                  icon: runtime.capability?.arSupported == true
                      ? Icons.view_in_ar_outlined
                      : Icons.sensors_off,
                  label: runtime.capability?.arSupported == true ? 'AR capable' : 'No AR support',
                  semanticLabel: runtime.capability?.arSupported == true
                      ? 'This phone supports AR, but this build uses sensor and visual landmark tracking'
                      : 'This phone has no AR support. Sensor and visual landmark tracking is used',
                ),
                StatusChip(
                  icon: Icons.sensors,
                  label: navigation.isCameraReady ? 'Sensors active' : 'Sensors idle',
                  semanticLabel: navigation.isCameraReady
                      ? 'Motion sensors and camera are active'
                      : 'Motion sensors are idle',
                ),
                StatusChip(
                  icon: Icons.collections_outlined,
                  label: '${navigation.routes.length} routes',
                  semanticLabel: '${navigation.routes.length} saved routes',
                ),
              ],
            ),
            const SizedBox(height: 20),
            ModeCard(
              icon: Icons.fiber_manual_record,
              title: 'Record a new route',
              subtitle: 'Walk the route once and save visual landmarks.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const RouteRecordingScreen()),
              ),
            ),
            const SizedBox(height: 12),
            ModeCard(
              icon: Icons.list_alt,
              title: 'Saved routes',
              subtitle: 'View, rename or delete routes, and start return navigation.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SavedRoutesScreen()),
              ),
            ),
            const SizedBox(height: 12),
            ModeCard(
              icon: Icons.undo,
              title: 'Return to a start point',
              subtitle: 'Guides you back along a saved route.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SavedRoutesScreen(selectForReturn: true),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('How accurate is it?', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(
                      'Position comes from the step counter and compass of the phone. '
                      'It drifts. Saved landmarks correct the drift when the camera recognises them. '
                      'When no landmark is recognised, the app says that the position is uncertain '
                      'and does not invent directions.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Processing mode: ${runtime.mode.spokenName}. '
                      '${settings.alertsEnabled ? 'Alerts are on.' : 'Alerts are off.'}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
