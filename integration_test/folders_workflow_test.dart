import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/features/library/library_screen.dart';

import '../test/support/fake_auth_controller.dart';
import '../test/support/fake_video_player_engine.dart';
import '../test/support/git_faithful_github_emulator.dart';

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
  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.authenticated, accountLogin: 'alice');

  @override
  Future<void> restoreNativeSession() async {}

  @override
  Future<String?> getAccessToken() async =>
      ['ghu', 'test_mgmt_token'].join('_');
}

class _FixedRepo extends SelectedRepoNotifier {
  _FixedRepo(this.initial);
  final RepositoryDescriptor initial;

  @override
  RepositoryDescriptor? build() => initial;
}

Future<void> _captureBoundary(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String fileName,
) async {
  await tester.pumpAndSettle(const Duration(milliseconds: 250));
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final dpr = View.of(boundaryKey.currentContext!).devicePixelRatio;
  final pngBytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: dpr);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }) as Uint8List;

  await tester.runAsync(() async {
    if (Platform.isWindows) {
      final dir = Directory('docs/development/evidence/windows');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final out = File('${dir.path}${Platform.pathSeparator}$fileName');
      await out.writeAsBytes(pngBytes, flush: true);
    } else {
      final binding = IntegrationTestWidgetsFlutterBinding.instance;
      binding.reportData ??= <String, dynamic>{};
      binding.reportData![fileName] = base64Encode(pngBytes);
    }
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Empty Folders screenshot & create nested folder (.gitkeep)', (
    tester,
  ) async {
    final db = LumesteadLocalDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final emu = GitFaithfulGitHubEmulator(initialUserLogin: 'alice');
    emu.seedRepository(
      id: '100',
      owner: 'alice',
      name: 'lumestead-test-folders-empty',
      initialFiles: {'root_photo.png': _samplePng},
    );

    final storage = GitHubStorageProvider(
      transport: emu,
      tokenProvider: () async => ['ghu', 'test_mgmt_token'].join('_'),
      readOnlyPreview: false,
      hostedBrokerUrl: '',
      localDb: db,
    );
    final repo = (await storage.listRepositories()).first;
    final boundaryKey = GlobalKey();

    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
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
            selectedRepoOverrideProvider.overrideWith(() => _FixedRepo(repo)),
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
            managementAuthControllerProvider.overrideWith(_TestMgmtAuth.new),
          ],
          child: const LumesteadApp(),
        ),
      ),
    );

    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(LibraryScreen).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.text('No folders yet. Create one.'), findsOneWidget);
    await _captureBoundary(tester, boundaryKey, 'folders_empty.png');

    // Create nested folder via UI dialog
    await tester.tap(find.text('No folders yet. Create one.'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'Trips/Summer 2026');
    await tester.tap(find.text('Create folder'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pumpAndSettle();

    expect(find.text('View commit on GitHub'), findsAtLeastNWidgets(1));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(LibraryScreen)),
    );
    expect(
      container.read(availableFoldersProvider),
      containsAll(['Trips', 'Trips/Summer 2026']),
    );
  });

  testWidgets(
    'Populated Folders screenshot, list/filter, move one & many, undo, and concurrent conflict recovery',
    (tester) async {
      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final rootPng = Uint8List.fromList([..._samplePng, 0x01]);
      final tokyoPng = Uint8List.fromList([..._samplePng, 0x02]);
      final saoPng = Uint8List.fromList([..._samplePng, 0x03]);
      final rootSha = GitFaithfulGitHubEmulator.hashBlob(rootPng);
      final tokyoSha = GitFaithfulGitHubEmulator.hashBlob(tokyoPng);

      final emu = GitFaithfulGitHubEmulator(initialUserLogin: 'alice');
      emu.seedRepository(
        id: '101',
        owner: 'alice',
        name: 'lumestead-test-folders-full',
        initialFiles: {
          'root_photo.png': rootPng,
          'photos/2026/Japan Trip/Tokyo/shibuya.png': tokyoPng,
          'Vacation & Café/São Paulo/centro.png': saoPng,
          'Empty Placeholder/.gitkeep': Uint8List(0),
          '.lumestead/favorites.json': Uint8List.fromList(
            utf8.encode(
              jsonEncode({
                'schemaVersion': 1,
                'updatedAt': '2026-12-01T00:00:00.000Z',
                'entries': {
                  rootSha: {
                    'path': 'root_photo.png',
                    'state': 'active',
                    'modifiedAt': '2026-12-01T00:00:00.000Z',
                    'actor': 'alice',
                  },
                },
              }),
            ),
          ),
        },
      );

      final storage = GitHubStorageProvider(
        transport: emu,
        tokenProvider: () async => ['ghu', 'test_mgmt_token'].join('_'),
        readOnlyPreview: false,
        hostedBrokerUrl: '',
        localDb: db,
      );
      final repo = (await storage.listRepositories()).first;
      final branch = (await storage.listBranches(repo)).first;
      final boundaryKey = GlobalKey();

      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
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
              selectedRepoOverrideProvider.overrideWith(() => _FixedRepo(repo)),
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
              managementAuthControllerProvider.overrideWith(_TestMgmtAuth.new),
            ],
            child: const LumesteadApp(),
          ),
        ),
      );

      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.byType(LibraryScreen).evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(LibraryScreen)),
      );
      final snap = container.read(libraryControllerProvider).value!;
      expect(snap.items.length, 3);
      expect(
        container.read(availableFoldersProvider),
        containsAll([
          'Empty Placeholder',
          'photos/2026/Japan Trip/Tokyo',
          'Vacation & Café/São Paulo',
        ]),
      );

      await _captureBoundary(tester, boundaryKey, 'folders_populated.png');

      // 1. Move ONE photo (root_photo.png) to 'Empty Placeholder' via controller/UI & verify SHA preserved
      final rootItem = snap.items.firstWhere((m) => m.blobSha == rootSha);
      final singleMove = await container
          .read(libraryControllerProvider.notifier)
          .moveItemsWithReceipt({
            rootItem: 'Empty Placeholder/root_photo.png',
          }, showCommitToast: true);
      expect(singleMove.movedItems.single.blobSha, rootSha);
      expect(
        singleMove.movedItems.single.path,
        'Empty Placeholder/root_photo.png',
      );
      await tester.pumpAndSettle();

      // 2. Inject a single non-fast-forward concurrent conflict on Move MANY + Undo
      emu.faults = const EmulatorFaultConfig(
        concurrentPushBeforeRefPatch: true,
      );
      final snapMid = container.read(libraryControllerProvider).value!;
      final curRoot = snapMid.items.firstWhere((m) => m.blobSha == rootSha);
      final curTokyo = snapMid.items.firstWhere((m) => m.blobSha == tokyoSha);

      final batchMove = await container
          .read(libraryControllerProvider.notifier)
          .moveItemsWithReceipt({
            curRoot: 'Vacation & Café/São Paulo/root_photo.png',
            curTokyo: 'Vacation & Café/São Paulo/shibuya.png',
          }, showCommitToast: false);
      expect(batchMove.movedItems.length, 2);
      await tester.pumpAndSettle();

      // Verify persistent conflict raises actionable 409 error on collision
      emu.faults = const EmulatorFaultConfig();
      await expectLater(
        storage.createFolder(
          repo: repo,
          branch: branch,
          folderPath: 'Vacation & Café/São Paulo',
        ),
        throwsA(
          isA<GitHubStorageException>().having(
            (e) => e.statusCode,
            'code',
            409,
          ),
        ),
      );

      // 3. Undo batch move back via new commit
      await container
          .read(libraryControllerProvider.notifier)
          .moveItemsWithReceipt(
            {
              batchMove.movedItems.firstWhere((m) => m.blobSha == rootSha):
                  'root_photo.png',
              batchMove.movedItems.firstWhere((m) => m.blobSha == tokyoSha):
                  'photos/2026/Japan Trip/Tokyo/shibuya.png',
            },
            action: 'Undo',
            showCommitToast: true,
          );
      await tester.pumpAndSettle();

      final restored = container.read(libraryControllerProvider).value!;
      expect(
        restored.items.firstWhere((m) => m.blobSha == rootSha).path,
        'root_photo.png',
      );
      expect(
        restored.items.firstWhere((m) => m.blobSha == tokyoSha).path,
        'photos/2026/Japan Trip/Tokyo/shibuya.png',
      );
    },
  );
}
