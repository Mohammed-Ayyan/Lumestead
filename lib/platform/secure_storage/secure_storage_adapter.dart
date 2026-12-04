/// Platform-agnostic interface for credential persistence.
///
/// Implementations live under `lib/platform/secure_storage/` and store tokens
/// in Windows Credential Manager, Android Keystore, or iOS Keychain.
/// Hosted web never stores GitHub tokens client-side.
abstract interface class SecureStorageAdapter {
  Future<void> write({required String key, required String value});
  Future<String?> read({required String key});
  Future<void> delete({required String key});
  Future<void> deleteAll();
}

/// In-memory test/demo fallback adapter (never used for real native secrets).
class InMemorySecureStorageAdapter implements SecureStorageAdapter {
  final Map<String, String> _store = {};

  @override
  Future<void> write({required String key, required String value}) async {
    _store[key] = value;
  }

  @override
  Future<String?> read({required String key}) async => _store[key];

  @override
  Future<void> delete({required String key}) async {
    _store.remove(key);
  }

  @override
  Future<void> deleteAll() async {
    _store.clear();
  }
}
