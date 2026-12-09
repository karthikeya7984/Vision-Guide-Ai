import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../core/app_services.dart';
import '../models/route_model.dart';
import '../providers/connectivity_provider.dart';
import '../providers/navigation_provider.dart';
import '../providers/settings_provider.dart';
import 'return_navigation_screen.dart';
import 'route_details_screen.dart';

class SavedRoutesScreen extends StatefulWidget {
  const SavedRoutesScreen({super.key, this.selectForReturn = false});

  final bool selectForReturn;

  @override
  State<SavedRoutesScreen> createState() => _SavedRoutesScreenState();
}

class _SavedRoutesScreenState extends State<SavedRoutesScreen> {
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NavigationProvider>().refreshRoutes();
    });
  }

  Future<void> _openRoute(SavedRoute route) async {
    if (widget.selectForReturn) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ReturnNavigationScreen(route: route)),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => RouteDetailsScreen(route: route)),
    );
  }

  Future<void> _rename(SavedRoute route) async {
    final controller = TextEditingController(text: route.name);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rename route'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Route name'),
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
    if (name == null || name.trim().isEmpty) return;
    await context.read<NavigationProvider>().renameRoute(route.id, name.trim());
  }

  Future<void> _delete(SavedRoute route) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete route?'),
        content: Text('${route.name} and its landmarks will be removed from this phone.'),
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
    await context.read<NavigationProvider>().deleteRoute(route.id);
  }

  Future<void> _sync() async {
    final settings = context.read<SettingsProvider>().settings;
    if (!settings.routeSyncEnabled) {
      await context.read<AppServices>().tts.speak(
            'Route synchronisation is off. Turn it on in the privacy settings.',
          );
      return;
    }
    setState(() => _syncing = true);
    try {
      final navigation = context.read<NavigationProvider>();
      await context.read<AppServices>().backend.syncRoutes(navigation.routes);
      await context.read<AppServices>().tts.speak(
            '${navigation.routes.length} routes synchronised.',
          );
      await navigation.refreshRoutes();
    } catch (error) {
      await context.read<AppServices>().tts.speak(
            'Route synchronisation failed. The routes stay on this phone.',
          );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final navigation = context.watch<NavigationProvider>();
    final settings = context.watch<SettingsProvider>().settings;
    final online = context.watch<ConnectivityProvider>().isOnline;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.selectForReturn ? 'Select a route' : 'Saved Routes'),
        actions: [
          IconButton(
            tooltip: 'Synchronise routes',
            onPressed: _syncing || !online ? null : _sync,
            icon: _syncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_sync_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: navigation.refreshRoutes,
          child: navigation.loadingRoutes
              ? const Center(child: CircularProgressIndicator())
              : navigation.routes.isEmpty
                  ? ListView(
                      padding: A11y.screenPadding,
                      children: [
                        const SizedBox(height: 40),
                        Icon(Icons.route_outlined, size: 64, color: theme.colorScheme.primary),
                        const SizedBox(height: 16),
                        Text(
                          'No routes are saved.',
                          style: theme.textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Open Indoor Navigation and record a route. It is stored only on this phone.',
                          style: theme.textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: A11y.screenPadding,
                      itemCount: navigation.routes.length + 1,
                      itemBuilder: (context, index) {
                        if (index == navigation.routes.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Text(
                              settings.routeSyncEnabled
                                  ? 'Route sync is on. Use the cloud button to copy routes to the server.'
                                  : 'Routes are stored on this phone only.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          );
                        }
                        final route = navigation.routes[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            leading: const Icon(Icons.route_outlined, size: 32),
                            title: Text(route.name),
                            subtitle: Text(
                              '${route.landmarkCount} landmarks, '
                              '${route.distanceMeters.round()} meters, '
                              'updated ${_dateLabel(route.updatedAt)}',
                            ),
                            onTap: () => _openRoute(route),
                            trailing: PopupMenuButton<String>(
                              tooltip: 'Route actions',
                              onSelected: (value) {
                                switch (value) {
                                  case 'details':
                                    _openRoute(route);
                                  case 'rename':
                                    _rename(route);
                                  case 'delete':
                                    _delete(route);
                                }
                              },
                              itemBuilder: (context) => const [
                                PopupMenuItem(value: 'details', child: Text('Open details')),
                                PopupMenuItem(value: 'rename', child: Text('Rename')),
                                PopupMenuItem(value: 'delete', child: Text('Delete')),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ),
    );
  }

  String _dateLabel(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);
    if (difference.inDays == 0) return 'today';
    if (difference.inDays == 1) return 'yesterday';
    return '${difference.inDays} days ago';
  }
}
