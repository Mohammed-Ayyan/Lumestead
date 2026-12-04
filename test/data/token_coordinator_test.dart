import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/data/providers/github/github_auth_service.dart';
import 'package:lumestead/platform/secure_storage/secure_storage_adapter.dart';

void main() {
  test('SingleFlightTokenCoordinator coalesces concurrent refreshes', () async {
    final storage = InMemorySecureStorageAdapter();
    var refreshCalls = 0;

    final coordinator = SingleFlightTokenCoordinator(
      storage: storage,
      onRefresh: (refreshToken) async {
        refreshCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return AuthSessionTokens(
          accessToken: 'ghu_rotated_token_123456',
          refreshToken: 'ghr_rotated_refresh_123456',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 8)),
        );
      },
    );

    await coordinator.saveSession(
      AuthSessionTokens(
        accessToken: 'ghu_expiring_soon_123456',
        refreshToken: 'ghr_initial_refresh_123456',
        expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 1)),
      ),
    );

    final results = await Future.wait([
      coordinator.getValidSession(),
      coordinator.getValidSession(),
      coordinator.getValidSession(),
    ]);

    expect(refreshCalls, 1);
    for (final r in results) {
      expect(r?.accessToken, 'ghu_rotated_token_123456');
    }
  });
}
