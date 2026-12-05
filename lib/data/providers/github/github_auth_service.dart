import 'dart:async';
import 'dart:convert';

import '../../../core/config/app_config.dart';
import '../../../core/logging/sensitive_redactor.dart';
import '../../../platform/secure_storage/secure_storage_adapter.dart';
import 'github_storage_provider.dart';

class HostedBudgetStatus {
  const HostedBudgetStatus({
    required this.status,
    required this.usedBytes,
    required this.limitBytes,
    required this.ratio,
    required this.month,
    required this.downloadUrl,
  });

  final String status; // 'ok' | 'warning' | 'exceeded'
  final int usedBytes;
  final int limitBytes;
  final double ratio;
  final String month;
  final String downloadUrl;

  bool get isWarning => status == 'warning';
  bool get isExceeded => status == 'exceeded';

  static HostedBudgetStatus? fromJson(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    final status = raw['status'] as String?;
    if (status == null) return null;
    return HostedBudgetStatus(
      status: status,
      usedBytes: (raw['usedBytes'] as num?)?.toInt() ?? 0,
      limitBytes: (raw['limitBytes'] as num?)?.toInt() ?? 0,
      ratio: (raw['ratio'] as num?)?.toDouble() ?? 0,
      month: raw['month'] as String? ?? '',
      downloadUrl:
          raw['downloadUrl'] as String? ?? AppConfig.releasesDownloadUrl,
    );
  }
}

class HostedSessionResult {
  const HostedSessionResult({required this.authenticated, this.budget});

  final bool authenticated;
  final HostedBudgetStatus? budget;
}

class AuthSessionTokens {
  const AuthSessionTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime expiresAt;

  bool isExpiringSoon([DateTime? now]) {
    final current = now ?? DateTime.now().toUtc();
    return current.isAfter(expiresAt.subtract(const Duration(minutes: 5)));
  }

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    if (refreshToken != null) 'refreshToken': refreshToken,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
  };

  factory AuthSessionTokens.fromJson(Map<String, dynamic> json) {
    return AuthSessionTokens(
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String?,
      expiresAt: DateTime.parse(json['expiresAt'] as String).toUtc(),
    );
  }
}

class DeviceCodeChallenge {
  const DeviceCodeChallenge({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUri,
    required this.expiresInSeconds,
    required this.intervalSeconds,
  });

  final String deviceCode;
  final String userCode;
  final Uri verificationUri;
  final int expiresInSeconds;
  final int intervalSeconds;
}

enum DevicePollStatus {
  pending,
  slowDown,
  authorized,
  expired,
  accessDenied,
  error,
}

class DevicePollResult {
  const DevicePollResult({
    required this.status,
    this.tokens,
    this.errorMessage,
  });

  final DevicePollStatus status;
  final AuthSessionTokens? tokens;
  final String? errorMessage;
}

class GitHubAccountProfile {
  const GitHubAccountProfile({required this.login, this.name, this.avatarUrl});

  final String login;
  final String? name;
  final String? avatarUrl;
}

class GitHubAuthException implements Exception {
  GitHubAuthException(String raw) : message = SensitiveRedactor.redact(raw);

  final String message;

  @override
  String toString() => 'GitHubAuthException: $message';
}

/// Coordinates single-flight GitHub token refresh so concurrent image/tree
/// requests never race and invalidate single-use rotating refresh tokens (ADR-002).
class SingleFlightTokenCoordinator {
  SingleFlightTokenCoordinator({
    required this._storage,
    required this._onRefresh,
    this.storageKey = defaultStorageKey,
  });

  static const defaultStorageKey = 'lumestead.github.session.v1';
  static const managementStorageKey = 'lumestead.github.management_session.v1';
  final String storageKey;
  final SecureStorageAdapter _storage;
  final Future<AuthSessionTokens> Function(String refreshToken) _onRefresh;
  Future<AuthSessionTokens?>? _inflightRefresh;

  Future<void> saveSession(AuthSessionTokens tokens) async {
    await _storage.write(key: storageKey, value: jsonEncode(tokens.toJson()));
  }

  Future<void> clearSession() => _storage.delete(key: storageKey);

  Future<AuthSessionTokens?> getStoredSessionRaw() async {
    final raw = await _storage.read(key: storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return AuthSessionTokens.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<AuthSessionTokens?> getValidSession({DateTime? now}) async {
    final current = await getStoredSessionRaw();
    if (current == null) return null;
    if (!current.isExpiringSoon(now)) {
      return current;
    }
    final refresh = current.refreshToken;
    if (refresh == null || refresh.isEmpty) {
      return null;
    }

    if (_inflightRefresh != null) {
      return _inflightRefresh!;
    }

    final completer = Completer<AuthSessionTokens?>();
    _inflightRefresh = completer.future;
    try {
      final rotated = await _onRefresh(refresh);
      await saveSession(rotated);
      completer.complete(rotated);
      return rotated;
    } catch (err) {
      await clearSession();
      completer.completeError(err);
      rethrow;
    } finally {
      _inflightRefresh = null;
    }
  }
}

/// Real GitHub App Device Flow & hosted-session client (ADR-002).
class GitHubAuthService {
  GitHubAuthService({
    required this.transport,
    required this.storage,
    this.clientIdProvider,
  });

  final GitHubHttpTransport transport;
  final SecureStorageAdapter storage;
  final String Function()? clientIdProvider;

  GitHubHttpTransport get _transport => transport;
  SecureStorageAdapter get _storage => storage;
  String Function()? get _clientIdProvider => clientIdProvider;

  static const String connectionsRevokeUrl =
      'https://github.com/settings/connections';

  SingleFlightTokenCoordinator createCoordinator({
    required String clientId,
    String storageKey = SingleFlightTokenCoordinator.defaultStorageKey,
  }) {
    return SingleFlightTokenCoordinator(
      storage: _storage,
      storageKey: storageKey,
      onRefresh: (refreshToken) => refreshTokens(
        clientId: clientId.isNotEmpty
            ? clientId
            : (_clientIdProvider?.call() ?? ''),
        refreshToken: refreshToken,
      ),
    );
  }

  Future<DeviceCodeChallenge> startDeviceFlow({
    required String clientId,
  }) async {
    if (clientId.trim().isEmpty) {
      throw GitHubAuthException(
        'Missing GitHub App Client ID. Set LUMESTEAD_GITHUB_CLIENT_ID or enter one below.',
      );
    }
    final resp = await _transport.send(
      method: 'POST',
      url: Uri.parse('https://github.com/login/device/code'),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'client_id': clientId.trim()}),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw GitHubAuthException(
        'Device flow start failed (${resp.statusCode}): ${resp.bodyText}',
      );
    }
    final map = resp.jsonBody as Map<String, dynamic>;
    if (map['error'] != null) {
      throw GitHubAuthException(
        '${map['error']}: ${map['error_description'] ?? ''}',
      );
    }
    return DeviceCodeChallenge(
      deviceCode: map['device_code'] as String,
      userCode: map['user_code'] as String,
      verificationUri: Uri.parse(
        map['verification_uri'] as String? ?? 'https://github.com/login/device',
      ),
      expiresInSeconds: (map['expires_in'] as num?)?.toInt() ?? 900,
      intervalSeconds: (map['interval'] as num?)?.toInt() ?? 5,
    );
  }

  Future<DevicePollResult> pollDeviceToken({
    required String clientId,
    required String deviceCode,
  }) async {
    final resp = await _transport.send(
      method: 'POST',
      url: Uri.parse('https://github.com/login/oauth/access_token'),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'client_id': clientId.trim(),
        'device_code': deviceCode,
        'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
      }),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      return DevicePollResult(
        status: DevicePollStatus.error,
        errorMessage: 'HTTP ${resp.statusCode}',
      );
    }
    final map = resp.jsonBody as Map<String, dynamic>;
    final token = map['access_token'] as String?;
    if (token != null && token.isNotEmpty) {
      final expiresIn = (map['expires_in'] as num?)?.toInt() ?? 28800;
      return DevicePollResult(
        status: DevicePollStatus.authorized,
        tokens: AuthSessionTokens(
          accessToken: token,
          refreshToken: map['refresh_token'] as String?,
          expiresAt: DateTime.now().toUtc().add(Duration(seconds: expiresIn)),
        ),
      );
    }
    final err = map['error'] as String? ?? 'unknown_error';
    return switch (err) {
      'authorization_pending' => const DevicePollResult(
        status: DevicePollStatus.pending,
      ),
      'slow_down' => const DevicePollResult(status: DevicePollStatus.slowDown),
      'expired_token' => const DevicePollResult(
        status: DevicePollStatus.expired,
        errorMessage: 'Device code expired. Start sign-in again.',
      ),
      'access_denied' => const DevicePollResult(
        status: DevicePollStatus.accessDenied,
        errorMessage: 'Authorization was cancelled on GitHub.',
      ),
      _ => DevicePollResult(
        status: DevicePollStatus.error,
        errorMessage: SensitiveRedactor.redact(
          '${map['error_description'] ?? err}',
        ),
      ),
    };
  }

  /// Refreshes a Device Flow user-to-server token WITHOUT `client_secret` (ADR-002).
  Future<AuthSessionTokens> refreshTokens({
    required String clientId,
    required String refreshToken,
  }) async {
    final resp = await _transport.send(
      method: 'POST',
      url: Uri.parse('https://github.com/login/oauth/access_token'),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'client_id': clientId.trim(),
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
      }),
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw GitHubAuthException(
        'Token refresh failed (HTTP ${resp.statusCode})',
      );
    }
    final map = resp.jsonBody as Map<String, dynamic>;
    final newAccess = map['access_token'] as String?;
    if (newAccess == null || newAccess.isEmpty) {
      throw GitHubAuthException(
        'Refresh rejected: ${map['error'] ?? 'invalid_grant'}',
      );
    }
    final expiresIn = (map['expires_in'] as num?)?.toInt() ?? 28800;
    return AuthSessionTokens(
      accessToken: newAccess,
      refreshToken: map['refresh_token'] as String? ?? refreshToken,
      expiresAt: DateTime.now().toUtc().add(Duration(seconds: expiresIn)),
    );
  }

  Future<GitHubAccountProfile> fetchCurrentUser(String accessToken) async {
    final resp = await _transport.send(
      method: 'GET',
      url: Uri.parse('https://api.github.com/user'),
      headers: {
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'Authorization': 'Bearer $accessToken',
      },
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw GitHubAuthException('User lookup failed (${resp.statusCode})');
    }
    final map = resp.jsonBody as Map<String, dynamic>;
    return GitHubAccountProfile(
      login: map['login'] as String,
      name: map['name'] as String?,
      avatarUrl: map['avatar_url'] as String?,
    );
  }

  /// Checks Hosted Web Preview session & monthly proxy budget via `services/web_auth`.
  Future<HostedSessionResult> checkHostedSessionDetailed(
    String brokerBaseUrl,
  ) async {
    if (brokerBaseUrl.trim().isEmpty) {
      return const HostedSessionResult(authenticated: false);
    }
    final clean = brokerBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    final resp = await _transport.send(
      method: 'GET',
      url: Uri.parse('$clean/auth/session'),
      headers: const {'Accept': 'application/json'},
    );
    final notice = resp.headers['x-lumestead-budget-notice'] ?? '';
    Map<String, dynamic>? map;
    try {
      final decoded = resp.jsonBody;
      if (decoded is Map<String, dynamic>) map = decoded;
    } catch (_) {}

    HostedBudgetStatus? budget = HostedBudgetStatus.fromJson(map?['budget']);
    if (budget == null && resp.statusCode == 503) {
      budget = HostedBudgetStatus(
        status: 'exceeded',
        usedBytes: 0,
        limitBytes: 0,
        ratio: 1.0,
        month: '',
        downloadUrl:
            (map?['downloadUrl'] as String?) ?? AppConfig.releasesDownloadUrl,
      );
    } else if (budget == null && notice == 'warning-80pct') {
      budget = const HostedBudgetStatus(
        status: 'warning',
        usedBytes: 0,
        limitBytes: 0,
        ratio: 0.8,
        month: '',
        downloadUrl: AppConfig.releasesDownloadUrl,
      );
    }

    if (resp.statusCode != 200) {
      return HostedSessionResult(authenticated: false, budget: budget);
    }
    return HostedSessionResult(
      authenticated: map?['authenticated'] == true,
      budget: budget,
    );
  }

  /// Checks Hosted Web Preview session via `services/web_auth` HTTP-only cookie.
  Future<bool> checkHostedSession(String brokerBaseUrl) async {
    final result = await checkHostedSessionDetailed(brokerBaseUrl);
    return result.authenticated;
  }

  Future<void> logoutHostedSession(String brokerBaseUrl) async {
    if (brokerBaseUrl.trim().isEmpty) return;
    final clean = brokerBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    await _transport.send(
      method: 'POST',
      url: Uri.parse('$clean/auth/logout'),
      headers: const {'Accept': 'application/json'},
    );
  }
}
