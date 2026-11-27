import 'dart:io';

import '../models/failure_category.dart';
import '../models/upload_failure.dart';
import '../ports/cancellation_signal.dart';

/// Classifies runtime exceptions and HTTP responses into structured [UploadFailure] objects.
class RetryClassifier {
  /// Classifies an HTTP response status code and headers into an [UploadFailure].
  static UploadFailure classifyHttpResponse({
    required int statusCode,
    Map<String, String> headers = const {},
    String? body,
  }) {
    final retryAfter = _parseRetryAfter(headers);

    if (statusCode == 429) {
      return UploadFailure(
        category: FailureCategory.rateLimited,
        isRetryable: true,
        message: 'Rate limit exceeded (HTTP 429)',
        statusCode: statusCode,
        retryAfter: retryAfter,
      );
    }

    if (statusCode == 408) {
      return UploadFailure(
        category: FailureCategory.network,
        isRetryable: true,
        message: 'Request timeout (HTTP 408)',
        statusCode: statusCode,
        retryAfter: retryAfter,
      );
    }

    if (statusCode == 401) {
      return UploadFailure(
        category: FailureCategory.unauthorized,
        isRetryable: true, // Candidate for one-time credential refresh
        message: 'Unauthorized (HTTP 401)',
        statusCode: statusCode,
        retryAfter: retryAfter,
      );
    }

    if (statusCode == 403) {
      return UploadFailure(
        category: FailureCategory.forbidden,
        isRetryable: false,
        message: 'Forbidden (HTTP 403)',
        statusCode: statusCode,
      );
    }

    if (statusCode >= 500 && statusCode <= 599) {
      // 500, 502, 503, 504 are transient server errors
      final isRetryable =
          statusCode == 500 ||
          statusCode == 502 ||
          statusCode == 503 ||
          statusCode == 504;
      return UploadFailure(
        category: FailureCategory.serverError,
        isRetryable: isRetryable,
        message: 'Server error (HTTP $statusCode)',
        statusCode: statusCode,
        retryAfter: retryAfter,
      );
    }

    if (statusCode >= 400 && statusCode <= 499) {
      return UploadFailure(
        category: FailureCategory.clientError,
        isRetryable: false,
        message: 'Client request error (HTTP $statusCode)',
        statusCode: statusCode,
      );
    }

    return UploadFailure(
      category: FailureCategory.unknown,
      isRetryable: false,
      message: 'Unexpected HTTP status code: $statusCode',
      statusCode: statusCode,
    );
  }

  /// Classifies a Dart exception or error into an [UploadFailure].
  static UploadFailure classifyException(
    Object exception, [
    StackTrace? stackTrace,
  ]) {
    if (exception is UploadFailure) {
      return exception;
    }

    if (exception is CancellationException) {
      return UploadFailure(
        category: FailureCategory.cancelled,
        isRetryable: false,
        message: exception.message,
        underlyingCause: exception,
      );
    }

    if (exception is SocketException ||
        exception is HttpException ||
        exception is HandshakeException ||
        exception is TlsException) {
      return UploadFailure(
        category: FailureCategory.network,
        isRetryable: true,
        message: 'Network connection failure: ${exception.runtimeType}',
        underlyingCause: exception,
      );
    }

    if (exception is FileSystemException) {
      return UploadFailure(
        category: FailureCategory.fileError,
        isRetryable: false,
        message: 'File access error: ${exception.message}',
        underlyingCause: exception,
      );
    }

    return UploadFailure(
      category: FailureCategory.unknown,
      isRetryable: false,
      message: 'Unexpected error: ${exception.toString().split('\n').first}',
      underlyingCause: exception,
    );
  }

  /// Parses the `Retry-After` header value into a [Duration].
  static Duration? _parseRetryAfter(Map<String, String> headers) {
    String? headerValue;
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase().trim() == 'retry-after') {
        headerValue = entry.value.trim();
        break;
      }
    }

    if (headerValue == null || headerValue.isEmpty) return null;

    // Check if it's integer seconds
    final seconds = int.tryParse(headerValue);
    if (seconds != null) {
      return Duration(seconds: seconds.clamp(0, 86400));
    }

    // Check if it's an HTTP-Date
    try {
      final date = HttpDate.parse(headerValue);
      final difference = date.difference(DateTime.now());
      if (difference.isNegative) return Duration.zero;
      return difference;
    } catch (_) {
      return null;
    }
  }
}
