import '../../core/logging/sensitive_redactor.dart';
import '../config/app_config.dart';

enum LumesteadErrorKind {
  offline,
  rateLimited,
  codeExpired,
  denied,
  noInstallations,
  suspended,
  revoked,
  permission,
  managementPermissionRequired,
  managementPartialRepo,
  managementPermissionNotAccepted,
  testWritesOnlyBlocked,
  repoDeleted,
  archivedRepo,
  protectedBranch,
  conflict,
  fileTooLarge,
  quotaExceeded,
  samlSso,
  githubOutage,
  missingClientId,
  unknown,
}

/// Plain-language error representation mapping raw transport/API/auth errors
/// to human actions without exposing HTTP status codes or secrets in primary UX.
class LumesteadUserError {
  const LumesteadUserError({
    required this.kind,
    required this.title,
    required this.message,
    required this.primaryFixLabel,
    this.fixUrl,
    this.secondaryFixLabel,
    this.technicalDetails,
  });

  final LumesteadErrorKind kind;
  final String title;
  final String message;
  final String primaryFixLabel;
  final Uri? fixUrl;
  final String? secondaryFixLabel;
  final String? technicalDetails;

  static LumesteadUserError fromKind(
    LumesteadErrorKind kind, {
    String? appSlug,
    String? details,
  }) {
    final slug = (appSlug == null || appSlug.trim().isEmpty)
        ? AppConfig.githubAppSlug
        : appSlug.trim();
    final safeDetails = details == null || details.trim().isEmpty
        ? null
        : SensitiveRedactor.redact(details.trim());

    switch (kind) {
      case LumesteadErrorKind.offline:
        return LumesteadUserError(
          kind: kind,
          title: 'You appear to be offline',
          message: 'Check your internet connection and try again. Cached photos remain available offline.',
          primaryFixLabel: 'Try again',
          secondaryFixLabel: 'View offline library',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.rateLimited:
        return LumesteadUserError(
          kind: kind,
          title: 'GitHub asked us to slow down',
          message: 'GitHub temporarily paused requests for your account. Wait a minute and try again.',
          primaryFixLabel: 'Retry now',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.codeExpired:
        return LumesteadUserError(
          kind: kind,
          title: 'That sign-in code expired',
          message: 'Verification codes expire after a few minutes for security. Request a fresh code to continue.',
          primaryFixLabel: 'Get new code',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.denied:
        return LumesteadUserError(
          kind: kind,
          title: 'Sign-in was cancelled',
          message: 'GitHub reported that sign-in was cancelled or denied before completion.',
          primaryFixLabel: 'Try signing in again',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.noInstallations:
        return LumesteadUserError(
          kind: kind,
          title: 'No photo repositories allowed yet',
          message: 'Choose at least one repository on GitHub where Lumestead can read your photos and albums.',
          primaryFixLabel: 'Allow repositories on GitHub',
          fixUrl: Uri.parse('https://github.com/apps/$slug/installations/new'),
          secondaryFixLabel: 'Check again',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.suspended:
        return LumesteadUserError(
          kind: kind,
          title: 'GitHub App access is paused',
          message: 'Your Lumestead installation on GitHub is currently suspended. Unsuspend it on GitHub to resume browsing.',
          primaryFixLabel: 'Open GitHub App settings',
          fixUrl: Uri.parse('https://github.com/settings/installations'),
          secondaryFixLabel: 'Check again',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.revoked:
        return LumesteadUserError(
          kind: kind,
          title: 'Your GitHub session needs a quick sign-in',
          message: 'Your previous authorization expired or was revoked. Your selected library and local index are still safe.',
          primaryFixLabel: 'Sign in again',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.permission:
        return LumesteadUserError(
          kind: kind,
          title: 'Permission needed for this repository',
          message: 'GitHub did not allow this repository action. Confirm the Lumestead app has access to it on GitHub.',
          primaryFixLabel: 'Review repository access',
          fixUrl: Uri.parse('https://github.com/settings/installations'),
          secondaryFixLabel: 'Choose another repository',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.managementPermissionRequired:
        return LumesteadUserError(
          kind: kind,
          title: 'Enable editing to make repository changes',
          message: 'Browsing uses a read-only connection by default. Authorize Management Mode in Settings to upload, rename, organize, or delete files.',
          primaryFixLabel: 'Open Settings',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.managementPartialRepo:
        return LumesteadUserError(
          kind: kind,
          title: 'Editing app not allowed on this repository yet',
          message: 'Lumestead Management is installed on some repositories, but does not have access to the selected photo repository yet. Add it on GitHub and click Check again.',
          primaryFixLabel: 'Allow repositories on GitHub',
          fixUrl: Uri.parse('https://github.com/apps/$slug/installations/new'),
          secondaryFixLabel: 'Check again',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.managementPermissionNotAccepted:
        return LumesteadUserError(
          kind: kind,
          title: 'Editing permissions need your approval on GitHub',
          message: 'The Lumestead Management GitHub App is installed, but its repository Contents (write) permission was not accepted yet.',
          primaryFixLabel: 'Review permissions on GitHub',
          fixUrl: Uri.parse('https://github.com/settings/installations'),
          secondaryFixLabel: 'Check again',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.testWritesOnlyBlocked:
        return LumesteadUserError(
          kind: kind,
          title: 'Blocked by development safety rail',
          message: 'This dev build has LUMESTEAD_TEST_WRITES_ONLY=true enabled, so writes are only permitted on repositories named lumestead-test-*.',
          primaryFixLabel: 'Switch to a test repository',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.archivedRepo:
        return LumesteadUserError(
          kind: kind,
          title: 'This repository is archived (read-only)',
          message: 'Archived repositories on GitHub cannot accept new uploads or edits. Unarchive it on GitHub or choose another repository.',
          primaryFixLabel: 'Choose another repository',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.protectedBranch:
        return LumesteadUserError(
          kind: kind,
          title: 'Branch protection blocked this change',
          message: 'GitHub prevented committing directly to this protected branch. Choose a writable branch or adjust branch rules on GitHub.',
          primaryFixLabel: 'Review branch rules',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.conflict:
        return LumesteadUserError(
          kind: kind,
          title: 'Another device updated this branch',
          message: 'Changes were pushed to GitHub while Lumestead was committing. Review and retry with the latest repository state.',
          primaryFixLabel: 'Refresh & retry',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.fileTooLarge:
        return LumesteadUserError(
          kind: kind,
          title: 'File exceeds GitHub’s 100 MiB file limit',
          message: 'GitHub rejects individual files of 100 MiB or larger. Compress or skip oversized files before uploading.',
          primaryFixLabel: 'Skip oversized files',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.quotaExceeded:
        return LumesteadUserError(
          kind: kind,
          title: 'Repository storage quota reached',
          message: 'GitHub reported a repository size or storage quota limit. Free space or use a separate repository for new photos.',
          primaryFixLabel: 'View repositories',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.repoDeleted:
        return LumesteadUserError(
          kind: kind,
          title: 'This repository is no longer available',
          message: 'It may have been deleted, renamed, or removed from your Lumestead installation on GitHub.',
          primaryFixLabel: 'Choose another repository',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.samlSso:
        return LumesteadUserError(
          kind: kind,
          title: 'Organization Single Sign-On required',
          message: 'Your organization requires SAML SSO authorization before third-party apps can view its repositories.',
          primaryFixLabel: 'Authorize SSO on GitHub',
          fixUrl: Uri.parse('https://github.com/settings/connections'),
          secondaryFixLabel: 'Refresh list',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.githubOutage:
        return LumesteadUserError(
          kind: kind,
          title: 'GitHub is having temporary trouble',
          message: 'GitHub returned an unexpected server problem. Your local library cache is unaffected.',
          primaryFixLabel: 'Retry',
          fixUrl: Uri.parse('https://www.githubstatus.com/'),
          secondaryFixLabel: 'GitHub Status',
          technicalDetails: safeDetails,
        );
      case LumesteadErrorKind.missingClientId:
        return LumesteadUserError(
          kind: kind,
          title: 'App build configuration is incomplete',
          message: 'This development build was started without an official GitHub App configuration. Developers should check the build docs or configure a custom Client ID in Settings → Advanced.',
          primaryFixLabel: 'Open Settings → Advanced',
          technicalDetails: safeDetails ?? 'Missing LUMESTEAD_GITHUB_CLIENT_ID compile-time define (pass --dart-define-from-file=env/flutter.official.json or env/flutter.local.json).',
        );
      case LumesteadErrorKind.unknown:
        return LumesteadUserError(
          kind: kind,
          title: 'Something interrupted the connection',
          message: 'Lumestead could not finish talking to GitHub. Try again in a moment.',
          primaryFixLabel: 'Try again',
          technicalDetails: safeDetails,
        );
    }
  }

  static LumesteadUserError fromException(
    Object error, {
    String? appSlug,
    int? statusCode,
  }) {
    final raw = error.toString();
    final lower = raw.toLowerCase();

    if (lower.contains('missing github app client id')) {
      return fromKind(
        LumesteadErrorKind.missingClientId,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('lumestead_test_writes_only') ||
        lower.contains('dev safety rail')) {
      return fromKind(
        LumesteadErrorKind.testWritesOnlyBlocked,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('read-only preview') ||
        lower.contains('management mode')) {
      return fromKind(
        LumesteadErrorKind.managementPermissionRequired,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('archived')) {
      return fromKind(
        LumesteadErrorKind.archivedRepo,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('protected')) {
      return fromKind(
        LumesteadErrorKind.protectedBranch,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('concurrently') ||
        lower.contains('fast forward') ||
        statusCode == 409) {
      return fromKind(
        LumesteadErrorKind.conflict,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (statusCode == 413 ||
        lower.contains('100 mib') ||
        lower.contains('too large')) {
      return fromKind(
        LumesteadErrorKind.fileTooLarge,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('quota') || lower.contains('repository size')) {
      return fromKind(
        LumesteadErrorKind.quotaExceeded,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('saml') || lower.contains('x-github-sso')) {
      return fromKind(
        LumesteadErrorKind.samlSso,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('suspended')) {
      return fromKind(
        LumesteadErrorKind.suspended,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (statusCode == 401 ||
        lower.contains('githubauthrequiredexception') ||
        lower.contains('revoked') ||
        lower.contains('invalid_grant') ||
        lower.contains('bad credentials') ||
        lower.contains('session expired')) {
      return fromKind(
        LumesteadErrorKind.revoked,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('expired_token') ||
        lower.contains('device code expired') ||
        lower.contains('expired')) {
      return fromKind(
        LumesteadErrorKind.codeExpired,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('denied') || lower.contains('cancelled')) {
      return fromKind(
        LumesteadErrorKind.denied,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (statusCode == 429 ||
        lower.contains('rate limit') ||
        lower.contains('secondary rate')) {
      return fromKind(
        LumesteadErrorKind.rateLimited,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (statusCode == 403 || lower.contains('forbidden')) {
      return fromKind(
        LumesteadErrorKind.permission,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (statusCode == 404 || lower.contains('not found')) {
      return fromKind(
        LumesteadErrorKind.repoDeleted,
        appSlug: appSlug,
        details: raw,
      );
    }
    if ((statusCode != null && statusCode >= 500) ||
        lower.contains('bad gateway') ||
        lower.contains('service unavailable') ||
        lower.contains('internal server error')) {
      return fromKind(
        LumesteadErrorKind.githubOutage,
        appSlug: appSlug,
        details: raw,
      );
    }
    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection error') ||
        lower.contains('connection refused') ||
        lower.contains('timed out') ||
        lower.contains('network')) {
      return fromKind(
        LumesteadErrorKind.offline,
        appSlug: appSlug,
        details: raw,
      );
    }
    return fromKind(LumesteadErrorKind.unknown, appSlug: appSlug, details: raw);
  }
}
