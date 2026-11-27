import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/failure_category.dart';
import '../models/persisted_task_record.dart';
import '../models/upload_config.dart';
import '../models/upload_failure.dart';
import '../models/upload_request.dart';
import '../models/upload_result.dart';
import '../models/upload_status.dart';
import '../models/upload_task_snapshot.dart';
import '../ports/cancellation_signal.dart';
import '../ports/clock.dart';
import '../ports/connectivity_monitor.dart';
import '../ports/upload_store.dart';
import '../ports/upload_transport.dart';
import '../utils/file_validator.dart';
import '../utils/progress_math.dart';
import 'retry_classifier.dart';
import 'state_machine.dart';

/// Callback invoked whenever an upload task snapshot updates.
typedef SnapshotCallback = void Function(UploadTaskSnapshot snapshot);

/// Coordinates the end-to-end execution lifecycle of an individual upload task.
class UploadExecutor {
  final UploadConfig config;
  final UploadTransport transport;
  final UploadStore store;
  final ConnectivityMonitor connectivity;
  final Clock clock;

  UploadExecutor({
    required this.config,
    required this.transport,
    required this.store,
    required this.connectivity,
    required this.clock,
  });

  /// Executes an upload task. Returns the final [UploadResult] on success,
  /// or throws an [UploadFailure] or [CancellationException] on terminal failure.
  Future<UploadResult> execute({
    required PersistedTaskRecord record,
    required CancellationSignal cancellation,
    CredentialProvider? credentialProvider,
    required SnapshotCallback onSnapshot,
  }) async {
    var currentRecord = record;
    cancellation.throwIfCancelled();

    // 1. Check network connectivity
    final isOnline = await connectivity.isConnected;
    if (!isOnline) {
      currentRecord = await _transition(
        record: currentRecord,
        to: UploadStatus.waitingForNetwork,
        onSnapshot: onSnapshot,
      );
      throw const UploadFailure(
        category: FailureCategory.network,
        isRetryable: true,
        message: 'No network connection available; task parked in waitingForNetwork.',
      );
    }

    // 2. Transition to preparing
    currentRecord = await _transition(
      record: currentRecord,
      to: UploadStatus.preparing,
      onSnapshot: onSnapshot,
    );
    cancellation.throwIfCancelled();

    // 3. Validate source file and handle staging
    String targetFilePath;
    int expectedSize;
    try {
      final verified = await FileValidator.verify(currentRecord.filePath);
      expectedSize = verified.size;

      // Check if file modified since original enqueue
      if (currentRecord.expectedFileSize > 0 &&
          currentRecord.expectedFileSize != verified.size) {
        throw const UploadFailure(
          category: FailureCategory.fileModified,
          isRetryable: false,
          message: 'Source file size changed after task was enqueued.',
        );
      }

      // Handle managed copy if requested
      if (currentRecord.managedCopy && currentRecord.stagedPath == null) {
        if (verified.size > config.maxStagedFileSize) {
          throw UploadFailure(
            category: FailureCategory.fileError,
            isRetryable: false,
            message:
                'Source file (${verified.size} bytes) exceeds maximum staged file size of ${config.maxStagedFileSize} bytes.',
          );
        }
        targetFilePath = await _stageFile(
          currentRecord.filePath,
          currentRecord.taskId,
        );
        currentRecord = currentRecord.copyWith(stagedPath: targetFilePath);
        await store.saveTask(currentRecord);
      } else {
        targetFilePath = currentRecord.stagedPath ?? currentRecord.filePath;
      }
    } catch (e) {
      final failure = e is UploadFailure
          ? e
          : RetryClassifier.classifyException(e);
      await _transition(
        record: currentRecord,
        to: UploadStatus.failed,
        lastError: failure,
        onSnapshot: onSnapshot,
      );
      throw failure;
    }

    // 4. Resolve just-in-time credentials
    final resolvedHeaders = Map<String, String>.from(
      currentRecord.staticHeaders,
    );
    resolvedHeaders['Idempotency-Key'] = currentRecord.idempotencyKey;

    if (credentialProvider != null) {
      try {
        final dynamicHeaders = await credentialProvider();
        resolvedHeaders.addAll(dynamicHeaders);
      } catch (e) {
        final failure = UploadFailure(
          category: FailureCategory.unauthorized,
          isRetryable: true,
          message:
              'Failed to resolve dynamic credentials: ${e.toString().split('\n').first}',
          underlyingCause: e,
        );
        return await _handleFailure(
          record: currentRecord,
          failure: failure,
          onSnapshot: onSnapshot,
        );
      }
    }

    cancellation.throwIfCancelled();

    // 5. Transition to uploading
    final attempt = currentRecord.attemptCount + 1;
    currentRecord = currentRecord.copyWith(attemptCount: attempt);
    currentRecord = await _transition(
      record: currentRecord,
      to: UploadStatus.uploading,
      onSnapshot: onSnapshot,
    );

    final transportRequest = UploadTransportRequest(
      taskId: currentRecord.taskId,
      uri: Uri.parse(currentRecord.uriString),
      method: currentRecord.method,
      filePath: targetFilePath,
      fileFieldName: currentRecord.fileFieldName,
      fileName: currentRecord.fileName,
      mimeType: currentRecord.mimeType,
      headers: resolvedHeaders,
      metadata: currentRecord.metadata,
    );

    // 6. Execute transport with throttled progress
    final progressCalculator = ProgressCalculator();
    DateTime lastEmitTime = clock.now;
    var totalBytesKnown = expectedSize;

    void onProgress(int sentBytes, int totalBytes) {
      totalBytesKnown = totalBytes;
      final now = clock.now;

      final shouldEmit =
          now.difference(lastEmitTime) >= config.progressUpdateInterval ||
          sentBytes == totalBytes;

      if (shouldEmit) {
        lastEmitTime = now;
        final speed = progressCalculator.update(sentBytes, now);
        final eta = ProgressCalculator.calculateEta(
          bytesSent: sentBytes,
          totalBytes: totalBytes,
          speed: speed,
        );
        final progress = ProgressCalculator.calculateProgress(
          sentBytes,
          totalBytes,
        );

        onSnapshot(
          UploadTaskSnapshot(
            taskId: currentRecord.taskId,
            status: UploadStatus.uploading,
            bytesSent: sentBytes,
            totalBytes: totalBytes,
            progress: progress,
            speed: speed,
            eta: eta,
            attemptCount: attempt,
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              currentRecord.createdAtMs,
            ),
            updatedAt: now,
            metadata: currentRecord.metadata,
          ),
        );
      }
    }

    try {
      final transportResult = await transport.send(
        transportRequest,
        onProgress: onProgress,
        cancellation: cancellation,
      );

      // Evaluate HTTP response status
      if (transportResult.statusCode >= 200 &&
          transportResult.statusCode <= 299) {
        // Mark succeeded
        await _transition(
          record: currentRecord,
          to: UploadStatus.succeeded,
          bytesSent: totalBytesKnown,
          totalBytes: totalBytesKnown,
          progress: 1.0,
          onSnapshot: onSnapshot,
        );

        // Clean up staged file if managed copy
        if (currentRecord.stagedPath != null) {
          try {
            final stagedFile = File(currentRecord.stagedPath!);
            if (await stagedFile.exists()) {
              await stagedFile.delete();
            }
          } catch (_) {}
        }

        return UploadResult(
          taskId: currentRecord.taskId,
          statusCode: transportResult.statusCode,
          headers: transportResult.headers,
          body: transportResult.body,
          remoteFileId: transportResult.remoteFileId,
          remoteUrl: transportResult.remoteUrl,
        );
      } else {
        final failure = RetryClassifier.classifyHttpResponse(
          statusCode: transportResult.statusCode,
          headers: transportResult.headers,
          body: transportResult.body,
        );
        return await _handleFailure(
          record: currentRecord,
          failure: failure,
          onSnapshot: onSnapshot,
        );
      }
    } catch (e) {
      if (cancellation.isCancelled || e is CancellationException) {
        await _transition(
          record: currentRecord,
          to: UploadStatus.cancelled,
          onSnapshot: onSnapshot,
        );
        throw CancellationException(cancellation.reason ?? 'Upload cancelled');
      }

      final failure = RetryClassifier.classifyException(e);
      return await _handleFailure(
        record: currentRecord,
        failure: failure,
        onSnapshot: onSnapshot,
      );
    }
  }

  Future<UploadResult> _handleFailure({
    required PersistedTaskRecord record,
    required UploadFailure failure,
    required SnapshotCallback onSnapshot,
  }) async {
    final policy = record.retryPolicy ?? config.retryPolicy;
    final canRetry =
        failure.isRetryable && record.attemptCount < policy.maxAttempts;

    if (canRetry) {
      final delay = policy.calculateDelay(
        record.attemptCount,
        retryAfter: failure.retryAfter,
      );
      final nextRetryAt = clock.now.add(delay);

      await _transition(
        record: record,
        to: UploadStatus.retryScheduled,
        lastError: failure,
        nextRetryAt: nextRetryAt,
        onSnapshot: onSnapshot,
      );
    } else {
      await _transition(
        record: record,
        to: UploadStatus.failed,
        lastError: failure,
        onSnapshot: onSnapshot,
      );
    }

    throw failure;
  }

  Future<PersistedTaskRecord> _transition({
    required PersistedTaskRecord record,
    required UploadStatus to,
    int? bytesSent,
    int? totalBytes,
    double? progress,
    UploadFailure? lastError,
    DateTime? nextRetryAt,
    required SnapshotCallback onSnapshot,
    bool isExplicitRetry = false,
  }) async {
    StateMachine.validateTransition(
      taskId: record.taskId,
      current: record.status,
      next: to,
      isExplicitRetry: isExplicitRetry,
    );

    final now = clock.now;
    final updated = record.copyWith(
      status: to,
      updatedAtMs: now.millisecondsSinceEpoch,
      lastError: lastError,
      nextRetryAtMs: nextRetryAt?.millisecondsSinceEpoch,
    );

    await store.saveTask(updated);

    onSnapshot(
      UploadTaskSnapshot(
        taskId: updated.taskId,
        status: to,
        bytesSent:
            bytesSent ??
            (to == UploadStatus.succeeded ? updated.expectedFileSize : 0),
        totalBytes: totalBytes ?? updated.expectedFileSize,
        progress: progress ?? (to == UploadStatus.succeeded ? 1.0 : 0.0),
        attemptCount: updated.attemptCount,
        createdAt: DateTime.fromMillisecondsSinceEpoch(updated.createdAtMs),
        updatedAt: now,
        lastError: lastError,
        nextRetryAt: nextRetryAt,
        metadata: updated.metadata,
      ),
    );

    return updated;
  }

  Future<String> _stageFile(String sourcePath, String taskId) async {
    final stagingDir = Directory(
      config.stagingDirectory ??
          p.join(Directory.systemTemp.path, 'upload_engine_staging'),
    );
    if (!await stagingDir.exists()) {
      await stagingDir.create(recursive: true);
    }

    final ext = p.extension(sourcePath);
    final targetPath = p.join(stagingDir.path, '${taskId}_staging$ext');
    final sourceFile = File(sourcePath);
    await sourceFile.copy(targetPath);
    return targetPath;
  }
}
