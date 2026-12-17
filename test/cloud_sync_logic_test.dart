import 'package:flutter_test/flutter_test.dart';
import 'package:swipeclean/data/cloud/cloud_auth_service.dart';
import 'package:swipeclean/domain/models/cloud_account.dart';
import 'package:swipeclean/domain/models/scanned_file.dart';

void main() {
  test('CloudAccount serializes and checks expiry correctly', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    final fresh = CloudAccount(
      provider: CloudProvider.googleDrive,
      email: 'alice@gmail.com',
      displayName: 'Alice',
      accessToken: 'tok_123',
      refreshToken: 'ref_456',
      expiresAtMs: now + 3600 * 1000,
      clientId: 'client_abc',
      connectedAtMs: now,
    );

    final restored = CloudAccount.fromMap(fresh.toMap());
    expect(restored.provider, CloudProvider.googleDrive);
    expect(restored.email, 'alice@gmail.com');
    expect(restored.accessToken, 'tok_123');
    expect(restored.isExpired, false);

    final expired = restored.copyWith(expiresAtMs: now - 1000);
    expect(expired.isExpired, true);
  });

  test('PKCE code verifier and S256 challenge produce URL-safe unpadded strings', () {
    final verifier = CloudAuthService.generateCodeVerifier();
    final challenge = CloudAuthService.generateCodeChallenge(verifier);

    expect(verifier.length, 64);
    expect(challenge.isNotEmpty, true);
    expect(challenge.contains('='), false);
    expect(challenge.contains('+'), false);
    expect(challenge.contains('/'), false);
  });

  test('AppSettings cloud defaults and copyWith preserve or clear active provider', () {
    const defaults = AppSettings();
    expect(defaults.cloudFolderName, 'SwipeClean Backup');
    expect(defaults.deleteLocalAfterCloudUpload, true);
    expect(defaults.activeCloudProviderName, isNull);

    final updated = defaults.copyWith(
      activeCloudProviderName: CloudProvider.oneDrive.name,
      cloudFolderName: 'Phone Archive',
      deleteLocalAfterCloudUpload: false,
    );
    expect(updated.activeCloudProviderName, 'oneDrive');
    expect(updated.cloudFolderName, 'Phone Archive');
    expect(updated.deleteLocalAfterCloudUpload, false);

    final cleared = updated.copyWith(clearActiveCloudProvider: true);
    expect(cleared.activeCloudProviderName, isNull);
  });

  test('AppSettings tracks separate Google Drive and OneDrive destination folders', () {
    const base = AppSettings();
    expect(base.folderIdForProvider('googleDrive'), '');
    expect(base.folderNameForProvider('googleDrive'), 'SwipeClean Backup');
    expect(base.folderNameForProvider('oneDrive'), 'SwipeClean Backup');

    final custom = base.copyWith(
      googleFolderId: 'g_folder_123',
      googleFolderName: 'My Drive / Photos Archive',
      oneDriveFolderId: 'od_folder_456',
      oneDriveFolderName: 'OneDrive / Camera Archive',
    );
    expect(custom.folderIdForProvider('googleDrive'), 'g_folder_123');
    expect(custom.folderNameForProvider('googleDrive'), 'My Drive / Photos Archive');
    expect(custom.folderIdForProvider('oneDrive'), 'od_folder_456');
    expect(custom.folderNameForProvider('oneDrive'), 'OneDrive / Camera Archive');

    const rootFolder = CloudFolder(id: '', name: 'My Drive');
    const subFolder = CloudFolder(id: 'sub_1', name: '2026', parentId: '');
    expect(rootFolder.isRoot, true);
    expect(subFolder.isRoot, false);
  });
}
