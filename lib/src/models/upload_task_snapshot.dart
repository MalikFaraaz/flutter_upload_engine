import 'package:flutter/foundation.dart';

import 'upload_status.dart';
import 'upload_failure.dart';

/// Immutable snapshot representing the observed state of an upload task at a specific moment.
@immutable
class UploadTaskSnapshot {
  /// Unique task identifier.
  final String taskId;

  /// Current lifecycle status.
  final UploadStatus status;

  /// Number of bytes successfully transmitted so far in the current session.
  final int bytesSent;

  /// Total expected file size in bytes (-1 if unknown).
  final int totalBytes;

  /// Progress ratio clamped between 0.0 and 1.0. Returns 0.0 if [totalBytes] <= 0.
  final double progress;

  /// Current upload speed in bytes per second (smoothed over rolling window/EMA), or null.
  final double? speed;

  /// Estimated time remaining, or null if speed is 0 or total bytes unknown.
  final Duration? eta;

  /// Number of execution attempts made for this task.
  final int attemptCount;

  /// Timestamp when the task was first enqueued.
  final DateTime createdAt;

  /// Timestamp when this snapshot was created.
  final DateTime updatedAt;

  /// The most recent error encountered by this task, if any.
  final UploadFailure? lastError;

  /// The scheduled timestamp for the next retry attempt, if status is [UploadStatus.retryScheduled].
  final DateTime? nextRetryAt;

  /// Remote session or upload identifier returned by the server, if applicable.
  final String? remoteUploadId;

  /// Associated non-sensitive metadata.
  final Map<String, String> metadata;

  const UploadTaskSnapshot({
    required this.taskId,
    required this.status,
    this.bytesSent = 0,
    this.totalBytes = -1,
    this.progress = 0.0,
    this.speed,
    this.eta,
    this.attemptCount = 0,
    required this.createdAt,
    required this.updatedAt,
    this.lastError,
    this.nextRetryAt,
    this.remoteUploadId,
    this.metadata = const {},
  });

  /// Convenient integer percentage (0 to 100).
  int get progressPercent => (progress * 100).clamp(0, 100).toInt();

  /// Whether the task has reached a terminal state (succeeded, failed, cancelled).
  bool get isTerminal => status.isTerminal;

  /// Whether the task is explicitly paused.
  bool get isPaused => status.isPaused;

  /// Whether the task is actively transmitting bytes.
  bool get isUploading => status == UploadStatus.uploading;

  /// Creates a copy of this snapshot with updated fields.
  UploadTaskSnapshot copyWith({
    UploadStatus? status,
    int? bytesSent,
    int? totalBytes,
    double? progress,
    double? speed,
    Duration? eta,
    int? attemptCount,
    DateTime? updatedAt,
    UploadFailure? lastError,
    DateTime? nextRetryAt,
    String? remoteUploadId,
    Map<String, String>? metadata,
  }) {
    return UploadTaskSnapshot(
      taskId: taskId,
      status: status ?? this.status,
      bytesSent: bytesSent ?? this.bytesSent,
      totalBytes: totalBytes ?? this.totalBytes,
      progress: progress ?? this.progress,
      speed: speed ?? this.speed,
      eta: eta ?? this.eta,
      attemptCount: attemptCount ?? this.attemptCount,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastError: lastError ?? this.lastError,
      nextRetryAt: nextRetryAt ?? this.nextRetryAt,
      remoteUploadId: remoteUploadId ?? this.remoteUploadId,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  String toString() =>
      'UploadTaskSnapshot(id: $taskId, status: ${status.name}, progress: $progressPercent%, speed: ${speed?.toStringAsFixed(0)} B/s, attempts: $attemptCount)';
}
