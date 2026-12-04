import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/data/providers/github/rate_limit_policy.dart';

void main() {
  test('RateLimitPolicy respects Retry-After and caps at maxDelay', () {
    const policy = RateLimitPolicy(maxDelay: Duration(seconds: 30));
    expect(
      policy.computeDelay(attempt: 0, retryAfterSeconds: 12),
      const Duration(seconds: 12),
    );
    expect(
      policy.computeDelay(attempt: 0, retryAfterSeconds: 120),
      const Duration(seconds: 30),
    );
    final exp = policy.computeDelay(attempt: 2, random: Random(0));
    expect(exp.inMilliseconds, greaterThanOrEqualTo(2000));
  });
}
