import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/logging/sensitive_redactor.dart';
import '../../../platform/secure_storage/secure_storage_adapter.dart';
import '../github/github_auth_service.dart';
import '../github/github_storage_provider.dart';
import 'google_drive_models.dart';
import 'google_oauth_platform_stub.dart'
    if (dart.library.io) 'google_oauth_platform_io.dart';

class GoogleOAuthCancelledException implements Exception {
  const GoogleOAuthCancelledException([
    this.message = 'Google sign-in was cancelled.',
  ]);
  final String message;

  @override
  String toString() => message;
}

class GoogleOAuthResult {
  const GoogleOAuthResult({required this.account, required this.tokens});

  final GoogleAccountDescriptor account;
  final AuthSessionTokens tokens;
}

typedef GoogleInteractiveAuthorizeCallback = Future<Uri> Function({
  required Uri Function(String redirectUri) buildAuthUri,
  required String androidRedirectScheme,
  required String expectedState,
});

/// Handles Google OAuth 2.0 + PKCE (S256) independently per connected account
/// on Windows (RFC 8252 loopback) and Android (custom URI redirect).
class GoogleOAuthService {
  GoogleOAuthService({
    required this._transport,
    required this._secureStorage,
    GoogleInteractiveAuthorizeCallback? interactiveAuthorize,
    String? windowsClientId,
    String? windowsClientSecret,
    String? androidClientId,
    String? androidRedirectScheme,
  }) : _interactiveAuthorize =
           interactiveAuthorize ??
           (({
             required Uri Function(String redirectUri) buildAuthUri,
             required String androidRedirectScheme,
             required String expectedState,
           }) => performPlatformGoogleOAuth(
             buildAuthUri: buildAuthUri,
             androidRedirectScheme: androidRedirectScheme,
             expectedState: expectedState,
           )),
       _windowsClientId = windowsClientId ?? AppConfig.googleWindowsClientId,
       _windowsClientSecret =
           windowsClientSecret ?? AppConfig.googleWindowsClientSecret,
       _androidClientId = androidClientId ?? AppConfig.googleAndroidClientId,
       _androidRedirectScheme =
           androidRedirectScheme ?? AppConfig.googleAndroidRedirectScheme;

  final GitHubHttpTransport _transport;
  final SecureStorageAdapter _secureStorage;
  final GoogleInteractiveAuthorizeCallback _interactiveAuthorize;
  final String _windowsClientId;
  final String _windowsClientSecret;
  final String _androidClientId;
  final String _androidRedirectScheme;

  static const String _tokenEndpoint = 'https://oauth2.googleapis.com/token';
  static const String _revokeEndpoint = 'https://oauth2.googleapis.com/revoke';
  static const String _authEndpoint =
      'https://accounts.google.com/o/oauth2/v2/auth';
  static const String _userInfoEndpoint =
      'https://openidconnect.googleapis.com/v1/userinfo';

  static String tokenStorageKey(String accountId) =>
      'lumestead_gdrive_tokens_$accountId';

  static const String _hasAccountsKey = 'lumestead_gdrive_has_accounts';

  Future<bool> hasStoredAccountsFlag() async {
    try {
      return (await _secureStorage.read(key: _hasAccountsKey)) == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> setHasStoredAccountsFlag(bool hasAccounts) async {
    try {
      if (hasAccounts) {
        await _secureStorage.write(key: _hasAccountsKey, value: '1');
      } else {
        await _secureStorage.delete(key: _hasAccountsKey);
      }
    } catch (_) {}
  }

  String get activeClientId {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return _androidClientId;
    }
    return _windowsClientId;
  }

  String get activeClientSecret {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return '';
    }
    return _windowsClientSecret;
  }

  String get activeAndroidScheme {
    if (_androidClientId.endsWith('.apps.googleusercontent.com')) {
      final prefix = _androidClientId.replaceAll(
        '.apps.googleusercontent.com',
        '',
      );
      if (prefix.isNotEmpty) return 'com.googleusercontent.apps.$prefix';
    }
    return _androidRedirectScheme;
  }

  bool get isConfigured => activeClientId.trim().isNotEmpty;

  static String generateCodeVerifier() {
    final rng = Random.secure();
    final bytes = List<int>.generate(48, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static String computeCodeChallenge(String verifier) {
    final digest = sha256.convert(ascii.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  static String _generateState() {
    final rng = Random.secure();
    final bytes = List<int>.generate(24, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  Future<GoogleOAuthResult> authorizeNewAccount({String? loginHint}) async {
    final clientId = activeClientId.trim();
    if (clientId.isEmpty) {
      throw const GoogleDriveStorageException(
        'Google OAuth Client ID is not configured for this platform.',
        reason: 'missing_client_id',
      );
    }

    final verifier = generateCodeVerifier();
    final challenge = computeCodeChallenge(verifier);
    final state = _generateState();
    late String capturedRedirectUri;

    final callbackUri = await _interactiveAuthorize(
      androidRedirectScheme: activeAndroidScheme,
      expectedState: state,
      buildAuthUri: (redirectUri) {
        capturedRedirectUri = redirectUri;
        return Uri.parse(_authEndpoint).replace(
          queryParameters: {
            'client_id': clientId,
            'redirect_uri': redirectUri,
            'response_type': 'code',
            'scope': AppConfig.googleDriveScopes.join(' '),
            'code_challenge': challenge,
            'code_challenge_method': 'S256',
            'state': state,
            'access_type': 'offline',
            'prompt': 'select_account consent',
            if (loginHint != null && loginHint.isNotEmpty)
              'login_hint': loginHint,
          },
        );
      },
    );

    final err = callbackUri.queryParameters['error'];
    if (err != null && err.isNotEmpty) {
      if (err == 'access_denied') {
        throw const GoogleOAuthCancelledException();
      }
      throw GoogleDriveStorageException(
        'Google sign-in failed ($err).',
        reason: err,
      );
    }

    final returnedState = callbackUri.queryParameters['state'];
    if (returnedState != state) {
      throw const GoogleDriveStorageException(
        'OAuth state mismatch. Please retry signing in.',
        reason: 'state_mismatch',
      );
    }

    final code = callbackUri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      throw const GoogleOAuthCancelledException(
        'Google sign-in did not return an authorization code.',
      );
    }

    final tokens = await _exchangeCode(
      code: code,
      codeVerifier: verifier,
      redirectUri: capturedRedirectUri,
      clientId: clientId,
      clientSecret: activeClientSecret,
    );

    final account = await _fetchUserProfile(tokens.accessToken);
    await saveTokens(account.accountId, tokens);
    return GoogleOAuthResult(account: account, tokens: tokens);
  }

  Future<AuthSessionTokens> _exchangeCode({
    required String code,
    required String codeVerifier,
    required String redirectUri,
    required String clientId,
    required String clientSecret,
  }) async {
    final formBody = <String, String>{
      'code': code,
      'client_id': clientId,
      'code_verifier': codeVerifier,
      'redirect_uri': redirectUri,
      'grant_type': 'authorization_code',
      if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
    };

    final res = await _transport.send(
      method: 'POST',
      url: Uri.parse(_tokenEndpoint),
      headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
      body: Uri(queryParameters: formBody).query,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw GoogleDriveStorageException(
        'Failed to exchange Google authorization code (${res.statusCode}).',
        statusCode: res.statusCode,
        reason: 'token_exchange_failed',
      );
    }
    return _parseTokens(res.bodyText);
  }

  Future<AuthSessionTokens> refreshTokens(String accountId) async {
    final existing = await loadTokens(accountId);
    final refreshToken = existing?.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      throw GoogleDriveStorageException(
        'Session expired for this Google account. Reconnect to continue.',
        statusCode: 401,
        reason: 'authExpired',
        accountId: accountId,
      );
    }

    final clientId = activeClientId.trim();
    final formBody = <String, String>{
      'client_id': clientId,
      'refresh_token': refreshToken,
      'grant_type': 'refresh_token',
      if (activeClientSecret.isNotEmpty) 'client_secret': activeClientSecret,
    };

    final res = await _transport.send(
      method: 'POST',
      url: Uri.parse(_tokenEndpoint),
      headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
      body: Uri(queryParameters: formBody).query,
    );

    if (res.statusCode == 400 || res.statusCode == 401) {
      throw GoogleDriveStorageException(
        'Google Drive access was revoked or expired. Reconnect this account.',
        statusCode: 401,
        reason: 'authExpired',
        accountId: accountId,
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw GoogleDriveStorageException(
        'Unable to refresh Google token (${res.statusCode}).',
        statusCode: res.statusCode,
        accountId: accountId,
      );
    }

    final parsed = _parseTokens(
      res.bodyText,
      fallbackRefreshToken: refreshToken,
    );
    await saveTokens(accountId, parsed);
    return parsed;
  }

  Future<String> getValidAccessToken(String accountId) async {
    final tokens = await loadTokens(accountId);
    if (tokens == null) {
      throw GoogleDriveStorageException(
        'No active credentials for this Google account. Reconnect to continue.',
        statusCode: 401,
        reason: 'authExpired',
        accountId: accountId,
      );
    }
    if (!tokens.isExpiringSoon()) {
      return tokens.accessToken;
    }
    final refreshed = await refreshTokens(accountId);
    return refreshed.accessToken;
  }

  Future<GoogleAccountDescriptor> _fetchUserProfile(String accessToken) async {
    final res = await _transport.send(
      method: 'GET',
      url: Uri.parse(_userInfoEndpoint),
      headers: {'Authorization': 'Bearer $accessToken'},
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw GoogleDriveStorageException(
        'Unable to read Google profile (${res.statusCode}).',
        statusCode: res.statusCode,
      );
    }
    final data = jsonDecode(res.bodyText) as Map<String, dynamic>;
    final sub = (data['sub'] as String?) ?? '';
    final email = (data['email'] as String?) ?? '';
    final accountId = sub.isNotEmpty ? sub : email;
    if (accountId.isEmpty) {
      throw const GoogleDriveStorageException(
        'Google account profile did not return a stable identifier.',
      );
    }
    return GoogleAccountDescriptor(
      accountId: accountId,
      email: email,
      displayName: data['name'] as String?,
      avatarUrl: data['picture'] as String?,
      status: GoogleAccountStatus.connected,
      createdAt: DateTime.now().toUtc(),
    );
  }

  Future<void> saveTokens(String accountId, AuthSessionTokens tokens) async {
    await _secureStorage.write(
      key: tokenStorageKey(accountId),
      value: jsonEncode(tokens.toJson()),
    );
  }

  Future<AuthSessionTokens?> loadTokens(String accountId) async {
    final raw = await _secureStorage.read(key: tokenStorageKey(accountId));
    if (raw == null || raw.isEmpty) return null;
    try {
      return AuthSessionTokens.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> disconnectAccount(String accountId) async {
    final tokens = await loadTokens(accountId);
    final revokeTarget = tokens?.refreshToken ?? tokens?.accessToken;
    if (revokeTarget != null && revokeTarget.isNotEmpty) {
      try {
        await _transport.send(
          method: 'POST',
          url: Uri.parse(_revokeEndpoint),
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: Uri(queryParameters: {'token': revokeTarget}).query,
        );
      } catch (e) {
        debugPrint(
          SensitiveRedactor.redact(
            '[Lumestead][GDrive] token revoke best-effort notice: $e',
          ),
        );
      }
    }
    await _secureStorage.delete(key: tokenStorageKey(accountId));
  }

  AuthSessionTokens _parseTokens(
    String rawBody, {
    String? fallbackRefreshToken,
  }) {
    final map = jsonDecode(rawBody) as Map<String, dynamic>;
    final accessToken = map['access_token'] as String?;
    if (accessToken == null || accessToken.isEmpty) {
      throw const GoogleDriveStorageException(
        'Google token response omitted access_token.',
      );
    }
    final expiresIn = (map['expires_in'] as num?)?.toInt() ?? 3600;
    final refreshToken =
        (map['refresh_token'] as String?) ?? fallbackRefreshToken;
    return AuthSessionTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: DateTime.now().toUtc().add(Duration(seconds: expiresIn)),
    );
  }
}
