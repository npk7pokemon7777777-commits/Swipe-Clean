import 'package:flutter/material.dart';

enum MediaCategory {
  photos('Photos'),
  videos('Videos'),
  audio('Audio'),
  documents('Documents'),
  downloads('Downloads'),
  others('Others');

  const MediaCategory(this.label);
  final String label;
}

enum AppSource {
  whatsappImages('WhatsApp Images', 'WhatsApp'),
  whatsappVideo('WhatsApp Video', 'WhatsApp'),
  whatsappAudio('WhatsApp Audio', 'WhatsApp'),
  whatsappDocuments('WhatsApp Documents', 'WhatsApp'),
  whatsappVoiceNotes('WhatsApp Voice Notes', 'WhatsApp'),
  telegram('Telegram', 'Telegram'),
  instagram('Instagram', 'Instagram'),
  screenshots('Screenshots', 'Screenshots'),
  camera('Camera', 'Camera'),
  downloads('Downloads', 'Downloads'),
  others('Others', 'Others');

  const AppSource(this.label, this.parentGroup);
  final String label;
  final String parentGroup;
}

enum SortOption {
  largestFirst('Largest first'),
  smallestFirst('Smallest first'),
  newestFirst('Newest first'),
  oldestFirst('Oldest first'),
  nameAsc('Name A–Z');

  const SortOption(this.label);
  final String label;
}

enum SizeFilterPreset {
  all('All sizes', 0),
  over10Mb('> 10 MB', 10 * 1024 * 1024),
  over50Mb('> 50 MB', 50 * 1024 * 1024),
  over100Mb('> 100 MB', 100 * 1024 * 1024),
  over500Mb('> 500 MB', 500 * 1024 * 1024),
  custom('Custom', 0);

  const SizeFilterPreset(this.label, this.minBytes);
  final String label;
  final int minBytes;
}

enum SwipeAction {
  keep,
  delete,
  skip,
  moveToCloud,
}

class ScannedFile {
  const ScannedFile({
    required this.id,
    required this.contentUri,
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.dateModifiedMs,
    required this.mimeType,
    required this.category,
    required this.appSource,
    this.width = 0,
    this.height = 0,
    this.durationMs = 0,
    this.bucketName = '',
    this.isMediaStore = true,
  });

  final String id;
  final String? contentUri;
  final String path;
  final String name;
  final int sizeBytes;
  final int dateModifiedMs;
  final String mimeType;
  final MediaCategory category;
  final AppSource appSource;
  final int width;
  final int height;
  final int durationMs;
  final String bucketName;
  final bool isMediaStore;

  DateTime get dateModified => DateTime.fromMillisecondsSinceEpoch(dateModifiedMs);

  String get extension {
    final idx = name.lastIndexOf('.');
    if (idx < 0 || idx == name.length - 1) return '';
    return name.substring(idx + 1).toLowerCase();
  }

  String get folderPath {
    final slash = path.lastIndexOf('/');
    if (slash <= 0) return '/';
    return path.substring(0, slash);
  }

  int get pixelCount => width * height;

  bool get isImage => category == MediaCategory.photos;
  bool get isVideo => category == MediaCategory.videos;
  bool get isAudio => category == MediaCategory.audio;

  Map<String, Object?> toMap() => {
        'id': id,
        'content_uri': contentUri,
        'path': path,
        'name': name,
        'size_bytes': sizeBytes,
        'date_modified_ms': dateModifiedMs,
        'mime_type': mimeType,
        'category': category.name,
        'app_source': appSource.name,
        'width': width,
        'height': height,
        'duration_ms': durationMs,
        'bucket_name': bucketName,
        'is_media_store': isMediaStore ? 1 : 0,
      };

  factory ScannedFile.fromMap(Map<String, Object?> map) {
    return ScannedFile(
      id: map['id'] as String,
      contentUri: map['content_uri'] as String?,
      path: map['path'] as String,
      name: map['name'] as String,
      sizeBytes: (map['size_bytes'] as num).toInt(),
      dateModifiedMs: (map['date_modified_ms'] as num).toInt(),
      mimeType: map['mime_type'] as String? ?? 'application/octet-stream',
      category: MediaCategory.values.firstWhere(
        (e) => e.name == map['category'],
        orElse: () => MediaCategory.others,
      ),
      appSource: AppSource.values.firstWhere(
        (e) => e.name == map['app_source'],
        orElse: () => AppSource.others,
      ),
      width: (map['width'] as num?)?.toInt() ?? 0,
      height: (map['height'] as num?)?.toInt() ?? 0,
      durationMs: (map['duration_ms'] as num?)?.toInt() ?? 0,
      bucketName: map['bucket_name'] as String? ?? '',
      isMediaStore: ((map['is_media_store'] as num?)?.toInt() ?? 1) == 1,
    );
  }
}

class FileGroup {
  const FileGroup({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.files,
    required this.reviewedCount,
    required this.totalCount,
    required this.totalSizeBytes,
  });

  final String id;
  final String title;
  final String subtitle;
  final List<ScannedFile> files;
  final int reviewedCount;
  final int totalCount;
  final int totalSizeBytes;

  double get progress => totalCount == 0 ? 0.0 : (reviewedCount / totalCount).clamp(0.0, 1.0);
}

class DuplicateGroup {
  const DuplicateGroup({
    required this.id,
    required this.isExact,
    required this.files,
    required this.bestFileId,
    required this.potentialSavingsBytes,
  });

  final String id;
  final bool isExact;
  final List<ScannedFile> files;
  final String bestFileId;
  final int potentialSavingsBytes;
}

class RecycleBinEntry {
  const RecycleBinEntry({
    required this.id,
    required this.originalPath,
    required this.binPath,
    required this.contentUri,
    required this.name,
    required this.sizeBytes,
    required this.mimeType,
    required this.category,
    required this.isMediaStore,
    required this.deletedAtMs,
    this.retentionDays = 30,
  });

  final String id;
  final String originalPath;
  final String binPath;
  final String? contentUri;
  final String name;
  final int sizeBytes;
  final String mimeType;
  final MediaCategory category;
  final bool isMediaStore;
  final int deletedAtMs;
  final int retentionDays;

  Map<String, Object?> toMap() => {
        'id': id,
        'original_path': originalPath,
        'bin_path': binPath,
        'content_uri': contentUri,
        'name': name,
        'size_bytes': sizeBytes,
        'mime_type': mimeType,
        'category': category.name,
        'is_media_store': isMediaStore ? 1 : 0,
        'deleted_at_ms': deletedAtMs,
        'retention_days': retentionDays,
      };

  factory RecycleBinEntry.fromMap(Map<String, Object?> map) {
    return RecycleBinEntry(
      id: map['id'] as String,
      originalPath: map['original_path'] as String,
      binPath: map['bin_path'] as String,
      contentUri: map['content_uri'] as String?,
      name: map['name'] as String,
      sizeBytes: (map['size_bytes'] as num).toInt(),
      mimeType: map['mime_type'] as String? ?? 'application/octet-stream',
      category: MediaCategory.values.firstWhere(
        (e) => e.name == map['category'],
        orElse: () => MediaCategory.others,
      ),
      isMediaStore: ((map['is_media_store'] as num?)?.toInt() ?? 0) == 1,
      deletedAtMs: (map['deleted_at_ms'] as num).toInt(),
      retentionDays: (map['retention_days'] as num?)?.toInt() ?? 30,
    );
  }
}

class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.dark,
    this.defaultSort = SortOption.largestFirst,
    this.binRetentionDays = 30,
    this.hapticsEnabled = true,
    this.onboardingCompleted = false,
    this.activeCloudProviderName,
    this.cloudFolderName = 'SwipeClean Backup',
    this.googleFolderId = '',
    this.googleFolderName = 'SwipeClean Backup',
    this.oneDriveFolderId = '',
    this.oneDriveFolderName = 'SwipeClean Backup',
    this.deleteLocalAfterCloudUpload = true,
    this.googleClientId = '',
    this.microsoftClientId = '',
  });

  final ThemeMode themeMode;
  final SortOption defaultSort;
  final int binRetentionDays;
  final bool hapticsEnabled;
  final bool onboardingCompleted;
  final String? activeCloudProviderName;
  final String cloudFolderName;
  final String googleFolderId;
  final String googleFolderName;
  final String oneDriveFolderId;
  final String oneDriveFolderName;
  final bool deleteLocalAfterCloudUpload;
  final String googleClientId;
  final String microsoftClientId;

  String folderIdForProvider(String providerName) {
    return providerName == 'oneDrive' ? oneDriveFolderId : googleFolderId;
  }

  String folderNameForProvider(String providerName) {
    final specific = providerName == 'oneDrive' ? oneDriveFolderName : googleFolderName;
    return specific.isNotEmpty ? specific : cloudFolderName;
  }

  AppSettings copyWith({
    ThemeMode? themeMode,
    SortOption? defaultSort,
    int? binRetentionDays,
    bool? hapticsEnabled,
    bool? onboardingCompleted,
    String? activeCloudProviderName,
    bool clearActiveCloudProvider = false,
    String? cloudFolderName,
    String? googleFolderId,
    String? googleFolderName,
    String? oneDriveFolderId,
    String? oneDriveFolderName,
    bool? deleteLocalAfterCloudUpload,
    String? googleClientId,
    String? microsoftClientId,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      defaultSort: defaultSort ?? this.defaultSort,
      binRetentionDays: binRetentionDays ?? this.binRetentionDays,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      activeCloudProviderName: clearActiveCloudProvider
          ? null
          : (activeCloudProviderName ?? this.activeCloudProviderName),
      cloudFolderName: cloudFolderName ?? this.cloudFolderName,
      googleFolderId: googleFolderId ?? this.googleFolderId,
      googleFolderName: googleFolderName ?? this.googleFolderName,
      oneDriveFolderId: oneDriveFolderId ?? this.oneDriveFolderId,
      oneDriveFolderName: oneDriveFolderName ?? this.oneDriveFolderName,
      deleteLocalAfterCloudUpload:
          deleteLocalAfterCloudUpload ?? this.deleteLocalAfterCloudUpload,
      googleClientId: googleClientId ?? this.googleClientId,
      microsoftClientId: microsoftClientId ?? this.microsoftClientId,
    );
  }
}

class CleaningStats {
  const CleaningStats({
    this.totalFreedBytes = 0,
    this.totalDeletedCount = 0,
    this.totalKeptCount = 0,
  });

  final int totalFreedBytes;
  final int totalDeletedCount;
  final int totalKeptCount;
}

class PermissionStatusState {
  const PermissionStatusState({
    this.allFilesGranted = false,
    this.mediaImagesGranted = false,
    this.mediaVideoGranted = false,
    this.mediaAudioGranted = false,
    this.isPartialMediaAccess = false,
    this.sdkInt = 35,
  });

  final bool allFilesGranted;
  final bool mediaImagesGranted;
  final bool mediaVideoGranted;
  final bool mediaAudioGranted;
  final bool isPartialMediaAccess;
  final int sdkInt;

  bool get hasAnyMediaAccess =>
      mediaImagesGranted || mediaVideoGranted || mediaAudioGranted || isPartialMediaAccess;

  bool get hasFullMediaAccess =>
      mediaImagesGranted && mediaVideoGranted && mediaAudioGranted && !isPartialMediaAccess;

  factory PermissionStatusState.fromMap(Map<Object?, Object?> map) {
    return PermissionStatusState(
      allFilesGranted: map['allFilesGranted'] == true,
      mediaImagesGranted: map['mediaImagesGranted'] == true,
      mediaVideoGranted: map['mediaVideoGranted'] == true,
      mediaAudioGranted: map['mediaAudioGranted'] == true,
      isPartialMediaAccess: map['isPartialMediaAccess'] == true,
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 35,
    );
  }
}

class StorageOverview {
  const StorageOverview({
    required this.totalBytes,
    required this.freeBytes,
    required this.usedBytes,
  });

  final int totalBytes;
  final int freeBytes;
  final int usedBytes;

  double get usedRatio => totalBytes <= 0 ? 0.0 : (usedBytes / totalBytes).clamp(0.0, 1.0);
}
