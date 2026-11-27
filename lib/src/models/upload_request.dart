import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'upload_method.dart';
import 'upload_priority.dart';
import 'retry_policy.dart';
import '../utils/uuid.dart';

/// Callback to resolve request credentials (e.g. auth tokens) immediately before transmission.
///
/// Credential results are never persisted to disk or written to log files.
typedef CredentialProvider = Future<Map<String, String>> Function();

/// Definition of an upload operation to be enqueued.
@immutable
class UploadRequest {
  /// Unique stable identifier for this upload task.
  /// If omitted, a cryptographically secure UUID v4 is automatically assigned.
  final String id;

  /// Absolute path to the source file on disk.
  final String filePath;

  /// Destination endpoint URI.
  final Uri uri;

  /// HTTP upload method (multipart or raw binary PUT/POST).
  final UploadMethod method;

  /// Form field name when using multipart upload (defaults to `'file'`).
  final String fileFieldName;

  /// File name to report in headers or multipart boundaries.
  /// Defaults to the filename basename of [filePath].
  final String fileName;

  /// MIME type of the file payload (e.g. `'image/jpeg'`).
  final String? mimeType;

  /// Non-sensitive user metadata to associate with this task.
  final Map<String, String> metadata;

  /// Static request headers.
  final Map<String, String> headers;

  /// Dynamic credential provider callback executed just-in-time before sending bytes.
  final CredentialProvider? credentialProvider;

  /// Queue priority.
  final UploadPriority priority;

  /// Idempotency key for server-side deduplication.
  /// Defaults to [id] if not explicitly specified.
  final String idempotencyKey;

  /// Optional custom retry policy override for this specific request.
  final RetryPolicy? retryPolicy;

  /// Whether the engine should copy the source file into a private managed directory
  /// to protect against cache eviction or temp file deletion by the OS.
  final bool managedCopy;

  /// Non-sensitive tags for grouping or querying uploads.
  final List<String> tags;

  UploadRequest({
    String? id,
    required File file,
    required this.uri,
    this.method = UploadMethod.multipart,
    this.fileFieldName = 'file',
    String? fileName,
    this.mimeType,
    Map<String, String>? metadata,
    Map<String, String>? headers,
    this.credentialProvider,
    this.priority = UploadPriority.normal,
    String? idempotencyKey,
    this.retryPolicy,
    this.managedCopy = false,
    List<String>? tags,
  }) : id = id ?? UuidUtil.generate(),
       filePath = file.path,
       fileName = fileName ?? p.basename(file.path),
       metadata = Map.unmodifiable(metadata ?? const {}),
       headers = Map.unmodifiable(headers ?? const {}),
       idempotencyKey = idempotencyKey ?? (id ?? UuidUtil.generate()),
       tags = List.unmodifiable(tags ?? const []);

  /// Validates request parameters against constraints.
  void validate({
    bool allowClearTextHttp = false,
    int maxMetadataSizeBytes = 65536,
  }) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Task ID cannot be empty');
    }

    if (!allowClearTextHttp && uri.scheme != 'https') {
      throw ArgumentError.value(
        uri.toString(),
        'uri',
        'Insecure HTTP schemes are not permitted unless allowClearTextHttp is enabled.',
      );
    }

    if (uri.scheme != 'https' && uri.scheme != 'http') {
      throw ArgumentError.value(
        uri.toString(),
        'uri',
        'URI scheme must be http or https, got "${uri.scheme}".',
      );
    }

    var metadataBytes = 0;
    for (final entry in metadata.entries) {
      metadataBytes += entry.key.length + entry.value.length;
    }
    if (metadataBytes > maxMetadataSizeBytes) {
      throw ArgumentError.value(
        metadataBytes,
        'metadata',
        'Metadata size exceeds maximum allowed of $maxMetadataSizeBytes bytes.',
      );
    }
  }

  /// Convenience getter for source [File].
  File get file => File(filePath);
}
