import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:lumestead/core/utils/git_blob_hash.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';

class EmulatorFaultConfig {
  const EmulatorFaultConfig({
    this.concurrentPushBeforeRefPatch = false,
    this.rateLimitStatus403Once = false,
    this.rateLimitRetryAfterSeconds = 0,
    this.tooManyRequests429Once = false,
    this.serverError502Once = false,
    this.unprocessable422Always = false,
    this.archivedRepo = false,
    this.protectedBranch = false,
    this.samlSsoRequired = false,
    this.suspendedInstallation = false,
    this.forceTruncatedRecursiveTree = false,
  });

  final bool concurrentPushBeforeRefPatch;
  final bool rateLimitStatus403Once;
  final int rateLimitRetryAfterSeconds;
  final bool tooManyRequests429Once;
  final bool serverError502Once;
  final bool unprocessable422Always;
  final bool archivedRepo;
  final bool protectedBranch;
  final bool samlSsoRequired;
  final bool suspendedInstallation;
  final bool forceTruncatedRecursiveTree;
}

class EmulatorCommit {
  const EmulatorCommit({
    required this.sha,
    required this.treeSha,
    required this.parents,
    required this.message,
    required this.timestampSeconds,
  });

  final String sha;
  final String treeSha;
  final List<String> parents;
  final String message;
  final int timestampSeconds;
}

class EmulatorRepoState {
  EmulatorRepoState({
    required this.id,
    required this.owner,
    required this.name,
    required this.isPrivate,
    this.defaultBranch = 'main',
    this.archived = false,
    this.protectedBranches = const {},
  });

  final String id;
  final String owner;
  final String name;
  final bool isPrivate;
  final String defaultBranch;
  bool archived;
  Set<String> protectedBranches;

  final Map<String, Uint8List> blobs = {};
  final Map<String, Map<String, String>> trees =
      {}; // treeSha -> {path: blobSha}
  final Map<String, EmulatorCommit> commits = {};
  final Map<String, String> branches = {}; // branch -> commitSha
}

/// Git-faithful in-memory GitHub REST & Git Database API emulator.
///
/// Computes canonical SHA-1 hashes matching `git hash-object`, `git mktree`,
/// and `git commit-tree`, enforces fast-forward ref updates (`422` otherwise),
/// supports `ETag`/`304`, HTTP `Range`, and fault injection.
class GitFaithfulGitHubEmulator implements GitHubHttpTransport {
  GitFaithfulGitHubEmulator({
    this.initialUserLogin = 'emulator-user',
    this.installationId = 1001,
    this.faults = const EmulatorFaultConfig(),
  });

  final String initialUserLogin;
  final int installationId;
  EmulatorFaultConfig faults;

  EmulatorFaultConfig get _faults => faults;

  final Map<String, EmulatorRepoState> _repos = {};
  final Map<String, String> _etags = {};
  int _etagSeq = 1;
  int _clockSeconds = 1764892800;

  bool _consumed403Once = false;
  bool _consumed429Once = false;
  bool _consumed502Once = false;
  bool _consumedConcurrentPush = false;

  final List<({String method, String path, Map<String, String> headers})>
  requestLog = [];

  static Uint8List _hexToBytes(String hex) {
    final out = Uint8List(hex.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  /// Computes canonical Git blob SHA-1 (`blob <len>\0<bytes>`).
  static String hashBlob(Uint8List bytes) =>
      GitBlobHash.computeGitBlobSha1(bytes);

  /// Computes canonical recursive Git tree SHA-1 hierarchy from flat `{path: blobSha}`.
  /// Returns both root `treeSha` and all intermediate subtrees (`sha -> {childName: (isTree, sha)}`).
  static ({
    String rootSha,
    Map<String, List<({String name, bool isTree, String sha})>> subtrees,
  })
  buildGitTreeHierarchy(Map<String, String> flatFiles) {
    final subtrees = <String, List<({String name, bool isTree, String sha})>>{};

    String buildDir(String prefix) {
      final childBlobs = <String, String>{};
      final childDirs = <String>{};

      for (final entry in flatFiles.entries) {
        final rel = prefix.isEmpty
            ? entry.key
            : (entry.key.startsWith('$prefix/')
                  ? entry.key.substring(prefix.length + 1)
                  : null);
        if (rel == null || rel.isEmpty) continue;
        final slash = rel.indexOf('/');
        if (slash == -1) {
          childBlobs[rel] = entry.value;
        } else {
          childDirs.add(rel.substring(0, slash));
        }
      }

      final entries = <({String name, bool isTree, String sha})>[
        for (final b in childBlobs.entries)
          (name: b.key, isTree: false, sha: b.value),
        for (final d in childDirs)
          (
            name: d,
            isTree: true,
            sha: buildDir(prefix.isEmpty ? d : '$prefix/$d'),
          ),
      ];

      // Canonical Git tree ordering: directories compare as `name + '/'`.
      entries.sort((a, b) {
        final ka = a.isTree ? '${a.name}/' : a.name;
        final kb = b.isTree ? '${b.name}/' : b.name;
        final ba = utf8.encode(ka);
        final bb = utf8.encode(kb);
        final minLen = ba.length < bb.length ? ba.length : bb.length;
        for (var i = 0; i < minLen; i++) {
          if (ba[i] != bb[i]) return ba[i] - bb[i];
        }
        return ba.length - bb.length;
      });

      final payload = BytesBuilder(copy: false);
      for (final e in entries) {
        final mode = e.isTree ? '40000' : '100644';
        payload.add(utf8.encode('$mode ${e.name}\u0000'));
        payload.add(_hexToBytes(e.sha));
      }
      final body = payload.toBytes();
      final header = utf8.encode('tree ${body.length}\u0000');
      final full = Uint8List(header.length + body.length)
        ..setAll(0, header)
        ..setAll(header.length, body);
      final treeSha = sha1.convert(full).toString();
      subtrees[treeSha] = entries;
      return treeSha;
    }

    final root = buildDir('');
    return (rootSha: root, subtrees: subtrees);
  }

  /// Computes canonical Git commit SHA-1.
  static String hashCommit({
    required String treeSha,
    required List<String> parents,
    required String message,
    required int timestampSeconds,
    String authorName = 'Lumestead Test',
    String authorEmail = 'test@lumestead.local',
  }) {
    final buf = StringBuffer()..writeln('tree $treeSha');
    for (final p in parents) {
      buf.writeln('parent $p');
    }
    buf.writeln('author $authorName <$authorEmail> $timestampSeconds +0000');
    buf.writeln('committer $authorName <$authorEmail> $timestampSeconds +0000');
    buf.writeln();
    buf.write(message.endsWith('\n') ? message : '$message\n');
    final body = utf8.encode(buf.toString());
    final header = utf8.encode('commit ${body.length}\u0000');
    final full = Uint8List(header.length + body.length)
      ..setAll(0, header)
      ..setAll(header.length, body);
    return sha1.convert(full).toString();
  }

  EmulatorRepoState seedRepository({
    String id = '1',
    String owner = 'test-owner',
    String name = 'lumestead-test-private',
    bool isPrivate = true,
    String defaultBranch = 'main',
    bool archived = false,
    Set<String> protectedBranches = const {},
    Map<String, Uint8List> initialFiles = const {},
  }) {
    final repo = EmulatorRepoState(
      id: id,
      owner: owner,
      name: name,
      isPrivate: isPrivate,
      defaultBranch: defaultBranch,
      archived: archived,
      protectedBranches: Set<String>.from(protectedBranches),
    );

    final flat = <String, String>{};
    for (final entry in initialFiles.entries) {
      final sha = hashBlob(entry.value);
      repo.blobs[sha] = Uint8List.fromList(entry.value);
      flat[entry.key] = sha;
    }

    final hierarchy = buildGitTreeHierarchy(flat);
    repo.trees[hierarchy.rootSha] = flat;
    final commitSha = hashCommit(
      treeSha: hierarchy.rootSha,
      parents: const [],
      message: 'Initial commit',
      timestampSeconds: _clockSeconds++,
    );
    repo.commits[commitSha] = EmulatorCommit(
      sha: commitSha,
      treeSha: hierarchy.rootSha,
      parents: const [],
      message: 'Initial commit',
      timestampSeconds: _clockSeconds,
    );
    repo.branches[defaultBranch] = commitSha;
    _repos['$owner/$name'] = repo;
    return repo;
  }

  EmulatorRepoState? repoBySlug(String owner, String name) =>
      _repos['$owner/$name'];

  void pushExternalCommit({
    required String owner,
    required String name,
    String branch = 'main',
    required Map<String, Uint8List> filesToPut,
    List<String> pathsToDelete = const [],
    String message = 'Concurrent external commit',
  }) {
    final repo = _repos['$owner/$name']!;
    final headSha = repo.branches[branch]!;
    final baseTreeSha = repo.commits[headSha]!.treeSha;
    final flat = Map<String, String>.from(repo.trees[baseTreeSha]!);
    for (final p in pathsToDelete) {
      flat.remove(p);
    }
    for (final entry in filesToPut.entries) {
      final sha = hashBlob(entry.value);
      repo.blobs[sha] = Uint8List.fromList(entry.value);
      flat[entry.key] = sha;
    }
    final hierarchy = buildGitTreeHierarchy(flat);
    repo.trees[hierarchy.rootSha] = flat;
    final ts = _clockSeconds++;
    final newCommitSha = hashCommit(
      treeSha: hierarchy.rootSha,
      parents: [headSha],
      message: message,
      timestampSeconds: ts,
    );
    repo.commits[newCommitSha] = EmulatorCommit(
      sha: newCommitSha,
      treeSha: hierarchy.rootSha,
      parents: [headSha],
      message: message,
      timestampSeconds: ts,
    );
    repo.branches[branch] = newCommitSha;
    _etagSeq++;
  }

  bool _isAncestor(EmulatorRepoState repo, String ancestorSha, String headSha) {
    final visited = <String>{};
    final queue = <String>[headSha];
    while (queue.isNotEmpty) {
      final cur = queue.removeLast();
      if (cur == ancestorSha) return true;
      if (!visited.add(cur)) continue;
      final commit = repo.commits[cur];
      if (commit != null) queue.addAll(commit.parents);
    }
    return false;
  }

  HttpResponseData _json(
    int statusCode,
    Object body, {
    Map<String, String> extraHeaders = const {},
  }) {
    return HttpResponseData(
      statusCode: statusCode,
      headers: {
        'content-type': 'application/json',
        'x-ratelimit-limit': '5000',
        'x-ratelimit-remaining': '4950',
        'x-ratelimit-reset': '1900000000',
        ...extraHeaders,
      },
      bodyBytes: Uint8List.fromList(utf8.encode(jsonEncode(body))),
    );
  }

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    required Map<String, String> headers,
    Object? body,
  }) async {
    final path = url.path;
    requestLog.add((method: method, path: path, headers: headers));

    if (_faults.rateLimitStatus403Once && !_consumed403Once) {
      _consumed403Once = true;
      return _json(
        403,
        {'message': 'You have exceeded a secondary rate limit.'},
        extraHeaders: {'retry-after': '${_faults.rateLimitRetryAfterSeconds}'},
      );
    }
    if (_faults.tooManyRequests429Once && !_consumed429Once) {
      _consumed429Once = true;
      return _json(
        429,
        {'message': 'Too many requests'},
        extraHeaders: {'retry-after': '0'},
      );
    }
    if (_faults.serverError502Once && !_consumed502Once) {
      _consumed502Once = true;
      return _json(502, {'message': 'Bad Gateway'});
    }

    if (method == 'GET' && path == '/user') {
      return _json(200, {'login': initialUserLogin, 'name': 'Emulator User'});
    }

    if (method == 'GET' && path == '/user/installations') {
      return _json(
        200,
        {
          'installations': [
            {
              'id': installationId,
              'account': {'login': initialUserLogin},
              if (_faults.suspendedInstallation)
                'suspended_at': '2026-12-01T00:00:00Z',
            },
          ],
        },
        extraHeaders: {
          if (_faults.samlSsoRequired)
            'x-github-sso': 'partial-results; organizations=4242',
        },
      );
    }

    if (method == 'GET' &&
        path == '/user/installations/$installationId/repositories') {
      if (_faults.suspendedInstallation) {
        return _json(200, {'repositories': const <dynamic>[]});
      }
      return _json(200, {
        'repositories': [
          for (final r in _repos.values)
            {
              'id': int.tryParse(r.id) ?? 1,
              'name': r.name,
              'owner': {'login': r.owner},
              'default_branch': r.defaultBranch,
              'private': r.isPrivate,
              'archived': r.archived || _faults.archivedRepo,
              'size': 256,
            },
        ],
      });
    }

    // Match `/repos/{owner}/{name}...`
    final repoMatch = RegExp(r'^/repos/([^/]+)/([^/]+)(.*)$').firstMatch(path);
    if (repoMatch == null) {
      return _json(404, {'message': 'Not Found'});
    }
    final owner = repoMatch.group(1)!;
    final repoName = repoMatch.group(2)!;
    final subPath = repoMatch.group(3)!;
    final repo = _repos['$owner/$repoName'];
    if (repo == null) {
      return _json(404, {'message': 'Not Found'});
    }

    if (method == 'GET' && subPath.isEmpty) {
      if (_faults.samlSsoRequired) {
        return _json(
          403,
          {'message': 'Resource protected by organization SAML enforcement.'},
          extraHeaders: {'x-github-sso': 'required; organizations=4242'},
        );
      }
      return _json(200, {
        'id': int.tryParse(repo.id) ?? 1,
        'name': repo.name,
        'owner': {'login': repo.owner},
        'default_branch': repo.defaultBranch,
        'private': repo.isPrivate,
        'archived': repo.archived || _faults.archivedRepo,
      });
    }

    if (method == 'GET' && subPath == '/branches') {
      return _json(200, [
        for (final b in repo.branches.entries)
          {
            'name': b.key,
            'commit': {'sha': b.value},
            'protected':
                repo.protectedBranches.contains(b.key) ||
                _faults.protectedBranch,
          },
      ]);
    }

    final refGetMatch = RegExp(r'^/git/ref/heads/(.+)$').firstMatch(subPath);
    if (method == 'GET' && refGetMatch != null) {
      final b = refGetMatch.group(1)!;
      final sha = repo.branches[b];
      if (sha == null) return _json(404, {'message': 'Ref not found'});
      return _json(200, {
        'ref': 'refs/heads/$b',
        'object': {'sha': sha, 'type': 'commit'},
      });
    }

    if (method == 'POST' && subPath == '/git/refs') {
      final map = jsonDecode(body as String) as Map<String, dynamic>;
      final ref = map['ref'] as String;
      final sha = map['sha'] as String;
      final bName = ref.replaceFirst('refs/heads/', '');
      repo.branches[bName] = sha;
      return _json(201, {
        'ref': ref,
        'object': {'sha': sha},
      });
    }

    final refPatchMatch = RegExp(r'^/git/refs/heads/(.+)$').firstMatch(subPath);
    if (method == 'PATCH' && refPatchMatch != null) {
      final b = refPatchMatch.group(1)!;
      if (repo.archived || _faults.archivedRepo) {
        return _json(403, {
          'message': 'Repository was archived so is read-only.',
        });
      }
      if (repo.protectedBranches.contains(b) || _faults.protectedBranch) {
        return _json(422, {
          'message': 'Protected branch update failed: required status checks or reviews.',
        });
      }
      if (_faults.unprocessable422Always) {
        return _json(422, {'message': 'Unprocessable Entity'});
      }
      if (_faults.concurrentPushBeforeRefPatch && !_consumedConcurrentPush) {
        _consumedConcurrentPush = true;
        pushExternalCommit(
          owner: repo.owner,
          name: repo.name,
          branch: b,
          filesToPut: {
            'concurrent_$_clockSeconds.txt': Uint8List.fromList(
              utf8.encode('concurrent'),
            ),
          },
        );
      }
      final map = jsonDecode(body as String) as Map<String, dynamic>;
      final newSha = map['sha'] as String;
      final force = map['force'] as bool? ?? false;
      final currentHead = repo.branches[b];
      if (currentHead == null) return _json(404, {'message': 'Ref not found'});
      if (!force && !_isAncestor(repo, currentHead, newSha)) {
        return _json(422, {'message': 'Update is not a fast forward'});
      }
      repo.branches[b] = newSha;
      _etagSeq++;
      return _json(200, {
        'ref': 'refs/heads/$b',
        'object': {'sha': newSha},
      });
    }

    if (method == 'DELETE' && refPatchMatch != null) {
      final b = refPatchMatch.group(1)!;
      if (!repo.branches.containsKey(b)) {
        return _json(404, {'message': 'Ref does not exist'});
      }
      repo.branches.remove(b);
      return HttpResponseData(statusCode: 204, bodyBytes: Uint8List(0));
    }

    final commitGetMatch = RegExp(r'^/git/commits/([0-9a-f]+)$')
        .firstMatch(subPath);
    if (method == 'GET' && commitGetMatch != null) {
      final c = repo.commits[commitGetMatch.group(1)!];
      if (c == null) return _json(404, {'message': 'Commit not found'});
      return _json(200, {
        'sha': c.sha,
        'message': c.message,
        'tree': {'sha': c.treeSha},
        'parents': [
          for (final p in c.parents) {'sha': p},
        ],
      });
    }

    if (method == 'POST' && subPath == '/git/commits') {
      if (repo.archived || _faults.archivedRepo) {
        return _json(403, {
          'message': 'Repository was archived so is read-only.',
        });
      }
      final map = jsonDecode(body as String) as Map<String, dynamic>;
      final treeSha = map['tree'] as String;
      final parents = (map['parents'] as List<dynamic>? ?? const [])
          .cast<String>();
      final msg = map['message'] as String;
      final ts = _clockSeconds++;
      final sha = hashCommit(
        treeSha: treeSha,
        parents: parents,
        message: msg,
        timestampSeconds: ts,
      );
      repo.commits[sha] = EmulatorCommit(
        sha: sha,
        treeSha: treeSha,
        parents: parents,
        message: msg,
        timestampSeconds: ts,
      );
      return _json(201, {
        'sha': sha,
        'tree': {'sha': treeSha},
      });
    }

    final treeGetMatch = RegExp(r'^/git/trees/([0-9a-f]+)$')
        .firstMatch(subPath);
    if (method == 'GET' && treeGetMatch != null) {
      final shaOrCommit = treeGetMatch.group(1)!;
      final resolvedTreeSha = repo.trees.containsKey(shaOrCommit)
          ? shaOrCommit
          : repo.commits[shaOrCommit]?.treeSha;

      final etagKey = '${repo.owner}/${repo.name}:$shaOrCommit:${url.query}';
      final currentEtag = '"emu-etag-$_etagSeq-${shaOrCommit.substring(0, 8)}"';
      if (headers['If-None-Match'] != null &&
          headers['If-None-Match'] == _etags[etagKey]) {
        return HttpResponseData(
          statusCode: 304,
          headers: {'etag': _etags[etagKey]!},
          bodyBytes: Uint8List(0),
        );
      }
      _etags[etagKey] = currentEtag;

      final isRecursive = url.queryParameters['recursive'] == '1';
      if (isRecursive && _faults.forceTruncatedRecursiveTree) {
        return _json(
          200,
          {
            'sha': resolvedTreeSha ?? shaOrCommit,
            'truncated': true,
            'tree': <dynamic>[],
          },
          extraHeaders: {'etag': currentEtag},
        );
      }

      if (resolvedTreeSha != null && repo.trees.containsKey(resolvedTreeSha)) {
        final flat = repo.trees[resolvedTreeSha]!;
        if (isRecursive) {
          return _json(
            200,
            {
              'sha': resolvedTreeSha,
              'truncated': false,
              'tree': [
                for (final e in flat.entries)
                  {
                    'path': e.key,
                    'mode': '100644',
                    'type': 'blob',
                    'sha': e.value,
                    'size': repo.blobs[e.value]?.length ?? 0,
                  },
              ],
            },
            extraHeaders: {'etag': currentEtag},
          );
        }
        // Non-recursive direct children from root tree
        final hierarchy = buildGitTreeHierarchy(flat);
        final rootEntries = hierarchy.subtrees[resolvedTreeSha] ?? const [];
        return _json(
          200,
          {
            'sha': resolvedTreeSha,
            'truncated': false,
            'tree': [
              for (final child in rootEntries)
                {
                  'path': child.name,
                  'mode': child.isTree ? '40000' : '100644',
                  'type': child.isTree ? 'tree' : 'blob',
                  'sha': child.sha,
                  if (!child.isTree) 'size': repo.blobs[child.sha]?.length ?? 0,
                },
            ],
          },
          extraHeaders: {'etag': currentEtag},
        );
      }

      // Check subtree SHA across existing commits/trees
      for (final flat in repo.trees.values) {
        final hierarchy = buildGitTreeHierarchy(flat);
        final subEntries = hierarchy.subtrees[shaOrCommit];
        if (subEntries != null) {
          return _json(
            200,
            {
              'sha': shaOrCommit,
              'truncated': false,
              'tree': [
                for (final child in subEntries)
                  {
                    'path': child.name,
                    'mode': child.isTree ? '40000' : '100644',
                    'type': child.isTree ? 'tree' : 'blob',
                    'sha': child.sha,
                    if (!child.isTree)
                      'size': repo.blobs[child.sha]?.length ?? 0,
                  },
              ],
            },
            extraHeaders: {'etag': currentEtag},
          );
        }
      }
      return _json(404, {'message': 'Tree not found'});
    }

    if (method == 'POST' && subPath == '/git/trees') {
      if (repo.archived || _faults.archivedRepo) {
        return _json(403, {
          'message': 'Repository was archived so is read-only.',
        });
      }
      final map = jsonDecode(body as String) as Map<String, dynamic>;
      final baseTreeSha = map['base_tree'] as String?;
      final baseFlat =
          baseTreeSha != null && repo.trees.containsKey(baseTreeSha)
          ? Map<String, String>.from(repo.trees[baseTreeSha]!)
          : <String, String>{};
      final items = (map['tree'] as List<dynamic>).cast<Map<String, dynamic>>();
      for (final item in items) {
        final p = item['path'] as String;
        final sha = item['sha'] as String?;
        if (sha == null) {
          baseFlat.remove(p);
        } else {
          baseFlat[p] = sha;
        }
      }
      final hierarchy = buildGitTreeHierarchy(baseFlat);
      repo.trees[hierarchy.rootSha] = baseFlat;
      return _json(201, {'sha': hierarchy.rootSha});
    }

    if (method == 'POST' && subPath == '/git/blobs') {
      if (repo.archived || _faults.archivedRepo) {
        return _json(403, {
          'message': 'Repository was archived so is read-only.',
        });
      }
      final map = jsonDecode(body as String) as Map<String, dynamic>;
      final content = map['content'] as String;
      final encoding = map['encoding'] as String? ?? 'utf-8';
      final raw = encoding == 'base64'
          ? Uint8List.fromList(base64Decode(content))
          : Uint8List.fromList(utf8.encode(content));
      final sha = hashBlob(raw);
      repo.blobs[sha] = raw;
      return _json(201, {'sha': sha});
    }

    final blobGetMatch = RegExp(r'^/git/blobs/([0-9a-f]+)$')
        .firstMatch(subPath);
    if (method == 'GET' && blobGetMatch != null) {
      final raw = repo.blobs[blobGetMatch.group(1)!];
      if (raw == null) return _json(404, {'message': 'Blob not found'});
      final accept = headers['Accept'] ?? headers['accept'] ?? '';
      if (accept.contains('raw')) {
        final rangeHeader = headers['Range'] ?? headers['range'];
        if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
          final parts = rangeHeader.substring(6).split('-');
          final start = int.tryParse(parts[0]) ?? 0;
          final end = parts.length > 1 && parts[1].isNotEmpty
              ? int.parse(parts[1]).clamp(0, raw.length - 1)
              : raw.length - 1;
          final slice = Uint8List.sublistView(raw, start, end + 1);
          return HttpResponseData(
            statusCode: 206,
            headers: {
              'content-range': 'bytes $start-$end/${raw.length}',
              'accept-ranges': 'bytes',
              'content-length': '${slice.length}',
            },
            bodyBytes: slice,
          );
        }
        return HttpResponseData(
          statusCode: 200,
          headers: {
            'accept-ranges': 'bytes',
            'content-length': '${raw.length}',
          },
          bodyBytes: raw,
        );
      }
      return _json(200, {
        'sha': blobGetMatch.group(1)!,
        'size': raw.length,
        'encoding': 'base64',
        'content': base64Encode(raw),
      });
    }

    final contentsMatch = RegExp(r'^/contents/(.+)$').firstMatch(subPath);
    if (method == 'GET' && contentsMatch != null) {
      final targetPath = Uri.decodeComponent(contentsMatch.group(1)!);
      final refName = url.queryParameters['ref'] ?? repo.defaultBranch;
      final commitSha = repo.branches[refName];
      if (commitSha == null) return _json(404, {'message': 'Ref not found'});
      final treeSha = repo.commits[commitSha]!.treeSha;
      final blobSha = repo.trees[treeSha]?[targetPath];
      if (blobSha == null) return _json(404, {'message': 'File not found'});
      final raw = repo.blobs[blobSha]!;
      return _json(200, {
        'type': 'file',
        'path': targetPath,
        'sha': blobSha,
        'size': raw.length,
        'encoding': 'base64',
        'content': base64Encode(raw),
      });
    }

    return _json(404, {'message': 'Unhandled endpoint: $method $path'});
  }
}
