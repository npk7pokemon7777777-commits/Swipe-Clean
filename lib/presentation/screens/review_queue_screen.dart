import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/logic/formatters.dart';
import '../../domain/models/scanned_file.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/file_thumbnail.dart';

class ReviewQueueScreen extends ConsumerStatefulWidget {
  const ReviewQueueScreen({super.key});

  @override
  ConsumerState<ReviewQueueScreen> createState() => _ReviewQueueScreenState();
}

class _ReviewQueueScreenState extends ConsumerState<ReviewQueueScreen> {
  final Set<String> _deselectedIds = {};
  bool _deleting = false;

  Future<void> _confirmDelete(List<ScannedFile> selected) async {
    if (selected.isEmpty || _deleting) return;
    final totalBytes = selected.fold<int>(0, (sum, f) => sum + f.sizeBytes);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${selected.length} files (${formatBytes(totalBytes)})?'),
        content: const Text(
          'Media files will move to Android Trash and non-media files will move to SwipeClean\'s 30-day Recycle Bin.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.coral),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Move to Bin'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _deleting = true);
    try {
      final count = await ref.read(swipeCleanProvider.notifier).confirmDeleteSelected(selected);
      if (mounted) {
        setState(() {
          _deselectedIds.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Moved $count files (${formatBytes(totalBytes)}) to Recycle Bin')),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(swipeCleanProvider);
    final queue = state.pendingQueue;
    final selected = queue.where((f) => !_deselectedIds.contains(f.id)).toList();
    final selectedBytes = selected.fold<int>(0, (sum, f) => sum + f.sizeBytes);
    final allSelected = queue.isNotEmpty && selected.length == queue.length;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Review Queue', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (queue.isNotEmpty)
            TextButton(
              onPressed: () {
                setState(() {
                  if (allSelected) {
                    _deselectedIds.addAll(queue.map((f) => f.id));
                  } else {
                    _deselectedIds.clear();
                  }
                });
              },
              style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
              child: Text(allSelected ? 'Select none' : 'Select all'),
            ),
        ],
      ),
      body: queue.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_outline_rounded, size: 56, color: scheme.primary),
                    const SizedBox(height: 14),
                    Text(
                      'Nothing queued for deletion',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Files you swipe left appear here for final confirmation before removal.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.78,
                    ),
                    itemCount: queue.length,
                    itemBuilder: (context, index) {
                      final file = queue[index];
                      final isSelected = !_deselectedIds.contains(file.id);
                      return Semantics(
                        button: true,
                        label: '${file.name}, ${formatBytes(file.sizeBytes)}, ${isSelected ? 'selected to delete' : 'unselected'}',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            setState(() {
                              if (isSelected) {
                                _deselectedIds.add(file.id);
                              } else {
                                _deselectedIds.remove(file.id);
                              }
                            });
                          },
                          onLongPress: () async {
                            await ref.read(swipeCleanProvider.notifier).removeFromPendingQueue([file.id]);
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected ? AppTheme.coral : scheme.outlineVariant,
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      FileThumbnail(file: file, fit: BoxFit.cover, width: 260, height: 260),
                                      Positioned(
                                        top: 6,
                                        right: 6,
                                        child: Container(
                                          width: 24,
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: isSelected ? AppTheme.coral : Colors.black54,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: Colors.white, width: 1.5),
                                          ),
                                          child: isSelected
                                              ? const Icon(Icons.check, size: 15, color: Colors.white)
                                              : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        file.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
                                      ),
                                      Text(
                                        formatBytes(file.sizeBytes),
                                        style: theme.textTheme.labelSmall?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Tap any item to unselect, or long-press to remove from queue.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (_deselectedIds.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: OutlinedButton(
                                onPressed: () async {
                                  await ref
                                      .read(swipeCleanProvider.notifier)
                                      .removeFromPendingQueue(_deselectedIds.toList());
                                  setState(() => _deselectedIds.clear());
                                },
                                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
                                child: const Text('Un-queue unselected'),
                              ),
                            ),
                          Expanded(
                            child: FilledButton(
                              onPressed: (selected.isEmpty || _deleting)
                                  ? null
                                  : () => _confirmDelete(selected),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.coral,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(double.infinity, 52),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              child: _deleting
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : Text('Delete ${selected.length} files (${formatBytes(selectedBytes)})?'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
