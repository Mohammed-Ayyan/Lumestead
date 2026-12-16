import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

const MethodChannel _androidOAuthChannel = MethodChannel(
  'app.lumestead.client/oauth',
);

/// Launches Google OAuth in the system browser using:
/// - Windows/Desktop: RFC 8252 ephemeral loopback HTTP server (`http://127.0.0.1:<port>/oauth2redirect`)
/// - Android: Custom URI scheme (`<androidRedirectScheme>:/oauth2redirect`) via MainActivity intent callback
Future<Uri> performPlatformGoogleOAuth({
  required Uri Function(String redirectUri) buildAuthUri,
  required String androidRedirectScheme,
  required String expectedState,
  Duration timeout = const Duration(minutes: 4),
}) async {
  if (Platform.isAndroid) {
    final redirectUri = '$androidRedirectScheme:/oauth2redirect';
    final authUri = buildAuthUri(redirectUri);

    final completer = Completer<Uri>();
    _androidOAuthChannel.setMethodCallHandler((call) async {
      if (call.method == 'onOAuthRedirect' && call.arguments is String) {
        final uri = Uri.tryParse(call.arguments as String);
        if (uri != null && !completer.isCompleted) {
          completer.complete(uri);
        }
      }
    });

    try {
      await _androidOAuthChannel.invokeMethod<void>('clearPendingRedirect');
    } catch (_) {}

    final launched = await launchUrl(
      authUri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched) {
      throw StateError('Unable to open browser for Google sign-in.');
    }

    return completer.future.timeout(
      timeout,
      onTimeout: () => throw TimeoutException('Google sign-in timed out.'),
    );
  }

  // Windows / Desktop loopback server (RFC 8252)
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final redirectUri = 'http://127.0.0.1:${server.port}/oauth2redirect';
  final authUri = buildAuthUri(redirectUri);

  final completer = Completer<Uri>();
  late final StreamSubscription<HttpRequest> sub;
  sub = server.listen((request) async {
    try {
      if (request.uri.path != '/oauth2redirect') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      final hasError = request.uri.queryParameters.containsKey('error');
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentType = ContentType.html;
      request.response.write(
        hasError
            ? '<!doctype html><html><body style="font-family:sans-serif;background:#17191B;color:#F4F3EF;padding:40px;"><h2>Sign-in cancelled</h2><p>You can close this tab and return to Lumestead.</p></body></html>'
            : '<!doctype html><html><body style="font-family:sans-serif;background:#17191B;color:#F4F3EF;padding:40px;"><h2>Google Drive connected</h2><p>Authentication complete. You can close this tab and return to Lumestead.</p></body></html>',
      );
      await request.response.close();

      if (!completer.isCompleted) {
        completer.complete(request.uri);
      }
    } finally {
      await sub.cancel();
      await server.close(force: true);
    }
  });

  final launched = await launchUrl(
    authUri,
    mode: LaunchMode.externalApplication,
  );
  if (!launched) {
    await sub.cancel();
    await server.close(force: true);
    throw StateError('Unable to open browser for Google sign-in.');
  }

  return completer.future.timeout(
    timeout,
    onTimeout: () async {
      await sub.cancel();
      await server.close(force: true);
      throw TimeoutException('Google sign-in timed out.');
    },
  );
}
