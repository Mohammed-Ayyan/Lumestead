import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/core/logging/sensitive_redactor.dart';

void main() {
  group('SensitiveRedactor', () {
    test('redacts GitHub App user, refresh, PAT, and Bearer tokens', () {
      const sample =
          'HTTP 401 Authorization: Bearer ghu_1234567890abcdef1234 '
          'refresh=ghr_abcdef1234567890abcd '
          'pat=github_pat_11ABCDEFG_0123456789abcdef '
          'url=https://example.com/cb?access_token=secret_val&code=abc123';

      final redacted = SensitiveRedactor.redact(sample);
      expect(redacted, isNot(contains('ghu_')));
      expect(redacted, isNot(contains('ghr_')));
      expect(redacted, isNot(contains('github_pat_')));
      expect(redacted, isNot(contains('secret_val')));
      expect(redacted, isNot(contains('abc123')));
      expect(redacted, contains('[REDACTED_TOKEN]'));
      expect(redacted, contains('[REDACTED]'));
    });
  });
}
