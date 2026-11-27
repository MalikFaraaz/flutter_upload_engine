import 'package:flutter/foundation.dart';

/// Represents the successful outcome of an upload operation.
@immutable
class UploadResult {
  /// Unique task identifier.
  final String taskId;

  /// HTTP status code returned by the server (typically 200, 201, or 204).
  final int statusCode;

  /// Sanitized response headers returned by the server.
  final Map<String, String> headers;

  /// Response body string received from the server.
  final String? body;

  /// Remote file identifier if extracted or provided by the server adapter.
  final String? remoteFileId;

  /// Remote publicly accessible URL if provided by the server adapter.
  final String? remoteUrl;

  const UploadResult({
    required this.taskId,
    required this.statusCode,
    this.headers = const {},
    this.body,
    this.remoteFileId,
    this.remoteUrl,
  });

  @override
  String toString() =>
      'UploadResult(taskId: $taskId, status: $statusCode, remoteFileId: $remoteFileId)';
}
