import 'package:flutter/foundation.dart';

import '../models/upload_method.dart';
import 'cancellation_signal.dart';

/// Request envelope passed to [UploadTransport] containing all resolved parameters.
@immutable
class UploadTransportRequest {
  /// Unique task identifier.
  final String taskId;

  /// Destination URI.
  final Uri uri;

  /// Transmission method (multipart, binary PUT/POST).
  final UploadMethod method;

  /// Local path of the source file to stream.
  final String filePath;

  /// Multipart form field name (if method is multipart).
  final String fileFieldName;

  /// File name reported to server.
  final String fileName;

  /// MIME type of the file.
  final String? mimeType;

  /// Resolved HTTP headers (including credentials, idempotency keys, etc.).
  final Map<String, String> headers;

  /// Non-sensitive metadata fields (sent as form fields in multipart).
  final Map<String, String> metadata;

  const UploadTransportRequest({
    required this.taskId,
    required this.uri,
    required this.method,
    required this.filePath,
    required this.fileFieldName,
    required this.fileName,
    this.mimeType,
    required this.headers,
    this.metadata = const {},
  });
}

/// The response envelope returned by an [UploadTransport] execution.
@immutable
class UploadTransportResult {
  /// HTTP status code returned by the remote server.
  final int statusCode;

  /// Response headers from the remote server.
  final Map<String, String> headers;

  /// Safe response body string, if available.
  final String? body;

  /// Optional remote file ID extracted by the transport/adapter.
  final String? remoteFileId;

  /// Optional remote URL extracted by the transport/adapter.
  final String? remoteUrl;

  const UploadTransportResult({
    required this.statusCode,
    required this.headers,
    this.body,
    this.remoteFileId,
    this.remoteUrl,
  });
}

/// Transport abstraction for transmitting file bytes over the network.
abstract interface class UploadTransport {
  /// Sends the upload request to the remote server, streaming bytes and reporting progress.
  Future<UploadTransportResult> send(
    UploadTransportRequest request, {
    required void Function(int sentBytes, int totalBytes) onProgress,
    required CancellationSignal cancellation,
  });

  /// Releases any held transport resources or connections.
  Future<void> dispose() async {}
}
