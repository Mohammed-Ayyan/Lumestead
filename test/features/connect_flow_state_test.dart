import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/core/errors/user_facing_error.dart';
import 'package:lumestead/data/providers/github/github_auth_service.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/features/onboarding/connect_flow_state.dart';

void main() {
  const sampleRepo = RepositoryDescriptor(
    id: '101',
    owner: 'alice',
    name: 'family-photos',
    defaultBranch: 'main',
    visibility: RepositoryVisibility.privateRepo,
    approxSizeBytes: 1024,
  );

  group('ConnectFlowResolver state machine', () {
    test('unauthenticated initial state resolves to account step, advancing on signIn/error/reauth', () {
      expect(
        ConnectFlowResolver.resolveStep(
          auth: const AuthState.unauthenticated(),
          inspection: null,
          selectedRepo: null,
          hasCompletedOnboarding: false,
        ),
        ConnectStep.account,
      );

      expect(
        ConnectFlowResolver.resolveStep(
          auth: const AuthState.unauthenticated(),
          inspection: null,
          selectedRepo: null,
          hasCompletedOnboarding: false,
          userInitiatedSignIn: true,
        ),
        ConnectStep.signIn,
      );

      expect(
        ConnectFlowResolver.resolveStep(
          auth: AuthState(
            status: AuthStatus.authorizing,
            challenge: DeviceCodeChallenge(
              deviceCode: 'dev',
              userCode: 'ABCD-1234',
              verificationUri: Uri.parse('https://github.com/login/device'),
              expiresInSeconds: 900,
              intervalSeconds: 5,
            ),
          ),
          inspection: null,
          selectedRepo: null,
          hasCompletedOnboarding: false,
        ),
        ConnectStep.signIn,
      );

      expect(
        ConnectFlowResolver.resolveStep(
          auth: const AuthState(status: AuthStatus.reauthRequired),
          inspection: null,
          selectedRepo: sampleRepo,
          hasCompletedOnboarding: true,
        ),
        ConnectStep.signIn,
      );
    });

    test('authenticated without active installation or repos resolves to allowAccess', () {
      const authed = AuthState(
        status: AuthStatus.authenticated,
        accountLogin: 'alice',
      );

      expect(
        ConnectFlowResolver.resolveStep(
          auth: authed,
          inspection: null,
          selectedRepo: null,
          hasCompletedOnboarding: false,
        ),
        ConnectStep.allowAccess,
      );

      expect(
        ConnectFlowResolver.resolveStep(
          auth: authed,
          inspection: const InstallationInspection(
            repositories: [],
            activeInstallationCount: 0,
            suspendedAccountLogins: ['alice'],
          ),
          selectedRepo: null,
          hasCompletedOnboarding: false,
        ),
        ConnectStep.allowAccess,
      );
    });

    test(
      'authenticated with visible repos transitions chooseRepository -> done',
      () {
        const authed = AuthState(
          status: AuthStatus.authenticated,
          accountLogin: 'alice',
        );
        const inspection = InstallationInspection(
          repositories: [sampleRepo],
          activeInstallationCount: 1,
        );

        expect(
          ConnectFlowResolver.resolveStep(
            auth: authed,
            inspection: inspection,
            selectedRepo: null,
            hasCompletedOnboarding: false,
          ),
          ConnectStep.chooseRepository,
        );

        expect(
          ConnectFlowResolver.resolveStep(
            auth: authed,
            inspection: inspection,
            selectedRepo: sampleRepo,
            hasCompletedOnboarding: false,
          ),
          ConnectStep.done,
        );
      },
    );

    test('validates GitHub verification URL, private repo params, and install poll backoff', () {
      expect(
        ConnectFlowResolver.isOfficialDeviceVerificationUri(
          Uri.parse('https://github.com/login/device'),
        ),
        isTrue,
      );
      expect(
        ConnectFlowResolver.isOfficialDeviceVerificationUri(
          Uri.parse('https://evil-phish.example.com/login/device'),
        ),
        isFalse,
      );

      final createUri = ConnectFlowResolver.buildCreatePrivateRepoUri();
      expect(createUri.host, 'github.com');
      expect(createUri.path, '/new');
      expect(createUri.queryParameters['visibility'], 'private');
      expect(createUri.queryParameters['name'], 'lumestead-photos');

      expect(ConnectFlowResolver.installPollDelay(0).inSeconds, 2);
      expect(ConnectFlowResolver.installPollDelay(3).inSeconds, 8);
      expect(ConnectFlowResolver.installPollDelay(99).inSeconds, 15);
    });
  });

  group('Plain-language Error Catalogue', () {
    test('maps every error kind without HTTP status codes in user copy and redacts secrets', () {
      const token = '${'ghu'}_verySecretToken123456';
      final httpCodePattern = RegExp(r'\b(401|403|404|429|500|502|503)\b');

      for (final kind in LumesteadErrorKind.values) {
        final err = LumesteadUserError.fromKind(
          kind,
          appSlug: 'lumestead-readonly',
          details: 'Diagnostic with $token and HTTP 403',
        );
        expect(err.title, isNotEmpty);
        expect(err.message, isNotEmpty);
        expect(err.primaryFixLabel, isNotEmpty);
        expect(httpCodePattern.hasMatch(err.title), isFalse);
        expect(httpCodePattern.hasMatch(err.message), isFalse);
        expect(err.technicalDetails!.contains(token), isFalse);
      }

      expect(
        LumesteadUserError.fromException('SocketException: network unreachable')
            .kind,
        LumesteadErrorKind.offline,
      );
      expect(
        LumesteadUserError.fromException(
          'Secondary rate limit',
          statusCode: 429,
        ).kind,
        LumesteadErrorKind.rateLimited,
      );
      expect(
        LumesteadUserError.fromException('expired_token').kind,
        LumesteadErrorKind.codeExpired,
      );
      expect(
        LumesteadUserError.fromException('access_denied').kind,
        LumesteadErrorKind.denied,
      );
      expect(
        LumesteadUserError.fromException(
          'X-GitHub-SSO partial-results',
          statusCode: 403,
        ).kind,
        LumesteadErrorKind.samlSso,
      );
      expect(
        LumesteadUserError.fromException('Installation suspended').kind,
        LumesteadErrorKind.suspended,
      );
      expect(
        LumesteadUserError.fromException(
          GitHubAuthRequiredException(),
          statusCode: 401,
        ).kind,
        LumesteadErrorKind.revoked,
      );
      expect(
        LumesteadUserError.fromException('Forbidden', statusCode: 403).kind,
        LumesteadErrorKind.permission,
      );
      expect(
        LumesteadUserError.fromException('Not Found', statusCode: 404).kind,
        LumesteadErrorKind.repoDeleted,
      );
      expect(
        LumesteadUserError.fromException('Bad Gateway', statusCode: 502).kind,
        LumesteadErrorKind.githubOutage,
      );
      expect(
        LumesteadUserError.fromException('Missing GitHub App Client ID').kind,
        LumesteadErrorKind.missingClientId,
      );
    });

    test('evaluateInstallationError surfaces suspended, SAML SSO, and empty states', () {
      expect(
        ConnectFlowResolver.evaluateInstallationError(
          const InstallationInspection(
            repositories: [],
            activeInstallationCount: 0,
            suspendedAccountLogins: ['alice'],
          ),
        )?.kind,
        LumesteadErrorKind.suspended,
      );
      expect(
        ConnectFlowResolver.evaluateInstallationError(
          const InstallationInspection(
            repositories: [],
            activeInstallationCount: 1,
            ssoOrganizations: ['999'],
          ),
        )?.kind,
        LumesteadErrorKind.samlSso,
      );
      expect(
        ConnectFlowResolver.evaluateInstallationError(
          const InstallationInspection(
            repositories: [],
            activeInstallationCount: 0,
          ),
        )?.kind,
        LumesteadErrorKind.noInstallations,
      );
    });
  });
}
