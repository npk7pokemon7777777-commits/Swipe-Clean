import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/logic/formatters.dart';
import '../../domain/logic/recycle_bin_logic.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';

class RecycleBinScreen extends ConsumerWidget {
  const RecycleBinScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(swipeCleanProvider);
    final notifier = ref.read(swipeCleanProvider.notifier);
    final bin = state.recycleBin;
    final retentionDays = state.settings.binRetentionDays;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final totalBytes = bin.fold<int>(0, (sum, e) => sum + e.sizeBytes);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recycle Bin', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (bin.isNotEmpty)
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Empty Recycle Bin (${formatBytes(totalBytes)})?'),
                    content: const Text(
                      'This permanently deletes all items in the bin. This cannot be undone.',
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: AppTheme.coral),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Empty Bin'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await notifier.emptyRecycleBin();
                }
              },
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.coral,
                minimumSize: const Size(64, 48),
              ),
              child: const Text('Empty bin'),
            ),
        ],
      ),
      body: bin.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.delete_sweep_outlined, size: 54, color: scheme.onSurfaceVariant),
                    const SizedBox(height: 12),
                    Text(
                      'Recycle Bin is empty',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Confirmed deletions stay here for $retentionDays days before automatic purge.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: bin.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${bin.length} items (${formatBytes(totalBytes)}) · Auto-purged after $retentionDays days',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  );
                }

                final entry = bin[index - 1];
                final daysLeft = RecycleBinLogic.daysRemaining(
                  entry,
                  nowMs: nowMs,
                  overrideRetentionDays: retentionDays,
                );

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            Text(
                              formatBytes(entry.sizeBytes),
                              style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${entry.category.label} · $daysLeft ${daysLeft == 1 ? 'day' : 'days'} remaining',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: daysLeft <= 5 ? AppTheme.coral : scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              onPressed: () => notifier.permanentlyDeleteFromBin([entry]),
                              style: TextButton.styleFrom(
                                foregroundColor: AppTheme.coral,
                                minimumSize: const Size(48, 44),
                              ),
                              icon: const Icon(Icons.delete_forever_outlined, size: 18),
                              label: const Text('Delete forever'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonalIcon(
                              onPressed: () => notifier.restoreFromBin([entry]),
                              style: FilledButton.styleFrom(minimumSize: const Size(48, 44)),
                              icon: const Icon(Icons.restore_rounded, size: 18),
                              label: const Text('Restore'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
