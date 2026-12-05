# Building & Hardening Lumestead for Android (`BUILD_ANDROID.md`)

## Prerequisites
- **Flutter SDK:** `3.50.1` (`Dart 3.14.0`)
- **Java:** JDK 17
- **Android SDK:** `platforms;android-35` / `android-36`, `build-tools;35.0.0`, NDK `28.2.13676358`, `minSdkVersion >= 24`

## Security & Hardening Defaults
- **Manifest (`android/app/src/main/AndroidManifest.xml`):**
  - `android:allowBackup="false"` and explicit `android:dataExtractionRules` + `android:fullBackupContent` excluding `sharedpref` (`FlutterSecureStorage`), `database` (`lumestead_index.sqlite`), and `lumestead_thumbs/`.
  - `android:usesCleartextTraffic="false"` (HTTPS enforced).
  - Minimal permissions (`android.permission.INTERNET` only; no `READ_MEDIA_IMAGES` / `READ_MEDIA_VIDEO` / `EXTERNAL_STORAGE` permissions — uses Android Photo Picker / SAF).
  - `android:enableOnBackInvokedCallback="true"` + `https` VIEW `<queries>` for GitHub Device Flow handoff.
- **R8 & Resource Shrinking (`android/app/build.gradle.kts`):**
  - Release builds run with `isDebuggable = false`, `isMinifyEnabled = true`, `isShrinkResources = true`, and `android/app/proguard-rules.pro`.

## Unsigned / Local Builds
```powershell
flutter build apk --release --dart-define-from-file=env/flutter.official.json
flutter build appbundle --release --dart-define-from-file=env/flutter.official.json
```
Without `android/key.properties`, Gradle signs with the local debug key for emulator testing.

## Release Keystore Signing (Human Step — `Rule A8`)
1. Generate a keystore **outside** the repository:
   ```powershell
   keytool -genkey -v -keystore C:\secure\lumestead-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias lumestead
   ```
2. Copy `android/key.properties.example` to `android/key.properties` (gitignored) and fill in your keystore path, alias, and passwords.
3. Re-run `flutter build appbundle --release --dart-define-from-file=env/flutter.official.json`.
