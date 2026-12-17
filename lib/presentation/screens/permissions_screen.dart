import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';

class PermissionsBannerCard extends ConsumerWidget {
  const PermissionsBannerCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(swipeCleanProvider);
    final perms = state.permissions;
    final notifier = ref.read(swipeCleanProvider.notifier);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (perms.hasFullMediaAccess && perms.allFilesGranted) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  perms.isPartialMediaAccess
                      ? Icons.warning_amber_rounded
                      : Icons.folder_open_rounded,
                  color: perms.isPartialMediaAccess ? AppTheme.amber : scheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    perms.isPartialMediaAccess
                        ? 'Partial photo access detected'
                        : !perms.hasAnyMediaAccess
                            ? 'Grant storage permissions to scan'
                            : 'Enable All Files Access for Documents & Downloads',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              perms.isPartialMediaAccess
                  ? 'Android 14/15 only shared selected photos. Grant full media access so SwipeClean can scan your entire gallery.'
                  : !perms.hasAnyMediaAccess
                      ? 'Allow media access for Photos, Videos, and Audio, and optionally All Files Access for WhatsApp docs, Downloads, and APKs.'
                      : 'Media files are ready. Grant "All files access" in Android Settings to include PDFs, Downloads, WhatsApp Documents, and Archives.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (!perms.hasFullMediaAccess)
                  FilledButton.icon(
                    onPressed: () async {
                      if (perms.isPartialMediaAccess) {
                        await notifier.openAppSettings();
                      } else {
                        await notifier.requestMediaPermissions();
                      }
                    },
                    style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(perms.isPartialMediaAccess ? 'Allow All Photos' : 'Grant Media Access'),
                  ),
                if (!perms.allFilesGranted)
                  OutlinedButton.icon(
                    onPressed: notifier.openAllFilesSettings,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                    icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
                    label: const Text('All Files Access'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
