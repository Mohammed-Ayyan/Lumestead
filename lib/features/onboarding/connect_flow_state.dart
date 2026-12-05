import 'package:flutter/foundation.dart';

import '../../app/providers.dart';
import '../../core/errors/user_facing_error.dart';
import '../../data/providers/github/github_storage_provider.dart';
import '../../data/providers/storage_provider.dart';

enum ConnectAppMode { readOnly, management }

enum ConnectStep { account, signIn, allowAccess, chooseRepository, done }

/// Pure, hermetically testable state resolver for the guided zero-setup
/// GitHub onboarding and editing-mode connection flows. Driven strictly by real
/// state: token present?, active installation/repos present?, repo selected?.
class ConnectFlowResolver {
  const ConnectFlowResolver._();

  static ConnectStep resolveStep({
    required AuthState auth,
    required InstallationInspection? inspection,
    required RepositoryDescriptor? selectedRepo,
    required bool hasCompletedOnboarding,
    bool userInitiatedSignIn = false,
    ConnectAppMode mode = ConnectAppMode.readOnly,
    RepositoryDescriptor? targetRepo,
  }) {
    if (!auth.isAuthenticated) {
      if (mode == ConnectAppMode.management ||
          auth.status == AuthStatus.authorizing ||
          auth.status == AuthStatus.reauthRequired ||
          auth.userError != null ||
          userInitiatedSignIn) {
        return ConnectStep.signIn;
      }
      return ConnectStep.account;
    }

    if (inspection == null ||
        inspection.hasSuspendedOnly ||
        inspection.hasUnacceptedWritePermission &&
            inspection.repositories.isEmpty ||
        inspection.repositories.isEmpty) {
      return ConnectStep.allowAccess;
    }

    if (mode == ConnectAppMode.management &&
        targetRepo != null &&
        !inspection.repositories.any(
          (r) => r.fullName == targetRepo.fullName,
        )) {
      return ConnectStep.allowAccess;
    }

    if (selectedRepo == null) {
      return ConnectStep.chooseRepository;
    }

    if (!hasCompletedOnboarding) {
      return ConnectStep.done;
    }

    return ConnectStep.done;
  }

  static LumesteadUserError? evaluateInstallationError(
    InstallationInspection? inspection, {
    String? appSlug,
    ConnectAppMode mode = ConnectAppMode.readOnly,
    RepositoryDescriptor? targetRepo,
  }) {
    if (inspection == null) return null;
    if (inspection.hasSuspendedOnly) {
      return LumesteadUserError.fromKind(
        LumesteadErrorKind.suspended,
        appSlug: appSlug,
        details:
            'Suspended installations: ${inspection.suspendedAccountLogins.join(', ')}',
      );
    }
    if (mode == ConnectAppMode.management &&
        inspection.hasUnacceptedWritePermission &&
        inspection.repositories.isEmpty) {
      return LumesteadUserError.fromKind(
        LumesteadErrorKind.managementPermissionNotAccepted,
        appSlug: appSlug,
        details:
            'Installations lacking Contents write permission: ${inspection.missingWritePermissionLogins.join(', ')}',
      );
    }
    if (inspection.hasSsoPartial && inspection.repositories.isEmpty) {
      return LumesteadUserError.fromKind(
        LumesteadErrorKind.samlSso,
        appSlug: appSlug,
        details:
            'SAML SSO org IDs requiring authorization: ${inspection.ssoOrganizations.join(', ')}',
      );
    }
    if (mode == ConnectAppMode.management &&
        targetRepo != null &&
        inspection.repositories.isNotEmpty &&
        !inspection.repositories.any(
          (r) => r.fullName == targetRepo.fullName,
        )) {
      return LumesteadUserError.fromKind(
        LumesteadErrorKind.managementPartialRepo,
        appSlug: appSlug,
        details:
            'Editing app installed for: ${inspection.repositories.map((e) => e.fullName).join(', ')} (missing ${targetRepo.fullName})',
      );
    }
    if (inspection.repositories.isEmpty) {
      return LumesteadUserError.fromKind(
        LumesteadErrorKind.noInstallations,
        appSlug: appSlug,
        details: inspection.rawInstallationCount > 0
            ? 'App installed (${inspection.rawInstallationCount}), but 0 repositories selected.'
            : null,
      );
    }
    return null;
  }

  /// Backoff schedule in seconds when polling `/user/installations` after user
  /// opens GitHub permissions or creates a new repository.
  static Duration installPollDelay(int attempt) {
    const schedule = [2, 3, 5, 8, 10, 15];
    final idx = attempt.clamp(0, schedule.length - 1);
    return Duration(seconds: schedule[idx]);
  }

  /// Only allows GitHub's official verification domain for Device Flow.
  static bool isOfficialDeviceVerificationUri(Uri uri) {
    return uri.scheme == 'https' &&
        (uri.host == 'github.com' || uri.host.endsWith('.github.com'));
  }

  static Uri buildCreatePrivateRepoUri({
    String suggestedName = 'lumestead-photos',
    String description = 'Private photo and video library for Lumestead',
  }) {
    return Uri.https('github.com', '/new', {
      'name': suggestedName,
      'visibility': 'private',
      'description': description,
    });
  }

  static Uri buildInstallAppUri(String appSlug) {
    final clean = appSlug.trim();
    if (clean.isEmpty) {
      return Uri.parse('https://github.com/settings/installations');
    }
    return Uri.parse('https://github.com/apps/$clean/installations/new');
  }
}

@immutable
class ConnectChecklistStatus {
  const ConnectChecklistStatus({
    required this.accountDone,
    required this.signInDone,
    required this.allowAccessDone,
    required this.chooseRepoDone,
  });

  final bool accountDone;
  final bool signInDone;
  final bool allowAccessDone;
  final bool chooseRepoDone;

  factory ConnectChecklistStatus.from({
    required ConnectStep currentStep,
    required AuthState auth,
    required InstallationInspection? inspection,
    required RepositoryDescriptor? selectedRepo,
  }) {
    final signedIn = auth.isAuthenticated;
    final accessOk =
        signedIn && inspection != null && inspection.repositories.isNotEmpty;
    final repoOk = accessOk && selectedRepo != null;
    return ConnectChecklistStatus(
      accountDone: signedIn || currentStep.index >= ConnectStep.signIn.index,
      signInDone: signedIn,
      allowAccessDone: accessOk,
      chooseRepoDone: repoOk,
    );
  }
}
