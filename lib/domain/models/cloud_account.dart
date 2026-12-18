enum CloudProvider {
  googleDrive('Google Drive'),
  oneDrive('Microsoft OneDrive');

  const CloudProvider(this.label);
  final String label;
}

class CloudAccount {
  const CloudAccount({
    required this.provider,
    required this.email,
    required this.displayName,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAtMs,
    required this.clientId,
    required this.connectedAtMs,
  });

  final CloudProvider provider;
  final String email;
  final String displayName;
  final String accessToken;
  final String refreshToken;
  final int expiresAtMs;
  final String clientId;
  final int connectedAtMs;

  bool get isExpired => DateTime.now().millisecondsSinceEpoch >= expiresAtMs - 60000;

  CloudAccount copyWith({
    String? email,
    String? displayName,
    String? accessToken,
    String? refreshToken,
    int? expiresAtMs,
    String? clientId,
  }) {
    return CloudAccount(
      provider: provider,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAtMs: expiresAtMs ?? this.expiresAtMs,
      clientId: clientId ?? this.clientId,
      connectedAtMs: connectedAtMs,
    );
  }

  Map<String, Object?> toMap() => {
        'provider': provider.name,
        'email': email,
        'display_name': displayName,
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expires_at_ms': expiresAtMs,
        'client_id': clientId,
        'connected_at_ms': connectedAtMs,
      };

  factory CloudAccount.fromMap(Map<String, Object?> map) {
    return CloudAccount(
      provider: CloudProvider.values.firstWhere(
        (e) => e.name == map['provider'],
        orElse: () => CloudProvider.googleDrive,
      ),
      email: map['email'] as String? ?? '',
      displayName: map['display_name'] as String? ?? '',
      accessToken: map['access_token'] as String? ?? '',
      refreshToken: map['refresh_token'] as String? ?? '',
      expiresAtMs: (map['expires_at_ms'] as num?)?.toInt() ?? 0,
      clientId: map['client_id'] as String? ?? '',
      connectedAtMs: (map['connected_at_ms'] as num?)?.toInt() ?? 0,
    );
  }
}

class CloudUploadResult {
  const CloudUploadResult({
    required this.success,
    this.remoteFileId,
    this.verifiedSizeBytes,
    this.cancelled = false,
    this.errorMessage,
  });

  final bool success;
  final String? remoteFileId;
  final int? verifiedSizeBytes;
  final bool cancelled;
  final String? errorMessage;
}

class CloudFolder {
  const CloudFolder({
    required this.id,
    required this.name,
    this.parentId,
  });

  final String id;
  final String name;
  final String? parentId;

  bool get isRoot => id.isEmpty;
}
