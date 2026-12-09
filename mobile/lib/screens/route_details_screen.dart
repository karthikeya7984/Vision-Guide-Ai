import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../models/route_model.dart';
import '../providers/navigation_provider.dart';
import '../widgets/status_chip.dart';
import 'return_navigation_screen.dart';

class RouteDetailsScreen extends StatelessWidget {
  const RouteDetailsScreen({super.key, required this.route});

  final SavedRoute route;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final navigation = context.watch<NavigationProvider>();
    final current = navigation.routes.firstWhere(
      (item) => item.id == route.id,
      orElse: () => route,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(current.name),
        actions: [
          IconButton(
            tooltip: 'Delete route',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Delete route?'),
                  content: const Text('The route and its landmarks will be removed from this phone.'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
              if (confirmed != true) return;
              await navigation.deleteRoute(current.id);
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: A11y.screenPadding,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Route information', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 10),
                    Text('Start point: ${current.startingPoint.isEmpty ? 'not named' : current.startingPoint}'),
                    Text('Distance: ${current.distanceMeters.toStringAsFixed(1)} meters'),
                    Text('Landmarks: ${current.landmarkCount}'),
                    Text('Created: ${current.createdAt.toLocal()}'),
                    Text('Updated: ${current.updatedAt.toLocal()}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            StatusChipRow(
              children: [
                StatusChip(
                  icon: Icons.straighten,
                  label: '${current.distanceMeters.round()} m',
                ),
                StatusChip(
                  icon: Icons.landscape_outlined,
                  label: '${current.landmarkCount} landmarks',
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReturnNavigationScreen(route: current),
                ),
              ),
              icon: const Icon(Icons.navigation_outlined),
              label: const Text('Start return navigation'),
            ),
            const SizedBox(height: 20),
            Text('Saved landmarks', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (current.landmarks.isEmpty)
              Text(
                'No landmarks were recorded. Return guidance will have low confidence.',
                style: theme.textTheme.bodyMedium,
              )
            else
              for (final landmark in current.landmarks)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${landmark.sequenceNumber + 1}')),
                    title: Text(landmark.reference),
                    subtitle: Text(
                      'Position ${landmark.x.toStringAsFixed(1)}, ${landmark.y.toStringAsFixed(1)} meters. '
                      'Heading ${landmark.heading.round()} degrees.',
                    ),
                    trailing: const Icon(Icons.fingerprint),
                  ),
                ),
            const SizedBox(height: 16),
            Text(
              'Landmarks are 64 bit visual fingerprints, not photos. '
              'They cannot be used to rebuild an image of your home.',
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
