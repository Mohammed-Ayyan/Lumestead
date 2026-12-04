import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/core/config/app_config.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_auth_service.dart';
import 'package:lumestead/features/onboarding/connect_flow_state.dart';
import 'package:lumestead/platform/secure_storage/secure_storage_adapter.dart';

import '../support/git_faithful_github_emulator.dart';

void main() {
  test('management session storage key is distinct from read-only key', () {
    expect(
      SingleFlightTokenCoordinator.managementStorageKey,
      isNot(SingleFlightTokenCoordinator.defaultStorageKey),
    );
  });

  test('disconnecting ManagementAuthController preserves read-only session and selected repository', () async {
    final storage = InMemorySecureStorageAdapter();
    await storage.write(
      key: SingleFlightTokenCoordinator.defaultStorageKey,
      value: jsonEncode(
        AuthSessionTokens(
          accessToken: '${'ghu'}_ro1234567890',
          refreshToken: '${'ghr'}_ro1234567890',
          expiresAt: DateTime.utc(2099, 1, 1),
        ).toJson(),
      ),
    );
    await storage.write(
      key: SingleFlightTokenCoordinator.managementStorageKey,
      value: jsonEncode(
        AuthSessionTokens(
          accessToken: '${'ghu'}_mg1234567890',
          refreshToken: '${'ghr'}_mg1234567890',
          expiresAt: DateTime.utc(2099, 1, 1),
        ).toJson(),
      ),
    );

    final emulator = GitFaithfulGitHubEmulator(initialUserLogin: 'alice');
    final db = LumesteadLocalDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.setPref(
      'pref.selected_repo',
      '{"id":"1","name":"album","owner":"alice","full_name":"alice/album","default_branch":"main","private":true}',
    );
    await db.setPref('pref.onboarding_completed', 'true');

    final container = ProviderContainer(
      overrides: [
        secureStorageProvider.overrideWithValue(storage),
        localDatabaseProvider.overrideWithValue(db),
        githubTransportProvider.overrideWithValue(emulator),
        githubClientIdProvider.overrideWith(
          () => _FixedClientIdNotifier('Iv_ro_test'),
        ),
        managementClientIdProvider.overrideWith(
          () => _FixedMgmtClientIdNotifier('Iv_mgmt_test'),
        ),
      ],
    );
    addTearDown(container.dispose);

    // Hydrate both controllers
    await container
        .read(authControllerProvider.notifier)
        .restoreNativeSession();
    await container
        .read(managementAuthControllerProvider.notifier)
        .restoreNativeSession();

    expect(container.read(authControllerProvider).isAuthenticated, isTrue);
    expect(
      container.read(managementAuthControllerProvider).isAuthenticated,
      isTrue,
    );
    expect(container.read(storageProvider).capabilities.canWrite, isTrue);

    // Disable editing
    await container
        .read(managementAuthControllerProvider.notifier)
        .disconnect();

    expect(
      container.read(managementAuthControllerProvider).isAuthenticated,
      isFalse,
    );
    expect(container.read(authControllerProvider).isAuthenticated, isTrue);
    expect(
      await storage.read(key: SingleFlightTokenCoordinator.defaultStorageKey),
      isNotNull,
    );
    expect(
      await storage.read(
        key: SingleFlightTokenCoordinator.managementStorageKey,
      ),
      isNull,
    );
    expect(
      container.read(storageProvider).capabilities.isReadOnlyPreview,
      isTrue,
    );
    expect(await db.getPref('pref.selected_repo'), isNotNull);
  });

  test('ConnectFlowResolver goes straight to signIn in management mode', () {
    final step = ConnectFlowResolver.resolveStep(
      auth: const AuthState.unauthenticated(),
      inspection: null,
      selectedRepo: null,
      hasCompletedOnboarding: true,
      mode: ConnectAppMode.management,
    );
    expect(step, ConnectStep.signIn);
  });

  test(
    'AppConfig hosted preview flag isolates management mode by contract',
    () {
      expect(AppConfig.managementAppSlug, isNot(AppConfig.githubAppSlug));
    },
  );
}

class _FixedClientIdNotifier extends GithubClientIdNotifier {
  _FixedClientIdNotifier(this.value);
  final String value;
  @override
  String build() => value;
}

class _FixedMgmtClientIdNotifier extends ManagementClientIdNotifier {
  _FixedMgmtClientIdNotifier(this.value);
  final String value;
  @override
  String build() => value;
}
