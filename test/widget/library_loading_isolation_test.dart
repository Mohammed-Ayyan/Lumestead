import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/app.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/composite_storage_provider.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/google_drive/google_drive_models.dart';
import 'package:lumestead/data/providers/google_drive/google_drive_storage_provider.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/design_system/components/lumestead_cards.dart';
import 'package:lumestead/design_system/components/lumestead_error_banner.dart';
import 'package:lumestead/design_system/components/lumestead_skeleton.dart';
import 'package:lumestead/design_system/components/lumestead_state_view.dart';
import 'package:lumestead/domain/models/media_item.dart';
import 'package:lumestead/features/library/library_screen.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';
import '../support/fake_video_player_engine.dart';

void main() {
  final validPng = Uint8List.fromList(const [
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

  RepositoryDescriptor driveRepo(String id, String email) =>
      RepositoryDescriptor(
        id: GoogleDriveStorageProvider.repoIdForAccount(id),
        owner: email,
        name: email,
        defaultBranch: 'drive',
        visibility: RepositoryVisibility.privateRepo,
        approxSizeBytes: 0,
      );

  MediaItem drivePhoto(String accountId, String email, String path) {
    final name = path.split('/').last;
    return MediaItem(
      id: 'gdrive:$accountId:$name',
      blobSha: 'blob_$accountId$name',
      path: path,
      fileName: name,
      title: name.split('.').first,
      mediaType: MediaType.image,
      width: 800,
      height: 600,
      sizeBytes: 2048,
      capturedAt: DateTime.utc(2026, 12, 10),
      providerId: 'google_drive',
      accountId: accountId,
      accountLabel: email,
    );
  }

  MediaItem githubPhoto(String name) => MediaItem(
    id: 'gh_$name',
    blobSha: 'sha_$name',
    path: 'photos/$name',
    fileName: name,
    title: name.split('.').first,
    mediaType: MediaType.image,
    width: 800,
    height: 600,
    sizeBytes: 1024,
    capturedAt: DateTime.utc(2026, 12, 11),
    providerId: 'github',
  );

  Future<void> pumpApp(
    WidgetTester tester, {
    required LumesteadLocalDatabase db,
    required StorageProvider storage,
    required AuthState authState,
    required List<GoogleAccountDescriptor> accounts,
    RepositoryDescriptor? initialRepo,
    bool keepSingle = false,
  }) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localDatabaseProvider.overrideWithValue(db),
          storageProvider.overrideWithValue(storage),
          onboardingCompletedProvider.overrideWith(
            () => OnboardingCompletedNotifier(true),
          ),
          if (initialRepo != null)
            selectedRepoOverrideProvider.overrideWith(
              () => _FixedSelectedRepo(initialRepo, single: keepSingle),
            ),
          if (initialRepo != null &&
              !CompositeStorageProvider.isUnifiedRepo(initialRepo) &&
              !GoogleDriveStorageProvider.isGoogleDriveRepo(initialRepo))
            selectedGitHubRepoProvider.overrideWith(
              () => _FixedGithubRepo(initialRepo),
            ),
          videoPlayerEngineFactoryProvider.overrideWithValue(
            () => FakeVideoPlayerEngine(),
          ),
          authControllerProvider.overrideWith(
            () => FakeAuthController(authState),
          ),
          googleAccountsProvider.overrideWith(
            () => _TestGoogleAccountsNotifier(accounts),
          ),
        ],
        child: const LumesteadApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    '1 & 4 & 8: GitHub + empty Drive Account 1 + populated Drive Account 2 exit skeletons, load only selected GitHub repo, and quota update does not restart loop',
    (tester) async {
      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const selectedGhRepo = RepositoryDescriptor(
        id: 'gh_selected',
        owner: 'Mohammed-Ayyan',
        name: 'lumestead-test-private',
        defaultBranch: 'main',
        visibility: RepositoryVisibility.privateRepo,
        approxSizeBytes: 1024,
      );
      const otherCodingRepo = RepositoryDescriptor(
        id: 'gh_coding',
        owner: 'Mohammed-Ayyan',
        name: 'HTML-CSS-JavaScript-100-Projects',
        defaultBranch: 'main',
        visibility: RepositoryVisibility.publicRepo,
        approxSizeBytes: 1024,
      );

      final loadedSources = <String>[];
      final fakeGh = _ScriptedStorage(
        repos: const [selectedGhRepo, otherCodingRepo],
        onLoad: (r) {
          loadedSources.add(r.fullName);
          return [githubPhoto('gh_only_photo.jpg')];
        },
        bytesBuilder: (_, _) async => validPng,
      );
      final accts = [
        GoogleAccountDescriptor(
          accountId: 'acct1',
          email: 'empty@gmail.com',
          displayName: 'Empty',
          createdAt: DateTime.utc(2026, 12, 1),
        ),
        GoogleAccountDescriptor(
          accountId: 'acct2',
          email: 'photos@gmail.com',
          displayName: 'Photos',
          createdAt: DateTime.utc(2026, 12, 2),
        ),
      ];
      final fakeDrive = _ScriptedDrive(
        accounts: accts,
        onLoad: (id) {
          loadedSources.add('gdrive:$id');
          if (id == 'acct1') return const [];
          return [
            drivePhoto('acct2', 'photos@gmail.com', 'Photos/p1.jpg'),
            drivePhoto('acct2', 'photos@gmail.com', 'Photos/p2.jpg'),
          ];
        },
        bytesBuilder: (_) async => validPng,
      );
      final composite = _ConfigurableComposite(
        fakeGithub: fakeGh,
        googleDrive: fakeDrive,
        preferredGithubRepoResolver: () => selectedGhRepo,
      );

      await pumpApp(
        tester,
        db: db,
        storage: composite,
        authState: const AuthState(
          status: AuthStatus.authenticated,
          accountLogin: 'Mohammed-Ayyan',
        ),
        accounts: accts,
        initialRepo: selectedGhRepo,
      );

      expect(find.byType(LumesteadSkeleton), findsNothing);
      expect(find.byType(LumesteadMediaTile), findsNWidgets(3));
      expect(loadedSources.contains(otherCodingRepo.fullName), isFalse);
      expect(
        loadedSources.where((s) => s == selectedGhRepo.fullName).length,
        1,
      );

      // Updating quota/status on GoogleAccountsNotifier must NOT re-trigger LibraryController reload!
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LibraryScreen)),
      );
      await container
          .read(googleAccountsProvider.notifier)
          .updateAccountQuota(
            'acct2',
            const DriveQuotaInfo(usedBytes: 500, limitBytes: 15000),
            GoogleAccountStatus.connected,
          );
      await tester.pump();
      expect(find.byType(LumesteadSkeleton), findsNothing);
      expect(loadedSources.where((s) => s == 'gdrive:acct2').length, 1);
    },
  );

  testWidgets(
    '2 & 3: Google Drive media renders even if GitHub fails or is unauthenticated, and one failing Drive account does not block another',
    (tester) async {
      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const selectedGhRepo = RepositoryDescriptor(
        id: 'gh_selected',
        owner: 'Mohammed-Ayyan',
        name: 'lumestead-test-private',
        defaultBranch: 'main',
        visibility: RepositoryVisibility.privateRepo,
        approxSizeBytes: 1024,
      );
      final accts = [
        GoogleAccountDescriptor(
          accountId: 'acct1',
          email: 'broken@gmail.com',
          displayName: 'Broken',
          createdAt: DateTime.utc(2026, 12, 1),
        ),
        GoogleAccountDescriptor(
          accountId: 'acct2',
          email: 'working@gmail.com',
          displayName: 'Working',
          createdAt: DateTime.utc(2026, 12, 2),
        ),
      ];
      final fakeGh = _ScriptedStorage(
        repos: const [selectedGhRepo],
        onLoad: (_) => throw GitHubAuthRequiredException('GitHub expired'),
        bytesBuilder: (_, _) async => validPng,
      );
      final fakeDrive = _ScriptedDrive(
        accounts: accts,
        onLoad: (id) {
          if (id == 'acct1') {
            throw const GoogleDriveStorageException(
              'Drive account 1 token expired',
              statusCode: 401,
              accountId: 'acct1',
            );
          }
          return [drivePhoto('acct2', 'working@gmail.com', 'Photos/ok.jpg')];
        },
        bytesBuilder: (_) async => validPng,
      );
      final composite = _ConfigurableComposite(
        fakeGithub: fakeGh,
        googleDrive: fakeDrive,
        preferredGithubRepoResolver: () => selectedGhRepo,
      );

      await pumpApp(
        tester,
        db: db,
        storage: composite,
        // Even with unauthenticated/failed GitHub state, Drive still renders!
        authState: const AuthState.unauthenticated(),
        accounts: accts,
        initialRepo: CompositeStorageProvider.unifiedDescriptor,
      );

      expect(find.byType(LumesteadSkeleton), findsNothing);
      expect(find.byType(LumesteadMediaTile), findsOneWidget);
      expect(find.textContaining('broken@gmail.com'), findsWidgets);
    },
  );

  testWidgets(
    '5: Library exits skeleton into LumesteadErrorBanner on total failure and recovers cleanly on Refresh',
    (tester) async {
      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final accts = [
        GoogleAccountDescriptor(
          accountId: 'acct2',
          email: 'working@gmail.com',
          displayName: 'Working',
          createdAt: DateTime.utc(2026, 12, 2),
        ),
      ];
      var shouldFail = true;
      final fakeGh = _ScriptedStorage(
        repos: const [],
        onLoad: (_) => const [],
        bytesBuilder: (_, _) async => validPng,
      );
      final fakeDrive = _ScriptedDrive(
        accounts: accts,
        onLoad: (_) {
          if (shouldFail) {
            throw const GoogleDriveStorageException(
              'Temporary Drive outage',
              statusCode: 503,
              accountId: 'acct2',
            );
          }
          return [drivePhoto('acct2', 'working@gmail.com', 'Photos/back.jpg')];
        },
        bytesBuilder: (_) async => validPng,
      );
      final composite = _ConfigurableComposite(
        fakeGithub: fakeGh,
        googleDrive: fakeDrive,
        includeGithub: false,
      );

      await pumpApp(
        tester,
        db: db,
        storage: composite,
        authState: const AuthState.unauthenticated(),
        accounts: accts,
        initialRepo: driveRepo('acct2', 'working@gmail.com'),
      );

      expect(find.byType(LumesteadSkeleton), findsNothing);
      expect(find.byType(LumesteadErrorBanner), findsOneWidget);

      shouldFail = false;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LibraryScreen)),
      );
      await container.read(libraryControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();

      expect(find.byType(LumesteadErrorBanner), findsNothing);
      expect(find.byType(LumesteadMediaTile), findsOneWidget);
    },
  );

  testWidgets(
    '6: Empty Google Drive account displays clean empty state instead of skeleton placeholders',
    (tester) async {
      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final accts = [
        GoogleAccountDescriptor(
          accountId: 'acct1',
          email: 'empty@gmail.com',
          displayName: 'Empty',
          createdAt: DateTime.utc(2026, 12, 1),
        ),
      ];
      final fakeGh = _ScriptedStorage(
        repos: const [],
        onLoad: (_) => const [],
        bytesBuilder: (_, _) async => validPng,
      );
      final fakeDrive = _ScriptedDrive(
        accounts: accts,
        onLoad: (_) => const [],
        bytesBuilder: (_) async => validPng,
      );
      final composite = _ConfigurableComposite(
        fakeGithub: fakeGh,
        googleDrive: fakeDrive,
        includeGithub: false,
      );

      await pumpApp(
        tester,
        db: db,
        storage: composite,
        authState: const AuthState.unauthenticated(),
        accounts: accts,
        initialRepo: driveRepo('acct1', 'empty@gmail.com'),
      );

      expect(find.byType(LumesteadSkeleton), findsNothing);
      expect(find.byType(LumesteadStateView), findsOneWidget);
      expect(find.text('No photos or videos yet'), findsOneWidget);
    },
  );

  testWidgets(
    '7: Thumbnail fetch failure does not block rendering of other media tiles in the grid',
    (tester) async {
      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final accts = [
        GoogleAccountDescriptor(
          accountId: 'acct2',
          email: 'working@gmail.com',
          displayName: 'Working',
          createdAt: DateTime.utc(2026, 12, 2),
        ),
      ];
      final fakeGh = _ScriptedStorage(
        repos: const [],
        onLoad: (_) => const [],
        bytesBuilder: (_, _) async => validPng,
      );
      final fakeDrive = _ScriptedDrive(
        accounts: accts,
        onLoad: (_) => [
          drivePhoto('acct2', 'working@gmail.com', 'Photos/broken_thumb.jpg'),
          drivePhoto('acct2', 'working@gmail.com', 'Photos/good_thumb.jpg'),
        ],
        bytesBuilder: (item) async {
          if (item.fileName == 'broken_thumb.jpg') {
            throw const GoogleDriveStorageException(
              'Thumbnail 403',
              statusCode: 403,
            );
          }
          return validPng;
        },
      );
      final composite = _ConfigurableComposite(
        fakeGithub: fakeGh,
        googleDrive: fakeDrive,
        includeGithub: false,
      );

      await pumpApp(
        tester,
        db: db,
        storage: composite,
        authState: const AuthState.unauthenticated(),
        accounts: accts,
        initialRepo: driveRepo('acct2', 'working@gmail.com'),
      );

      expect(find.byType(LumesteadSkeleton), findsNothing);
      expect(find.byType(LumesteadMediaTile), findsNWidgets(2));
      expect(find.text('JPG'), findsOneWidget);
    },
  );
}

class _FixedSelectedRepo extends SelectedRepoNotifier {
  _FixedSelectedRepo(this._repo, {this.single = false});
  final RepositoryDescriptor _repo;
  final bool single;

  @override
  bool get explicitSingleSource => single;

  @override
  RepositoryDescriptor? build() => _repo;
}

class _FixedGithubRepo extends SelectedGitHubRepoNotifier {
  _FixedGithubRepo(this._repo);
  final RepositoryDescriptor _repo;

  @override
  RepositoryDescriptor? build() => _repo;
}

class _TestGoogleAccountsNotifier extends GoogleAccountsNotifier {
  _TestGoogleAccountsNotifier(this._initial);
  final List<GoogleAccountDescriptor> _initial;

  @override
  List<GoogleAccountDescriptor> build() => _initial;
}

class _NoopTransport implements GitHubHttpTransport {
  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    required Map<String, String> headers,
    Object? body,
  }) async => HttpResponseData(
    statusCode: 200,
    bodyBytes: Uint8List.fromList(utf8.encode('{}')),
  );
}

class _ScriptedStorage extends FakeStorageProvider {
  _ScriptedStorage({
    required this.repos,
    required this.onLoad,
    required this.bytesBuilder,
  });

  final List<RepositoryDescriptor> repos;
  final List<MediaItem> Function(RepositoryDescriptor repo) onLoad;
  final Future<Uint8List> Function(RepositoryDescriptor repo, MediaItem item)
  bytesBuilder;

  @override
  Future<List<RepositoryDescriptor>> listRepositories() async => repos;

  @override
  Future<List<BranchDescriptor>> listBranches(
    RepositoryDescriptor repo,
  ) async => const [
    BranchDescriptor(name: 'main', headCommitSha: 'abc123', isDefault: true),
  ];

  @override
  Future<LibrarySnapshot> loadLibrary({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    String mediaRootPath = '',
  }) async {
    return LibrarySnapshot(
      repository: repo,
      branch: branch,
      items: onLoad(repo),
      albums: const [],
      syncedAt: DateTime.utc(2026, 12, 12),
    );
  }

  @override
  Future<Uint8List> fetchMediaBytes({
    required RepositoryDescriptor repo,
    required MediaItem item,
    ThumbnailSize? preferredSize,
  }) => bytesBuilder(repo, item);
}

class _ScriptedDrive extends GoogleDriveStorageProvider {
  _ScriptedDrive({
    required this.accounts,
    required this.onLoad,
    required this.bytesBuilder,
  }) : super(
         transport: _NoopTransport(),
         tokenProvider: (id, {forceRefresh = false}) async => 'tok_$id',
         accountsLoader: () async => accounts,
       );

  final List<GoogleAccountDescriptor> accounts;
  final List<MediaItem> Function(String accountId) onLoad;
  final Future<Uint8List> Function(MediaItem item) bytesBuilder;

  @override
  Future<List<RepositoryDescriptor>> listRepositories() async => [
    for (final a in accounts)
      RepositoryDescriptor(
        id: GoogleDriveStorageProvider.repoIdForAccount(a.accountId),
        owner: a.email,
        name: a.effectiveName,
        defaultBranch: 'drive',
        visibility: RepositoryVisibility.privateRepo,
        approxSizeBytes: 0,
      ),
  ];

  @override
  Future<LibrarySnapshot> loadLibrary({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    String mediaRootPath = '',
  }) async {
    final id = GoogleDriveStorageProvider.accountIdFromRepo(repo);
    return LibrarySnapshot(
      repository: repo,
      branch: branch,
      items: onLoad(id),
      albums: const [],
      syncedAt: DateTime.utc(2026, 12, 12),
    );
  }

  @override
  Future<Uint8List> fetchMediaBytes({
    required RepositoryDescriptor repo,
    required MediaItem item,
    ThumbnailSize? preferredSize,
  }) => bytesBuilder(item);
}

class _ConfigurableComposite extends CompositeStorageProvider {
  _ConfigurableComposite({
    required this.fakeGithub,
    required super.googleDrive,
    super.includeGithub,
    super.preferredGithubRepoResolver,
  }) : super(
         github: GitHubStorageProvider(
           transport: _NoopTransport(),
           tokenProvider: () async => 'gh_tok',
         ),
       );

  final _ScriptedStorage fakeGithub;

  @override
  StorageProvider providerForRepo(RepositoryDescriptor repo) =>
      GoogleDriveStorageProvider.isGoogleDriveRepo(repo)
      ? googleDrive
      : fakeGithub;

  @override
  Future<List<RepositoryDescriptor>> listRepositories() async => [
    ...await fakeGithub.listRepositories(),
    ...await googleDrive.listRepositories(),
  ];

  @override
  Future<Uint8List> fetchMediaBytes({
    required RepositoryDescriptor repo,
    required MediaItem item,
    ThumbnailSize? preferredSize,
  }) {
    if (item.isGoogleDrive) {
      return googleDrive.fetchMediaBytes(
        repo: repo,
        item: item,
        preferredSize: preferredSize,
      );
    }
    return fakeGithub.fetchMediaBytes(
      repo: repo,
      item: item,
      preferredSize: preferredSize,
    );
  }
}
