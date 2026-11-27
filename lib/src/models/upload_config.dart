import 'package:flutter/foundation.dart';

import 'retry_policy.dart';

/// Global configuration options for the upload engine.
@immutable
class UploadConfig {
  /// Maximum number of upload tasks executed concurrently across all destinations.
  final int maxConcurrentUploads;

  /// Maximum concurrent upload connections allowed to a single destination host.
  final int perHostLimit;

  /// Default retry policy applied when a task does not specify an override.
  final RetryPolicy retryPolicy;

  /// Throttling interval between progress event broadcasts to prevent UI thrashing.
  final Duration progressUpdateInterval;

  /// Maximum file size permitted for managed staging in bytes (default 500 MB).
  final int maxStagedFileSize;

  /// Whether cleartext HTTP schemes (`http://`) are permitted.
  /// Should only be enabled in development and test environments.
  final bool allowClearTextHttp;

  /// Maximum allowed byte size for user metadata attached to a task.
  final int maxMetadataSize;

  /// Optional base directory used when staging managed file copies.
  final String? stagingDirectory;

  const UploadConfig({
    this.maxConcurrentUploads = 2,
    this.perHostLimit = 2,
    this.retryPolicy = const RetryPolicy(),
    this.progressUpdateInterval = const Duration(milliseconds: 200),
    this.maxStagedFileSize = 500 * 1024 * 1024,
    this.allowClearTextHttp = false,
    this.maxMetadataSize = 65536,
    this.stagingDirectory,
  }) : assert(maxConcurrentUploads >= 1, 'maxConcurrentUploads must be >= 1'),
       assert(perHostLimit >= 1, 'perHostLimit must be >= 1'),
       assert(maxStagedFileSize > 0, 'maxStagedFileSize must be positive'),
       assert(maxMetadataSize > 0, 'maxMetadataSize must be positive');
}
