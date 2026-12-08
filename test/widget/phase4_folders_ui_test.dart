import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/core/security/media_validator.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/features/library/library_screen.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_video_player_engine.dart';
import '../support/git_faithful_github_emulator.dart';

final _samplePng = Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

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
  String build() => 'lumestead-management';
}

class _FixedMgmtClientId extends ManagementClientIdNotifier {
  @override
  String build() => 'Iv23liw337Cdn2YuT0Iq';
}

class _TestMgmtAuth extends ManagementAuthController {
  _TestMgmtAuth([
    this.initial = const AuthState(
      status: AuthStatus.authenticated,
      accountLogin: 'alice',
    ),
  ]);

  final AuthState initial;

  @override
  AuthState build() => initial;

  @override
  Future<void> restoreNativeSession() async {}

  @override
  Future<String?> getAccessToken() async =>
      state.isAuthenticated ? ['ghu', 'test_mgmt_token'].join('_') : null;
}

class _FixedRepoNotifier extends SelectedRepoNotifier {
  _FixedRepoNotifier(this.initial);
  final RepositoryDescriptor initial;

  @override
  RepositoryDescriptor? build() => initial;
}

void main() {
  group('MediaValidator folder name validation', () {
    test('rejects Windows reserved names, trailing dots/spaces, slashes, length, and collisions; applies NFC normalization', () {
      expect(MediaValidator.validateFolderPath('CON').isValid, isFalse);
      expect(MediaValidator.validateFolderPath('photos/LPT1').isValid, isFalse);
      expect(MediaValidator.validateFolderPath('trips.').isValid, isFalse);
      expect(MediaValidator.validateFolderPath('trips ').isValid, isFalse);
      expect(MediaValidator.validateFolderPath('/trips').isValid, isFalse);
      expect(MediaValidator.validateFolderPath('trips/').isValid, isFalse);
      expect(MediaValidator.validateFolderPath('a//b').isValid, isFalse);
      expect(MediaValidator.validateFolderPath(r'a\b').isValid, isFalse);
      expect(MediaValidator.validateFolderPath('.git').isValid, isFalse);
      expect(MediaValidator.validateFolderPath('.lumestead').isValid, isFalse);
      expect(MediaValidator.validateFolderPath('a' * 225).isValid, isFalse);

      final nfc = MediaValidator.validateFolderPath(
        'Cafe\u0301/Sa\u0303o Paulo',
      );
      expect(nfc.isValid, isTrue);
      expect(nfc.normalizedPath, 'Café/São Paulo');

      final collided = MediaValidator.validateFolderPath(
        'café/são paulo',
        existingFolders: ['Café/São Paulo'],
      );
      expect(collided.isValid, isFalse);
      expect(collided.errorMessage, contains('already exists'));
    });
  });

  group('Folders UI on Desktop and Mobile with GitHubStorageProvider', () {
    Future<({ProviderContainer container, GitFaithfulGitHubEmulator emu})>
    pumpRealRepoApp(
      WidgetTester tester, {
      required Size size,
      required Map<String, Uint8List> files,
      bool editingEnabled = true,
      EmulatorFaultConfig faults = const EmulatorFaultConfig(),
      Set<String> protectedBranches = const {},
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final emu = GitFaithfulGitHubEmulator(
        initialUserLogin: 'alice',
        faults: faults,
      );
      emu.seedRepository(
        id: '11',
        owner: 'alice',
        name: 'lumestead-test-folders',
        protectedBranches: protectedBranches,
        initialFiles: files,
      );

      final storage = GitHubStorageProvider(
        transport: emu,
        tokenProvider: () async => ['ghu', 'test_write_token'].join('_'),
        readOnlyPreview: !editingEnabled,
        hostedBrokerUrl: '',
        localDb: db,
      );
      final repo = (await storage.listRepositories()).first;

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: size),
          child: ProviderScope(
            overrides: [
              localDatabaseProvider.overrideWithValue(db),
              storageProvider.overrideWithValue(storage),
              githubTransportProvider.overrideWithValue(emu),
              githubAppSlugProvider.overrideWith(_FixedRoSlug.new),
              githubClientIdProvider.overrideWith(_FixedRoClientId.new),
              managementAppSlugProvider.overrideWith(_FixedMgmtSlug.new),
              managementClientIdProvider.overrideWith(_FixedMgmtClientId.new),
              onboardingCompletedProvider.overrideWith(
                () => OnboardingCompletedNotifier(true),
              ),
              selectedRepoOverrideProvider.overrideWith(
                () => _FixedRepoNotifier(repo),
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
                () => _TestMgmtAuth(
                  editingEnabled
                      ? const AuthState(
                          status: AuthStatus.authenticated,
                          accountLogin: 'alice',
                        )
                      : const AuthState.unauthenticated(),
                ),
              ),
            ],
            child: const LumesteadApp(),
          ),
        ),
      );

      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(LibraryScreen)),
      );
      return (container: container, emu: emu);
    }

    testWidgets(
      'Mobile empty folders state shows "No folders yet. Create one." and New folder creates .gitkeep in 1 commit',
      (tester) async {
        final ctx = await pumpRealRepoApp(
          tester,
          size: const Size(390, 844),
          files: {'root_photo.png': _samplePng},
        );

        expect(find.text('Folders'), findsOneWidget);
        expect(find.text('No folders yet. Create one.'), findsOneWidget);
        expect(find.text('New folder'), findsOneWidget);

        await tester.tap(find.text('New folder'));
        await tester.pumpAndSettle();

        // Invalid name shows clear inline reason without dismissing
        await tester.enterText(find.byType(EditableText).last, 'CON');
        await tester.tap(find.text('Create folder'));
        await tester.pumpAndSettle();
        expect(find.textContaining('reserved on Windows'), findsOneWidget);

        // Valid unicode + nested name creates folder via .gitkeep
        await tester.enterText(
          find.byType(EditableText).last,
          'Trips/Cafe\u0301 2026',
        );
        await tester.tap(find.text('Create folder'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        expect(find.text('View commit on GitHub'), findsAtLeastNWidgets(1));
        expect(find.textContaining('Trips/Café 2026 (0)'), findsOneWidget);
        // .gitkeep is hidden from library items
        final snap = ctx.container.read(libraryControllerProvider).value!;
        expect(snap.items.any((m) => m.fileName == '.gitkeep'), isFalse);
      },
    );

    testWidgets(
      'Desktop sidebar derives nested, unicode, and .gitkeep folders with counts; Move keeps blob SHAs, handles collisions, and supports Undo',
      (tester) async {
        final imgA = Uint8List.fromList([..._samplePng, 0x01]);
        final imgB = Uint8List.fromList([..._samplePng, 0x02]);
        final imgExisting = Uint8List.fromList([..._samplePng, 0x03]);
        final ctx = await pumpRealRepoApp(
          tester,
          size: const Size(1280, 800),
          files: {
            'root_photo.png': imgA,
            'photos/2026/Japan Trip/Tokyo/shibuya.png': imgB,
            'Vacation & Café/São Paulo/shibuya.png': imgExisting,
            'Empty Placeholder/.gitkeep': Uint8List(0),
          },
        );

        final snap = ctx.container.read(libraryControllerProvider).value!;
        // .gitkeep is excluded from items
        expect(snap.items.length, 3);
        expect(find.text('Folders'), findsOneWidget);
        expect(find.text('Empty Placeholder'), findsOneWidget);
        expect(find.text('Tokyo'), findsOneWidget);

        // Filter by clicking Tokyo in desktop sidebar
        await tester.tap(find.text('Tokyo'));
        await tester.pumpAndSettle();
        expect(
          find.text('Folder: photos/2026/Japan Trip/Tokyo ×'),
          findsOneWidget,
        );
        expect(ctx.container.read(filteredLibraryItemsProvider).length, 1);

        // Clear filter
        await tester.tap(find.text('Folder: photos/2026/Japan Trip/Tokyo ×'));
        await tester.pumpAndSettle();
        expect(ctx.container.read(filteredLibraryItemsProvider).length, 3);

        // Move multiple items (root_photo.png + shibuya.png) into 'Vacation & Café/São Paulo'
        // where 'shibuya.png' already collides -> test Keep both!
        final itemRoot = snap.items.firstWhere(
          (m) => m.path == 'root_photo.png',
        );
        final itemTokyo = snap.items.firstWhere(
          (m) => m.path == 'photos/2026/Japan Trip/Tokyo/shibuya.png',
        );
        final origRootSha = itemRoot.blobSha;
        final origTokyoSha = itemTokyo.blobSha;

        ctx.container.read(selectedMediaIdsProvider.notifier).selectAll({
          itemRoot.id,
          itemTokyo.id,
        });
        await tester.pumpAndSettle();

        ctx.emu.requestLog.clear();
        await tester.tap(find.text('Move'));
        await tester.pumpAndSettle();

        // Real folder tree shows nested 'Tokyo', unicode 'São Paulo', 'Empty Placeholder', plus 'New folder'
        expect(find.text('New folder'), findsOneWidget);
        expect(find.text('São Paulo'), findsAtLeastNWidgets(1));

        await tester.ensureVisible(find.text('São Paulo').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('São Paulo').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Move files'));
        await tester.pumpAndSettle();

        // Collision dialog appears for shibuya.png
        expect(find.text('File name already exists in folder'), findsOneWidget);
        await tester.tap(find.text('Keep both'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        // Zero media blob uploads occurred during Move; single /git/trees & /git/commits!
        expect(
          ctx.emu.requestLog
              .where((r) => r.method == 'POST' && r.path.endsWith('/git/blobs'))
              .length,
          0,
        );
        expect(
          ctx.emu.requestLog
              .where(
                (r) => r.method == 'POST' && r.path.endsWith('/git/commits'),
              )
              .length,
          1,
        );

        final afterMove = ctx.container.read(libraryControllerProvider).value!;
        final movedRoot = afterMove.items.firstWhere(
          (m) => m.blobSha == origRootSha,
        );
        final movedTokyo = afterMove.items.firstWhere(
          (m) => m.blobSha == origTokyoSha,
        );
        expect(movedRoot.path, 'Vacation & Café/São Paulo/root_photo.png');
        expect(movedTokyo.path, 'Vacation & Café/São Paulo/shibuya (2).png');

        // Toast shows Undo + View commit on GitHub
        expect(find.text('Undo'), findsOneWidget);
        expect(find.text('View commit on GitHub'), findsAtLeastNWidgets(1));

        // Click Undo -> restores original paths via a new commit
        await tester.tap(find.text('Undo'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        final afterUndo = ctx.container.read(libraryControllerProvider).value!;
        expect(
          afterUndo.items.firstWhere((m) => m.blobSha == origRootSha).path,
          'root_photo.png',
        );
        expect(
          afterUndo.items.firstWhere((m) => m.blobSha == origTokyoSha).path,
          'photos/2026/Japan Trip/Tokyo/shibuya.png',
        );
      },
    );

    testWidgets('Never fails silently when editing is turned off', (
      tester,
    ) async {
      await pumpRealRepoApp(
        tester,
        size: const Size(1280, 800),
        files: {'root_photo.png': _samplePng},
        editingEnabled: false,
      );
      await tester.tap(find.text('No folders yet. Create one.'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Editing is turned off'), findsOneWidget);
      expect(find.text('Enable editing'), findsOneWidget);
    });

    testWidgets('Never fails silently when branch is protected', (
      tester,
    ) async {
      await pumpRealRepoApp(
        tester,
        size: const Size(1280, 800),
        files: {'root_photo.png': _samplePng},
        editingEnabled: true,
        protectedBranches: {'main'},
      );
      await tester.tap(find.text('No folders yet. Create one.'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'Protected Test');
      await tester.tap(find.text('Create folder'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('protected branch'), findsAtLeastNWidgets(1));
      expect(find.text('Review branch rules'), findsOneWidget);
    });
  });
}
