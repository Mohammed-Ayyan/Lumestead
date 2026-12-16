import 'package:flutter/foundation.dart';

enum GoogleAccountStatus { connected, reauthRequired, quotaExceeded }

@immutable
class DriveQuotaInfo {
  const DriveQuotaInfo({
    required this.usedBytes,
    required this.limitBytes,
    this.usageInDriveBytes = 0,
    this.usageInTrashBytes = 0,
  });

  static const String sharedStorageExplanation =
      'Google account storage is shared across Google Drive, Gmail, and Google Photos.';

  final int usedBytes;
  final int limitBytes;
  final int usageInDriveBytes;
  final int usageInTrashBytes;

  bool get isUnlimited => limitBytes <= 0;

  double get usageRatio =>
      isUnlimited ? 0.0 : (usedBytes / limitBytes).clamp(0.0, 1.0);

  bool get isApproachingLimit => !isUnlimited && usageRatio >= 0.85;

  bool get isExhausted => !isUnlimited && usedBytes >= limitBytes;

  int get remainingBytes =>
      isUnlimited ? -1 : (limitBytes - usedBytes).clamp(0, limitBytes);

  String get summaryLabel {
    if (isUnlimited) {
      return '${_formatGb(usedBytes)} used';
    }
    return '${_formatGb(usedBytes)} of ${_formatGb(limitBytes)} used';
  }

  static String _formatGb(int bytes) {
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Map<String, dynamic> toJson() => {
    'usedBytes': usedBytes,
    'limitBytes': limitBytes,
    'usageInDriveBytes': usageInDriveBytes,
    'usageInTrashBytes': usageInTrashBytes,
  };

  factory DriveQuotaInfo.fromJson(Map<String, dynamic> json) {
    return DriveQuotaInfo(
      usedBytes: (json['usedBytes'] as num?)?.toInt() ?? 0,
      limitBytes: (json['limitBytes'] as num?)?.toInt() ?? 0,
      usageInDriveBytes: (json['usageInDriveBytes'] as num?)?.toInt() ?? 0,
      usageInTrashBytes: (json['usageInTrashBytes'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class GoogleAccountDescriptor {
  const GoogleAccountDescriptor({
    required this.accountId,
    required this.email,
    this.displayName,
    this.avatarUrl,
    this.status = GoogleAccountStatus.connected,
    this.quota,
    this.lastSyncedAt,
    required this.createdAt,
  });

  final String accountId;
  final String email;
  final String? displayName;
  final String? avatarUrl;
  final GoogleAccountStatus status;
  final DriveQuotaInfo? quota;
  final DateTime? lastSyncedAt;
  final DateTime createdAt;

  String get effectiveName =>
      (displayName != null && displayName!.trim().isNotEmpty)
      ? displayName!.trim()
      : email;

  bool get needsReauth => status == GoogleAccountStatus.reauthRequired;

  bool get isQuotaExhausted =>
      status == GoogleAccountStatus.quotaExceeded ||
      (quota?.isExhausted ?? false);

  GoogleAccountDescriptor copyWith({
    String? email,
    String? displayName,
    String? avatarUrl,
    GoogleAccountStatus? status,
    DriveQuotaInfo? quota,
    DateTime? lastSyncedAt,
  }) {
    return GoogleAccountDescriptor(
      accountId: accountId,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      status: status ?? this.status,
      quota: quota ?? this.quota,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'accountId': accountId,
    'email': email,
    if (displayName != null) 'displayName': displayName,
    if (avatarUrl != null) 'avatarUrl': avatarUrl,
    'status': status.name,
    if (quota != null) 'quota': quota!.toJson(),
    if (lastSyncedAt != null)
      'lastSyncedAt': lastSyncedAt!.toUtc().toIso8601String(),
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  factory GoogleAccountDescriptor.fromJson(Map<String, dynamic> json) {
    final statusStr = json['status'] as String? ?? 'connected';
    return GoogleAccountDescriptor(
      accountId: json['accountId'] as String,
      email: json['email'] as String,
      displayName: json['displayName'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      status: GoogleAccountStatus.values.firstWhere(
        (s) => s.name == statusStr,
        orElse: () => GoogleAccountStatus.connected,
      ),
      quota: json['quota'] is Map<String, dynamic>
          ? DriveQuotaInfo.fromJson(json['quota'] as Map<String, dynamic>)
          : null,
      lastSyncedAt: json['lastSyncedAt'] != null
          ? DateTime.parse(json['lastSyncedAt'] as String).toUtc()
          : null,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String).toUtc()
          : DateTime.now().toUtc(),
    );
  }
}

class GoogleDriveStorageException implements Exception {
  const GoogleDriveStorageException(
    this.message, {
    this.statusCode,
    this.reason,
    this.accountId,
  });

  final String message;
  final int? statusCode;
  final String? reason;
  final String? accountId;

  bool get isAuthError => statusCode == 401 || reason == 'authExpired';
  bool get isQuotaError =>
      statusCode == 507 ||
      reason == 'storageQuotaExceeded' ||
      reason == 'quotaExceeded';
  bool get isRateLimit =>
      statusCode == 429 ||
      reason == 'rateLimitExceeded' ||
      reason == 'userRateLimitExceeded';

  @override
  String toString() =>
      'GoogleDriveStorageException($statusCode, $reason): $message';
}
