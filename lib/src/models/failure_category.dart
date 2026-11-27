/// Categorization of an upload failure.
enum FailureCategory {
  /// Low-level socket, DNS, timeout, or connection drop.
  network,

  /// HTTP 429 Rate Limiting.
  rateLimited,

  /// HTTP 401 Unauthorized (candidate for credential refresh).
  unauthorized,

  /// HTTP 403 Forbidden.
  forbidden,

  /// Client-side HTTP 4xx error (validation, rejected content, etc.).
  clientError,

  /// Server-side HTTP 5xx error.
  serverError,

  /// Source file was missing, deleted, or unreadable.
  fileError,

  /// Source file was modified after enqueue time.
  fileModified,

  /// Local database or persistence error.
  storage,

  /// Cancelled by user or application.
  cancelled,

  /// Unknown or unexpected error.
  unknown,
}
