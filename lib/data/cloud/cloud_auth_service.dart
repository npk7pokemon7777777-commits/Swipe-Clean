import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import '../../domain/models/cloud_account.dart';
import '../platform/storage_channel.dart';

class CloudAuthService {
  CloudAuthService(this._channel);

  final StorageChannel _channel;

  static const String redirectUri = 'com.swipeclean.app://oauth2redirect';
  static const String builtInGoogleClientId = String.fromEnvironment('GOOGLE_DRIVE_CLIENT_ID');
  static const String builtInOneDriveClientId = String.fromEnvironment('ONEDRIVE_CLIENT_ID');

  static String defaultClientIdFor(CloudProvider provider) {
    return provider == CloudProvider.googleDrive
        ? builtInGoogleClientId.trim()
        : builtInOneDriveClientId.trim();
  }

  static String generateCodeVerifier() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rand = Random.secure();
    return List.generate(64, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  static String generateCodeChallenge(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  static String generateState() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final rand = Random.secure();
    return List.generate(32, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  Future<CloudAccount> signIn({
    required CloudProvider provider,
    required String clientId,
  }) async {
    final trimmedId = clientId.trim();
    if (trimmedId.isEmpty) {
      throw StateError('OAuth Client ID is required to sign in to ${provider.label}.');
    }

    final verifier = generateCodeVerifier();
    final challenge = generateCodeChallenge(verifier);
    final stateToken = generateState();

    final authUri = _buildAuthUri(
      provider: provider,
      clientId: trimmedId,
      challenge: challenge,
      state: stateToken,
    );

    final completer = Completer<Uri>();
    late final StreamSubscription<String> sub;
    sub = _channel.oAuthRedirectStream.listen((rawUri) {
      final parsed = Uri.tryParse(rawUri);
      if (parsed == null) return;
      if (parsed.scheme == 'com.swipeclean.app') {
        if (!completer.isCompleted) {
          completer.complete(parsed);
        }
      }
    });

    try {
      final launched = await _channel.launchOAuthUrl(authUri.toString());
      if (!launched) {
        throw StateError('Could not open browser for ${provider.label} sign-in.');
      }

      final callbackUri = await completer.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => throw TimeoutException('Sign-in timed out. Please try again.'),
      );

      final returnedError = callbackUri.queryParameters['error'];
      if (returnedError != null) {
        final desc = callbackUri.queryParameters['error_description'] ?? returnedError;
        throw StateError('${provider.label} sign-in declined: $desc');
      }

      final returnedState = callbackUri.queryParameters['state'];
      if (returnedState != stateToken) {
        throw StateError('OAuth state mismatch. Please retry sign-in.');
      }

      final code = callbackUri.queryParameters['code'];
      if (code == null || code.isEmpty) {
        throw StateError('Missing authorization code from ${provider.label}.');
      }

      final tokenData = await _exchangeCodeForToken(
        provider: provider,
        clientId: trimmedId,
        code: code,
        verifier: verifier,
      );

      final accessToken = tokenData['access_token'] as String? ?? '';
      final refreshToken = tokenData['refresh_token'] as String? ?? '';
      final expiresIn = (tokenData['expires_in'] as num?)?.toInt() ?? 3600;
      if (accessToken.isEmpty) {
        throw StateError('Empty access token received from ${provider.label}.');
      }

      final profile = await _fetchUserProfile(provider, accessToken);
      final now = DateTime.now().millisecondsSinceEpoch;

      return CloudAccount(
        provider: provider,
        email: profile.$1,
        displayName: profile.$2,
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAtMs: now + (expiresIn * 1000),
        clientId: trimmedId,
        connectedAtMs: now,
      );
    } finally {
      await sub.cancel();
    }
  }

  Future<CloudAccount> ensureValidToken(CloudAccount account) async {
    if (!account.isExpired) return account;
    if (account.refreshToken.isEmpty) {
      throw StateError('${account.provider.label} session expired. Please reconnect in Settings.');
    }

    final tokenUri = account.provider == CloudProvider.googleDrive
        ? Uri.parse('https://oauth2.googleapis.com/token')
        : Uri.parse('https://login.microsoftonline.com/common/oauth2/v2.0/token');

    final body = <String, String>{
      'client_id': account.clientId,
      'grant_type': 'refresh_token',
      'refresh_token': account.refreshToken,
    };
    if (account.provider == CloudProvider.oneDrive) {
      body['scope'] = 'Files.ReadWrite User.Read offline_access';
    }

    final data = await _postForm(tokenUri, body);
    final newAccess = data['access_token'] as String? ?? '';
    if (newAccess.isEmpty) {
      throw StateError('Failed to refresh ${account.provider.label} token.');
    }
    final newRefresh = data['refresh_token'] as String? ?? account.refreshToken;
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;

    return account.copyWith(
      accessToken: newAccess,
      refreshToken: newRefresh,
      expiresAtMs: DateTime.now().millisecondsSinceEpoch + (expiresIn * 1000),
    );
  }

  Uri _buildAuthUri({
    required CloudProvider provider,
    required String clientId,
    required String challenge,
    required String state,
  }) {
    if (provider == CloudProvider.googleDrive) {
      return Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': 'https://www.googleapis.com/auth/drive openid email profile',
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
        'access_type': 'offline',
        'prompt': 'consent',
      });
    }

    return Uri.https('login.microsoftonline.com', '/common/oauth2/v2.0/authorize', {
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': 'Files.ReadWrite User.Read offline_access',
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'state': state,
      'prompt': 'select_account',
    });
  }

  Future<Map<String, Object?>> _exchangeCodeForToken({
    required CloudProvider provider,
    required String clientId,
    required String code,
    required String verifier,
  }) async {
    final tokenUri = provider == CloudProvider.googleDrive
        ? Uri.parse('https://oauth2.googleapis.com/token')
        : Uri.parse('https://login.microsoftonline.com/common/oauth2/v2.0/token');

    final body = <String, String>{
      'client_id': clientId,
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri,
      'code_verifier': verifier,
    };
    if (provider == CloudProvider.oneDrive) {
      body['scope'] = 'Files.ReadWrite User.Read offline_access';
    }

    return _postForm(tokenUri, body);
  }

  Future<(String, String)> _fetchUserProfile(CloudProvider provider, String accessToken) async {
    final client = HttpClient();
    try {
      final url = provider == CloudProvider.googleDrive
          ? Uri.parse('https://www.googleapis.com/oauth2/v3/userinfo')
          : Uri.parse('https://graph.microsoft.com/v1.0/me');
      final req = await client.getUrl(url);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return ('Connected account', provider.label);
      }
      final jsonMap = jsonDecode(text) as Map<String, Object?>;
      if (provider == CloudProvider.googleDrive) {
        final email = jsonMap['email'] as String? ?? 'Google Drive user';
        final name = jsonMap['name'] as String? ?? email;
        return (email, name);
      } else {
        final email = (jsonMap['mail'] as String?) ??
            (jsonMap['userPrincipalName'] as String?) ??
            'OneDrive user';
        final name = jsonMap['displayName'] as String? ?? email;
        return (email, name);
      }
    } catch (_) {
      return ('Connected account', provider.label);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, Object?>> _postForm(Uri uri, Map<String, String> fields) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
      final encoded = fields.entries
          .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
          .join('&');
      req.write(encoded);
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, Object?>) {
        throw StateError('Unexpected OAuth server response.');
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final err = decoded['error_description'] ?? decoded['error'] ?? 'HTTP ${res.statusCode}';
        throw StateError('Token exchange failed: $err');
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }
}
