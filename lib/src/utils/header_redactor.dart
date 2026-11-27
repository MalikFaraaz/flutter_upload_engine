/// Utilities for redacting sensitive headers and credentials from debug outputs and logs.
class HeaderRedactor {
  static final Set<String> _sensitiveHeaderNames = {
    'authorization',
    'cookie',
    'set-cookie',
    'x-api-key',
    'api-key',
    'x-auth-token',
    'proxy-authorization',
    'token',
    'access-token',
  };

  /// Returns a copy of [headers] with sensitive values redacted to `'[REDACTED]'`.
  static Map<String, String> redact(Map<String, String> headers) {
    final sanitized = <String, String>{};
    for (final entry in headers.entries) {
      if (_sensitiveHeaderNames.contains(entry.key.toLowerCase().trim())) {
        sanitized[entry.key] = '[REDACTED]';
      } else {
        sanitized[entry.key] = entry.value;
      }
    }
    return sanitized;
  }
}
