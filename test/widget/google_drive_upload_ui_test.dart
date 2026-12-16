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
import 'package:lumestead/domain/models/media_item.dart';
import 'package:lumestead/features/library/library_screen.dart';
import 'package:lumestead/platform/file_transfer/file_transfer_adapter.dart';

import '../support/fake_auth_controller.dart';
import '../support/fake_storage_provider.dart';
import '../support/fake_video_player_engine.dart';

class _TestGoogleAccounts extends GoogleAccountsNotifier {
  _TestGoogleAccounts(this._initial);
  final List<GoogleAccountDescriptor> _initial;

  @override
  List<GoogleAccountDescriptor> build() => _initial;

  @override
  Future<void> restoreAccounts() async {}
}

class _FixedMgmtAuth extends ManagementAuthController {
  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.authenticated, accountLogin: 'alice');

  @override
  Future<void> restoreNativeSession() async {}

  @override
  Future<String?> getAccessToken() async => 'mgmt_tok';
}

class _FakeFileTransfer implements FileTransferAdapter {
  _FakeFileTransfer(this.candidates);
  final List<PickedMediaCandidate> candidates;

  @override
  Future<PickedMediaCandidate?> candidateFromPath(String path) async => null;

  @override
  Future<List<PickedMediaCandidate>> pickMediaFiles() async => candidates;

  @override
  Future<bool> saveOriginalFile({
    required String suggestedFileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  }) async => true;

  @override
  Future<bool> shareMedia({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? text,
  }) async => true;
}

void main() {
  testWidgets(
    'UploadSheet detects >100 MB video for GitHub, preserves GitHub untouched, and offers Google Drive routing',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final fakeStorage = FakeStorageProvider();

      final oversizedCandidate = PickedMediaCandidate(
        fileName: 'holiday_4k.mp4',
        sizeBytes: 120 * 1024 * 1024, // 120 MB > GitHub 100 MB limit
        readBytes: () async => Uint8List.fromList([0, 0, 0, 0x18]),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localDatabaseProvider.overrideWithValue(db),
            storageProvider.overrideWithValue(fakeStorage),
            onboardingCompletedProvider.overrideWith(
              () => OnboardingCompletedNotifier(true),
            ),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => FakeVideoPlayerEngine(),
            ),
            fileTransferAdapterProvider.overrideWithValue(
              _FakeFileTransfer([oversizedCandidate]),
            ),
            authControllerProvider.overrideWith(
              () => FakeAuthController(
                const AuthState(
                  status: AuthStatus.authenticated,
                  accountLogin: 'alice',
                ),
              ),
            ),
            managementAuthControllerProvider.overrideWith(_FixedMgmtAuth.new),
            googleAccountsProvider.overrideWith(
              () => _TestGoogleAccounts([
                GoogleAccountDescriptor(
                  accountId: 'sub_1',
                  email: 'drive.user@gmail.com',
                  displayName: 'Drive User',
                  createdAt: DateTime.utc(2026, 12, 1),
                ),
              ]),
            ),
          ],
          child: const LumesteadApp(),
        ),
      );

      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byType(LibraryScreen).evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();

      await tester.tap(find.text('Upload'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Select photos & videos'));
      await tester.pumpAndSettle();

      expect(find.text("File exceeds GitHub's 100 MB limit"), findsOneWidget);
      expect(find.text('drive.user@gmail.com'), findsOneWidget);
      expect(find.text('Upload to Google Drive'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Unified library loads Google Drive Photos alongside GitHub even when a GitHub repo was previously selected',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final fakeGh = FakeStorageProvider();
      final ghRepo = (await fakeGh.listRepositories()).first;

      final fakeDrive = _FakeDriveProvider(
        accounts: [
          GoogleAccountDescriptor(
            accountId: 'acct_a',
            email: 'a@gmail.com',
            displayName: 'Account A',
            createdAt: DateTime.utc(2026, 12, 1),
          ),
          GoogleAccountDescriptor(
            accountId: 'acct_b',
            email: 'b@gmail.com',
            displayName: 'Account B',
            createdAt: DateTime.utc(2026, 12, 2),
          ),
        ],
      );

      final composite = _TestCompositeProvider(
        fakeGithub: fakeGh,
        googleDrive: fakeDrive,
        preferredGhRepo: ghRepo,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localDatabaseProvider.overrideWithValue(db),
            storageProvider.overrideWithValue(composite),
            onboardingCompletedProvider.overrideWith(
              () => OnboardingCompletedNotifier(true),
            ),
            // Simulate existing persisted GitHub selection before Google accounts were connected!
            selectedRepoOverrideProvider.overrideWith(
              () => _InitialSelectedRepo(ghRepo),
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
            googleAccountsProvider.overrideWith(
              () => _TestGoogleAccounts(fakeDrive.accounts),
            ),
          ],
          child: const LumesteadApp(),
        ),
      );

      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byType(LibraryScreen).evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();

      // Both GitHub and Google Drive Photos items are visible in the unified library
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LibraryScreen)),
      );
      final items = container.read(filteredLibraryItemsProvider);
      expect(items.any((m) => !m.isGoogleDrive), isTrue);
      expect(
        items.any(
          (m) => m.isGoogleDrive && m.path == 'Photos/drive_photo_1.jpg',
        ),
        isTrue,
      );
      expect(
        items.any((m) => m.isGoogleDrive && m.accountId == 'acct_b'),
        isTrue,
      );

      // Filter to Account A only by tapping the UI chip
      await tester.tap(find.text('Drive · a@gmail.com'));
      await tester.pumpAndSettle();
      final onlyA = container.read(filteredLibraryItemsProvider);
      expect(onlyA.every((m) => m.accountId == 'acct_a'), isTrue);
      expect(onlyA.length, 2);

      // Filter back to All Sources by tapping the UI chip
      await tester.tap(find.text('All Sources'));
      await tester.pumpAndSettle();
      expect(container.read(filteredLibraryItemsProvider).length, items.length);
    },
  );
}

class _InitialSelectedRepo extends SelectedRepoNotifier {
  _InitialSelectedRepo(this._repo);
  final RepositoryDescriptor _repo;

  @override
  RepositoryDescriptor? build() => _repo;
}

class _FakeDriveProvider extends GoogleDriveStorageProvider {
  _FakeDriveProvider({required this.accounts})
    : super(
        transport: _NoopTransport(),
        tokenProvider: (id, {forceRefresh = false}) async => 'tok_$id',
        accountsLoader: () async => accounts,
      );

  final List<GoogleAccountDescriptor> accounts;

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
    final acctId = GoogleDriveStorageProvider.accountIdFromRepo(repo);
    final items = acctId == 'acct_a'
        ? [
            MediaItem(
              id: 'gdrive:acct_a:f1',
              blobSha: 'f1',
              path: 'Photos/drive_photo_1.jpg',
              fileName: 'drive_photo_1.jpg',
              title: 'drive_photo_1',
              mediaType: MediaType.image,
              width: 800,
              height: 600,
              sizeBytes: 1024,
              capturedAt: DateTime.utc(2026, 12, 10),
              providerId: 'google_drive',
              accountId: 'acct_a',
              accountLabel: 'a@gmail.com',
            ),
            MediaItem(
              id: 'gdrive:acct_a:f2',
              blobSha: 'f2',
              path: 'Photos/drive_photo_2.jpg',
              fileName: 'drive_photo_2.jpg',
              title: 'drive_photo_2',
              mediaType: MediaType.image,
              width: 800,
              height: 600,
              sizeBytes: 2048,
              capturedAt: DateTime.utc(2026, 12, 11),
              providerId: 'google_drive',
              accountId: 'acct_a',
              accountLabel: 'a@gmail.com',
            ),
          ]
        : [
            MediaItem(
              id: 'gdrive:acct_b:f3',
              blobSha: 'f3',
              path: 'clip.mp4',
              fileName: 'clip.mp4',
              title: 'clip',
              mediaType: MediaType.video,
              width: 1920,
              height: 1080,
              sizeBytes: 4096,
              capturedAt: DateTime.utc(2026, 12, 9),
              providerId: 'google_drive',
              accountId: 'acct_b',
              accountLabel: 'b@gmail.com',
            ),
          ];
    return LibrarySnapshot(
      repository: repo,
      branch: branch,
      items: items,
      albums: const [],
      syncedAt: DateTime.utc(2026, 12, 12),
    );
  }
}

class _TestCompositeProvider extends CompositeStorageProvider {
  _TestCompositeProvider({
    required this.fakeGithub,
    required super.googleDrive,
    required RepositoryDescriptor preferredGhRepo,
  }) : super(
         github: GitHubStorageProvider(
           transport: _NoopTransport(),
           tokenProvider: () async => 'gh_tok',
         ),
         preferredGithubRepoResolver: () => preferredGhRepo,
       );

  final FakeStorageProvider fakeGithub;

  @override
  StorageProvider providerForRepo(RepositoryDescriptor repo) =>
      GoogleDriveStorageProvider.isGoogleDriveRepo(repo)
      ? googleDrive
      : fakeGithub;

  @override
  Future<List<RepositoryDescriptor>> listRepositories() async {
    return [
      ...await fakeGithub.listRepositories(),
      ...await googleDrive.listRepositories(),
    ];
  }

  @override
  Future<Uint8List> fetchMediaBytes({
    required RepositoryDescriptor repo,
    required MediaItem item,
    ThumbnailSize? preferredSize,
  }) async {
    return Uint8List.fromList([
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
  }
}

class _NoopTransport implements GitHubHttpTransport {
  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    required Map<String, String> headers,
    Object? body,
  }) async => HttpResponseData(statusCode: 200, bodyBytes: Uint8List(0));
}
