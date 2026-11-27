import 'dart:async';

import '../models/upload_result.dart';
import '../models/upload_task_snapshot.dart';

/// A handle to an enqueued upload task returned immediately by [UploadManager.enqueue].
class UploadTask {
  /// The unique, stable task identifier.
  final String id;

  /// Future that completes with the final [UploadResult] on success,
  /// or throws an exception on failure or cancellation.
  final Future<UploadResult> result;

  /// Stream emitting live status and progress updates for this task.
  final Stream<UploadTaskSnapshot> snapshots;

  final UploadTaskSnapshot Function() _getLatestSnapshot;
  final Future<bool> Function() _pauseCallback;
  final Future<bool> Function() _resumeCallback;
  final Future<bool> Function() _cancelCallback;
  final Future<bool> Function() _retryCallback;

  UploadTask({
    required this.id,
    required this.result,
    required this.snapshots,
    required UploadTaskSnapshot Function() latestSnapshot,
    required Future<bool> Function() onPause,
    required Future<bool> Function() onResume,
    required Future<bool> Function() onCancel,
    required Future<bool> Function() onRetry,
  }) : _getLatestSnapshot = latestSnapshot,
       _pauseCallback = onPause,
       _resumeCallback = onResume,
       _cancelCallback = onCancel,
       _retryCallback = onRetry;

  /// The most recently observed state snapshot of this task.
  UploadTaskSnapshot get latestSnapshot => _getLatestSnapshot();

  /// Explicitly requests this task to be paused.
  Future<bool> pause() => _pauseCallback();

  /// Resumes execution of a previously paused task.
  Future<bool> resume() => _resumeCallback();

  /// Cancels this upload task.
  Future<bool> cancel() => _cancelCallback();

  /// Manually retries a failed or cancelled task.
  Future<bool> retry() => _retryCallback();
}
