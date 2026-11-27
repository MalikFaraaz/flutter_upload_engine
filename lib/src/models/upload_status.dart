/// The execution state of an upload task.
enum UploadStatus {
  /// Persisted and waiting for a scheduler slot.
  queued,

  /// No acceptable network connection; task is parked.
  waitingForNetwork,

  /// Validating source, staging if configured, and preparing request.
  preparing,

  /// Bytes are currently being sent to the remote destination.
  uploading,

  /// Explicitly paused by the application or user.
  paused,

  /// A transient failure occurred; retry is scheduled for a future time.
  retryScheduled,

  /// Server accepted the upload and adapter returned success. Terminal state.
  succeeded,

  /// Permanent failure or retry budget exhausted. Terminal until explicit retry.
  failed,

  /// Cancelled by caller. Terminal state.
  cancelled;

  /// Whether this state is terminal (cannot transition further without explicit retry).
  bool get isTerminal =>
      this == UploadStatus.succeeded ||
      this == UploadStatus.failed ||
      this == UploadStatus.cancelled;

  /// Whether the task is currently paused.
  bool get isPaused => this == UploadStatus.paused;

  /// Whether the task is active (either preparing or actively uploading).
  bool get isActive =>
      this == UploadStatus.preparing || this == UploadStatus.uploading;
}
