import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'secure_storage_adapter.dart';

/// OS-backed credential storage implementation:
/// - Windows Credential Manager
/// - Android EncryptedSharedPreferences / Keystore
/// - iOS Keychain
///
/// On Hosted Web Preview (`kIsWeb`), tokens are never stored client-side; the
/// adapter falls back to an inert no-op (session lives in HTTP-only cookie).
class FlutterSecureStorageAdapter implements SecureStorageAdapter {
  FlutterSecureStorageAdapter([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
            mOptions: MacOsOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<void> write({required String key, required String value}) async {
    if (kIsWeb) return;
    await _storage.write(key: key, value: value);
  }

  @override
  Future<String?> read({required String key}) async {
    if (kIsWeb) return null;
    return _storage.read(key: key);
  }

  @override
  Future<void> delete({required String key}) async {
    if (kIsWeb) return;
    await _storage.delete(key: key);
  }

  @override
  Future<void> deleteAll() async {
    if (kIsWeb) return;
    await _storage.deleteAll();
  }
}
