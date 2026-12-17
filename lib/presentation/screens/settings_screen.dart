import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/logic/formatters.dart';
import '../../domain/models/scanned_file.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(swipeCleanProvider);
    final notifier = ref.read(swipeCleanProvider.notifier);
    final settings = state.settings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _SectionLabel('Appearance'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Theme', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                      ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                      ButtonSegment(value: ThemeMode.system, label: Text('System')),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (val) {
                      notifier.updateSettings(settings.copyWith(themeMode: val.first));
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _SectionLabel('Deck & Cleanup'),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Default sort order'),
                  subtitle: Text(settings.defaultSort.label),
                  trailing: DropdownButton<SortOption>(
                    value: settings.defaultSort,
                    underline: const SizedBox.shrink(),
                    onChanged: (val) {
                      if (val != null) {
                        notifier.updateSettings(settings.copyWith(defaultSort: val));
                      }
                    },
                    items: SortOption.values
                        .map((o) => DropdownMenuItem(value: o, child: Text(o.label)))
                        .toList(),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Haptic feedback'),
                  subtitle: const Text('Vibrate softly when crossing swipe threshold'),
                  value: settings.hapticsEnabled,
                  onChanged: (val) {
                    notifier.updateSettings(settings.copyWith(hapticsEnabled: val));
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Recycle bin retention'),
                  subtitle: Text('Auto-purge after ${settings.binRetentionDays} days'),
                  trailing: DropdownButton<int>(
                    value: settings.binRetentionDays,
                    underline: const SizedBox.shrink(),
                    onChanged: (days) {
                      if (days != null) {
                        notifier.updateSettings(settings.copyWith(binRetentionDays: days));
                      }
                    },
                    items: const [7, 14, 30, 60, 90]
                        .map((d) => DropdownMenuItem(value: d, child: Text('$d days')))
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionLabel('Storage & Permissions'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    state.permissions.hasFullMediaAccess ? Icons.check_circle : Icons.warning_amber_rounded,
                    color: state.permissions.hasFullMediaAccess ? AppTheme.emerald : AppTheme.amber,
                  ),
                  title: const Text('Media access'),
                  subtitle: Text(
                    state.permissions.hasFullMediaAccess
                        ? 'Full Photos, Videos & Audio access granted'
                        : state.permissions.isPartialMediaAccess
                            ? 'Partial access only — tap to allow all media'
                            : 'Tap to grant media permissions',
                  ),
                  onTap: () {
                    if (state.permissions.isPartialMediaAccess) {
                      notifier.openAppSettings();
                    } else {
                      notifier.requestMediaPermissions();
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    state.permissions.allFilesGranted ? Icons.check_circle : Icons.folder_open_rounded,
                    color: state.permissions.allFilesGranted ? AppTheme.emerald : scheme.primary,
                  ),
                  title: const Text('All files access'),
                  subtitle: Text(
                    state.permissions.allFilesGranted
                        ? 'Granted — scanning Documents, Downloads & Others'
                        : 'Optional — required for Documents, APKs & non-media bin',
                  ),
                  onTap: notifier.openAllFilesSettings,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionLabel('Data'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.restart_alt_rounded),
                  title: const Text('Reset kept files'),
                  subtitle: Text('${state.keptIds.length} files currently marked as kept'),
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Reset kept files?'),
                        content: const Text(
                          'Previously kept files will reappear in swipe decks on your next review.',
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reset')),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await notifier.resetKeptFiles();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Kept files memory cleared')),
                        );
                      }
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_forever_outlined, color: AppTheme.coral),
                  title: const Text('Clear recycle bin'),
                  subtitle: Text('${state.recycleBin.length} items in bin'),
                  onTap: state.recycleBin.isEmpty
                      ? null
                      : () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Clear recycle bin?'),
                              content: const Text('Permanently remove all items from the recycle bin?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: AppTheme.coral),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Clear Bin'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await notifier.emptyRecycleBin();
                          }
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionLabel('About'),
          Card(
            child: ListTile(
              title: const Text('SwipeClean v1.0.0'),
              subtitle: Text(
                '100% offline Android 15 storage cleaner · Lifetime freed: ${formatBytes(state.stats.totalFreedBytes)} across ${state.stats.totalDeletedCount} files',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
