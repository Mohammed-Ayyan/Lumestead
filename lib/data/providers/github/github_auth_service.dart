import 'dart:async';
import 'dart:convert';

import '../../../platform/secure_storage/secure_storage_adapter.dart';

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

/// Coordinates single-flight GitHub token refresh so concurrent image/tree
/// requests never race and invalidate single-use rotating refresh tokens (ADR-002).
class SingleFlightTokenCoordinator {
  SingleFlightTokenCoordinator({
    required this._storage,
    required this._onRefresh,
  });

  static const _storageKey = 'lumestead.github.session.v1';
  final SecureStorageAdapter _storage;
  final Future<AuthSessionTokens> Function(String refreshToken) _onRefresh;
  Future<AuthSessionTokens?>? _inflightRefresh;

  Future<void> saveSession(AuthSessionTokens tokens) async {
    await _storage.write(key: _storageKey, value: jsonEncode(tokens.toJson()));
  }

  Future<void> clearSession() => _storage.delete(key: _storageKey);

  Future<AuthSessionTokens?> getValidSession({DateTime? now}) async {
    final raw = await _storage.read(key: _storageKey);
    if (raw == null || raw.isEmpty) return null;
    final current = AuthSessionTokens.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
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
