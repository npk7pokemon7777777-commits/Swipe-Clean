import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/cloud/cloud_auth_service.dart';
import '../../data/cloud/cloud_upload_service.dart';
import '../../data/database/app_database.dart';
import '../../data/platform/storage_channel.dart';
import '../../data/repositories/file_scanner_repository.dart';
import '../../domain/logic/deck_queue_logic.dart';
import '../../domain/logic/month_grouper.dart';
import '../../domain/models/cloud_account.dart';
import '../../domain/models/scanned_file.dart';

final storageChannelProvider = Provider<StorageChannel>((ref) => StorageChannel());
final appDatabaseProvider = Provider<AppDatabase>((ref) => AppDatabase.instance);

final repositoryProvider = Provider<FileScannerRepository>((ref) {
  return FileScannerRepository(
    channel: ref.watch(storageChannelProvider),
    db: ref.watch(appDatabaseProvider),
  );
});

final cloudAuthServiceProvider = Provider<CloudAuthService>((ref) {
  return CloudAuthService(ref.watch(storageChannelProvider));
});

final cloudUploadServiceProvider = Provider<CloudUploadService>((ref) {
  return CloudUploadService(ref.watch(storageChannelProvider));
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
    this.cloudQueue = const [],
    this.cloudAccounts = const [],
    this.isConnectingCloud = false,
    this.isUploadingCloud = false,
    this.cloudUploadCompleted = 0,
    this.cloudUploadTotal = 0,
    this.cloudUploadBytesSent = 0,
    this.cloudUploadBytesTotal = 0,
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
  final List<ScannedFile> cloudQueue;
  final List<CloudAccount> cloudAccounts;
  final bool isConnectingCloud;
  final bool isUploadingCloud;
  final int cloudUploadCompleted;
  final int cloudUploadTotal;
  final int cloudUploadBytesSent;
  final int cloudUploadBytesTotal;
  final List<RecycleBinEntry> recycleBin;
  final List<DuplicateGroup> duplicateGroups;
  final bool isScanningDuplicates;
  final CleaningStats stats;
  final AppSettings settings;

  Set<String> get pendingIds => pendingQueue.map((e) => e.id).toSet();
  int get pendingBytes => pendingQueue.fold<int>(0, (sum, f) => sum + f.sizeBytes);

  Set<String> get cloudIds => cloudQueue.map((e) => e.id).toSet();
  int get cloudBytes => cloudQueue.fold<int>(0, (sum, f) => sum + f.sizeBytes);

  CloudAccount? accountFor(CloudProvider provider) {
    for (final acct in cloudAccounts) {
      if (acct.provider == provider) return acct;
    }
    return null;
  }

  CloudAccount? get activeCloudAccount {
    if (cloudAccounts.isEmpty) return null;
    final preferred = settings.activeCloudProviderName;
    if (preferred != null) {
      for (final acct in cloudAccounts) {
        if (acct.provider.name == preferred) return acct;
      }
    }
    return cloudAccounts.first;
  }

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
    List<ScannedFile>? cloudQueue,
    List<CloudAccount>? cloudAccounts,
    bool? isConnectingCloud,
    bool? isUploadingCloud,
    int? cloudUploadCompleted,
    int? cloudUploadTotal,
    int? cloudUploadBytesSent,
    int? cloudUploadBytesTotal,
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
      cloudQueue: cloudQueue ?? this.cloudQueue,
      cloudAccounts: cloudAccounts ?? this.cloudAccounts,
      isConnectingCloud: isConnectingCloud ?? this.isConnectingCloud,
      isUploadingCloud: isUploadingCloud ?? this.isUploadingCloud,
      cloudUploadCompleted: cloudUploadCompleted ?? this.cloudUploadCompleted,
      cloudUploadTotal: cloudUploadTotal ?? this.cloudUploadTotal,
      cloudUploadBytesSent: cloudUploadBytesSent ?? this.cloudUploadBytesSent,
      cloudUploadBytesTotal: cloudUploadBytesTotal ?? this.cloudUploadBytesTotal,
      recycleBin: recycleBin ?? this.recycleBin,
      duplicateGroups: duplicateGroups ?? this.duplicateGroups,
      isScanningDuplicates: isScanningDuplicates ?? this.isScanningDuplicates,
      stats: stats ?? this.stats,
      settings: settings ?? this.settings,
    );
  }
}

class SwipeCleanNotifier extends StateNotifier<SwipeCleanState> {
  SwipeCleanNotifier(
    this._repo,
    this._channel,
    this._db,
    this._cloudAuth,
    this._cloudUpload,
  ) : super(const SwipeCleanState());

  final FileScannerRepository _repo;
  final StorageChannel _channel;
  final AppDatabase _db;
  final CloudAuthService _cloudAuth;
  final CloudUploadService _cloudUpload;
  CloudUploadCancelToken? _activeUploadCancelToken;

  Future<void> initialize() async {
    final settings = await _db.getSettings();
    await _repo.autoPurgeExpiredBinEntries(retentionDays: settings.binRetentionDays);

    final kept = await _db.getKeptFileIds();
    final pending = await _db.getPendingQueue();
    final cloudQ = await _db.getCloudQueue();
    final accounts = await _db.getCloudAccounts();
    final bin = await _db.getRecycleBinEntries();
    final stats = await _db.getStats();
    final perms = await _channel.checkPermissions();
    final storage = await _channel.getStorageOverview();

    state = state.copyWith(
      isInitialized: true,
      settings: settings,
      keptIds: kept,
      pendingQueue: pending,
      cloudQueue: cloudQ,
      cloudAccounts: accounts,
      recycleBin: bin,
      stats: stats,
      permissions: perms,
      storageOverview: storage,
    );

    for (final acct in accounts) {
      if (acct.provider == CloudProvider.googleDrive) {
        unawaited(_refreshGoogleAccountSilently(acct));
      }
    }

    if (perms.hasAnyMediaAccess || perms.allFilesGranted) {
      await rescanFiles();
    }
  }

  Future<void> _refreshGoogleAccountSilently(CloudAccount existing) async {
    try {
      final refreshed = await _cloudAuth.trySilentGoogleRefresh(existing);
      if (refreshed != null) {
        await _db.upsertCloudAccount(refreshed);
        final accounts = await _db.getCloudAccounts();
        if (mounted) {
          state = state.copyWith(cloudAccounts: accounts);
        }
      }
    } catch (_) {
      // Remain 100% offline-safe when network or Play Services is unavailable.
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

  Future<void> connectCloudAccount(
    CloudProvider provider,
    String clientId, {
    bool switchAccount = false,
  }) async {
    if (state.isConnectingCloud) return;
    state = state.copyWith(isConnectingCloud: true, clearError: true);
    try {
      final resolvedClientId = clientId.trim().isNotEmpty
          ? clientId.trim()
          : CloudAuthService.defaultClientIdFor(provider);

      final updatedSettings = provider == CloudProvider.googleDrive
          ? state.settings.copyWith(googleClientId: resolvedClientId)
          : state.settings.copyWith(microsoftClientId: resolvedClientId);
      await _db.saveSettings(updatedSettings);
      state = state.copyWith(settings: updatedSettings);

      final account = await _cloudAuth.signIn(
        provider: provider,
        clientId: resolvedClientId,
        switchAccount: switchAccount,
      );
      await _db.upsertCloudAccount(account);
      final accounts = await _db.getCloudAccounts();

      final hasActivePreferred = state.settings.activeCloudProviderName != null &&
          accounts.any((a) => a.provider.name == state.settings.activeCloudProviderName);
      final nextSettings = hasActivePreferred
          ? updatedSettings
          : updatedSettings.copyWith(activeCloudProviderName: provider.name);
      await _db.saveSettings(nextSettings);

      state = state.copyWith(
        isConnectingCloud: false,
        cloudAccounts: accounts,
        settings: nextSettings,
      );
    } on CloudAuthException catch (e) {
      state = state.copyWith(
        isConnectingCloud: false,
        errorMessage: e.message,
      );
      rethrow;
    } catch (_) {
      const fallback = 'Cloud sign-in failed. Please try again.';
      state = state.copyWith(
        isConnectingCloud: false,
        errorMessage: fallback,
      );
      throw const CloudAuthException(fallback);
    }
  }

  Future<void> disconnectCloudAccount(CloudProvider provider) async {
    if (provider == CloudProvider.googleDrive) {
      await _cloudAuth.signOutGoogle();
    }
    await _db.deleteCloudAccount(provider);
    final accounts = await _db.getCloudAccounts();
    var nextSettings = state.settings;
    if (state.settings.activeCloudProviderName == provider.name) {
      nextSettings = accounts.isEmpty
          ? state.settings.copyWith(clearActiveCloudProvider: true)
          : state.settings.copyWith(activeCloudProviderName: accounts.first.provider.name);
      await _db.saveSettings(nextSettings);
    }
    state = state.copyWith(cloudAccounts: accounts, settings: nextSettings);
  }

  Future<void> setActiveCloudProvider(CloudProvider provider) async {
    final next = state.settings.copyWith(activeCloudProviderName: provider.name);
    await _db.saveSettings(next);
    state = state.copyWith(settings: next);
  }

  Future<List<CloudFolder>> listCloudFolders(
    CloudProvider provider, {
    String parentFolderId = '',
  }) async {
    var account = state.accountFor(provider);
    if (account == null) {
      throw StateError('${provider.label} is not connected.');
    }
    account = await _cloudAuth.ensureValidToken(account);
    await _db.upsertCloudAccount(account);
    return _cloudUpload.listFolders(account: account, parentFolderId: parentFolderId);
  }

  Future<CloudFolder> createCloudFolder(
    CloudProvider provider, {
    required String name,
    String parentFolderId = '',
  }) async {
    var account = state.accountFor(provider);
    if (account == null) {
      throw StateError('${provider.label} is not connected.');
    }
    account = await _cloudAuth.ensureValidToken(account);
    await _db.upsertCloudAccount(account);
    return _cloudUpload.createFolder(
      account: account,
      name: name,
      parentFolderId: parentFolderId,
    );
  }

  Future<void> selectCloudFolder(
    CloudProvider provider, {
    required String folderId,
    required String folderPathName,
  }) async {
    final next = provider == CloudProvider.googleDrive
        ? state.settings.copyWith(
            googleFolderId: folderId,
            googleFolderName: folderPathName,
            cloudFolderName: folderPathName,
          )
        : state.settings.copyWith(
            oneDriveFolderId: folderId,
            oneDriveFolderName: folderPathName,
            cloudFolderName: folderPathName,
          );
    await _db.saveSettings(next);
    state = state.copyWith(settings: next);
  }

  Future<void> queueForCloud(ScannedFile file) async {
    await _db.addToCloudQueue(file);
    final cloudQ = await _db.getCloudQueue();
    state = state.copyWith(cloudQueue: cloudQ);
  }

  Future<void> removeFromCloudQueue(List<String> ids) async {
    await _db.removeFromCloudQueue(ids);
    final cloudQ = await _db.getCloudQueue();
    state = state.copyWith(cloudQueue: cloudQ);
  }

  void cancelCloudUpload() {
    _activeUploadCancelToken?.cancel();
  }

  Future<(int uploadedCount, String? error)> uploadCloudQueueFiles(
    List<ScannedFile> files,
  ) async {
    if (files.isEmpty || state.isUploadingCloud) return (0, null);
    var account = state.activeCloudAccount;
    if (account == null) {
      return (0, 'No cloud account connected.');
    }

    final totalBytes = files.fold<int>(0, (sum, f) => sum + f.sizeBytes);
    final cancelToken = CloudUploadCancelToken();
    _activeUploadCancelToken = cancelToken;

    state = state.copyWith(
      isUploadingCloud: true,
      cloudUploadCompleted: 0,
      cloudUploadTotal: files.length,
      cloudUploadBytesSent: 0,
      cloudUploadBytesTotal: totalBytes,
      clearError: true,
    );

    final uploadedFiles = <ScannedFile>[];
    String? lastError;
    var completedBytes = 0;

    try {
      account = await _cloudAuth.ensureValidToken(account);
      await _db.upsertCloudAccount(account);

      final targetFolderId = state.settings.folderIdForProvider(account.provider.name);
      final targetFolderName = state.settings.folderNameForProvider(account.provider.name);

      for (var i = 0; i < files.length; i++) {
        if (cancelToken.isCancelled) {
          lastError = 'Upload cancelled.';
          break;
        }
        final file = files[i];
        final res = await _cloudUpload.uploadFile(
          account: account,
          file: file,
          targetFolderName: targetFolderName,
          targetFolderId: targetFolderId,
          cancelToken: cancelToken,
          onProgress: (sentBytes, _) {
            if (mounted) {
              state = state.copyWith(
                cloudUploadBytesSent: completedBytes + sentBytes,
              );
            }
          },
        );
        if (res.cancelled || cancelToken.isCancelled) {
          lastError = 'Upload cancelled.';
          break;
        }
        if (res.success && res.verifiedSizeBytes == file.sizeBytes) {
          uploadedFiles.add(file);
        } else {
          lastError = res.errorMessage ?? 'Upload verification failed for ${file.name}.';
        }
        completedBytes += file.sizeBytes;
        state = state.copyWith(
          cloudUploadCompleted: i + 1,
          cloudUploadBytesSent: completedBytes,
        );
      }

      if (uploadedFiles.isNotEmpty) {
        final uploadedIds = uploadedFiles.map((f) => f.id).toList();
        await _db.removeFromCloudQueue(uploadedIds);

        if (state.settings.deleteLocalAfterCloudUpload) {
          await _repo.confirmDeleteFiles(
            uploadedFiles,
            retentionDays: state.settings.binRetentionDays,
          );
          final deletedSet = uploadedIds.toSet();
          final remaining = state.allFiles.where((f) => !deletedSet.contains(f.id)).toList();
          final bin = await _db.getRecycleBinEntries();
          final stats = await _db.getStats();
          final storage = await _channel.getStorageOverview();
          state = state.copyWith(
            allFiles: remaining,
            recycleBin: bin,
            stats: stats,
            storageOverview: storage,
          );
        } else {
          for (final file in uploadedFiles) {
            await _db.markFileKept(file);
          }
          final kept = await _db.getKeptFileIds();
          state = state.copyWith(keptIds: kept);
        }
      }

      final updatedAccounts = await _db.getCloudAccounts();
      final updatedCloudQ = await _db.getCloudQueue();
      state = state.copyWith(
        isUploadingCloud: false,
        cloudAccounts: updatedAccounts,
        cloudQueue: updatedCloudQ,
        errorMessage: lastError,
      );
      return (uploadedFiles.length, lastError);
    } on CloudAuthException catch (e) {
      state = state.copyWith(isUploadingCloud: false, errorMessage: e.message);
      return (uploadedFiles.length, e.message);
    } catch (_) {
      const msg = 'Cloud upload interrupted. Local files were not removed.';
      state = state.copyWith(isUploadingCloud: false, errorMessage: msg);
      return (uploadedFiles.length, msg);
    } finally {
      _activeUploadCancelToken = null;
    }
  }

  Future<void> scanDuplicates() async {
    if (state.isScanningDuplicates || state.allFiles.isEmpty) return;
    state = state.copyWith(isScanningDuplicates: true);
    try {
      final available = state.allFiles
          .where(
            (f) =>
                !state.keptIds.contains(f.id) &&
                !state.pendingIds.contains(f.id) &&
                !state.cloudIds.contains(f.id),
          )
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
    ref.watch(cloudAuthServiceProvider),
    ref.watch(cloudUploadServiceProvider),
  );
});

final mediaGroupsProvider = Provider<List<FileGroup>>((ref) {
  final s = ref.watch(swipeCleanProvider);
  final pending = s.pendingIds;
  final cloud = s.cloudIds;
  return MediaCategory.values.map((cat) {
    final files = s.allFiles.where((f) => f.category == cat).toList();
    final reviewed = files
        .where((f) => s.keptIds.contains(f.id) || pending.contains(f.id) || cloud.contains(f.id))
        .length;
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
  final cloud = s.cloudIds;
  return AppSource.values.map((src) {
    final files = s.allFiles.where((f) => f.appSource == src).toList();
    final reviewed = files
        .where((f) => s.keptIds.contains(f.id) || pending.contains(f.id) || cloud.contains(f.id))
        .length;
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
  final cloud = s.cloudIds;
  final buckets = MonthGrouper.groupByMonth(s.allFiles);
  return buckets.map((bucket) {
    final reviewed = bucket.files
        .where((f) => s.keptIds.contains(f.id) || pending.contains(f.id) || cloud.contains(f.id))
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
  Set<String> cloudIds = const {},
  required SortOption sort,
  required int minSizeBytes,
}) {
  return DeckQueueLogic.filterAndSort(
    sourceFiles,
    keptIds: keptIds,
    pendingDeleteIds: pendingIds,
    cloudQueueIds: cloudIds,
    sort: sort,
    minSizeBytes: minSizeBytes,
  );
}
