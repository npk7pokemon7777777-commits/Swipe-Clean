import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/logic/deck_queue_logic.dart';
import '../../domain/logic/formatters.dart';
import '../../domain/models/scanned_file.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/swipe_card_deck.dart';
import 'full_screen_preview_screen.dart';

class SwipeDeckScreen extends ConsumerStatefulWidget {
  const SwipeDeckScreen({
    super.key,
    required this.groupId,
    required this.title,
    required this.sourceFiles,
    required this.onOpenReview,
    this.onOpenSettings,
  });

  final String groupId;
  final String title;
  final List<ScannedFile> sourceFiles;
  final VoidCallback onOpenReview;
  final VoidCallback? onOpenSettings;

  @override
  ConsumerState<SwipeDeckScreen> createState() => _SwipeDeckScreenState();
}

class _SwipeDeckScreenState extends ConsumerState<SwipeDeckScreen> {
  static const int _pageSize = 30;
  late SortOption _sort;
  SizeFilterPreset _filterPreset = SizeFilterPreset.all;
  int _customMinMb = 25;
  int _loadedWindow = _pageSize;

  final List<DeckSwipeHistoryItem> _undoStack = [];
  final Set<String> _sessionHandledIds = {};
  int _sessionQueuedBytes = 0;
  int _sessionCloudBytes = 0;
  int _sessionKeptCount = 0;

  @override
  void initState() {
    super.initState();
    _sort = ref.read(swipeCleanProvider).settings.defaultSort;
  }

  int get _minBytes {
    if (_filterPreset == SizeFilterPreset.custom) {
      return _customMinMb * 1024 * 1024;
    }
    return _filterPreset.minBytes;
  }

  Future<void> _handleSwipe(ScannedFile file, SwipeAction action) async {
    final notifier = ref.read(swipeCleanProvider.notifier);
    setState(() {
      _undoStack.add(
        DeckSwipeHistoryItem(file: file, action: action, previousIndex: 0),
      );
      _sessionHandledIds.add(file.id);
      if (action == SwipeAction.delete) {
        _sessionQueuedBytes += file.sizeBytes;
      } else if (action == SwipeAction.moveToCloud) {
        _sessionCloudBytes += file.sizeBytes;
      } else if (action == SwipeAction.keep) {
        _sessionKeptCount++;
      }
    });

    if (action == SwipeAction.keep) {
      await notifier.recordKeep(file);
    } else if (action == SwipeAction.delete) {
      await notifier.queueForDeletion(file);
    } else if (action == SwipeAction.moveToCloud) {
      await notifier.queueForCloud(file);
    }
  }

  Future<void> _handleUndo() async {
    if (_undoStack.isEmpty) return;
    final last = _undoStack.removeLast();
    final notifier = ref.read(swipeCleanProvider.notifier);

    setState(() {
      _sessionHandledIds.remove(last.file.id);
      if (last.action == SwipeAction.delete) {
        _sessionQueuedBytes = (_sessionQueuedBytes - last.file.sizeBytes).clamp(0, 1 << 62);
      } else if (last.action == SwipeAction.moveToCloud) {
        _sessionCloudBytes = (_sessionCloudBytes - last.file.sizeBytes).clamp(0, 1 << 62);
      } else if (last.action == SwipeAction.keep) {
        _sessionKeptCount = (_sessionKeptCount - 1).clamp(0, 1 << 30);
      }
    });

    if (last.action == SwipeAction.keep) {
      await notifier.undoKeep(last.file);
    } else if (last.action == SwipeAction.delete) {
      await notifier.removeFromPendingQueue([last.file.id]);
    } else if (last.action == SwipeAction.moveToCloud) {
      await notifier.removeFromCloudQueue([last.file.id]);
    }
  }

  Future<void> _promptConnectCloud() async {
    final goSettings = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('No cloud drive connected'),
        content: const Text(
          'Sign in to Google Drive or Microsoft OneDrive in Settings (optional) to queue files for cloud backup.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    if (goSettings == true && mounted) {
      Navigator.of(context).pop();
      widget.onOpenSettings?.call();
    }
  }

  Future<void> _pickCustomSize() async {
    var tempMb = _customMinMb.toDouble();
    final chosen = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Minimum file size'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${tempMb.round()} MB and larger', style: Theme.of(ctx).textTheme.titleMedium),
              Slider(
                value: tempMb,
                min: 1,
                max: 1000,
                divisions: 99,
                onChanged: (v) => setDialogState(() => tempMb = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, tempMb.round()), child: const Text('Apply')),
          ],
        ),
      ),
    );
    if (chosen != null) {
      setState(() {
        _customMinMb = chosen;
        _filterPreset = SizeFilterPreset.custom;
        _loadedWindow = _pageSize;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(swipeCleanProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final pendingIds = state.pendingIds;
    final cloudIds = state.cloudIds;
    final deckItems = DeckQueueLogic.filterAndSort(
      widget.sourceFiles,
      keptIds: state.keptIds,
      pendingDeleteIds: pendingIds,
      cloudQueueIds: cloudIds,
      sort: _sort,
      minSizeBytes: _minBytes,
    ).where((f) => !_sessionHandledIds.contains(f.id)).toList();

    // Paginate / lazy-load 30 items at a time and prefetch thumbnails
    if (deckItems.length < 10 && _loadedWindow < widget.sourceFiles.length) {
      _loadedWindow += _pageSize;
    }
    final visibleWindow = deckItems.take(_loadedWindow).toList();
    if (visibleWindow.isNotEmpty) {
      ref.read(repositoryProvider).prefetchThumbnails(visibleWindow);
    }

    final totalCount = widget.sourceFiles.length;
    final reviewedCount = widget.sourceFiles
        .where(
          (f) =>
              state.keptIds.contains(f.id) ||
              pendingIds.contains(f.id) ||
              cloudIds.contains(f.id) ||
              _sessionHandledIds.contains(f.id),
        )
        .length;
    final progress = totalCount == 0 ? 0.0 : (reviewedCount / totalCount).clamp(0.0, 1.0);
    final totalReviewCount = state.pendingQueue.length + state.cloudQueue.length;
    final activeCloud = state.activeCloudAccount;
    final activeCloudLabel = activeCloud == null
        ? null
        : (activeCloud.provider.name == 'googleDrive' ? 'Google Drive' : 'OneDrive');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
            Text(
              '$reviewedCount of $totalCount reviewed',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<SortOption>(
            tooltip: 'Sort files',
            initialValue: _sort,
            icon: const Icon(Icons.sort_rounded),
            onSelected: (opt) => setState(() => _sort = opt),
            itemBuilder: (_) => SortOption.values
                .map((opt) => PopupMenuItem(value: opt, child: Text(opt.label)))
                .toList(),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.tonal(
              onPressed: () {
                Navigator.of(context).pop();
                widget.onOpenReview();
              },
              style: FilledButton.styleFrom(minimumSize: const Size(48, 40)),
              child: Text('Review ($totalReviewCount)'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                children: SizeFilterPreset.values.map((preset) {
                  final selected = _filterPreset == preset;
                  final label = preset == SizeFilterPreset.custom && selected
                      ? '> $_customMinMb MB'
                      : preset.label;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(label),
                      selected: selected,
                      onSelected: (_) {
                        if (preset == SizeFilterPreset.custom) {
                          _pickCustomSize();
                        } else {
                          setState(() {
                            _filterPreset = preset;
                            _loadedWindow = _pageSize;
                          });
                        }
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            Expanded(
              child: visibleWindow.isEmpty
                  ? _AllDoneView(
                      sessionQueuedBytes: _sessionQueuedBytes + _sessionCloudBytes,
                      sessionKeptCount: _sessionKeptCount,
                      pendingCount: totalReviewCount,
                      canUndo: _undoStack.isNotEmpty,
                      onUndo: _handleUndo,
                      onOpenReview: () {
                        Navigator.of(context).pop();
                        widget.onOpenReview();
                      },
                    )
                  : SwipeCardDeck(
                      currentFile: visibleWindow.first,
                      nextFile: visibleWindow.length > 1 ? visibleWindow[1] : null,
                      hapticsEnabled: state.settings.hapticsEnabled,
                      canUndo: _undoStack.isNotEmpty,
                      activeCloudLabel: activeCloudLabel,
                      onSwipe: (action) => _handleSwipe(visibleWindow.first, action),
                      onUndo: _handleUndo,
                      onCloudTap: _promptConnectCloud,
                      onTapPreview: (file) {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => FullScreenPreviewScreen(file: file),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AllDoneView extends StatelessWidget {
  const _AllDoneView({
    required this.sessionQueuedBytes,
    required this.sessionKeptCount,
    required this.pendingCount,
    required this.canUndo,
    required this.onUndo,
    required this.onOpenReview,
  });

  final int sessionQueuedBytes;
  final int sessionKeptCount;
  final int pendingCount;
  final bool canUndo;
  final VoidCallback onUndo;
  final VoidCallback onOpenReview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: AppTheme.emerald.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.celebration_rounded, size: 44, color: AppTheme.emerald),
            ),
            const SizedBox(height: 20),
            Text(
              'All done!',
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              sessionQueuedBytes > 0
                  ? 'You queued ${formatBytes(sessionQueuedBytes)} for cleanup and kept $sessionKeptCount files.'
                  : 'No more files match this filter in this folder.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                if (canUndo)
                  OutlinedButton.icon(
                    onPressed: onUndo,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(120, 48)),
                    icon: const Icon(Icons.undo_rounded),
                    label: const Text('Undo last'),
                  ),
                if (pendingCount > 0)
                  FilledButton.icon(
                    onPressed: onOpenReview,
                    style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
                    icon: const Icon(Icons.fact_check_outlined),
                    label: Text('Review $pendingCount queued'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
