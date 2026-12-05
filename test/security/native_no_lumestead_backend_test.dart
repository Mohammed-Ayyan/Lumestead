import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/app/providers.dart';
import 'package:lumestead/core/config/app_config.dart';
import 'package:lumestead/data/local/lumestead_database.dart';
import 'package:lumestead/data/providers/github/github_storage_provider.dart';
import 'package:lumestead/platform/secure_storage/secure_storage_adapter.dart';

class _RecordingTransport implements GitHubHttpTransport {
  final List<Uri> requestedUrls = [];

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    requestedUrls.add(url);
    if (url.path == '/user/installations') {
      return HttpResponseData(
        statusCode: 200,
        bodyBytes: utf8.encode('{"installations":[]}'),
      );
    }
    return HttpResponseData(statusCode: 200, bodyBytes: utf8.encode('{}'));
  }
}

class _MemorySecureStorage implements SecureStorageAdapter {
  final Map<String, String> _store = {};

  @override
  Future<void> write({required String key, required String value}) async =>
      _store[key] = value;

  @override
  Future<String?> read({required String key}) async => _store[key];

  @override
  Future<void> delete({required String key}) async => _store.remove(key);

  @override
  Future<void> deleteAll() async => _store.clear();
}

void main() {
  group('Native builds never contact any Lumestead backend server', () {
    const allowedNativeHosts = <String>{
      'github.com',
      'api.github.com',
      'raw.githubusercontent.com',
      'objects.githubusercontent.com',
      'www.githubstatus.com',
      // XMP XML namespace URI string inside JpegGpsStripper (not an HTTP endpoint).
      'ns.adobe.com',
    };

    const forbiddenBackendMarkers = <String>[
      'lumestead.dev',
      'lumestead.app',
      'workers.dev',
      'onrender.com',
      'fly.dev',
      '127.0.0.1',
      'localhost',
      'web_auth',
    ];

    test('lib/ source contains zero non-GitHub hosts or web_auth URLs', () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue);

      final urlPattern = RegExp(r'https?://[^\s\x27")>`]+');
      final badUrls = <String>[];
      final badMarkers = <String>[];

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final relativePath = entity.path.replaceAll('\\', '/');
        final content = entity.readAsStringSync();
        // Strip single-line and block comments so architectural doc comments
        // don't match, while any hardcoded string/URL in executable code fails.
        final stripped = content
            .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
            .replaceAll(RegExp(r'//.*'), '');
        final lower = stripped.toLowerCase();

        for (final marker in forbiddenBackendMarkers) {
          if (lower.contains(marker)) {
            badMarkers.add('$relativePath contains "$marker"');
          }
        }

        for (final match in urlPattern.allMatches(stripped)) {
          var raw = match.group(0)!;
          raw = raw.replaceAll(RegExp(r'\$[a-zA-Z_][a-zA-Z0-9_]*'), 'slug');
          raw = raw.replaceAll(RegExp(r'\$\{[^}]+\}'), 'slug');
          final uri = Uri.tryParse(raw);
          if (uri == null || uri.host.isEmpty) continue;
          if (!allowedNativeHosts.contains(uri.host.toLowerCase())) {
            badUrls.add('$relativePath -> $raw (host=${uri.host})');
          }
        }
      }

      expect(badMarkers, isEmpty);
      expect(badUrls, isEmpty);
    });

    test('AppConfig.authBrokerUrl & native providers remain isolated from web_auth', () async {
      final configSource = File('lib/core/config/app_config.dart')
          .readAsStringSync();
      expect(configSource, contains('(kIsWeb && isHostedPreviewMode)'));

      final providersSource = File('lib/app/providers.dart').readAsStringSync();
      expect(
        providersSource,
        contains('if (!(AppConfig.isHostedPreviewMode && kIsWeb)) return;'),
      );

      // Native VM check (kIsWeb == false)
      expect(kIsWeb, isFalse);
      expect(AppConfig.authBrokerUrl, isEmpty);

      final transport = _RecordingTransport();
      final db = LumesteadLocalDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          githubTransportProvider.overrideWithValue(transport),
          localDatabaseProvider.overrideWithValue(db),
          secureStorageProvider.overrideWithValue(_MemorySecureStorage()),
        ],
      );
      addTearDown(container.dispose);

      final storage = container.read(storageProvider) as GitHubStorageProvider;
      expect(storage.hostedBrokerUrl, isEmpty);
      expect(storage.isPublicDemo, isFalse);

      final diagnostics = container.read(connectionDiagnosticsServiceProvider);
      expect(diagnostics.hostedBrokerUrl, isEmpty);

      await container
          .read(authControllerProvider.notifier)
          .restoreHostedSession();
      await storage.listRepositories();

      for (final uri in transport.requestedUrls) {
        expect(
          allowedNativeHosts.contains(uri.host.toLowerCase()),
          isTrue,
          reason: 'Unexpected non-GitHub host requested natively: $uri',
        );
        expect(uri.path, isNot(startsWith('/auth/')));
        expect(uri.path, isNot(startsWith('/api/github')));
        expect(uri.path, isNot(startsWith('/api/media')));
      }
    });
  });
}
