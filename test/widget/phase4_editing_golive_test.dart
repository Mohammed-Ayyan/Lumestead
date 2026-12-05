import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/core/errors/user_facing_error.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/features/library/library_screen.dart';
import 'package:lumestead/features/onboarding/connect_flow_state.dart';
import 'package:lumestead/features/uploads/upload_queue_controller.dart';
import 'package:lumestead/platform/file_transfer/file_transfer_adapter.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_video_player_engine.dart';
import '../support/git_faithful_github_emulator.dart';

class _TestManagementAuthController extends ManagementAuthController {
  _TestManagementAuthController(this.initial);
  final AuthState initial;

  @override
  AuthState build() => initial;

  @override
  Future<void> restoreNativeSession() async {}

  @override
  Future<String?> getAccessToken() async =>
      state.isAuthenticated ? ['ghu', 'test_mgmt_token'].join('_') : null;

  @override
  Future<void> disconnect() async {
    state = const AuthState.unauthenticated();
  }
}

class _FixedRoSlug extends GithubAppSlugNotifier {
  @override
  String build() => 'lumestead-read-only-0ebc';
}

class _FixedRoClientId extends GithubClientIdNotifier {
  @override
  String build() => 'Iv23licB4rNGaJFNujng';
}

class _FixedMgmtSlug extends ManagementAppSlugNotifier {
  @override
  String build() => 'lumestead-management-9346';
}

class _FixedMgmtClientId extends ManagementClientIdNotifier {
  @override
  String build() => 'Iv23liW8M3dmOGcuRhuX';
}

class _FixedSelectedRepo extends SelectedRepoNotifier {
  _FixedSelectedRepo(this.initial);
  final RepositoryDescriptor initial;

  @override
  RepositoryDescriptor? build() => initial;
}

class _SequencedMgmtTransport implements GitHubHttpTransport {
  _SequencedMgmtTransport(this.delegate);
  final GitHubHttpTransport delegate;
  bool coverTargetRepo = false;
  final List<({Uri url, Map<String, String> headers})> requests = [];

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    requests.add((url: url, headers: headers));

    if (url.path == '/user/installations') {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: utf8.encode(
          jsonEncode({
            'total_count': 1,
            'installations': [
              {
                'id': 91,
                'account': {'login': 'alice'},
                'permissions': {'contents': 'write'},
                'suspended_at': null,
              },
            ],
          }),
        ),
      );
    }

    if (url.path == '/user/installations/91/repositories') {
      final repos = <Map<String, dynamic>>[
        {
          'id': 1,
          'name': 'other-repo',
          'full_name': 'alice/other-repo',
          'private': true,
          'default_branch': 'main',
          'size': 200,
          'owner': {'login': 'alice'},
        },
        if (coverTargetRepo)
          {
            'id': 2,
            'name': 'lumestead-test-private',
            'full_name': 'alice/lumestead-test-private',
            'private': true,
            'default_branch': 'main',
            'size': 512,
            'owner': {'login': 'alice'},
          },
      ];
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: utf8.encode(
          jsonEncode({'total_count': repos.length, 'repositories': repos}),
        ),
      );
    }

    return delegate.send(
      method: method,
      url: url,
      headers: headers,
      body: body,
    );
  }
}

void main() {
  group('Management guided flow edge cases', () {
    const activeRepo = RepositoryDescriptor(
      id: '2',
      owner: 'alice',
      name: 'lumestead-test-private',
      defaultBranch: 'main',
      visibility: RepositoryVisibility.privateRepo,
      approxSizeBytes: 512,
    );
    const otherRepo = RepositoryDescriptor(
      id: '1',
      owner: 'alice',
      name: 'other-repo',
      defaultBranch: 'main',
      visibility: RepositoryVisibility.privateRepo,
      approxSizeBytes: 200,
    );

    test('handles not-installed, partial repo coverage, permission not accepted, suspended, and expired session', () {
      // 1. Not installed
      const notInstalled = InstallationInspection(
        activeInstallationCount: 0,
        repositories: [],
        lastHttpStatus: 200,
      );
      expect(
        ConnectFlowResolver.resolveStep(
          auth: const AuthState(
            status: AuthStatus.authenticated,
            accountLogin: 'alice',
          ),
          inspection: notInstalled,
          selectedRepo: activeRepo,
          hasCompletedOnboarding: true,
          mode: ConnectAppMode.management,
          targetRepo: activeRepo,
        ),
        ConnectStep.allowAccess,
      );
      expect(
        ConnectFlowResolver.evaluateInstallationError(
          notInstalled,
          appSlug: 'lumestead-management-9346',
          mode: ConnectAppMode.management,
          targetRepo: activeRepo,
        )?.kind,
        LumesteadErrorKind.noInstallations,
      );

      // 2. Installed only on other-repo (partial coverage)
      const partial = InstallationInspection(
        activeInstallationCount: 1,
        repositories: [otherRepo],
        lastHttpStatus: 200,
      );
      expect(
        ConnectFlowResolver.resolveStep(
          auth: const AuthState(
            status: AuthStatus.authenticated,
            accountLogin: 'alice',
          ),
          inspection: partial,
          selectedRepo: activeRepo,
          hasCompletedOnboarding: true,
          mode: ConnectAppMode.management,
          targetRepo: activeRepo,
        ),
        ConnectStep.allowAccess,
      );
      expect(
        ConnectFlowResolver.evaluateInstallationError(
          partial,
          appSlug: 'lumestead-management-9346',
          mode: ConnectAppMode.management,
          targetRepo: activeRepo,
        )?.kind,
        LumesteadErrorKind.managementPartialRepo,
      );

      // 3. Contents: write permission not accepted
      const missingPerm = InstallationInspection(
        activeInstallationCount: 1,
        repositories: [],
        missingWritePermissionLogins: ['alice'],
        lastHttpStatus: 200,
      );
      expect(
        ConnectFlowResolver.resolveStep(
          auth: const AuthState(
            status: AuthStatus.authenticated,
            accountLogin: 'alice',
          ),
          inspection: missingPerm,
          selectedRepo: activeRepo,
          hasCompletedOnboarding: true,
          mode: ConnectAppMode.management,
          targetRepo: activeRepo,
        ),
        ConnectStep.allowAccess,
      );
      expect(
        ConnectFlowResolver.evaluateInstallationError(
          missingPerm,
          appSlug: 'lumestead-management-9346',
          mode: ConnectAppMode.management,
          targetRepo: activeRepo,
        )?.kind,
        LumesteadErrorKind.managementPermissionNotAccepted,
      );

      // 4. Suspended installation
      const suspended = InstallationInspection(
        activeInstallationCount: 0,
        rawInstallationCount: 1,
        repositories: [],
        suspendedAccountLogins: ['alice'],
        lastHttpStatus: 200,
      );
      expect(
        ConnectFlowResolver.evaluateInstallationError(
          suspended,
          appSlug: 'lumestead-management-9346',
          mode: ConnectAppMode.management,
          targetRepo: activeRepo,
        )?.kind,
        LumesteadErrorKind.suspended,
      );

      // 5. Expired management session
      expect(
        ConnectFlowResolver.resolveStep(
          auth: const AuthState(
            status: AuthStatus.reauthRequired,
            accountLogin: 'alice',
          ),
          inspection: notInstalled,
          selectedRepo: activeRepo,
          hasCompletedOnboarding: true,
          mode: ConnectAppMode.management,
          targetRepo: activeRepo,
        ),
        ConnectStep.signIn,
      );
    });

    testWidgets(
      'Library shows per-repo Editing ON vs Read-only · Tap to enable editing and guided flow supports Check again & Show details',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = LumesteadLocalDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final emu = GitFaithfulGitHubEmulator(initialUserLogin: 'alice');
        emu.seedRepository(
          id: '2',
          owner: 'alice',
          name: 'lumestead-test-private',
          initialFiles: {
            'photos/2026/a.jpg': Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
          },
        );
        final transport = _SequencedMgmtTransport(emu);
        final storage = GitHubStorageProvider(
          transport: transport,
          tokenProvider: () async => ['ghu', 'test_token'].join('_'),
          readOnlyPreview: false,
          hostedBrokerUrl: '',
          localDb: db,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localDatabaseProvider.overrideWithValue(db),
              storageProvider.overrideWithValue(storage),
              githubTransportProvider.overrideWithValue(transport),
              githubAppSlugProvider.overrideWith(_FixedRoSlug.new),
              githubClientIdProvider.overrideWith(_FixedRoClientId.new),
              managementAppSlugProvider.overrideWith(_FixedMgmtSlug.new),
              managementClientIdProvider.overrideWith(_FixedMgmtClientId.new),
              onboardingCompletedProvider.overrideWith(
                () => OnboardingCompletedNotifier(true),
              ),
              selectedRepoOverrideProvider.overrideWith(
                () => _FixedSelectedRepo(activeRepo),
              ),
              videoPlayerEngineFactoryProvider.overrideWithValue(
                () => FakeVideoPlayerEngine(),
              ),
              authControllerProvider.overrideWith(
                () => FakeAuthController(
                  const AuthState(
                    status: AuthStatus.authenticated,
                    accountLogin: 'alice',
                  ),
                ),
              ),
              managementAuthControllerProvider.overrideWith(
                () => _TestManagementAuthController(
                  const AuthState(
                    status: AuthStatus.authenticated,
                    accountLogin: 'alice',
                  ),
                ),
              ),
            ],
            child: const LumesteadApp(),
          ),
        );

        await tester.pumpAndSettle();

        // Active repo is lumestead-test-private, NOT covered yet by management app -> Read-only badge + Upload hidden
        expect(
          find.textContaining('lumestead-test-private · Read-only'),
          findsOneWidget,
        );
        expect(find.text('Upload'), findsNothing);

        // Tap per-repo badge -> enters guided /enable-editing flow on Allow access
        await tester.tap(
          find.textContaining('lumestead-test-private · Read-only'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Allow access to photos'), findsOneWidget);
        expect(find.text('Check again'), findsOneWidget);
        expect(find.text('Show details'), findsAtLeastNWidgets(1));

        // Open Show details panel and verify partial-repo telemetry & banner
        await tester.tap(find.text('Show details').last);
        await tester.pumpAndSettle();

        expect(find.textContaining('Signed in as: @alice'), findsOneWidget);
        expect(find.textContaining('Installations found: 1'), findsOneWidget);
        expect(find.textContaining('Last HTTP status: 200'), findsOneWidget);
        expect(
          find.text('Editing app not allowed on this repository yet'),
          findsOneWidget,
        );

        // Grant target repo access and click Check again -> advances to Done step
        transport.coverTargetRepo = true;
        await tester.tap(find.text('Check again'));
        await tester.pumpAndSettle();

        expect(find.text('Back to settings'), findsOneWidget);
        await tester.tap(find.text('Back to settings'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Memories').last);
        await tester.pumpAndSettle();

        expect(find.byType(LibraryScreen), findsOneWidget);
        expect(
          find.text('lumestead-test-private · Editing ON'),
          findsOneWidget,
        );
      },
    );
  });

  group('GitHub write commits, View commit toast, Activity log, and safety rail', () {
    testWidgets(
      'uploads, renames, deletes (with Undo + View commit), favorites, creates album, logs last 20 changes in Settings, and enforces LUMESTEAD_TEST_WRITES_ONLY rail',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = LumesteadLocalDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final emu = GitFaithfulGitHubEmulator(initialUserLogin: 'alice');
        emu.seedRepository(
          id: '1',
          owner: 'alice',
          name: 'lumestead-test-private',
          initialFiles: {
            'photos/2026/beach.jpg': Uint8List.fromList([
              0xFF,
              0xD8,
              0xFF,
              0xD9,
            ]),
            'photos/2026/mountain.jpg': Uint8List.fromList([
              0xFF,
              0xD8,
              0xFF,
              0xDB,
              0xFF,
              0xD9,
            ]),
          },
        );
        emu.seedRepository(
          id: '2',
          owner: 'alice',
          name: 'holiday-photos',
          initialFiles: {
            'photos/2026/family.jpg': Uint8List.fromList([
              0xFF,
              0xD8,
              0xFF,
              0xD9,
            ]),
          },
        );

        final guardedStorage = GitHubStorageProvider(
          transport: emu,
          tokenProvider: () async => ['ghu', 'test_write_token'].join('_'),
          readOnlyPreview: false,
          hostedBrokerUrl: '',
          localDb: db,
          testWritesOnly: true,
        );

        // 1. Safety rail: non lumestead-test-* repo must be blocked with 403 -> testWritesOnlyBlocked
        final repos = await guardedStorage.listRepositories();
        final blockedRepo = repos.firstWhere((r) => r.name == 'holiday-photos');
        final blockedBranch = (await guardedStorage.listBranches(blockedRepo))
            .first;
        await expectLater(
          () => guardedStorage.createAlbum(
            repo: blockedRepo,
            branch: blockedBranch,
            name: 'Blocked',
          ),
          throwsA(
            isA<GitHubStorageException>().having(
              (e) => LumesteadUserError.fromException(
                e,
                statusCode: e.statusCode,
              ).kind,
              'errorKind',
              LumesteadErrorKind.testWritesOnlyBlocked,
            ),
          ),
        );

        // 2. Mount app against lumestead-test-private
        final testRepo = repos.firstWhere(
          (r) => r.name == 'lumestead-test-private',
        );
        final testBranch = (await guardedStorage.listBranches(testRepo)).first;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localDatabaseProvider.overrideWithValue(db),
              storageProvider.overrideWithValue(guardedStorage),
              githubTransportProvider.overrideWithValue(emu),
              githubAppSlugProvider.overrideWith(_FixedRoSlug.new),
              githubClientIdProvider.overrideWith(_FixedRoClientId.new),
              managementAppSlugProvider.overrideWith(_FixedMgmtSlug.new),
              managementClientIdProvider.overrideWith(_FixedMgmtClientId.new),
              onboardingCompletedProvider.overrideWith(
                () => OnboardingCompletedNotifier(true),
              ),
              selectedRepoOverrideProvider.overrideWith(
                () => _FixedSelectedRepo(testRepo),
              ),
              videoPlayerEngineFactoryProvider.overrideWithValue(
                () => FakeVideoPlayerEngine(),
              ),
              authControllerProvider.overrideWith(
                () => FakeAuthController(
                  const AuthState(
                    status: AuthStatus.authenticated,
                    accountLogin: 'alice',
                  ),
                ),
              ),
              managementAuthControllerProvider.overrideWith(
                () => _TestManagementAuthController(
                  const AuthState(
                    status: AuthStatus.authenticated,
                    accountLogin: 'alice',
                  ),
                ),
              ),
            ],
            child: const LumesteadApp(),
          ),
        );

        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(LibraryScreen)),
        );

        // Upload a photo -> View commit on GitHub toast + Activity entry
        final tmpDir = Directory.systemTemp.createTempSync('lumestead_up_');
        addTearDown(() {
          try {
            if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
          } catch (_) {}
        });
        final uploadFile = File(
          '${tmpDir.path}${Platform.pathSeparator}new_shot.jpg',
        )..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xC0, 0xFF, 0xD9]);
        await tester.runAsync(
          () => container
              .read(uploadQueueControllerProvider.notifier)
              .enqueueCandidates(
                repo: testRepo,
                branch: testBranch,
                candidates: [
                  PickedMediaCandidate(
                    fileName: 'new_shot.jpg',
                    sizeBytes: uploadFile.lengthSync(),
                    localPath: uploadFile.path,
                    readBytes: () => uploadFile.readAsBytes(),
                  ),
                ],
                existingItems: container
                    .read(libraryControllerProvider)
                    .value!
                    .items,
              ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)),
        );
        await tester.pumpAndSettle();
        expect(find.text('View commit on GitHub'), findsAtLeastNWidgets(1));

        // Rename item -> toast + Activity entry
        final initialItems = container
            .read(libraryControllerProvider)
            .value!
            .items;
        await tester.runAsync(
          () => container
              .read(libraryControllerProvider.notifier)
              .renameItem(initialItems.first, 'renamed_shot.jpg'),
        );
        await tester.pumpAndSettle();
        expect(find.text('View commit on GitHub'), findsAtLeastNWidgets(1));

        // Create album -> Activity entry
        await tester.runAsync(
          () => container
              .read(libraryControllerProvider.notifier)
              .createAlbum('Trip 2026'),
        );
        await tester.pumpAndSettle();

        // Favorite -> Activity entry
        await tester.runAsync(
          () => container
              .read(libraryControllerProvider.notifier)
              .toggleFavorite(
                container.read(libraryControllerProvider).value!.items.first,
              ),
        );
        await tester.pumpAndSettle();

        // Clear existing stacked toasts before tapping bottom selection Delete
        for (final t in container.read(toastQueueProvider)) {
          container.read(toastQueueProvider.notifier).dismiss(t.id);
        }
        await tester.pumpAndSettle();

        // Delete item through MediaActionsHelper toast + Undo + View commit on GitHub
        final toDelete = container
            .read(libraryControllerProvider)
            .value!
            .items
            .first;
        container.read(selectedMediaIdsProvider.notifier).selectAll({
          toDelete.id,
        });
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete from branch'));
        await tester.pumpAndSettle();

        expect(find.text('Undo'), findsOneWidget);
        expect(find.text('View commit on GitHub'), findsAtLeastNWidgets(1));

        // Undo delete
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        // Verify activity log recorded Upload, Rename, Album, Favourite, Delete, Undo delete
        final activities = container.read(writeActivityProvider);
        expect(
          activities.map((a) => a.action).toSet(),
          containsAll([
            'Upload',
            'Rename',
            'Album',
            'Favourite',
            'Delete',
            'Undo',
          ]),
        );

        // Verify 20-entry cap on WriteActivityNotifier
        for (var i = 0; i < 20; i++) {
          container
              .read(writeActivityProvider.notifier)
              .recordCommit(
                action: 'Edit',
                summary: 'Extra commit #$i',
                repoFullName: 'alice/lumestead-test-private',
                commitSha: 'sha${i.toString().padLeft(37, '0')}',
                showToast: false,
              );
        }
        final capped = container.read(writeActivityProvider);
        expect(capped.length, 20);
        expect(capped.first.summary, 'Extra commit #19');

        // Navigate to Settings and verify Activity section
        await tester.tap(find.text('Settings').last);
        await tester.pumpAndSettle();
        expect(find.text('Activity (last 20 changes)'), findsOneWidget);
        expect(find.textContaining('Edit · Extra commit #19'), findsOneWidget);
        expect(find.text('View commit on GitHub'), findsAtLeastNWidgets(1));
      },
    );
  });
}
