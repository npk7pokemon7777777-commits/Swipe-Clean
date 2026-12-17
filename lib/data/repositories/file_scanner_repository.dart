import 'dart:collection';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../domain/logic/app_folder_detector.dart';
import '../../domain/logic/duplicate_detector.dart';
import '../../domain/logic/recycle_bin_logic.dart';
import '../../domain/models/scanned_file.dart';
import '../database/app_database.dart';
import '../platform/storage_channel.dart';

class ThumbnailCache {
  ThumbnailCache({this.maxMemoryEntries = 240});

  final int maxMemoryEntries;
  final LinkedHashMap<String, Uint8List> _memory = LinkedHashMap();
  Directory? _diskCacheDir;

  Future<Directory> _ensureDiskDir() async {
    if (_diskCacheDir != null) return _diskCacheDir!;
    final tmp = await getTemporaryDirectory();
    final dir = Directory(p.join(tmp.path, 'swipeclean_thumbs'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _diskCacheDir = dir;
    return dir;
  }

  String _safeKey(String fileId) => fileId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  Future<Uint8List?> get(String fileId) async {
    final mem = _memory.remove(fileId);
    if (mem != null) {
      _memory[fileId] = mem;
      return mem;
    }
    try {
      final dir = await _ensureDiskDir();
      final f = File(p.join(dir.path, '${_safeKey(fileId)}.jpg'));
      if (await f.exists()) {
        final bytes = await f.readAsBytes();
        _putMemory(fileId, bytes);
        return bytes;
      }
    } catch (_) {}
    return null;
  }

  Future<void> put(String fileId, Uint8List bytes) async {
    _putMemory(fileId, bytes);
    try {
      final dir = await _ensureDiskDir();
      final f = File(p.join(dir.path, '${_safeKey(fileId)}.jpg'));
      await f.writeAsBytes(bytes, flush: false);
    } catch (_) {}
  }

  void _putMemory(String fileId, Uint8List bytes) {
    _memory.remove(fileId);
    _memory[fileId] = bytes;
    if (_memory.length > maxMemoryEntries) {
      _memory.remove(_memory.keys.first);
    }
  }
}

class FileScannerRepository {
  FileScannerRepository({
    required this.channel,
    required this.db,
  });

  final StorageChannel channel;
  final AppDatabase db;
  final ThumbnailCache thumbCache = ThumbnailCache();
  static const _uuid = Uuid();

  /// Scans MediaStore in batches of 5000 + non-media tree, converting raw maps
  /// inside a background Isolate so 50,000+ files never stall the UI thread.
  Future<List<ScannedFile>> scanAllFiles({
    required PermissionStatusState permissions,
    void Function(int loadedCount)? onProgress,
  }) async {
    final allRawMedia = <Map<String, Object?>>[];

    if (permissions.hasAnyMediaAccess) {
      var offset = 0;
      const pageSize = 5000;
      while (true) {
        final batch = await channel.queryMediaStoreFiles(offset: offset, limit: pageSize);
        if (batch.isEmpty) break;
        for (final item in batch) {
          allRawMedia.add(
            item.map((k, v) => MapEntry(k?.toString() ?? '', v)),
          );
        }
        onProgress?.call(allRawMedia.length);
        if (batch.length < pageSize) break;
        offset += pageSize;
      }
    }

    var allRawNonMedia = <Map<String, Object?>>[];
    if (permissions.allFilesGranted) {
      final rawNonMedia = await channel.scanNonMediaFiles();
      allRawNonMedia = rawNonMedia
          .map((item) => item.map((k, v) => MapEntry(k?.toString() ?? '', v)))
          .toList();
      onProgress?.call(allRawMedia.length + allRawNonMedia.length);
    }

    return Isolate.run(() => _parseScannedFilesIsolate(allRawMedia, allRawNonMedia));
  }

  static List<ScannedFile> _parseScannedFilesIsolate(
    List<Map<String, Object?>> mediaRows,
    List<Map<String, Object?>> nonMediaRows,
  ) {
    final seenPaths = <String>{};
    final result = <ScannedFile>[];

    for (final row in mediaRows) {
      final idNum = (row['id'] as num?)?.toInt() ?? 0;
      final path = row['path'] as String? ?? '';
      final name = row['name'] as String? ?? 'file_$idNum';
      final size = (row['size'] as num?)?.toInt() ?? 0;
      if (size <= 0) continue;
      if (path.isNotEmpty) {
        seenPaths.add(path);
      }
      final mediaType = (row['mediaType'] as num?)?.toInt() ?? 1;
      final mime = row['mimeType'] as String? ?? 'application/octet-stream';
      final category = AppFolderDetector.classifyCategory(
        path: path,
        mimeType: mime,
        mediaStoreType: mediaType,
      );
      final appSource = AppFolderDetector.detectAppSource(path);

      result.add(
        ScannedFile(
          id: 'ms_$idNum',
          contentUri: row['contentUri'] as String?,
          path: path,
          name: name,
          sizeBytes: size,
          dateModifiedMs: (row['dateModifiedMs'] as num?)?.toInt() ?? 0,
          mimeType: mime,
          category: category,
          appSource: appSource,
          width: (row['width'] as num?)?.toInt() ?? 0,
          height: (row['height'] as num?)?.toInt() ?? 0,
          durationMs: (row['durationMs'] as num?)?.toInt() ?? 0,
          bucketName: row['bucketName'] as String? ?? '',
          isMediaStore: true,
        ),
      );
    }

    for (final row in nonMediaRows) {
      final path = row['path'] as String? ?? '';
      if (path.isEmpty || seenPaths.contains(path)) continue;
      final size = (row['size'] as num?)?.toInt() ?? 0;
      if (size <= 0) continue;
      final name = row['name'] as String? ?? p.basename(path);
      final mime = row['mimeType'] as String? ?? 'application/octet-stream';
      final category = AppFolderDetector.classifyCategory(path: path, mimeType: mime);
      final appSource = AppFolderDetector.detectAppSource(path);

      result.add(
        ScannedFile(
          id: 'fs_${path.hashCode}_${size}_${row['dateModifiedMs'] ?? 0}',
          contentUri: null,
          path: path,
          name: name,
          sizeBytes: size,
          dateModifiedMs: (row['dateModifiedMs'] as num?)?.toInt() ?? 0,
          mimeType: mime,
          category: category,
          appSource: appSource,
          isMediaStore: false,
        ),
      );
    }

    return result;
  }

  Future<Uint8List?> loadThumbnail(ScannedFile file, {int width = 420, int height = 420}) async {
    if (!file.isImage && !file.isVideo) return null;
    final cached = await thumbCache.get(file.id);
    if (cached != null) return cached;

    if (file.contentUri != null && file.id.startsWith('ms_')) {
      final mediaId = int.tryParse(file.id.substring(3)) ?? -1;
      final mediaType = file.isVideo ? 3 : 1;
      final bytes = await channel.getThumbnailBytes(
        uri: file.contentUri!,
        mediaId: mediaId,
        mediaType: mediaType,
        width: width,
        height: height,
      );
      if (bytes != null && bytes.isNotEmpty) {
        await thumbCache.put(file.id, bytes);
        return bytes;
      }
    }
    return null;
  }

  Future<void> prefetchThumbnails(List<ScannedFile> files) async {
    for (final file in files.take(8)) {
      if (file.isImage || file.isVideo) {
        await loadThumbnail(file);
      }
    }
  }

  /// Confirms deletion of selected pending items:
  /// - MediaStore files -> single batched `MediaStore.createTrashRequest` system prompt
  /// - Non-media files -> moved to app-specific external `recycle_bin` directory
  Future<List<RecycleBinEntry>> confirmDeleteFiles(
    List<ScannedFile> selectedFiles, {
    required int retentionDays,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final mediaFiles = selectedFiles.where((f) => f.isMediaStore && f.contentUri != null).toList();
    final nonMediaFiles = selectedFiles.where((f) => !f.isMediaStore || f.contentUri == null).toList();

    final createdEntries = <RecycleBinEntry>[];

    if (mediaFiles.isNotEmpty) {
      final uris = mediaFiles.map((f) => f.contentUri!).toList();
      final res = await channel.trashMediaBatch(uris);
      if (res.success) {
        for (final file in mediaFiles) {
          createdEntries.add(
            RecycleBinEntry(
              id: file.id,
              originalPath: file.path,
              binPath: '',
              contentUri: file.contentUri,
              name: file.name,
              sizeBytes: file.sizeBytes,
              mimeType: file.mimeType,
              category: file.category,
              isMediaStore: true,
              deletedAtMs: now,
              retentionDays: retentionDays,
            ),
          );
        }
      }
    }

    for (final file in nonMediaFiles) {
      try {
        final exists = await channel.fileExists(file.path);
        if (!exists) continue;
        final binPath = await channel.moveToRecycleBin(file.path);
        createdEntries.add(
          RecycleBinEntry(
            id: file.id.isNotEmpty ? file.id : _uuid.v4(),
            originalPath: file.path,
            binPath: binPath,
            contentUri: null,
            name: file.name,
            sizeBytes: file.sizeBytes,
            mimeType: file.mimeType,
            category: file.category,
            isMediaStore: false,
            deletedAtMs: now,
            retentionDays: retentionDays,
          ),
        );
      } catch (_) {
        // Vanished or unreadable file skipped gracefully
      }
    }

    if (createdEntries.isNotEmpty) {
      await db.insertRecycleBinEntries(createdEntries);
      await db.removeFromPendingQueue(createdEntries.map((e) => e.id).toList());
      final freed = createdEntries.fold<int>(0, (sum, e) => sum + e.sizeBytes);
      await db.recordFreedSpace(freed, createdEntries.length);
    }

    return createdEntries;
  }

  Future<void> restoreRecycleBinEntries(List<RecycleBinEntry> entries) async {
    final media = entries.where((e) => e.isMediaStore && e.contentUri != null).toList();
    final nonMedia = entries.where((e) => !e.isMediaStore).toList();
    final restoredIds = <String>[];

    if (media.isNotEmpty) {
      final res = await channel.restoreMediaBatch(media.map((e) => e.contentUri!).toList());
      if (res.success) {
        restoredIds.addAll(media.map((e) => e.id));
      }
    }

    for (final entry in nonMedia) {
      try {
        await channel.restoreFromRecycleBin(
          binPath: entry.binPath,
          originalPath: entry.originalPath,
        );
        restoredIds.add(entry.id);
      } catch (_) {
        restoredIds.add(entry.id);
      }
    }

    await db.deleteRecycleBinEntries(restoredIds);
  }

  Future<void> permanentlyDeleteBinEntries(List<RecycleBinEntry> entries) async {
    final media = entries.where((e) => e.isMediaStore && e.contentUri != null).toList();
    final nonMedia = entries.where((e) => !e.isMediaStore).toList();
    final deletedIds = <String>[];

    if (media.isNotEmpty) {
      final res = await channel.deleteMediaBatch(media.map((e) => e.contentUri!).toList());
      if (res.success) {
        deletedIds.addAll(media.map((e) => e.id));
      }
    }

    for (final entry in nonMedia) {
      if (entry.binPath.isNotEmpty) {
        await channel.deleteFilePermanently(entry.binPath);
      }
      deletedIds.add(entry.id);
    }

    await db.deleteRecycleBinEntries(deletedIds);
  }

  Future<int> autoPurgeExpiredBinEntries({required int retentionDays}) async {
    final all = await db.getRecycleBinEntries();
    if (all.isEmpty) return 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    final partition = RecycleBinLogic.partitionExpired(
      all,
      nowMs: now,
      overrideRetentionDays: retentionDays,
    );
    if (partition.expired.isEmpty) return 0;

    // Purge non-media files silently on startup; MediaStore trashed entries are auto-purged by Android or removed from DB.
    final nonMedia = partition.expired.where((e) => !e.isMediaStore).toList();
    for (final entry in nonMedia) {
      if (entry.binPath.isNotEmpty) {
        await channel.deleteFilePermanently(entry.binPath);
      }
    }
    await db.deleteRecycleBinEntries(partition.expired.map((e) => e.id).toList());
    return partition.expired.length;
  }

  Future<List<DuplicateGroup>> findAllDuplicatesAndSimilar(List<ScannedFile> files) async {
    final exact = await DuplicateDetector.findExactDuplicatesInIsolate(files);

    // Compute dHash on small thumbnails for images (cap to first 1500 images for responsiveness)
    final imageFiles = files.where((f) => f.isImage).take(1500).toList();
    final thumbBytesMap = <String, Uint8List>{};
    for (final imgFile in imageFiles) {
      final bytes = await loadThumbnail(imgFile, width: 128, height: 128);
      if (bytes != null) {
        thumbBytesMap[imgFile.id] = bytes;
      }
    }

    final dHashes = await Isolate.run(() {
      final map = <String, int>{};
      for (final entry in thumbBytesMap.entries) {
        final hash = DuplicateDetector.computeDHashFromBytes(entry.value);
        if (hash != null) {
          map[entry.key] = hash;
        }
      }
      return map;
    });

    final similar = DuplicateDetector.groupSimilarByDHash(imageFiles, dHashes);
    return [...exact, ...similar];
  }
}
