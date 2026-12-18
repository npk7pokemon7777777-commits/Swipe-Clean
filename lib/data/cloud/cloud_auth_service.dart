import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../domain/models/cloud_account.dart';
import '../platform/storage_channel.dart';

class CloudAuthException implements Exception {
  const CloudAuthException(this.message, {this.code, this.isCancelled = false});

  final String message;
  final String? code;
  final bool isCancelled;

  @override
  String toString() => message;
}

class CloudAuthService {
  CloudAuthService(this._channel);

  final StorageChannel _channel;
  bool _googleInitialized = false;

  static const String redirectUri = 'com.swipeclean.app://oauth2redirect';
  static const String builtInGoogleClientId = String.fromEnvironment('GOOGLE_DRIVE_CLIENT_ID');
  static const String builtInOneDriveClientId = String.fromEnvironment('ONEDRIVE_CLIENT_ID');
  static const List<String> googleDriveScopes = <String>[
    'https://www.googleapis.com/auth/drive.file',
  ];

  static bool get isGoogleConfigured => builtInGoogleClientId.trim().isNotEmpty;
  static bool get isOneDriveConfigured => builtInOneDriveClientId.trim().isNotEmpty;

  static String defaultClientIdFor(CloudProvider provider) {
    return provider == CloudProvider.googleDrive
        ? builtInGoogleClientId.trim()
        : builtInOneDriveClientId.trim();
  }

  static String formatGoogleSignInError({
    required String codeName,
    String? description,
  }) {
    final desc = (description ?? '').trim();
    if (codeName == GoogleSignInExceptionCode.canceled.name) {
      return 'Google sign-in was cancelled.';
    }
    if (desc.contains('28444')) {
      return 'Google Cloud setup mismatch (code 28444). Verify package name com.swipeclean.app + signing SHA-1 in your Android OAuth client and the Web Client ID in GOOGLE_DRIVE_CLIENT_ID.';
    }
    if (codeName == GoogleSignInExceptionCode.clientConfigurationError.name) {
      return 'Google sign-in configuration error. Verify your Web Client ID and Android OAuth client SHA-1.';
    }
    if (codeName == GoogleSignInExceptionCode.providerConfigurationError.name) {
      return 'Google Play Services account sign-in is unavailable on this device.';
    }
    if (codeName == GoogleSignInExceptionCode.uiUnavailable.name) {
      return 'Could not display the Google account chooser. Please try again.';
    }
    if (codeName == GoogleSignInExceptionCode.interrupted.name) {
      return 'Google sign-in was interrupted. Please try again.';
    }
    return 'Google sign-in failed ($codeName). Check your network and Google Cloud setup.';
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

  Future<void> _ensureGoogleInitialized({String? overrideServerClientId}) async {
    final serverClientId = (overrideServerClientId?.trim().isNotEmpty == true)
        ? overrideServerClientId!.trim()
        : builtInGoogleClientId.trim();
    if (serverClientId.isEmpty) {
      throw const CloudAuthException(
        'Cloud sign-in is not configured in this build.',
        code: 'not_configured',
      );
    }
    if (!_googleInitialized) {
      await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
      _googleInitialized = true;
    }
  }

  Future<CloudAccount> signInGoogle({
    String? overrideServerClientId,
    bool switchAccount = false,
  }) async {
    await _ensureGoogleInitialized(overrideServerClientId: overrideServerClientId);
    final serverClientId = (overrideServerClientId?.trim().isNotEmpty == true)
        ? overrideServerClientId!.trim()
        : builtInGoogleClientId.trim();

    try {
      if (switchAccount) {
        await GoogleSignIn.instance.signOut();
      }

      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw const CloudAuthException(
          'Native Google sign-in is not supported on this platform.',
          code: 'unsupported',
        );
      }

      final GoogleSignInAccount account = await GoogleSignIn.instance.authenticate(
        scopeHint: googleDriveScopes,
      );

      final authClient = account.authorizationClient;
      var authorization = await authClient.authorizationForScopes(googleDriveScopes);
      authorization ??= await authClient.authorizeScopes(googleDriveScopes);

      final accessToken = authorization.accessToken;
      if (accessToken.isEmpty) {
        throw const CloudAuthException(
          'Google Drive permission was not granted.',
          code: 'empty_token',
        );
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      return CloudAccount(
        provider: CloudProvider.googleDrive,
        email: account.email,
        displayName: account.displayName ?? account.email,
        accessToken: accessToken,
        refreshToken: '',
        expiresAtMs: now + 55 * 60 * 1000,
        clientId: serverClientId,
        connectedAtMs: now,
      );
    } on GoogleSignInException catch (e) {
      debugPrint(
        '[SwipeClean][GoogleSignIn] code=${e.code.name} description=${e.description}',
      );
      final readable = formatGoogleSignInError(
        codeName: e.code.name,
        description: e.description,
      );
      throw CloudAuthException(
        readable,
        code: e.code.name,
        isCancelled: e.code == GoogleSignInExceptionCode.canceled,
      );
    } on CloudAuthException {
      rethrow;
    } catch (e) {
      debugPrint('[SwipeClean][GoogleSignIn] unexpected=$e');
      throw const CloudAuthException(
        'Could not complete Google Drive sign-in. Please check your connection and try again.',
      );
    }
  }

  Future<CloudAccount?> trySilentGoogleRefresh(CloudAccount existing) async {
    final serverClientId = existing.clientId.trim().isNotEmpty
        ? existing.clientId.trim()
        : builtInGoogleClientId.trim();
    if (serverClientId.isEmpty) return existing;

    try {
      await _ensureGoogleInitialized(overrideServerClientId: serverClientId);
      final lightFuture = GoogleSignIn.instance.attemptLightweightAuthentication();
      final account = lightFuture == null ? null : await lightFuture;
      if (account == null) return null;

      final auth = await account.authorizationClient.authorizationForScopes(googleDriveScopes);
      if (auth == null || auth.accessToken.isEmpty) {
        return null;
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      return existing.copyWith(
        email: account.email,
        displayName: account.displayName ?? account.email,
        accessToken: auth.accessToken,
        expiresAtMs: now + 55 * 60 * 1000,
        clientId: serverClientId,
      );
    } on GoogleSignInException catch (e) {
      debugPrint(
        '[SwipeClean][GoogleSignIn][Silent] code=${e.code.name} description=${e.description}',
      );
      return null;
    } catch (e) {
      debugPrint('[SwipeClean][GoogleSignIn][Silent] error=$e');
      return null;
    }
  }

  Future<void> signOutGoogle() async {
    if (!isGoogleConfigured && !_googleInitialized) return;
    try {
      await _ensureGoogleInitialized();
      await GoogleSignIn.instance.disconnect();
    } catch (e) {
      debugPrint('[SwipeClean][GoogleSignIn] signOut error=$e');
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }

  Future<CloudAccount> signIn({
    required CloudProvider provider,
    required String clientId,
    bool switchAccount = false,
  }) async {
    if (provider == CloudProvider.googleDrive) {
      return signInGoogle(
        overrideServerClientId: clientId,
        switchAccount: switchAccount,
      );
    }

    final trimmedId = clientId.trim();
    if (trimmedId.isEmpty) {
      throw const CloudAuthException('Cloud sign-in is not configured in this build.');
    }

    final verifier = generateCodeVerifier();
    final challenge = generateCodeChallenge(verifier);
    final stateToken = generateState();

    final authUri = Uri.https('login.microsoftonline.com', '/common/oauth2/v2.0/authorize', {
      'client_id': trimmedId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': 'Files.ReadWrite User.Read offline_access',
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'state': stateToken,
      'prompt': 'select_account',
    });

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
        throw CloudAuthException('Could not open browser for ${provider.label} sign-in.');
      }

      final callbackUri = await completer.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => throw const CloudAuthException('Sign-in timed out. Please try again.'),
      );

      final returnedError = callbackUri.queryParameters['error'];
      if (returnedError != null) {
        throw CloudAuthException('${provider.label} sign-in was declined ($returnedError).');
      }

      final returnedState = callbackUri.queryParameters['state'];
      if (returnedState != stateToken) {
        throw const CloudAuthException('OAuth state mismatch. Please retry sign-in.');
      }

      final code = callbackUri.queryParameters['code'];
      if (code == null || code.isEmpty) {
        throw CloudAuthException('Missing authorization code from ${provider.label}.');
      }

      final tokenData = await _exchangeOneDriveCodeForToken(
        clientId: trimmedId,
        code: code,
        verifier: verifier,
      );

      final accessToken = tokenData['access_token'] as String? ?? '';
      final refreshToken = tokenData['refresh_token'] as String? ?? '';
      final expiresIn = (tokenData['expires_in'] as num?)?.toInt() ?? 3600;
      if (accessToken.isEmpty) {
        throw CloudAuthException('Empty access token received from ${provider.label}.');
      }

      final profile = await _fetchOneDriveProfile(accessToken);
      final now = DateTime.now().millisecondsSinceEpoch;

      return CloudAccount(
        provider: CloudProvider.oneDrive,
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
    if (account.provider == CloudProvider.googleDrive) {
      if (!account.isExpired && account.accessToken.isNotEmpty) {
        return account;
      }
      final refreshed = await trySilentGoogleRefresh(account);
      if (refreshed != null) {
        return refreshed;
      }
      // Fall back to explicit authorization prompt if token expired and user interacted.
      return signInGoogle(overrideServerClientId: account.clientId);
    }

    if (!account.isExpired) return account;
    if (account.refreshToken.isEmpty) {
      throw CloudAuthException('${account.provider.label} session expired. Please reconnect in Settings.');
    }

    final tokenUri = Uri.parse('https://login.microsoftonline.com/common/oauth2/v2.0/token');
    final body = <String, String>{
      'client_id': account.clientId,
      'grant_type': 'refresh_token',
      'refresh_token': account.refreshToken,
      'scope': 'Files.ReadWrite User.Read offline_access',
    };

    final data = await _postForm(tokenUri, body);
    final newAccess = data['access_token'] as String? ?? '';
    if (newAccess.isEmpty) {
      throw CloudAuthException('Failed to refresh ${account.provider.label} token.');
    }
    final newRefresh = data['refresh_token'] as String? ?? account.refreshToken;
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;

    return account.copyWith(
      accessToken: newAccess,
      refreshToken: newRefresh,
      expiresAtMs: DateTime.now().millisecondsSinceEpoch + (expiresIn * 1000),
    );
  }

  Future<Map<String, Object?>> _exchangeOneDriveCodeForToken({
    required String clientId,
    required String code,
    required String verifier,
  }) async {
    final tokenUri = Uri.parse('https://login.microsoftonline.com/common/oauth2/v2.0/token');
    return _postForm(tokenUri, {
      'client_id': clientId,
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri,
      'code_verifier': verifier,
      'scope': 'Files.ReadWrite User.Read offline_access',
    });
  }

  Future<(String, String)> _fetchOneDriveProfile(String accessToken) async {
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse('https://graph.microsoft.com/v1.0/me'));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return ('Connected account', CloudProvider.oneDrive.label);
      }
      final jsonMap = jsonDecode(text) as Map<String, Object?>;
      final email = (jsonMap['mail'] as String?) ??
          (jsonMap['userPrincipalName'] as String?) ??
          'OneDrive user';
      final name = jsonMap['displayName'] as String? ?? email;
      return (email, name);
    } catch (_) {
      return ('Connected account', CloudProvider.oneDrive.label);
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
        throw const CloudAuthException('Unexpected authentication response.');
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final err = decoded['error'] ?? 'HTTP ${res.statusCode}';
        debugPrint('[SwipeClean][OneDriveAuth] token error=$err status=${res.statusCode}');
        throw CloudAuthException('Sign-in token exchange failed ($err).');
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }
}
