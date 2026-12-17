import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/logic/formatters.dart';
import '../../domain/models/scanned_file.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import 'permissions_screen.dart';
import 'swipe_deck_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenReview,
    this.onOpenSettings,
  });

  final VoidCallback onOpenReview;
  final VoidCallback? onOpenSettings;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _sectionIndex = 0;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(swipeCleanProvider);
    final mediaGroups = ref.watch(mediaGroupsProvider);
    final appGroups = ref.watch(appGroupsProvider);
    final monthGroups = ref.watch(monthGroupsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final totalReviewCount = state.pendingQueue.length + state.cloudQueue.length;
    final totalReviewBytes = state.pendingBytes + state.cloudBytes;

    final groups = switch (_sectionIndex) {
      0 => mediaGroups,
      1 => appGroups,
      _ => monthGroups,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'SwipeClean',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Rescan storage',
            onPressed: state.isScanning
                ? null
                : () => ref.read(swipeCleanProvider.notifier).rescanFiles(),
            icon: state.isScanning
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.tonalIcon(
              onPressed: widget.onOpenReview,
              style: FilledButton.styleFrom(minimumSize: const Size(48, 40)),
              icon: Badge(
                isLabelVisible: totalReviewCount > 0,
                label: Text('$totalReviewCount'),
                child: const Icon(Icons.playlist_remove_rounded, size: 20),
              ),
              label: Text(
                totalReviewCount == 0 ? 'Review' : formatBytes(totalReviewBytes),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(swipeCleanProvider.notifier).rescanFiles(),
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: PermissionsBannerCard()),
            if (state.errorMessage != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Material(
                    color: AppTheme.coral.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        state.errorMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(color: AppTheme.coral),
                      ),
                    ),
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: _StatsHeaderCard(state: state),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Media'), icon: Icon(Icons.perm_media_outlined)),
                    ButtonSegment(value: 1, label: Text('Apps'), icon: Icon(Icons.apps_outlined)),
                    ButtonSegment(value: 2, label: Text('Monthly'), icon: Icon(Icons.calendar_month_outlined)),
                  ],
                  selected: {_sectionIndex},
                  onSelectionChanged: (val) => setState(() => _sectionIndex = val.first),
                ),
              ),
            ),
            if (state.isScanning && groups.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 14),
                      Text(
                        'Scanning files (${state.scanProgressCount} found)...',
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              )
            else if (groups.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.folder_off_outlined, size: 52, color: scheme.onSurfaceVariant),
                        const SizedBox(height: 12),
                        Text(
                          'No files loaded yet',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Grant storage access above and pull to refresh to scan your device.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.separated(
                  itemCount: groups.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final group = groups[index];
                    return _GroupCard(
                      group: group,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SwipeDeckScreen(
                              groupId: group.id,
                              title: group.title,
                              sourceFiles: group.files,
                              onOpenReview: widget.onOpenReview,
                              onOpenSettings: widget.onOpenSettings,
                            ),
                          ),
                        );
                      },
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

class _StatsHeaderCard extends StatelessWidget {
  const _StatsHeaderCard({required this.state});

  final SwipeCleanState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final storage = state.storageOverview;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _AnimatedMetricColumn(
                    label: 'Space freed so far',
                    value: formatBytes(state.stats.totalFreedBytes),
                    accent: AppTheme.emerald,
                  ),
                ),
                Container(width: 1, height: 38, color: scheme.outlineVariant),
                const SizedBox(width: 16),
                Expanded(
                  child: _AnimatedMetricColumn(
                    label: 'Queued to delete',
                    value: '${state.pendingQueue.length} · ${formatBytes(state.pendingBytes)}',
                    accent: state.pendingQueue.isNotEmpty ? AppTheme.coral : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (storage.totalBytes > 0) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: storage.usedRatio,
                  minHeight: 8,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${formatBytes(storage.usedBytes)} used of ${formatBytes(storage.totalBytes)} (${formatBytes(storage.freeBytes)} free)',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AnimatedMetricColumn extends StatelessWidget {
  const _AnimatedMetricColumn({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: Text(
            value,
            key: ValueKey(value),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, required this.onTap});

  final FileGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      group.title,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    formatBytes(group.totalSizeBytes),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '${group.reviewedCount} of ${group.totalCount} reviewed',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const Spacer(),
                  Text(
                    '${(group.progress * 100).round()}%',
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: group.progress,
                  minHeight: 6,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
