import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/user_facing_error.dart';
import '../storage_provider.dart';
import 'github_storage_provider.dart';

enum ConnectionCheckStatus { pass, warn, fail }

@immutable
class ConnectionCheckItem {
  const ConnectionCheckItem({
    required this.id,
    required this.label,
    required this.status,
    required this.detail,
    this.fixLabel,
    this.fixUrl,
    this.errorKind,
  });

  final String id;
  final String label;
  final ConnectionCheckStatus status;
  final String detail;
  final String? fixLabel;
  final Uri? fixUrl;
  final LumesteadErrorKind? errorKind;

  bool get passed => status == ConnectionCheckStatus.pass;
}

/// Runs the Settings "Connection Check" steps reusing the same live endpoints as
/// `tools/doctor.mjs`: network, token, app installation, visible repositories,
/// selected repository readability, and rate limit remaining.
class ConnectionDiagnosticsService {
  const ConnectionDiagnosticsService({
    required this.transport,
    required this.tokenProvider,
    required this.storageProvider,
    this.hostedBrokerUrl = '',
    this.appSlug = AppConfig.githubAppSlug,
  });

  final GitHubHttpTransport transport;
  final Future<String?> Function() tokenProvider;
  final StorageProvider storageProvider;
  final String hostedBrokerUrl;
  final String appSlug;

  String get _apiBase {
    final cleanBroker = hostedBrokerUrl.replaceFirst(RegExp(r'/+$'), '');
    if (storageProvider.capabilities.isReadOnlyPreview &&
        cleanBroker.isNotEmpty) {
      return '$cleanBroker/api/github';
    }
    return 'https://api.github.com';
  }

  Future<List<ConnectionCheckItem>> run({
    RepositoryDescriptor? selectedRepo,
  }) async {
    final items = <ConnectionCheckItem>[];
    final token = await tokenProvider();
    final isHosted =
        storageProvider.capabilities.isReadOnlyPreview &&
        hostedBrokerUrl.trim().isNotEmpty;

    // 1. Network connectivity to GitHub API / proxy
    HttpResponseData? rateLimitResp;
    try {
      rateLimitResp = await transport.send(
        method: 'GET',
        url: Uri.parse('$_apiBase/rate_limit'),
        headers: {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
          if (!isHosted && token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        },
      );
      final netOk = rateLimitResp.statusCode < 500;
      items.add(
        ConnectionCheckItem(
          id: 'network',
          label: 'Network connection',
          status: netOk
              ? ConnectionCheckStatus.pass
              : ConnectionCheckStatus.fail,
          detail: netOk
              ? 'Reached GitHub successfully.'
              : 'GitHub returned a temporary server problem.',
          fixLabel: netOk ? null : 'Check GitHub Status',
          fixUrl: netOk ? null : Uri.parse('https://www.githubstatus.com/'),
          errorKind: netOk ? null : LumesteadErrorKind.githubOutage,
        ),
      );
    } catch (_) {
      items.add(
        const ConnectionCheckItem(
          id: 'network',
          label: 'Network connection',
          status: ConnectionCheckStatus.fail,
          detail: 'Could not reach GitHub. Check your internet connection.',
          fixLabel: 'Retry check',
          errorKind: LumesteadErrorKind.offline,
        ),
      );
      return items;
    }

    // 2. Signed-in token valid (/user)
    var tokenOk = false;
    try {
      final userResp = await transport.send(
        method: 'GET',
        url: Uri.parse('$_apiBase/user'),
        headers: {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
          if (!isHosted && token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        },
      );
      if (userResp.statusCode >= 200 && userResp.statusCode < 300) {
        final login =
            (userResp.jsonBody as Map<String, dynamic>)['login'] as String? ??
            'connected';
        tokenOk = true;
        items.add(
          ConnectionCheckItem(
            id: 'token',
            label: 'Signed-in token',
            status: ConnectionCheckStatus.pass,
            detail: 'Valid session for @$login.',
          ),
        );
      } else {
        items.add(
          const ConnectionCheckItem(
            id: 'token',
            label: 'Signed-in token',
            status: ConnectionCheckStatus.fail,
            detail: 'GitHub sign-in expired or was revoked.',
            fixLabel: 'Sign in again',
            errorKind: LumesteadErrorKind.revoked,
          ),
        );
      }
    } catch (_) {
      items.add(
        const ConnectionCheckItem(
          id: 'token',
          label: 'Signed-in token',
          status: ConnectionCheckStatus.fail,
          detail: 'Could not verify your GitHub session.',
          fixLabel: 'Sign in again',
          errorKind: LumesteadErrorKind.revoked,
        ),
      );
    }

    if (!tokenOk) return items;

    // 3 & 4. App installed + repositories visible
    final installUri = Uri.parse(
      'https://github.com/apps/${appSlug.trim().isEmpty ? AppConfig.githubAppSlug : appSlug.trim()}/installations/new',
    );
    List<RepositoryDescriptor> visibleRepos = const [];
    if (storageProvider is GitHubStorageProvider) {
      try {
        final inspection = await (storageProvider as GitHubStorageProvider)
            .inspectInstallations();
        visibleRepos = inspection.repositories;

        if (inspection.hasSuspendedOnly) {
          items.add(
            ConnectionCheckItem(
              id: 'installation',
              label: 'GitHub App installed',
              status: ConnectionCheckStatus.fail,
              detail:
                  'Paused for: ${inspection.suspendedAccountLogins.join(', ')}.',
              fixLabel: 'Resume on GitHub',
              fixUrl: Uri.parse('https://github.com/settings/installations'),
              errorKind: LumesteadErrorKind.suspended,
            ),
          );
        } else if (inspection.activeInstallationCount == 0) {
          items.add(
            ConnectionCheckItem(
              id: 'installation',
              label: 'GitHub App installed',
              status: ConnectionCheckStatus.fail,
              detail: 'Lumestead is not installed on any repositories yet.',
              fixLabel: 'Allow repositories on GitHub',
              fixUrl: installUri,
              errorKind: LumesteadErrorKind.noInstallations,
            ),
          );
        } else {
          items.add(
            ConnectionCheckItem(
              id: 'installation',
              label: 'GitHub App installed',
              status: ConnectionCheckStatus.pass,
              detail:
                  '${inspection.activeInstallationCount} active installation(s).',
            ),
          );
        }

        if (inspection.hasSsoPartial) {
          items.add(
            ConnectionCheckItem(
              id: 'repos',
              label: 'Repositories visible',
              status: ConnectionCheckStatus.warn,
              detail:
                  '${visibleRepos.length} visible; SAML SSO authorization required for ${inspection.ssoOrganizations.length} organization(s).',
              fixLabel: 'Authorize SSO on GitHub',
              fixUrl: Uri.parse('https://github.com/settings/connections'),
              errorKind: LumesteadErrorKind.samlSso,
            ),
          );
        } else if (visibleRepos.isEmpty) {
          items.add(
            ConnectionCheckItem(
              id: 'repos',
              label: 'Repositories visible',
              status: ConnectionCheckStatus.fail,
              detail: 'No repositories shared with Lumestead yet.',
              fixLabel: 'Allow repositories on GitHub',
              fixUrl: installUri,
              errorKind: LumesteadErrorKind.noInstallations,
            ),
          );
        } else {
          items.add(
            ConnectionCheckItem(
              id: 'repos',
              label: 'Repositories visible',
              status: ConnectionCheckStatus.pass,
              detail: '${visibleRepos.length} repository(ies) accessible.',
            ),
          );
        }
      } catch (e) {
        final mapped = LumesteadUserError.fromException(e, appSlug: appSlug);
        items.add(
          ConnectionCheckItem(
            id: 'installation',
            label: 'GitHub App installed',
            status: ConnectionCheckStatus.fail,
            detail: mapped.message,
            fixLabel: mapped.primaryFixLabel,
            fixUrl: mapped.fixUrl ?? installUri,
            errorKind: mapped.kind,
          ),
        );
      }
    } else {
      visibleRepos = await storageProvider.listRepositories();
      items.add(
        ConnectionCheckItem(
          id: 'installation',
          label: 'Storage provider ready',
          status: ConnectionCheckStatus.pass,
          detail: storageProvider.capabilities.providerLabel,
        ),
      );
      items.add(
        ConnectionCheckItem(
          id: 'repos',
          label: 'Repositories visible',
          status: visibleRepos.isEmpty
              ? ConnectionCheckStatus.fail
              : ConnectionCheckStatus.pass,
          detail: '${visibleRepos.length} repository(ies) accessible.',
        ),
      );
    }

    // 5. Selected repository readable
    if (selectedRepo == null) {
      items.add(
        const ConnectionCheckItem(
          id: 'selectedRepo',
          label: 'Selected repository readable',
          status: ConnectionCheckStatus.warn,
          detail: 'No active repository chosen yet.',
          fixLabel: 'Choose repository',
        ),
      );
    } else {
      try {
        final repoResp = await transport.send(
          method: 'GET',
          url: Uri.parse(
            '$_apiBase/repos/${selectedRepo.owner}/${selectedRepo.name}',
          ),
          headers: {
            'Accept': 'application/vnd.github+json',
            'X-GitHub-Api-Version': '2022-11-28',
            if (!isHosted && token != null && token.isNotEmpty)
              'Authorization': 'Bearer $token',
          },
        );
        if (repoResp.statusCode >= 200 && repoResp.statusCode < 300) {
          items.add(
            ConnectionCheckItem(
              id: 'selectedRepo',
              label: 'Selected repository readable',
              status: ConnectionCheckStatus.pass,
              detail: '${selectedRepo.fullName} is readable.',
            ),
          );
        } else {
          final kind = repoResp.statusCode == 404
              ? LumesteadErrorKind.repoDeleted
              : LumesteadErrorKind.permission;
          final err = LumesteadUserError.fromKind(kind, appSlug: appSlug);
          items.add(
            ConnectionCheckItem(
              id: 'selectedRepo',
              label: 'Selected repository readable',
              status: ConnectionCheckStatus.fail,
              detail: err.title,
              fixLabel: err.primaryFixLabel,
              fixUrl: err.fixUrl,
              errorKind: kind,
            ),
          );
        }
      } catch (_) {
        items.add(
          const ConnectionCheckItem(
            id: 'selectedRepo',
            label: 'Selected repository readable',
            status: ConnectionCheckStatus.fail,
            detail: 'Could not read selected repository.',
            fixLabel: 'Try again',
            errorKind: LumesteadErrorKind.offline,
          ),
        );
      }
    }

    // 6. Rate-limit remaining
    final rlRemaining = int.tryParse(
      rateLimitResp.headers['x-ratelimit-remaining'] ?? '',
    );
    final rlLimit = int.tryParse(
      rateLimitResp.headers['x-ratelimit-limit'] ?? '',
    );
    if (rlRemaining != null && rlLimit != null) {
      final low = rlRemaining < 100;
      items.add(
        ConnectionCheckItem(
          id: 'rateLimit',
          label: 'GitHub request quota',
          status: low ? ConnectionCheckStatus.warn : ConnectionCheckStatus.pass,
          detail: '$rlRemaining of $rlLimit requests remaining this hour.',
          fixLabel: low ? 'Wait for quota reset' : null,
        ),
      );
    } else {
      items.add(
        const ConnectionCheckItem(
          id: 'rateLimit',
          label: 'GitHub request quota',
          status: ConnectionCheckStatus.pass,
          detail: 'Quota headers active.',
        ),
      );
    }

    return items;
  }
}
