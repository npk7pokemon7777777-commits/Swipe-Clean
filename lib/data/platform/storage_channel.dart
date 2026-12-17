import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../domain/models/scanned_file.dart';

class BatchMediaResult {
  const BatchMediaResult({required this.success, required this.count});

  final bool success;
  final int count;
}

class StorageChannel {
  StorageChannel() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onOAuthRedirect') {
        final uri = call.arguments as String?;
        if (uri != null && uri.isNotEmpty) {
          _oauthController.add(uri);
        }
      }
    });
  }

  static const MethodChannel _channel = MethodChannel('com.swipeclean.app/storage');
  final StreamController<String> _oauthController = StreamController<String>.broadcast();

  Stream<String> get oAuthRedirectStream => _oauthController.stream;

  Future<bool> launchOAuthUrl(String url) async {
    final ok = await _channel.invokeMethod<bool>('launchOAuthUrl', {'url': url});
    return ok == true;
  }

  Future<PermissionStatusState> checkPermissions() async {
    final map = await _channel.invokeMethod<Map<Object?, Object?>>('checkPermissions');
    if (map == null) return const PermissionStatusState();
    return PermissionStatusState.fromMap(map);
  }

  Future<PermissionStatusState> requestMediaPermissions() async {
    final current = await checkPermissions();
    if (current.sdkInt >= 33) {
      await [
        Permission.photos,
        Permission.videos,
        Permission.audio,
      ].request();
    } else {
      await [Permission.storage].request();
    }
    return checkPermissions();
  }

  Future<void> openAllFilesSettings() async {
    await _channel.invokeMethod<bool>('openAllFilesSettings');
  }

  Future<void> openAppSettings() async {
    await _channel.invokeMethod<bool>('openAppSettings');
  }

  Future<StorageOverview> getStorageOverview() async {
    final map = await _channel.invokeMethod<Map<Object?, Object?>>('getStorageOverview');
    if (map == null) {
      return const StorageOverview(totalBytes: 0, freeBytes: 0, usedBytes: 0);
    }
    return StorageOverview(
      totalBytes: (map['totalBytes'] as num?)?.toInt() ?? 0,
      freeBytes: (map['freeBytes'] as num?)?.toInt() ?? 0,
      usedBytes: (map['usedBytes'] as num?)?.toInt() ?? 0,
    );
  }

  Future<List<Map<Object?, Object?>>> queryMediaStoreFiles({
    int offset = 0,
    int limit = 5000,
  }) async {
    final list = await _channel.invokeMethod<List<Object?>>(
      'queryMediaStoreFiles',
      {'offset': offset, 'limit': limit},
    );
    if (list == null) return const [];
    return list.whereType<Map<Object?, Object?>>().toList();
  }

  Future<List<Map<Object?, Object?>>> scanNonMediaFiles() async {
    final list = await _channel.invokeMethod<List<Object?>>('scanNonMediaFiles');
    if (list == null) return const [];
    return list.whereType<Map<Object?, Object?>>().toList();
  }

  Future<Uint8List?> getThumbnailBytes({
    required String uri,
    required int mediaId,
    required int mediaType,
    int width = 420,
    int height = 420,
  }) async {
    return _channel.invokeMethod<Uint8List>('getThumbnailBytes', {
      'uri': uri,
      'mediaId': mediaId,
      'mediaType': mediaType,
      'width': width,
      'height': height,
    });
  }

  Future<BatchMediaResult> trashMediaBatch(List<String> uris) async {
    if (uris.isEmpty) return const BatchMediaResult(success: true, count: 0);
    final res = await _channel.invokeMethod<Map<Object?, Object?>>(
      'trashMediaBatch',
      {'uris': uris},
    );
    return BatchMediaResult(
      success: res?['success'] == true,
      count: (res?['count'] as num?)?.toInt() ?? 0,
    );
  }

  Future<BatchMediaResult> deleteMediaBatch(List<String> uris) async {
    if (uris.isEmpty) return const BatchMediaResult(success: true, count: 0);
    final res = await _channel.invokeMethod<Map<Object?, Object?>>(
      'deleteMediaBatch',
      {'uris': uris},
    );
    return BatchMediaResult(
      success: res?['success'] == true,
      count: (res?['count'] as num?)?.toInt() ?? 0,
    );
  }

  Future<BatchMediaResult> restoreMediaBatch(List<String> uris) async {
    if (uris.isEmpty) return const BatchMediaResult(success: true, count: 0);
    final res = await _channel.invokeMethod<Map<Object?, Object?>>(
      'restoreMediaBatch',
      {'uris': uris},
    );
    return BatchMediaResult(
      success: res?['success'] == true,
      count: (res?['count'] as num?)?.toInt() ?? 0,
    );
  }

  Future<String> moveToRecycleBin(String path) async {
    final res = await _channel.invokeMethod<Map<Object?, Object?>>(
      'moveToRecycleBin',
      {'path': path},
    );
    return res?['binPath'] as String? ?? '';
  }

  Future<String> restoreFromRecycleBin({
    required String binPath,
    required String originalPath,
  }) async {
    final res = await _channel.invokeMethod<Map<Object?, Object?>>(
      'restoreFromRecycleBin',
      {'binPath': binPath, 'originalPath': originalPath},
    );
    return res?['restoredPath'] as String? ?? originalPath;
  }

  Future<bool> deleteFilePermanently(String path) async {
    final ok = await _channel.invokeMethod<bool>(
      'deleteFilePermanently',
      {'path': path},
    );
    return ok == true;
  }

  Future<bool> fileExists(String path) async {
    final ok = await _channel.invokeMethod<bool>('fileExists', {'path': path});
    return ok == true;
  }

  Future<Uint8List?> readContentUriRange({
    required String uri,
    required int offset,
    required int length,
  }) async {
    return _channel.invokeMethod<Uint8List>('readContentUriRange', {
      'uri': uri,
      'offset': offset,
      'length': length,
    });
  }
}
