import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../../domain/models/cloud_account.dart';
import '../../domain/models/scanned_file.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, 'swipeclean.db');
    _db = await openDatabase(
      dbPath,
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE kept_files (
            file_id TEXT PRIMARY KEY,
            path TEXT NOT NULL,
            kept_at_ms INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE pending_queue (
            id TEXT PRIMARY KEY,
            content_uri TEXT,
            path TEXT NOT NULL,
            name TEXT NOT NULL,
            size_bytes INTEGER NOT NULL,
            date_modified_ms INTEGER NOT NULL,
            mime_type TEXT NOT NULL,
            category TEXT NOT NULL,
            app_source TEXT NOT NULL,
            width INTEGER NOT NULL DEFAULT 0,
            height INTEGER NOT NULL DEFAULT 0,
            duration_ms INTEGER NOT NULL DEFAULT 0,
            bucket_name TEXT NOT NULL DEFAULT '',
            is_media_store INTEGER NOT NULL DEFAULT 1,
            queued_at_ms INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE cloud_queue (
            id TEXT PRIMARY KEY,
            content_uri TEXT,
            path TEXT NOT NULL,
            name TEXT NOT NULL,
            size_bytes INTEGER NOT NULL,
            date_modified_ms INTEGER NOT NULL,
            mime_type TEXT NOT NULL,
            category TEXT NOT NULL,
            app_source TEXT NOT NULL,
            width INTEGER NOT NULL DEFAULT 0,
            height INTEGER NOT NULL DEFAULT 0,
            duration_ms INTEGER NOT NULL DEFAULT 0,
            bucket_name TEXT NOT NULL DEFAULT '',
            is_media_store INTEGER NOT NULL DEFAULT 1,
            queued_at_ms INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE cloud_accounts (
            provider TEXT PRIMARY KEY,
            email TEXT NOT NULL,
            display_name TEXT NOT NULL,
            access_token TEXT NOT NULL,
            refresh_token TEXT NOT NULL,
            expires_at_ms INTEGER NOT NULL,
            client_id TEXT NOT NULL,
            connected_at_ms INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE recycle_bin (
            id TEXT PRIMARY KEY,
            original_path TEXT NOT NULL,
            bin_path TEXT NOT NULL,
            content_uri TEXT,
            name TEXT NOT NULL,
            size_bytes INTEGER NOT NULL,
            mime_type TEXT NOT NULL,
            category TEXT NOT NULL,
            is_media_store INTEGER NOT NULL,
            deleted_at_ms INTEGER NOT NULL,
            retention_days INTEGER NOT NULL DEFAULT 30
          )
        ''');
        await db.execute('''
          CREATE TABLE stats (
            id INTEGER PRIMARY KEY,
            total_freed_bytes INTEGER NOT NULL DEFAULT 0,
            total_deleted_count INTEGER NOT NULL DEFAULT 0,
            total_kept_count INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.insert('stats', {
          'id': 1,
          'total_freed_bytes': 0,
          'total_deleted_count': 0,
          'total_kept_count': 0,
        });
        await db.execute('''
          CREATE TABLE settings (
            id INTEGER PRIMARY KEY,
            theme_mode TEXT NOT NULL DEFAULT 'dark',
            default_sort TEXT NOT NULL DEFAULT 'largestFirst',
            bin_retention_days INTEGER NOT NULL DEFAULT 30,
            haptics_enabled INTEGER NOT NULL DEFAULT 1,
            onboarding_completed INTEGER NOT NULL DEFAULT 0,
            active_cloud_provider TEXT,
            cloud_folder_name TEXT NOT NULL DEFAULT 'SwipeClean Backup',
            google_folder_id TEXT NOT NULL DEFAULT '',
            google_folder_name TEXT NOT NULL DEFAULT 'SwipeClean Backup',
            onedrive_folder_id TEXT NOT NULL DEFAULT '',
            onedrive_folder_name TEXT NOT NULL DEFAULT 'SwipeClean Backup',
            delete_local_after_cloud INTEGER NOT NULL DEFAULT 1,
            google_client_id TEXT NOT NULL DEFAULT '',
            microsoft_client_id TEXT NOT NULL DEFAULT ''
          )
        ''');
        await db.insert('settings', {
          'id': 1,
          'theme_mode': 'dark',
          'default_sort': 'largestFirst',
          'bin_retention_days': 30,
          'haptics_enabled': 1,
          'onboarding_completed': 0,
          'active_cloud_provider': null,
          'cloud_folder_name': 'SwipeClean Backup',
          'google_folder_id': '',
          'google_folder_name': 'SwipeClean Backup',
          'onedrive_folder_id': '',
          'onedrive_folder_name': 'SwipeClean Backup',
          'delete_local_after_cloud': 1,
          'google_client_id': '',
          'microsoft_client_id': '',
        });
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS cloud_queue (
              id TEXT PRIMARY KEY,
              content_uri TEXT,
              path TEXT NOT NULL,
              name TEXT NOT NULL,
              size_bytes INTEGER NOT NULL,
              date_modified_ms INTEGER NOT NULL,
              mime_type TEXT NOT NULL,
              category TEXT NOT NULL,
              app_source TEXT NOT NULL,
              width INTEGER NOT NULL DEFAULT 0,
              height INTEGER NOT NULL DEFAULT 0,
              duration_ms INTEGER NOT NULL DEFAULT 0,
              bucket_name TEXT NOT NULL DEFAULT '',
              is_media_store INTEGER NOT NULL DEFAULT 1,
              queued_at_ms INTEGER NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS cloud_accounts (
              provider TEXT PRIMARY KEY,
              email TEXT NOT NULL,
              display_name TEXT NOT NULL,
              access_token TEXT NOT NULL,
              refresh_token TEXT NOT NULL,
              expires_at_ms INTEGER NOT NULL,
              client_id TEXT NOT NULL,
              connected_at_ms INTEGER NOT NULL
            )
          ''');
          await db.execute("ALTER TABLE settings ADD COLUMN active_cloud_provider TEXT");
          await db.execute(
            "ALTER TABLE settings ADD COLUMN cloud_folder_name TEXT NOT NULL DEFAULT 'SwipeClean Backup'",
          );
          await db.execute(
            'ALTER TABLE settings ADD COLUMN delete_local_after_cloud INTEGER NOT NULL DEFAULT 1',
          );
          await db.execute(
            "ALTER TABLE settings ADD COLUMN google_client_id TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE settings ADD COLUMN microsoft_client_id TEXT NOT NULL DEFAULT ''",
          );
        }
        if (oldVersion < 3) {
          await db.execute(
            "ALTER TABLE settings ADD COLUMN google_folder_id TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE settings ADD COLUMN google_folder_name TEXT NOT NULL DEFAULT 'SwipeClean Backup'",
          );
          await db.execute(
            "ALTER TABLE settings ADD COLUMN onedrive_folder_id TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE settings ADD COLUMN onedrive_folder_name TEXT NOT NULL DEFAULT 'SwipeClean Backup'",
          );
        }
      },
    );
    return _db!;
  }

  Future<Set<String>> getKeptFileIds() async {
    final db = await database;
    final rows = await db.query('kept_files', columns: ['file_id']);
    return rows.map((r) => r['file_id'] as String).toSet();
  }

  Future<void> markFileKept(ScannedFile file) async {
    final db = await database;
    await db.insert(
      'kept_files',
      {
        'file_id': file.id,
        'path': file.path,
        'kept_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.rawUpdate(
      'UPDATE stats SET total_kept_count = total_kept_count + 1 WHERE id = 1',
    );
  }

  Future<void> unmarkFileKept(String fileId) async {
    final db = await database;
    await db.delete('kept_files', where: 'file_id = ?', whereArgs: [fileId]);
  }

  Future<void> resetKeptFiles() async {
    final db = await database;
    await db.delete('kept_files');
  }

  Future<List<ScannedFile>> getPendingQueue() async {
    final db = await database;
    final rows = await db.query('pending_queue', orderBy: 'queued_at_ms DESC');
    return rows.map(ScannedFile.fromMap).toList();
  }

  Future<void> addToPendingQueue(ScannedFile file) async {
    final db = await database;
    final map = file.toMap()
      ..['queued_at_ms'] = DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      'pending_queue',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> addManyToPendingQueue(List<ScannedFile> files) async {
    if (files.isEmpty) return;
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final batch = db.batch();
    for (final file in files) {
      final map = file.toMap()..['queued_at_ms'] = now;
      batch.insert(
        'pending_queue',
        map,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> removeFromPendingQueue(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final id in ids) {
      batch.delete('pending_queue', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  Future<List<RecycleBinEntry>> getRecycleBinEntries() async {
    final db = await database;
    final rows = await db.query('recycle_bin', orderBy: 'deleted_at_ms DESC');
    return rows.map(RecycleBinEntry.fromMap).toList();
  }

  Future<void> insertRecycleBinEntries(List<RecycleBinEntry> entries) async {
    if (entries.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final entry in entries) {
      batch.insert(
        'recycle_bin',
        entry.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteRecycleBinEntries(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final id in ids) {
      batch.delete('recycle_bin', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  Future<CleaningStats> getStats() async {
    final db = await database;
    final rows = await db.query('stats', where: 'id = 1');
    if (rows.isEmpty) return const CleaningStats();
    final r = rows.first;
    return CleaningStats(
      totalFreedBytes: (r['total_freed_bytes'] as num).toInt(),
      totalDeletedCount: (r['total_deleted_count'] as num).toInt(),
      totalKeptCount: (r['total_kept_count'] as num).toInt(),
    );
  }

  Future<void> recordFreedSpace(int freedBytes, int deletedCount) async {
    final db = await database;
    await db.rawUpdate(
      '''
      UPDATE stats
      SET total_freed_bytes = total_freed_bytes + ?,
          total_deleted_count = total_deleted_count + ?
      WHERE id = 1
      ''',
      [freedBytes, deletedCount],
    );
  }

  Future<AppSettings> getSettings() async {
    final db = await database;
    final rows = await db.query('settings', where: 'id = 1');
    if (rows.isEmpty) return const AppSettings();
    final r = rows.first;
    final themeStr = r['theme_mode'] as String? ?? 'dark';
    final sortStr = r['default_sort'] as String? ?? 'largestFirst';
    return AppSettings(
      themeMode: ThemeMode.values.firstWhere(
        (e) => e.name == themeStr,
        orElse: () => ThemeMode.dark,
      ),
      defaultSort: SortOption.values.firstWhere(
        (e) => e.name == sortStr,
        orElse: () => SortOption.largestFirst,
      ),
      binRetentionDays: (r['bin_retention_days'] as num?)?.toInt() ?? 30,
      hapticsEnabled: ((r['haptics_enabled'] as num?)?.toInt() ?? 1) == 1,
      onboardingCompleted: ((r['onboarding_completed'] as num?)?.toInt() ?? 0) == 1,
      activeCloudProviderName: r['active_cloud_provider'] as String?,
      cloudFolderName: r['cloud_folder_name'] as String? ?? 'SwipeClean Backup',
      googleFolderId: r['google_folder_id'] as String? ?? '',
      googleFolderName: r['google_folder_name'] as String? ?? 'SwipeClean Backup',
      oneDriveFolderId: r['onedrive_folder_id'] as String? ?? '',
      oneDriveFolderName: r['onedrive_folder_name'] as String? ?? 'SwipeClean Backup',
      deleteLocalAfterCloudUpload:
          ((r['delete_local_after_cloud'] as num?)?.toInt() ?? 1) == 1,
      googleClientId: r['google_client_id'] as String? ?? '',
      microsoftClientId: r['microsoft_client_id'] as String? ?? '',
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await database;
    await db.update(
      'settings',
      {
        'theme_mode': settings.themeMode.name,
        'default_sort': settings.defaultSort.name,
        'bin_retention_days': settings.binRetentionDays,
        'haptics_enabled': settings.hapticsEnabled ? 1 : 0,
        'onboarding_completed': settings.onboardingCompleted ? 1 : 0,
        'active_cloud_provider': settings.activeCloudProviderName,
        'cloud_folder_name': settings.cloudFolderName,
        'google_folder_id': settings.googleFolderId,
        'google_folder_name': settings.googleFolderName,
        'onedrive_folder_id': settings.oneDriveFolderId,
        'onedrive_folder_name': settings.oneDriveFolderName,
        'delete_local_after_cloud': settings.deleteLocalAfterCloudUpload ? 1 : 0,
        'google_client_id': settings.googleClientId,
        'microsoft_client_id': settings.microsoftClientId,
      },
      where: 'id = 1',
    );
  }

  Future<List<CloudAccount>> getCloudAccounts() async {
    final db = await database;
    final rows = await db.query('cloud_accounts', orderBy: 'connected_at_ms DESC');
    return rows.map(CloudAccount.fromMap).toList();
  }

  Future<void> upsertCloudAccount(CloudAccount account) async {
    final db = await database;
    await db.insert(
      'cloud_accounts',
      account.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCloudAccount(CloudProvider provider) async {
    final db = await database;
    await db.delete('cloud_accounts', where: 'provider = ?', whereArgs: [provider.name]);
  }

  Future<List<ScannedFile>> getCloudQueue() async {
    final db = await database;
    final rows = await db.query('cloud_queue', orderBy: 'queued_at_ms DESC');
    return rows.map(ScannedFile.fromMap).toList();
  }

  Future<void> addToCloudQueue(ScannedFile file) async {
    final db = await database;
    final map = file.toMap()
      ..['queued_at_ms'] = DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      'cloud_queue',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> removeFromCloudQueue(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final id in ids) {
      batch.delete('cloud_queue', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }
}
