import 'dart:math';

/// Computes retry delays honoring GitHub `Retry-After` and `X-RateLimit-Reset`
/// headers plus jittered exponential backoff.
class RateLimitPolicy {
  const RateLimitPolicy({
    this.baseDelay = const Duration(milliseconds: 500),
    this.maxDelay = const Duration(seconds: 60),
    this.maxAttempts = 4,
  });

  final Duration baseDelay;
  final Duration maxDelay;
  final int maxAttempts;

  Duration computeDelay({
    required int attempt,
    int? retryAfterSeconds,
    int? rateLimitRemaining,
    int? rateLimitResetEpochSeconds,
    DateTime? now,
    Random? random,
  }) {
    if (retryAfterSeconds != null && retryAfterSeconds > 0) {
      final d = Duration(seconds: retryAfterSeconds);
      return d > maxDelay ? maxDelay : d;
    }

    if (rateLimitRemaining == 0 && rateLimitResetEpochSeconds != null) {
      final current =
          (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch ~/ 1000;
      final waitSecs = (rateLimitResetEpochSeconds - current).clamp(1, 300);
      final d = Duration(seconds: waitSecs);
      return d > maxDelay ? maxDelay : d;
    }

    final expMs = baseDelay.inMilliseconds * (1 << attempt.clamp(0, 6));
    final rng = random ?? Random();
    final jitterMs = (expMs * 0.25 * rng.nextDouble()).round();
    final total = Duration(milliseconds: expMs + jitterMs);
    return total > maxDelay ? maxDelay : total;
  }
}
