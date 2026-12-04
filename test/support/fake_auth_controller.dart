import 'package:lumestead/app/providers.dart';

/// Hermetic test-only [AuthController] avoiding real secure-storage I/O or
/// network polls during widget and golden tests.
class FakeAuthController extends AuthController {
  FakeAuthController([
    this.initialState = const AuthState(
      status: AuthStatus.authenticated,
      accountLogin: 'test-owner',
      accountName: 'Test Owner',
    ),
  ]);

  final AuthState initialState;

  @override
  AuthState build() => initialState;

  @override
  Future<void> restoreNativeSession() async {}

  @override
  Future<void> restoreHostedSession() async {}

  @override
  Future<String?> getAccessToken() async => 'test-token-placeholder';

  @override
  Future<void> disconnect() async {
    ref.read(selectedRepoOverrideProvider.notifier).clear();
    ref.read(onboardingCompletedProvider.notifier).reset();
    state = const AuthState.unauthenticated();
  }
}
