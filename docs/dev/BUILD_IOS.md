# iOS Target (`BUILD_IOS.md`)

> **Status: Not planned (out of scope).**
> Lumestead targets **Windows 10/11**, **Android**, and the **read-only Hosted Web Preview**. iOS builds and CI workflows (`build-ios-unsigned`) have been removed from support; the `ios/` directory is kept dormant in the repository without active maintenance or App Store distribution plans.

## Prerequisites (macOS / CI)
- Xcode 16+ & CocoaPods on macOS (`macos-latest` runner in GitHub Actions)
- Flutter `3.50.1` (`Dart 3.14.0`)

## Hardened Configuration
- **Bundle Identifier:** `app.lumestead.client`
- **Deployment Target:** `iOS 15.0` (`ios/Runner.xcodeproj/project.pbxproj` + `ios/Podfile`)
- **`ios/Runner/Info.plist`:**
  - `NSPhotoLibraryUsageDescription` & `NSPhotoLibraryAddUsageDescription`
  - `ITSAppUsesNonExemptEncryption = false`
  - `NSAppTransportSecurity` with `NSAllowsArbitraryLoads = false`
  - `LSApplicationQueriesSchemes = [https]`
- **`ios/Runner/PrivacyInfo.xcprivacy`:**
  - `NSPrivacyTracking = false`, empty `NSPrivacyCollectedDataTypes`, and required-reason API declarations (`UserDefaults` `CA92.1`, `FileTimestamp` `C617.1`, `DiskSpace` `E174.1`, `SystemBootTime` `35F9.1`).
- **Keychain Policy:** `FlutterSecureStorageAdapter` configures `KeychainAccessibility.first_unlock_this_device`. Note that iOS Keychain items can outlive app deletion unless cleared explicitly; deleting and reinstalling the app keeps any prior Keychain entry until the user disconnects in **Settings**, while the SQLite metadata index in Application Support is removed with the app sandbox.

## Unsigned & Signed Build Commands (macOS)
```bash
flutter pub get
flutter build ios --no-codesign --dart-define-from-file=env/flutter.official.json
```
For App Store / TestFlight distribution (`Rule A8`), configure your Apple Developer Team ID and provisioning profiles in Xcode (`Runner.xcworkspace`) and run `flutter build ipa --dart-define-from-file=env/flutter.official.json`.
