import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/core/config/app_config.dart';
import 'package:lumestead/core/security/media_validator.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/data/providers/google_drive/google_drive_models.dart';
import 'package:lumestead/data/providers/google_drive/google_drive_storage_provider.dart';
import 'package:lumestead/data/providers/google_drive/google_oauth_service.dart';
import 'package:lumestead/data/providers/storage_provider.dart';
import 'package:lumestead/platform/secure_storage/secure_storage_adapter.dart';
import 'package:lumestead/platform/thumb_cache/thumb_cache_mem.dart';

class _MemSecureStorage implements SecureStorageAdapter {
  final Map<String, String> _store = {};

  @override
  Future<void> delete({required String key}) async => _store.remove(key);

  @override
  Future<void> deleteAll() async => _store.clear();

  @override
  Future<String?> read({required String key}) async => _store[key];

  @override
  Future<void> write({required String key, required String value}) async =>
      _store[key] = value;

  Map<String, String> get rawEntries => Map.unmodifiable(_store);
}

class _MockGoogleTransport implements GitHubHttpTransport {
  final List<
    ({String method, Uri url, Map<String, String> headers, Object? body})
  >
  requests = [];

  Future<HttpResponseData> Function(
    String method,
    Uri url,
    Map<String, String> headers,
    Object? body,
  )?
  handler;

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    required Map<String, String> headers,
    Object? body,
  }) async {
    requests.add((method: method, url: url, headers: headers, body: body));
    if (handler != null) {
      return handler!(method, url, headers, body);
    }
    return HttpResponseData(
      statusCode: 200,
      headers: const {},
      bodyBytes: Uint8List(0),
    );
  }
}

void main() {
  test('Multi-account Google OAuth PKCE stores isolated tokens, supports refresh, and handles cancellation', () async {
    final storage = _MemSecureStorage();
    final transport = _MockGoogleTransport();
    var currentUser = 'alice';

    transport.handler = (method, url, headers, body) async {
      if (url.toString() == 'https://oauth2.googleapis.com/token') {
        final b = body as String? ?? '';
        if (b.contains('grant_type=refresh_token')) {
          return HttpResponseData(
            statusCode: 200,
            headers: const {},
            bodyBytes: utf8.encode(
              jsonEncode({
                'access_token': 'refreshed_access_$currentUser',
                'expires_in': 3600,
              }),
            ),
          );
        }
        return HttpResponseData(
          statusCode: 200,
          headers: const {},
          bodyBytes: utf8.encode(
            jsonEncode({
              'access_token': 'access_$currentUser',
              'refresh_token': 'refresh_$currentUser',
              'expires_in': 3600,
            }),
          ),
        );
      }
      if (url.toString() ==
          'https://openidconnect.googleapis.com/v1/userinfo') {
        final auth = headers['Authorization'] ?? '';
        final who = auth.contains('bob') ? 'bob' : 'alice';
        return HttpResponseData(
          statusCode: 200,
          headers: const {},
          bodyBytes: utf8.encode(
            jsonEncode({
              'sub': 'sub_$who',
              'email': '$who@example.com',
              'name': '${who.toUpperCase()} User',
            }),
          ),
        );
      }
      return HttpResponseData(
        statusCode: 200,
        headers: const {},
        bodyBytes: Uint8List(0),
      );
    };

    final oauth = GoogleOAuthService(
      transport: transport,
      secureStorage: storage,
      windowsClientId: 'win-client-123.apps.googleusercontent.com',
      androidClientId: 'android-client-123.apps.googleusercontent.com',
      interactiveAuthorize:
          ({
            required buildAuthUri,
            required androidRedirectScheme,
            required expectedState,
          }) async {
            final authUri = buildAuthUri(
              'http://127.0.0.1:41234/oauth2redirect',
            );
            expect(authUri.queryParameters['code_challenge_method'], 'S256');
            expect(
              authUri.queryParameters['scope'],
              contains('https://www.googleapis.com/auth/drive'),
            );
            if (currentUser == 'cancel') {
              return Uri.parse(
                'http://127.0.0.1:41234/oauth2redirect?error=access_denied&state=$expectedState',
              );
            }
            return Uri.parse(
              'http://127.0.0.1:41234/oauth2redirect?code=code_$currentUser&state=$expectedState',
            );
          },
    );

    final resAlice = await oauth.authorizeNewAccount();
    currentUser = 'bob';
    final resBob = await oauth.authorizeNewAccount();

    expect(resAlice.account.email, 'alice@example.com');
    expect(resBob.account.email, 'bob@example.com');
    expect(storage.rawEntries.length, 2);
    expect((await oauth.loadTokens('sub_alice'))?.accessToken, 'access_alice');
    expect((await oauth.loadTokens('sub_bob'))?.accessToken, 'access_bob');

    // Token refresh keeps accounts isolated
    currentUser = 'alice';
    final refreshed = await oauth.refreshTokens('sub_alice');
    expect(refreshed.accessToken, 'refreshed_access_alice');
    expect((await oauth.loadTokens('sub_bob'))?.accessToken, 'access_bob');

    // Disconnect Alice only
    await oauth.disconnectAccount('sub_alice');
    expect(await oauth.loadTokens('sub_alice'), isNull);
    expect(await oauth.loadTokens('sub_bob'), isNotNull);

    // OAuth cancellation throws GoogleOAuthCancelledException
    currentUser = 'cancel';
    await expectLater(
      oauth.authorizeNewAccount(),
      throwsA(isA<GoogleOAuthCancelledException>()),
    );
  });

  test('GoogleDriveStorageProvider supports pagination, folder hierarchy, thumbnails, resumable uploads, duplicates, rename, move, delete/undo, and quota errors', () async {
    final db = LumesteadLocalDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final transport = _MockGoogleTransport();
    final accounts = [
      GoogleAccountDescriptor(
        accountId: 'sub_alice',
        email: 'alice@example.com',
        displayName: 'Alice',
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    ];

    var retryInjected = false;
    var quotaExhaustedMode = false;
    var duplicateCheckHits = 0;

    transport.handler = (method, url, headers, body) async {
      final s = url.toString();
      if (s.contains('/about?')) {
        return HttpResponseData(
          statusCode: 200,
          headers: const {},
          bodyBytes: utf8.encode(
            jsonEncode({
              'storageQuota': {
                'usage': '5000000000',
                'limit': '16106127360',
                'usageInDrive': '3000000000',
                'usageInDriveTrash': '0',
              },
            }),
          ),
        );
      }
      if (method == 'GET' && s.contains('/drive/v3/files?')) {
        // Folder lookup or duplicate check
        if (url.queryParameters['q']?.contains("name = 'dup.jpg'") ?? false) {
          duplicateCheckHits++;
          return HttpResponseData(
            statusCode: 200,
            headers: const {},
            bodyBytes: utf8.encode(
              jsonEncode({
                'files': [
                  {'id': 'existing_dup', 'name': 'dup.jpg', 'size': '4'},
                ],
              }),
            ),
          );
        }
        if (url.queryParameters['q']?.contains(
              'mimeType = \'application/vnd.google-apps.folder\' and trashed',
            ) ??
            false) {
          return HttpResponseData(
            statusCode: 200,
            headers: const {},
            bodyBytes: utf8.encode(
              jsonEncode({'files': <Map<String, dynamic>>[]}),
            ),
          );
        }
        if (url.queryParameters['q']?.contains("name = '") ?? false) {
          return HttpResponseData(
            statusCode: 200,
            headers: const {},
            bodyBytes: utf8.encode(
              jsonEncode({'files': <Map<String, dynamic>>[]}),
            ),
          );
        }
        // Paginated listing (2 pages)
        final pageToken = url.queryParameters['pageToken'];
        if (pageToken == null) {
          if (!retryInjected) {
            retryInjected = true;
            return HttpResponseData(
              statusCode: 429,
              headers: const {},
              bodyBytes: Uint8List(0),
            );
          }
          return HttpResponseData(
            statusCode: 200,
            headers: const {},
            bodyBytes: utf8.encode(
              jsonEncode({
                'nextPageToken': 'page_2',
                'files': [
                  {
                    'id': 'fld_trips',
                    'name': 'Trips',
                    'mimeType': 'application/vnd.google-apps.folder',
                  },
                  {
                    'id': 'file_1',
                    'name': 'shibuya.jpg',
                    'mimeType': 'image/jpeg',
                    'size': '2048',
                    'parents': ['fld_trips'],
                    'createdTime': '2026-10-01T10:00:00Z',
                    'thumbnailLink':
                        'https://lh3.googleusercontent.com/thumb=s220',
                    'webViewLink':
                        'https://drive.google.com/file/d/file_1/view',
                  },
                ],
              }),
            ),
          );
        } else {
          return HttpResponseData(
            statusCode: 200,
            headers: const {},
            bodyBytes: utf8.encode(
              jsonEncode({
                'files': [
                  {
                    'id': 'file_2',
                    'name': 'clip.mp4',
                    'mimeType': 'video/mp4',
                    'size': '157286400', // 150 MB video > GitHub 100 MB limit
                    'createdTime': '2026-10-02T10:00:00Z',
                  },
                ],
              }),
            ),
          );
        }
      }

      if (s == 'https://lh3.googleusercontent.com/thumb=s256') {
        return HttpResponseData(
          statusCode: 200,
          headers: const {},
          bodyBytes: Uint8List.fromList([1, 2, 3]),
        );
      }
      if (s.contains('/files/file_1?alt=media')) {
        return HttpResponseData(
          statusCode: 200,
          headers: const {},
          bodyBytes: Uint8List.fromList([9, 8, 7, 6]),
        );
      }
      if (method == 'POST' &&
          s == 'https://www.googleapis.com/drive/v3/files') {
        return HttpResponseData(
          statusCode: 200,
          headers: const {},
          bodyBytes: utf8.encode(jsonEncode({'id': 'fld_created'})),
        );
      }
      if (method == 'POST' && s.contains('uploadType=resumable')) {
        if (quotaExhaustedMode) {
          return HttpResponseData(
            statusCode: 403,
            headers: const {},
            bodyBytes: utf8.encode(
              jsonEncode({
                'error': {
                  'message': 'Storage quota exceeded',
                  'errors': [
                    {'reason': 'storageQuotaExceeded'},
                  ],
                },
              }),
            ),
          );
        }
        return HttpResponseData(
          statusCode: 200,
          headers: const {
            'location': 'https://www.googleapis.com/upload/session/1',
          },
          bodyBytes: Uint8List(0),
        );
      }
      if (method == 'PUT' &&
          s == 'https://www.googleapis.com/upload/session/1') {
        return HttpResponseData(
          statusCode: 200,
          headers: const {},
          bodyBytes: utf8.encode(
            jsonEncode({'id': 'uploaded_1', 'name': 'large.mp4'}),
          ),
        );
      }
      if (method == 'GET' && s.contains('/files/file_1?fields=parents')) {
        return HttpResponseData(
          statusCode: 200,
          headers: const {},
          bodyBytes: utf8.encode(
            jsonEncode({
              'parents': ['fld_trips'],
            }),
          ),
        );
      }
      if (method == 'PATCH') {
        return HttpResponseData(
          statusCode: 200,
          headers: const {},
          bodyBytes: utf8.encode(jsonEncode({'id': 'file_1'})),
        );
      }
      return HttpResponseData(
        statusCode: 200,
        headers: const {},
        bodyBytes: Uint8List(0),
      );
    };

    final provider = GoogleDriveStorageProvider(
      transport: transport,
      tokenProvider: (accountId, {forceRefresh = false}) async =>
          'tok_$accountId',
      accountsLoader: () async => accounts,
      localDb: db,
      thumbCache: InMemoryThumbCache(maxMemoryBytes: 1024 * 1024),
      pageSize: 2,
    );

    final repos = await provider.listRepositories();
    expect(repos.single.id, 'gdrive:sub_alice');
    final branch = (await provider.listBranches(repos.single)).single;

    // Pagination + rate limit retry + folder reconstruction
    final snap = await provider.loadLibrary(repo: repos.single, branch: branch);
    expect(snap.items.length, 2);
    expect(snap.items.first.path, 'Trips/shibuya.jpg');
    expect(snap.items.last.sizeBytes, 157286400);

    // Thumbnail & original download
    final thumb = await provider.fetchMediaBytes(
      repo: repos.single,
      item: snap.items.first,
      preferredSize: ThumbnailSize.grid256,
    );
    expect(thumb, [1, 2, 3]);
    final orig = await provider.fetchMediaBytes(
      repo: repos.single,
      item: snap.items.first,
    );
    expect(orig, [9, 8, 7, 6]);

    // Video source carries Authorization header
    final vidSrc = await provider.resolveVideoPlaybackSource(
      repo: repos.single,
      item: snap.items.last,
    );
    expect(vidSrc?.headers['Authorization'], 'Bearer tok_sub_alice');

    // Resumable upload + duplicate skip
    final receipt = await provider.uploadBatch(
      repo: repos.single,
      branch: branch,
      entries: [
        UploadBatchEntry(
          targetPath: 'Trips/dup.jpg',
          bytes: Uint8List.fromList([1, 2, 3, 4]),
        ),
        UploadBatchEntry(
          targetPath: 'Trips/large.mp4',
          bytes: Uint8List(1024),
          isVideo: true,
        ),
      ],
    );
    expect(duplicateCheckHits, 1);
    expect(receipt.uploadedItems.length, 1);

    // Rename, move, delete & undo
    final renamed = await provider.renameItem(
      repo: repos.single,
      branch: branch,
      item: snap.items.first,
      newFileName: 'tokyo.jpg',
    );
    expect(renamed.path, 'Trips/tokyo.jpg');

    final moved = await provider.moveItems(
      repo: repos.single,
      branch: branch,
      destinationPathsByItem: {renamed: 'Archive/tokyo.jpg'},
    );
    expect(moved.single.path, 'Archive/tokyo.jpg');

    final delReceipt = await provider.deleteItems(
      repo: repos.single,
      branch: branch,
      items: [renamed],
    );
    await provider.undoDeleteCommit(
      repo: repos.single,
      branch: branch,
      receipt: delReceipt,
    );

    // Quota exhaustion error
    quotaExhaustedMode = true;
    await expectLater(
      provider.uploadBatch(
        repo: repos.single,
        branch: branch,
        entries: [
          UploadBatchEntry(
            targetPath: 'Trips/over.jpg',
            bytes: Uint8List.fromList([5, 6]),
          ),
        ],
      ),
      throwsA(
        isA<GoogleDriveStorageException>().having(
          (e) => e.isQuotaError,
          'isQuotaError',
          isTrue,
        ),
      ),
    );
  });

  test('Database v3 -> v4 migration preserves existing GitHub repos and isolates Google accounts', () async {
    final exec = NativeDatabase.memory(
      setup: (rawDb) {
        rawDb.execute('''
            CREATE TABLE cached_repos (
              id TEXT PRIMARY KEY, owner TEXT NOT NULL, name TEXT NOT NULL,
              default_branch TEXT NOT NULL, is_private INTEGER NOT NULL,
              approx_size_bytes INTEGER NOT NULL, has_lumestead_meta INTEGER NOT NULL DEFAULT 0
            );
          ''');
        rawDb.execute(
          "INSERT INTO cached_repos VALUES ('gh1', 'alice', 'photos', 'main', 1, 1024, 1);",
        );
        rawDb.execute('PRAGMA user_version = 3;');
      },
    );
    final db = LumesteadLocalDatabase(exec);
    addTearDown(db.close);

    final repos = await db.loadRepositories();
    expect(repos.single.fullName, 'alice/photos');

    await db.saveGoogleAccount(
      GoogleAccountDescriptor(
        accountId: 'sub_1',
        email: 'user1@gmail.com',
        displayName: 'User One',
        quota: const DriveQuotaInfo(
          usedBytes: 5 * 1024 * 1024 * 1024,
          limitBytes: 15 * 1024 * 1024 * 1024,
        ),
        createdAt: DateTime.utc(2026, 12, 1),
      ),
    );
    final loaded = await db.loadGoogleAccounts();
    expect(loaded.single.email, 'user1@gmail.com');
    expect(DriveQuotaInfo.sharedStorageExplanation, contains('Gmail'));
    expect(DriveQuotaInfo.sharedStorageExplanation, contains('Google Photos'));

    await db.deleteGoogleAccount('sub_1');
    expect(await db.loadGoogleAccounts(), isEmpty);
    expect((await db.loadRepositories()).single.fullName, 'alice/photos');
  });

  test('MediaValidator distinguishes 95 MiB safety threshold vs 100 MiB GitHub hard limit and allows Drive > 100 MB', () {
    const size96MiB = 96 * 1024 * 1024;
    const size105MiB = 105 * 1024 * 1024;

    expect(MediaValidator.isOverGitHubSafetyThreshold(size96MiB), isTrue);
    expect(MediaValidator.isOverGitHubHardLimit(size96MiB), isFalse);
    expect(MediaValidator.isOverGitHubHardLimit(size105MiB), isTrue);
    expect(AppConfig.maxUploadFileBytes, 100 * 1024 * 1024);

    final ghRejected = MediaValidator.validateUpload(
      relativePath: 'videos/4k_clip.mp4',
      sizeBytes: size105MiB,
    );
    expect(ghRejected.isAllowed, isFalse);

    final driveAllowed = MediaValidator.validateGoogleDriveUpload(
      relativePath: 'videos/4k_clip.mp4',
      sizeBytes: size105MiB,
    );
    expect(driveAllowed.isAllowed, isTrue);
  });
}
