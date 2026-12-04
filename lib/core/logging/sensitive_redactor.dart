/// Strips GitHub tokens, Authorization headers, and sensitive query parameters
/// before any diagnostic string reaches logs, UI error views, or crash output.
class SensitiveRedactor {
  const SensitiveRedactor._();

  static final RegExp _githubTokenPattern = RegExp(
    r'\b(gh[pousr]_[A-Za-z0-9_]{12,}|github_pat_[A-Za-z0-9_]{16,})\b',
  );

  static final RegExp _bearerPattern = RegExp(
    r'(Authorization\s*:\s*(?:Bearer|token)\s+)[^\s,;]+',
    caseSensitive: false,
  );

  static final RegExp _queryTokenPattern = RegExp(
    r'([?&](?:access_token|refresh_token|client_secret|code)=)[^&\s]+',
    caseSensitive: false,
  );

  static String redact(String input) {
    var out = input.replaceAll(_githubTokenPattern, '[REDACTED_TOKEN]');
    out = out.replaceAllMapped(
      _bearerPattern,
      (m) => '${m.group(1)}[REDACTED]',
    );
    out = out.replaceAllMapped(
      _queryTokenPattern,
      (m) => '${m.group(1)}[REDACTED]',
    );
    return out;
  }
}
