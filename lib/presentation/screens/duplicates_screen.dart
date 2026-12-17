import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/logic/formatters.dart';
import '../../domain/models/scanned_file.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/file_thumbnail.dart';

class DuplicatesScreen extends ConsumerWidget {
  const DuplicatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(swipeCleanProvider);
    final notifier = ref.read(swipeCleanProvider.notifier);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final groups = state.duplicateGroups;
    final totalPotential = groups.fold<int>(0, (sum, g) => sum + g.potentialSavingsBytes);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Duplicates & Similar', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.tonalIcon(
              onPressed: state.isScanningDuplicates || state.allFiles.isEmpty
                  ? null
                  : notifier.scanDuplicates,
              style: FilledButton.styleFrom(minimumSize: const Size(48, 40)),
              icon: state.isScanningDuplicates
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.manage_search_rounded, size: 20),
              label: Text(state.isScanningDuplicates ? 'Scanning...' : 'Scan'),
            ),
          ),
        ],
      ),
      body: groups.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.filter_none_rounded, size: 54, color: scheme.onSurfaceVariant),
                    const SizedBox(height: 14),
                    Text(
                      state.isScanningDuplicates
                          ? 'Analyzing hashes & perceptual thumbnails...'
                          : 'Find exact duplicates & near-identical photos',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Uses fast partial + full SHA-1 for exact matches and 64-bit dHash (Hamming ≤ 8) for burst photos, running in background isolates.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: state.isScanningDuplicates || state.allFiles.isEmpty
                          ? null
                          : notifier.scanDuplicates,
                      style: FilledButton.styleFrom(minimumSize: const Size(180, 48)),
                      icon: const Icon(Icons.search_rounded),
                      label: const Text('Find Duplicates'),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: groups.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const Icon(Icons.auto_awesome_motion_rounded, color: AppTheme.emerald),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${groups.length} groups · Up to ${formatBytes(totalPotential)} reclaimable',
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final group = groups[index - 1];
                return _DuplicateGroupCard(
                  group: group,
                  onKeepBest: () => notifier.keepBestAndQueueRest(group),
                  onPickBest: (chosen) => notifier.keepCustomAndQueueRest(group, chosen),
                );
              },
            ),
    );
  }
}

class _DuplicateGroupCard extends StatelessWidget {
  const _DuplicateGroupCard({
    required this.group,
    required this.onKeepBest,
    required this.onPickBest,
  });

  final DuplicateGroup group;
  final VoidCallback onKeepBest;
  final void Function(ScannedFile file) onPickBest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  group.isExact ? 'Exact duplicate' : 'Similar photos',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: group.isExact ? AppTheme.coral : AppTheme.cobalt,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '· ${group.files.length} files · Save ${formatBytes(group.potentialSavingsBytes)}',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 158,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: group.files.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final file = group.files[i];
                  final isBest = file.id == group.bestFileId;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onPickBest(file),
                    child: SizedBox(
                      width: 120,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isBest ? AppTheme.emerald : scheme.outlineVariant,
                                      width: isBest ? 2 : 1,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: FileThumbnail(file: file, fit: BoxFit.cover, width: 220, height: 220),
                                ),
                                if (isBest)
                                  Positioned(
                                    top: 6,
                                    left: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppTheme.emerald,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        'BEST',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            file.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${formatBytes(file.sizeBytes)}${file.width > 0 ? ' · ${file.width}×${file.height}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tap a file to keep only it, or:',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
                FilledButton.tonal(
                  onPressed: onKeepBest,
                  style: FilledButton.styleFrom(minimumSize: const Size(48, 44)),
                  child: const Text('Keep best, queue rest'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
