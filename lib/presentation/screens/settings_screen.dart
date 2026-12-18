import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/cloud/cloud_auth_service.dart';
import '../../domain/logic/formatters.dart';
import '../../domain/models/cloud_account.dart';
import '../../domain/models/scanned_file.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/cloud_folder_picker_dialog.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _connectProvider(
    BuildContext context,
    WidgetRef ref,
    CloudProvider provider, {
    bool switchAccount = false,
  }) async {
    final builtInId = CloudAuthService.defaultClientIdFor(provider);
    if (builtInId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cloud sign-in is not configured in this build.')),
      );
      return;
    }

    if (!context.mounted) return;
    try {
      await ref.read(swipeCleanProvider.notifier).connectCloudAccount(
            provider,
            builtInId,
            switchAccount: switchAccount,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${provider.label} connected')),
        );
      }
    } on CloudAuthException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not connect ${provider.label}. Please try again.')),
        );
      }
    }
  }

  Future<void> _pickOrEditCloudFolder(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
    CloudAccount? targetAccount,
  ) async {
    if (targetAccount != null) {
      await showDialog<bool>(
        context: context,
        builder: (_) => CloudFolderPickerDialog(account: targetAccount),
      );
      return;
    }

    final controller = TextEditingController(text: settings.cloudFolderName);
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Default backup folder name'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Folder name',
            hintText: 'SwipeClean Backup',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (nextName != null && nextName.isNotEmpty) {
      await ref.read(swipeCleanProvider.notifier).updateSettings(
            settings.copyWith(
              cloudFolderName: nextName,
              googleFolderName: nextName,
              oneDriveFolderName: nextName,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(swipeCleanProvider);
    final notifier = ref.read(swipeCleanProvider.notifier);
    final settings = state.settings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final googleAccount = state.accountFor(CloudProvider.googleDrive);
    final oneDriveAccount = state.accountFor(CloudProvider.oneDrive);
    final activeCloud = state.activeCloudAccount;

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
          _SectionLabel('Cloud Accounts (Optional)'),
          Card(
            child: Column(
              children: [
                _CloudAccountTile(
                  provider: CloudProvider.googleDrive,
                  icon: Icons.add_to_drive_rounded,
                  account: googleAccount,
                  selectedFolderName: settings.googleFolderName,
                  isActive: activeCloud?.provider == CloudProvider.googleDrive,
                  busy: state.isConnectingCloud,
                  onConnect: () => _connectProvider(
                    context,
                    ref,
                    CloudProvider.googleDrive,
                  ),
                  onSwitchAccount: googleAccount == null
                      ? null
                      : () => _connectProvider(
                            context,
                            ref,
                            CloudProvider.googleDrive,
                            switchAccount: true,
                          ),
                  onPickFolder: googleAccount == null
                      ? null
                      : () => _pickOrEditCloudFolder(context, ref, settings, googleAccount),
                  onDisconnect: () => notifier.disconnectCloudAccount(CloudProvider.googleDrive),
                ),
                const Divider(height: 1),
                _CloudAccountTile(
                  provider: CloudProvider.oneDrive,
                  icon: Icons.cloud_outlined,
                  account: oneDriveAccount,
                  selectedFolderName: settings.oneDriveFolderName,
                  isActive: activeCloud?.provider == CloudProvider.oneDrive,
                  busy: state.isConnectingCloud,
                  onConnect: () => _connectProvider(
                    context,
                    ref,
                    CloudProvider.oneDrive,
                  ),
                  onSwitchAccount: oneDriveAccount == null
                      ? null
                      : () => _connectProvider(
                            context,
                            ref,
                            CloudProvider.oneDrive,
                            switchAccount: true,
                          ),
                  onPickFolder: oneDriveAccount == null
                      ? null
                      : () => _pickOrEditCloudFolder(context, ref, settings, oneDriveAccount),
                  onDisconnect: () => notifier.disconnectCloudAccount(CloudProvider.oneDrive),
                ),
                if (state.cloudAccounts.length > 1) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Active Move-to-Cloud destination',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 10),
                        SegmentedButton<CloudProvider>(
                          segments: const [
                            ButtonSegment(
                              value: CloudProvider.googleDrive,
                              label: Text('Google Drive'),
                            ),
                            ButtonSegment(
                              value: CloudProvider.oneDrive,
                              label: Text('OneDrive'),
                            ),
                          ],
                          selected: {activeCloud?.provider ?? CloudProvider.googleDrive},
                          onSelectionChanged: (val) => notifier.setActiveCloudProvider(val.first),
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.folder_copy_outlined),
                  title: const Text('Cloud backup folder'),
                  subtitle: Text(
                    activeCloud != null
                        ? settings.folderNameForProvider(activeCloud.provider.name)
                        : settings.cloudFolderName,
                  ),
                  trailing: TextButton(
                    onPressed: () => _pickOrEditCloudFolder(context, ref, settings, activeCloud),
                    child: Text(activeCloud != null ? 'Choose' : 'Edit'),
                  ),
                  onTap: () => _pickOrEditCloudFolder(context, ref, settings, activeCloud),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Move local file to bin after upload'),
                  subtitle: const Text('Frees phone space automatically once upload succeeds'),
                  value: settings.deleteLocalAfterCloudUpload,
                  onChanged: (val) {
                    notifier.updateSettings(settings.copyWith(deleteLocalAfterCloudUpload: val));
                  },
                ),
              ],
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
                'Offline-first Android 15 cleaner with optional cloud backup · Lifetime freed: ${formatBytes(state.stats.totalFreedBytes)} across ${state.stats.totalDeletedCount} files',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CloudAccountTile extends StatelessWidget {
  const _CloudAccountTile({
    required this.provider,
    required this.icon,
    required this.account,
    required this.selectedFolderName,
    required this.isActive,
    required this.busy,
    required this.onConnect,
    this.onSwitchAccount,
    this.onPickFolder,
    required this.onDisconnect,
  });

  final CloudProvider provider;
  final IconData icon;
  final CloudAccount? account;
  final String selectedFolderName;
  final bool isActive;
  final bool busy;
  final VoidCallback onConnect;
  final VoidCallback? onSwitchAccount;
  final VoidCallback? onPickFolder;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final connected = account != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                color: connected ? AppTheme.cobalt : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            provider.label,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        if (connected && isActive) ...[
                          const SizedBox(width: 8),
                          const Text(
                            'Active',
                            style: TextStyle(
                              color: AppTheme.emerald,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      connected
                          ? '${account!.email}\nFolder: $selectedFolderName'
                          : 'Optional — connect to enable Move to Cloud',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              if (!connected) ...[
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: busy ? null : onConnect,
                  child: const Text('Connect'),
                ),
              ],
            ],
          ),
          if (connected) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (onPickFolder != null)
                  OutlinedButton.icon(
                    onPressed: busy ? null : onPickFolder,
                    icon: const Icon(Icons.folder_open_rounded, size: 16),
                    label: const Text('Folder'),
                  ),
                if (onSwitchAccount != null)
                  TextButton(
                    onPressed: busy ? null : onSwitchAccount,
                    child: const Text('Switch account'),
                  ),
                TextButton(
                  onPressed: busy ? null : onDisconnect,
                  child: const Text('Disconnect'),
                ),
              ],
            ),
          ],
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
