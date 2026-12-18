import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../../domain/models/cloud_account.dart';
import '../../domain/models/scanned_file.dart';
import '../platform/storage_channel.dart';

class CloudUploadCancelToken {
  bool isCancelled = false;

  void cancel() {
    isCancelled = true;
  }
}

class CloudUploadService {
  CloudUploadService(this._channel);

  final StorageChannel _channel;
  static const int _chunkSize = 1024 * 1024 * 2; // 2 MB chunks (320 KB aligned for OneDrive)

  Future<List<CloudFolder>> listFolders({
    required CloudAccount account,
    String parentFolderId = '',
  }) async {
    if (account.provider == CloudProvider.googleDrive) {
      return _listGoogleDriveFolders(
        token: account.accessToken,
        parentFolderId: parentFolderId,
      );
    } else {
      return _listOneDriveFolders(
        token: account.accessToken,
        parentFolderId: parentFolderId,
      );
    }
  }

  Future<CloudFolder> createFolder({
    required CloudAccount account,
    required String name,
    String parentFolderId = '',
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw StateError('Folder name cannot be empty.');
    }
    if (account.provider == CloudProvider.googleDrive) {
      return _createGoogleDriveFolder(
        token: account.accessToken,
        name: trimmed,
        parentFolderId: parentFolderId,
      );
    } else {
      return _createOneDriveFolder(
        token: account.accessToken,
        name: trimmed,
        parentFolderId: parentFolderId,
      );
    }
  }

  Future<CloudUploadResult> uploadFile({
    required CloudAccount account,
    required ScannedFile file,
    required String targetFolderName,
    String targetFolderId = '',
    CloudUploadCancelToken? cancelToken,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    try {
      if (cancelToken?.isCancelled == true) {
        return const CloudUploadResult(
          success: false,
          cancelled: true,
          errorMessage: 'Upload cancelled.',
        );
      }

      if (account.provider == CloudProvider.googleDrive) {
        final (id, verifiedSize) = await _uploadToGoogleDrive(
          token: account.accessToken,
          file: file,
          folderName: targetFolderName,
          folderId: targetFolderId,
          cancelToken: cancelToken,
          onProgress: onProgress,
        );
        if (verifiedSize != file.sizeBytes) {
          return CloudUploadResult(
            success: false,
            errorMessage:
                'Uploaded size mismatch for ${file.name} (expected ${file.sizeBytes} B, got $verifiedSize B).',
          );
        }
        return CloudUploadResult(
          success: true,
          remoteFileId: id,
          verifiedSizeBytes: verifiedSize,
        );
      } else {
        final (id, verifiedSize) = await _uploadToOneDrive(
          token: account.accessToken,
          file: file,
          folderName: targetFolderName,
          folderId: targetFolderId,
          cancelToken: cancelToken,
          onProgress: onProgress,
        );
        if (verifiedSize != file.sizeBytes) {
          return CloudUploadResult(
            success: false,
            errorMessage:
                'Uploaded size mismatch for ${file.name} (expected ${file.sizeBytes} B, got $verifiedSize B).',
          );
        }
        return CloudUploadResult(
          success: true,
          remoteFileId: id,
          verifiedSizeBytes: verifiedSize,
        );
      }
    } on _UploadCancelledException {
      return const CloudUploadResult(
        success: false,
        cancelled: true,
        errorMessage: 'Upload cancelled.',
      );
    } catch (e) {
      return CloudUploadResult(success: false, errorMessage: '$e');
    }
  }

  Future<List<CloudFolder>> _listGoogleDriveFolders({
    required String token,
    required String parentFolderId,
  }) async {
    final client = HttpClient();
    try {
      final parent = parentFolderId.isEmpty ? 'root' : parentFolderId.replaceAll("'", "\\'");
      final queryUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q': "'$parent' in parents and mimeType='application/vnd.google-apps.folder' and trashed=false",
        'fields': 'files(id,name)',
        'orderBy': 'name',
        'pageSize': '100',
        'spaces': 'drive',
      });
      final req = await client.getUrl(queryUri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw StateError('Could not load Google Drive folders (HTTP ${res.statusCode}).');
      }
      final parsed = jsonDecode(text) as Map<String, Object?>;
      final files = parsed['files'] as List<Object?>? ?? const [];
      return files
          .whereType<Map<String, Object?>>()
          .map(
            (m) => CloudFolder(
              id: m['id'] as String? ?? '',
              name: m['name'] as String? ?? 'Folder',
              parentId: parentFolderId,
            ),
          )
          .where((f) => f.id.isNotEmpty)
          .toList();
    } finally {
      client.close(force: true);
    }
  }

  Future<CloudFolder> _createGoogleDriveFolder({
    required String token,
    required String name,
    required String parentFolderId,
  }) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(
        Uri.parse('https://www.googleapis.com/drive/v3/files'),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'name': name,
        'mimeType': 'application/vnd.google-apps.folder',
        if (parentFolderId.isNotEmpty) 'parents': [parentFolderId],
      }));
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw StateError('Could not create Google Drive folder (HTTP ${res.statusCode}).');
      }
      final created = jsonDecode(text) as Map<String, Object?>;
      return CloudFolder(
        id: created['id'] as String? ?? '',
        name: created['name'] as String? ?? name,
        parentId: parentFolderId,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<List<CloudFolder>> _listOneDriveFolders({
    required String token,
    required String parentFolderId,
  }) async {
    final client = HttpClient();
    try {
      final path = parentFolderId.isEmpty
          ? '/v1.0/me/drive/root/children'
          : '/v1.0/me/drive/items/${Uri.encodeComponent(parentFolderId)}/children';
      final queryUri = Uri.https('graph.microsoft.com', path, {
        r'$filter': 'folder ne null',
        r'$select': 'id,name',
        r'$orderby': 'name',
        r'$top': '100',
      });
      final req = await client.getUrl(queryUri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw StateError('Could not load OneDrive folders (HTTP ${res.statusCode}).');
      }
      final parsed = jsonDecode(text) as Map<String, Object?>;
      final items = parsed['value'] as List<Object?>? ?? const [];
      return items
          .whereType<Map<String, Object?>>()
          .map(
            (m) => CloudFolder(
              id: m['id'] as String? ?? '',
              name: m['name'] as String? ?? 'Folder',
              parentId: parentFolderId,
            ),
          )
          .where((f) => f.id.isNotEmpty)
          .toList();
    } finally {
      client.close(force: true);
    }
  }

  Future<CloudFolder> _createOneDriveFolder({
    required String token,
    required String name,
    required String parentFolderId,
  }) async {
    final client = HttpClient();
    try {
      final path = parentFolderId.isEmpty
          ? '/v1.0/me/drive/root/children'
          : '/v1.0/me/drive/items/${Uri.encodeComponent(parentFolderId)}/children';
      final req = await client.postUrl(Uri.https('graph.microsoft.com', path));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'name': name,
        'folder': <String, Object?>{},
        '@microsoft.graph.conflictBehavior': 'rename',
      }));
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw StateError('Could not create OneDrive folder (HTTP ${res.statusCode}).');
      }
      final created = jsonDecode(text) as Map<String, Object?>;
      return CloudFolder(
        id: created['id'] as String? ?? '',
        name: created['name'] as String? ?? name,
        parentId: parentFolderId,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<Uint8List?> _readFileChunk(ScannedFile file, int offset, int length) async {
    if (file.path.isNotEmpty) {
      final f = File(file.path);
      if (await f.exists()) {
        final raf = await f.open();
        try {
          await raf.setPosition(offset);
          final bytes = await raf.read(length);
          return bytes;
        } finally {
          await raf.close();
        }
      }
    }
    if (file.contentUri != null) {
      return _channel.readContentUriRange(
        uri: file.contentUri!,
        offset: offset,
        length: length,
      );
    }
    return null;
  }

  Future<String> _ensureGoogleDriveFolder(String token, String folderName) async {
    final targetName = folderName.trim().isEmpty ? 'SwipeClean Backup' : folderName.trim();
    final client = HttpClient();
    try {
      final escaped = targetName.replaceAll("'", "\\'");
      final queryUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q': "mimeType='application/vnd.google-apps.folder' and name='$escaped' and trashed=false",
        'fields': 'files(id,name)',
        'spaces': 'drive',
      });
      final listReq = await client.getUrl(queryUri);
      listReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final listRes = await listReq.close();
      final listText = await listRes.transform(utf8.decoder).join();
      if (listRes.statusCode >= 200 && listRes.statusCode < 300) {
        final parsed = jsonDecode(listText) as Map<String, Object?>;
        final files = parsed['files'] as List<Object?>? ?? const [];
        if (files.isNotEmpty && files.first is Map<String, Object?>) {
          final id = (files.first as Map<String, Object?>)['id'] as String?;
          if (id != null && id.isNotEmpty) return id;
        }
      }

      final created = await _createGoogleDriveFolder(
        token: token,
        name: targetName,
        parentFolderId: '',
      );
      return created.id;
    } finally {
      client.close(force: true);
    }
  }

  Future<int?> _fetchGoogleDriveFileSize(HttpClient client, String token, String fileId) async {
    if (fileId.isEmpty) return null;
    final req = await client.getUrl(
      Uri.parse('https://www.googleapis.com/drive/v3/files/$fileId?fields=id,size'),
    );
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    if (res.statusCode < 200 || res.statusCode >= 300) return null;
    final jsonMap = jsonDecode(text) as Map<String, Object?>;
    return int.tryParse('${jsonMap['size'] ?? ''}');
  }

  Future<(String, int)> _uploadToGoogleDrive({
    required String token,
    required ScannedFile file,
    required String folderName,
    required String folderId,
    CloudUploadCancelToken? cancelToken,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    final resolvedFolderId =
        folderId.isNotEmpty ? folderId : await _ensureGoogleDriveFolder(token, folderName);
    final totalSize = file.sizeBytes;
    if (totalSize <= 0) {
      throw StateError('Cannot upload empty file ${file.name}.');
    }

    final client = HttpClient();
    try {
      final initUri = Uri.parse(
        'https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&fields=id,size',
      );
      final initReq = await client.postUrl(initUri);
      initReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      initReq.headers.contentType = ContentType.json;
      initReq.headers.set('X-Upload-Content-Type', file.mimeType);
      initReq.headers.set('X-Upload-Content-Length', totalSize.toString());
      initReq.write(jsonEncode({
        'name': file.name,
        if (resolvedFolderId.isNotEmpty) 'parents': [resolvedFolderId],
      }));
      final initRes = await initReq.close();
      await initRes.drain<void>();
      if (initRes.statusCode < 200 || initRes.statusCode >= 300) {
        throw StateError('Drive upload initialization failed (HTTP ${initRes.statusCode}).');
      }
      final sessionLocation = initRes.headers.value(HttpHeaders.locationHeader);
      if (sessionLocation == null || sessionLocation.isEmpty) {
        throw StateError('Missing Google Drive upload session URL.');
      }

      final sessionUri = Uri.parse(sessionLocation);
      var offset = 0;
      String? createdId;
      int? remoteSize;

      while (offset < totalSize) {
        if (cancelToken?.isCancelled == true) {
          try {
            final delReq = await client.deleteUrl(sessionUri);
            await (await delReq.close()).drain<void>();
          } catch (_) {}
          throw const _UploadCancelledException();
        }

        final remaining = totalSize - offset;
        final len = remaining < _chunkSize ? remaining : _chunkSize;
        final chunk = await _readFileChunk(file, offset, len);
        if (chunk == null || chunk.isEmpty) {
          throw StateError('Could not read local file bytes for ${file.name}.');
        }

        final putReq = await client.putUrl(sessionUri);
        putReq.headers.set(HttpHeaders.contentLengthHeader, chunk.length.toString());
        putReq.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $offset-${offset + chunk.length - 1}/$totalSize',
        );
        putReq.add(chunk);
        final putRes = await putReq.close();
        final body = await putRes.transform(utf8.decoder).join();

        if (putRes.statusCode == 200 || putRes.statusCode == 201) {
          final jsonMap = jsonDecode(body) as Map<String, Object?>;
          createdId = jsonMap['id'] as String? ?? '';
          remoteSize = int.tryParse('${jsonMap['size'] ?? ''}');
          onProgress?.call(totalSize, totalSize);
          break;
        }
        if (putRes.statusCode != 308) {
          throw StateError('Drive upload failed (HTTP ${putRes.statusCode}).');
        }
        offset += chunk.length;
        onProgress?.call(offset, totalSize);
      }

      final fileId = createdId ?? '';
      if (fileId.isEmpty) {
        throw StateError('Drive upload completed without returning a file ID.');
      }
      final verifiedSize = remoteSize ?? await _fetchGoogleDriveFileSize(client, token, fileId);
      if (verifiedSize == null) {
        throw StateError('Could not verify uploaded file size for ${file.name}.');
      }
      return (fileId, verifiedSize);
    } finally {
      client.close(force: true);
    }
  }

  Future<(String, int)> _uploadToOneDrive({
    required String token,
    required ScannedFile file,
    required String folderName,
    required String folderId,
    CloudUploadCancelToken? cancelToken,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    final totalSize = file.sizeBytes;
    if (totalSize <= 0) {
      throw StateError('Cannot upload empty file ${file.name}.');
    }

    final cleanName = Uri.encodeComponent(file.name);
    final Uri sessionUri;
    if (folderId.isNotEmpty) {
      final cleanFolderId = Uri.encodeComponent(folderId);
      sessionUri = Uri.parse(
        'https://graph.microsoft.com/v1.0/me/drive/items/$cleanFolderId:/$cleanName:/createUploadSession',
      );
    } else {
      final cleanFolder = Uri.encodeComponent(folderName);
      sessionUri = Uri.parse(
        'https://graph.microsoft.com/v1.0/me/drive/root:/$cleanFolder/$cleanName:/createUploadSession',
      );
    }

    final client = HttpClient();
    try {
      final initReq = await client.postUrl(sessionUri);
      initReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      initReq.headers.contentType = ContentType.json;
      initReq.write(jsonEncode({
        'item': {'@microsoft.graph.conflictBehavior': 'rename'},
      }));
      final initRes = await initReq.close();
      final initText = await initRes.transform(utf8.decoder).join();
      if (initRes.statusCode < 200 || initRes.statusCode >= 300) {
        throw StateError('OneDrive upload initialization failed (HTTP ${initRes.statusCode}).');
      }
      final initJson = jsonDecode(initText) as Map<String, Object?>;
      final uploadUrl = initJson['uploadUrl'] as String? ?? '';
      if (uploadUrl.isEmpty) {
        throw StateError('Missing OneDrive upload session URL.');
      }

      final targetUri = Uri.parse(uploadUrl);
      var offset = 0;
      String? createdId;
      int? remoteSize;

      while (offset < totalSize) {
        if (cancelToken?.isCancelled == true) {
          try {
            final delReq = await client.deleteUrl(targetUri);
            await (await delReq.close()).drain<void>();
          } catch (_) {}
          throw const _UploadCancelledException();
        }

        final remaining = totalSize - offset;
        final len = remaining < _chunkSize ? remaining : _chunkSize;
        final chunk = await _readFileChunk(file, offset, len);
        if (chunk == null || chunk.isEmpty) {
          throw StateError('Could not read local file bytes for ${file.name}.');
        }

        final putReq = await client.putUrl(targetUri);
        putReq.headers.set(HttpHeaders.contentLengthHeader, chunk.length.toString());
        putReq.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $offset-${offset + chunk.length - 1}/$totalSize',
        );
        putReq.add(chunk);
        final putRes = await putReq.close();
        final body = await putRes.transform(utf8.decoder).join();

        if (putRes.statusCode == 200 || putRes.statusCode == 201) {
          final jsonMap = jsonDecode(body) as Map<String, Object?>;
          createdId = jsonMap['id'] as String? ?? '';
          remoteSize = (jsonMap['size'] as num?)?.toInt();
          onProgress?.call(totalSize, totalSize);
          break;
        }
        if (putRes.statusCode != 202) {
          throw StateError('OneDrive upload failed (HTTP ${putRes.statusCode}).');
        }
        offset += chunk.length;
        onProgress?.call(offset, totalSize);
      }

      final fileId = createdId ?? '';
      if (fileId.isEmpty) {
        throw StateError('OneDrive upload completed without returning a file ID.');
      }
      return (fileId, remoteSize ?? totalSize);
    } finally {
      client.close(force: true);
    }
  }
}

class _UploadCancelledException implements Exception {
  const _UploadCancelledException();
}
