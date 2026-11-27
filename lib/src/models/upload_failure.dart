import 'package:flutter/foundation.dart';

import 'failure_category.dart';

/// Represents a typed failure encountered during an upload attempt.
@immutable
class UploadFailure {
  /// The categorical classification of the failure.
  final FailureCategory category;

  /// Whether the failure is considered transient and eligible for retry.
  final bool isRetryable;

  /// A sanitized, log-safe error description (contains no tokens or credentials).
  final String message;

  /// The HTTP status code, if the failure was triggered by an HTTP response.
  final int? statusCode;

  /// Server-requested backoff duration (from `Retry-After`), if supplied.
  final Duration? retryAfter;

  /// The underlying exception or error object, available for debugging.
  final Object? underlyingCause;

  const UploadFailure({
    required this.category,
    required this.isRetryable,
    required this.message,
    this.statusCode,
    this.retryAfter,
    this.underlyingCause,
  });

  /// Serializes to a JSON-compatible map for persistence (excluding sensitive cause).
  Map<String, dynamic> toJson() => {
    'category': category.name,
    'isRetryable': isRetryable,
    'message': message,
    if (statusCode != null) 'statusCode': statusCode,
    if (retryAfter != null) 'retryAfterMs': retryAfter!.inMilliseconds,
  };

  /// Recreates a failure from persisted JSON.
  factory UploadFailure.fromJson(Map<String, dynamic> json) {
    final catName = json['category'] as String?;
    final category = FailureCategory.values.firstWhere(
      (e) => e.name == catName,
      orElse: () => FailureCategory.unknown,
    );
    final retryAfterMs = json['retryAfterMs'] as int?;
    return UploadFailure(
      category: category,
      isRetryable: json['isRetryable'] as bool? ?? false,
      message: json['message'] as String? ?? 'Unknown error',
      statusCode: json['statusCode'] as int?,
      retryAfter: retryAfterMs != null
          ? Duration(milliseconds: retryAfterMs)
          : null,
    );
  }

  @override
  String toString() {
    final buffer = StringBuffer(
      'UploadFailure($category, retryable: $isRetryable: $message',
    );
    if (statusCode != null) buffer.write(', status: $statusCode');
    if (retryAfter != null) buffer.write(', retryAfter: $retryAfter');
    buffer.write(')');
    return buffer.toString();
  }
}
