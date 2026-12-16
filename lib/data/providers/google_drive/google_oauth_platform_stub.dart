import 'dart:async';

Future<Uri> performPlatformGoogleOAuth({
  required Uri Function(String redirectUri) buildAuthUri,
  required String androidRedirectScheme,
  required String expectedState,
  Duration timeout = const Duration(minutes: 4),
}) async {
  throw UnsupportedError(
    'Google Drive OAuth is supported on native Windows and Android builds.',
  );
}
