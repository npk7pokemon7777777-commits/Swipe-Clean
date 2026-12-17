import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/database/app_database.dart';
import '../../data/platform/storage_channel.dart';
import '../../data/repositories/file_scanner_repository.dart';
import '../../domain/logic/deck_queue_logic.dart';
import '../../domain/logic/month_grouper.dart';
import '../../domain/models/scanned_file.dart';

final storageChannelProvider = Provider<StorageChannel>((ref) => StorageChannel());
final appDatabaseProvider = Provider<AppDatabase>((ref) => AppDatabase.instance);

final repositoryProvider = Provider<FileScannerRepository>((ref) {
  return FileScannerRepository(
    channel: ref.watch(storageChannelProvider),
    db: ref.watch(appDatabaseProvider),
  );
});

class SwipeCleanState {
  const SwipeCleanState({
    this.isInitialized = false,
    this.isScanning = false,
    this.scanProgressCount = 0,
    this.errorMessage,
    this.permissions = const PermissionStatusState(),
    this.storageOverview = const StorageOverview(totalBytes: 0, freeBytes: 0, usedBytes: 0),
    this.allFiles = const [],
    this.keptIds = const {},
    this.pendingQueue = const [],
    this.recycleBin = const [],
    this.duplicateGroups = const [],
    this.isScanningDuplicates = false,
    this.stats = const CleaningStats(),
    this.settings = const AppSettings(),
  });

  final bool isInitialized;
  final bool isScanning;
  final int scanProgressCount;
  final String? errorMessage;
  final PermissionStatusState permissions;
  final StorageOverview storageOverview;
  final List<ScannedFile> allFiles;
  final Set<String> keptIds;
  final List<ScannedFile> pendingQueue;
  final List<RecycleBinEntry> recycleBin;
  final List<DuplicateGroup> duplicateGroups;
  final bool isScanningDuplicates;
  final CleaningStats stats;
  final AppSettings settings;

  Set<String> get pendingIds => pendingQueue.map((e) => e.id).toSet();
  int get pendingBytes => pendingQueue.fold<int>(0, (sum, f) => sum + f.sizeBytes);

  SwipeCleanState copyWith({
    bool? isInitialized,
    bool? isScanning,
    int? scanProgressCount,
    String? errorMessage,
    bool clearError = false,
    PermissionStatusState? permissions,
    StorageOverview? storageOverview,
    List<ScannedFile>? allFiles,
    Set<String>? keptIds,
    List<ScannedFile>? pendingQueue,
    List<RecycleBinEntry>? recycleBin,
    List<DuplicateGroup>? duplicateGroups,
    bool? isScanningDuplicates,
    CleaningStats? stats,
    AppSettings? settings,
  }) {
    return SwipeCleanState(
      isInitialized: isInitialized ?? this.isInitialized,
      isScanning: isScanning ?? this.isScanning,
      scanProgressCount: scanProgressCount ?? this.scanProgressCount,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      permissions: permissions ?? this.permissions,
      storageOverview: storageOverview ?? this.storageOverview,
      allFiles: allFiles ?? this.allFiles,
      keptIds: keptIds ?? this.keptIds,
      pendingQueue: pendingQueue ?? this.pendingQueue,
      recycleBin: recycleBin ?? this.recycleBin,
      duplicateGroups: duplicateGroups ?? this.duplicateGroups,
      isScanningDuplicates: isScanningDuplicates ?? this.isScanningDuplicates,
      stats: stats ?? this.stats,
      settings: settings ?? this.settings,
    );
  }
}

class SwipeCleanNotifier extends StateNotifier<SwipeCleanState> {
  SwipeCleanNotifier(this._repo, this._channel, this._db) : super(const SwipeCleanState());

  final FileScannerRepository _repo;
  final StorageChannel _channel;
  final AppDatabase _db;

  Future<void> initialize() async {
    final settings = await _db.getSettings();
    await _repo.autoPurgeExpiredBinEntries(retentionDays: settings.binRetentionDays);

    final kept = await _db.getKeptFileIds();
    final pending = await _db.getPendingQueue();
    final bin = await _db.getRecycleBinEntries();
    final stats = await _db.getStats();
    final perms = await _channel.checkPermissions();
    final storage = await _channel.getStorageOverview();

    state = state.copyWith(
      isInitialized: true,
      settings: settings,
      keptIds: kept,
      pendingQueue: pending,
      recycleBin: bin,
      stats: stats,
      permissions: perms,
      storageOverview: storage,
    );

    if (perms.hasAnyMediaAccess || perms.allFilesGranted) {
      await rescanFiles();
    }
  }

  Future<void> refreshPermissionsAndScan() async {
    final perms = await _channel.checkPermissions();
    final storage = await _channel.getStorageOverview();
    state = state.copyWith(permissions: perms, storageOverview: storage);
    if (perms.hasAnyMediaAccess || perms.allFilesGranted) {
      await rescanFiles();
    }
  }

  Future<void> requestMediaPermissions() async {
    final perms = await _channel.requestMediaPermissions();
    state = state.copyWith(permissions: perms);
    if (perms.hasAnyMediaAccess) {
      await rescanFiles();
    }
  }

  Future<void> openAllFilesSettings() => _channel.openAllFilesSettings();
  Future<void> openAppSettings() => _channel.openAppSettings();

  Future<void> rescanFiles() async {
    if (state.isScanning) return;
    state = state.copyWith(isScanning: true, scanProgressCount: 0, clearError: true);
    try {
      final perms = await _channel.checkPermissions();
      final storage = await _channel.getStorageOverview();
      if (!perms.hasAnyMediaAccess && !perms.allFilesGranted) {
        state = state.copyWith(
          isScanning: false,
          permissions: perms,
          storageOverview: storage,
          allFiles: const [],
        );
        return;
      }

      final files = await _repo.scanAllFiles(
        permissions: perms,
        onProgress: (count) {
          state = state.copyWith(scanProgressCount: count);
        },
      );
      state = state.copyWith(
        isScanning: false,
        permissions: perms,
        storageOverview: storage,
        allFiles: files,
      );
    } catch (e) {
      state = state.copyWith(
        isScanning: false,
        errorMessage: 'Storage scan interrupted: $e',
      );
    }
  }

  Future<void> completeOnboarding() async {
    final next = state.settings.copyWith(onboardingCompleted: true);
    await _db.saveSettings(next);
    state = state.copyWith(settings: next);
  }

  Future<void> updateSettings(AppSettings next) async {
    await _db.saveSettings(next);
    state = state.copyWith(settings: next);
  }

  Future<void> recordKeep(ScannedFile file) async {
    await _db.markFileKept(file);
    final nextKept = Set<String>.from(state.keptIds)..add(file.id);
    final stats = await _db.getStats();
    state = state.copyWith(keptIds: nextKept, stats: stats);
  }

  Future<void> undoKeep(ScannedFile file) async {
    await _db.unmarkFileKept(file.id);
    final nextKept = Set<String>.from(state.keptIds)..remove(file.id);
    state = state.copyWith(keptIds: nextKept);
  }

  Future<void> queueForDeletion(ScannedFile file) async {
    await _db.addToPendingQueue(file);
    final pending = await _db.getPendingQueue();
    state = state.copyWith(pendingQueue: pending);
  }

  Future<void> queueManyForDeletion(List<ScannedFile> files) async {
    await _db.addManyToPendingQueue(files);
    final pending = await _db.getPendingQueue();
    state = state.copyWith(pendingQueue: pending);
  }

  Future<void> removeFromPendingQueue(List<String> ids) async {
    await _db.removeFromPendingQueue(ids);
    final pending = await _db.getPendingQueue();
    state = state.copyWith(pendingQueue: pending);
  }

  Future<int> confirmDeleteSelected(List<ScannedFile> selected) async {
    final created = await _repo.confirmDeleteFiles(
      selected,
      retentionDays: state.settings.binRetentionDays,
    );
    final deletedIds = created.map((e) => e.id).toSet();
    final remainingFiles = state.allFiles.where((f) => !deletedIds.contains(f.id)).toList();
    final pending = await _db.getPendingQueue();
    final bin = await _db.getRecycleBinEntries();
    final stats = await _db.getStats();
    final storage = await _channel.getStorageOverview();
    state = state.copyWith(
      allFiles: remainingFiles,
      pendingQueue: pending,
      recycleBin: bin,
      stats: stats,
      storageOverview: storage,
    );
    return created.length;
  }

  Future<void> restoreFromBin(List<RecycleBinEntry> entries) async {
    await _repo.restoreRecycleBinEntries(entries);
    final bin = await _db.getRecycleBinEntries();
    state = state.copyWith(recycleBin: bin);
    await rescanFiles();
  }

  Future<void> permanentlyDeleteFromBin(List<RecycleBinEntry> entries) async {
    await _repo.permanentlyDeleteBinEntries(entries);
    final bin = await _db.getRecycleBinEntries();
    state = state.copyWith(recycleBin: bin);
  }

  Future<void> emptyRecycleBin() async {
    await _repo.permanentlyDeleteBinEntries(state.recycleBin);
    final bin = await _db.getRecycleBinEntries();
    state = state.copyWith(recycleBin: bin);
  }

  Future<void> resetKeptFiles() async {
    await _db.resetKeptFiles();
    state = state.copyWith(keptIds: const {});
  }

  Future<void> scanDuplicates() async {
    if (state.isScanningDuplicates || state.allFiles.isEmpty) return;
    state = state.copyWith(isScanningDuplicates: true);
    try {
      final available = state.allFiles
          .where((f) => !state.keptIds.contains(f.id) && !state.pendingIds.contains(f.id))
          .toList();
      final groups = await _repo.findAllDuplicatesAndSimilar(available);
      state = state.copyWith(duplicateGroups: groups, isScanningDuplicates: false);
    } catch (e) {
      state = state.copyWith(
        isScanningDuplicates: false,
        errorMessage: 'Duplicate scan failed: $e',
      );
    }
  }

  Future<void> keepBestAndQueueRest(DuplicateGroup group) async {
    final best = group.files.firstWhere(
      (f) => f.id == group.bestFileId,
      orElse: () => group.files.first,
    );
    final rest = group.files.where((f) => f.id != best.id).toList();
    await recordKeep(best);
    await queueManyForDeletion(rest);
    final updated = state.duplicateGroups.where((g) => g.id != group.id).toList();
    state = state.copyWith(duplicateGroups: updated);
  }

  Future<void> keepCustomAndQueueRest(DuplicateGroup group, ScannedFile chosenBest) async {
    final rest = group.files.where((f) => f.id != chosenBest.id).toList();
    await recordKeep(chosenBest);
    await queueManyForDeletion(rest);
    final updated = state.duplicateGroups.where((g) => g.id != group.id).toList();
    state = state.copyWith(duplicateGroups: updated);
  }
}

final swipeCleanProvider = StateNotifierProvider<SwipeCleanNotifier, SwipeCleanState>((ref) {
  return SwipeCleanNotifier(
    ref.watch(repositoryProvider),
    ref.watch(storageChannelProvider),
    ref.watch(appDatabaseProvider),
  );
});

final mediaGroupsProvider = Provider<List<FileGroup>>((ref) {
  final s = ref.watch(swipeCleanProvider);
  final pending = s.pendingIds;
  return MediaCategory.values.map((cat) {
    final files = s.allFiles.where((f) => f.category == cat).toList();
    final reviewed = files.where((f) => s.keptIds.contains(f.id) || pending.contains(f.id)).length;
    final totalSize = files.fold<int>(0, (sum, f) => sum + f.sizeBytes);
    return FileGroup(
      id: 'media_${cat.name}',
      title: cat.label,
      subtitle: '${files.length} files',
      files: files,
      reviewedCount: reviewed,
      totalCount: files.length,
      totalSizeBytes: totalSize,
    );
  }).where((g) => g.totalCount > 0).toList();
});

final appGroupsProvider = Provider<List<FileGroup>>((ref) {
  final s = ref.watch(swipeCleanProvider);
  final pending = s.pendingIds;
  return AppSource.values.map((src) {
    final files = s.allFiles.where((f) => f.appSource == src).toList();
    final reviewed = files.where((f) => s.keptIds.contains(f.id) || pending.contains(f.id)).length;
    final totalSize = files.fold<int>(0, (sum, f) => sum + f.sizeBytes);
    return FileGroup(
      id: 'app_${src.name}',
      title: src.label,
      subtitle: src.parentGroup,
      files: files,
      reviewedCount: reviewed,
      totalCount: files.length,
      totalSizeBytes: totalSize,
    );
  }).where((g) => g.totalCount > 0).toList()
    ..sort((a, b) => b.totalSizeBytes.compareTo(a.totalSizeBytes));
});

final monthGroupsProvider = Provider<List<FileGroup>>((ref) {
  final s = ref.watch(swipeCleanProvider);
  final pending = s.pendingIds;
  final buckets = MonthGrouper.groupByMonth(s.allFiles);
  return buckets.map((bucket) {
    final reviewed = bucket.files
        .where((f) => s.keptIds.contains(f.id) || pending.contains(f.id))
        .length;
    return FileGroup(
      id: 'month_${bucket.key}',
      title: bucket.label,
      subtitle: '${bucket.files.length} files',
      files: bucket.files,
      reviewedCount: reviewed,
      totalCount: bucket.files.length,
      totalSizeBytes: bucket.totalSizeBytes,
    );
  }).toList();
});

List<ScannedFile> buildDeckItems({
  required List<ScannedFile> sourceFiles,
  required Set<String> keptIds,
  required Set<String> pendingIds,
  required SortOption sort,
  required int minSizeBytes,
}) {
  return DeckQueueLogic.filterAndSort(
    sourceFiles,
    keptIds: keptIds,
    pendingDeleteIds: pendingIds,
    sort: sort,
    minSizeBytes: minSizeBytes,
  );
}
