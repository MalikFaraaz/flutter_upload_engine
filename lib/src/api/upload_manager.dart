import 'dart:async';
import 'dart:io';

import '../core/queue_scheduler.dart';
import '../core/state_machine.dart';
import '../core/upload_executor.dart';
import '../models/persisted_task_record.dart';
import '../models/upload_config.dart';
import '../models/upload_request.dart';
import '../models/upload_result.dart';
import '../models/upload_status.dart';
import '../models/upload_task_snapshot.dart';
import '../ports/cancellation_signal.dart';
import '../ports/clock.dart';
import '../ports/connectivity_monitor.dart';
import '../ports/upload_store.dart';
import '../ports/upload_transport.dart';
import '../storage/json_file_upload_store.dart';
import '../transport/http_upload_transport.dart';
import '../utils/file_validator.dart';
import 'upload_task.dart';

/// Public facade coordinating upload queues, persistence, lifecycle transitions,
/// retries, and network connectivity.
class UploadManager {
  final UploadConfig config;
  final UploadTransport transport;
  final UploadStore store;
  final ConnectivityMonitor connectivity;
  final Clock clock;

  late final QueueScheduler _scheduler;
  late final UploadExecutor _executor;

  bool _initialized = false;
  bool _disposed = false;

  final Map<String, UploadTaskSnapshot> _snapshots = {};
  final Map<String, StreamController<UploadTaskSnapshot>> _taskControllers = {};
  final StreamController<List<UploadTaskSnapshot>> _queueController =
      StreamController<List<UploadTaskSnapshot>>.broadcast();

  final Map<String, Completer<UploadResult>> _resultCompleters = {};
  final Map<String, CancellationSignal> _activeCancellations = {};
  final Map<String, CredentialProvider> _credentialProviders = {};
  final Map<String, Timer> _scheduledRetryTimers = {};

  StreamSubscription<bool>? _connectivitySub;
  Timer? _retryTimer;

  UploadManager({
    this.config = const UploadConfig(),
    UploadTransport? transport,
    UploadStore? store,
    ConnectivityMonitor? connectivity,
    this.clock = const SystemClock(),
  }) : transport = transport ?? HttpUploadTransport(),
       store =
           store ??
           JsonFileUploadStore(
             directory: Directory(
               '${Directory.systemTemp.path}/upload_engine_store',
             ),
           ),
       connectivity = connectivity ?? DefaultConnectivityMonitor() {
    _scheduler = QueueScheduler(
      maxConcurrentUploads: config.maxConcurrentUploads,
      perHostLimit: config.perHostLimit,
    );
    _executor = UploadExecutor(
      config: config,
      transport: this.transport,
      store: this.store,
      connectivity: this.connectivity,
      clock: clock,
    );
  }

  /// Initializes the storage engine and recovers persisted tasks.
  ///
  /// This method is idempotent. Unfinished tasks interrupted by an app kill
  /// or system restart are safely recovered and scheduled.
  Future<void> initialize() async {
    if (_initialized) return;
    if (_disposed) throw StateError('UploadManager is already disposed.');

    await store.initialize();

    // Recover persisted tasks
    final persistedTasks = await store.getAllTasks();
    final now = clock.now;

    for (final task in persistedTasks) {
      var recoveredTask = task;

      // Reconcile tasks that were actively executing when the app was terminated
      if (task.status == UploadStatus.uploading ||
          task.status == UploadStatus.preparing) {
        recoveredTask = task.copyWith(
          status: UploadStatus.queued,
          updatedAtMs: now.millisecondsSinceEpoch,
        );
        await store.saveTask(recoveredTask);
      }

      // Re-register queued and retryScheduled tasks
      _scheduler.registerTask(recoveredTask);

      _updateSnapshot(
        UploadTaskSnapshot(
          taskId: recoveredTask.taskId,
          status: recoveredTask.status,
          attemptCount: recoveredTask.attemptCount,
          createdAt: DateTime.fromMillisecondsSinceEpoch(
            recoveredTask.createdAtMs,
          ),
          updatedAt: DateTime.fromMillisecondsSinceEpoch(
            recoveredTask.updatedAtMs,
          ),
          lastError: recoveredTask.lastError,
          nextRetryAt: recoveredTask.nextRetryAtMs != null
              ? DateTime.fromMillisecondsSinceEpoch(
                  recoveredTask.nextRetryAtMs!,
                )
              : null,
          metadata: recoveredTask.metadata,
        ),
      );
    }

    // Listen to network changes
    _connectivitySub = connectivity.onConnectivityChanged.listen((isOnline) {
      if (isOnline) {
        _onNetworkRestored();
      }
    });

    // Start periodic check for scheduled retries
    _retryTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _checkScheduledRetries();
    });

    _initialized = true;
    _scheduleNext();
  }

  void _checkInitialized() {
    if (!_initialized) {
      throw StateError(
        'UploadManager must be initialized before use. Call initialize() first.',
      );
    }
    if (_disposed) {
      throw StateError('UploadManager has been disposed.');
    }
  }

  /// Enqueues an upload request. Returns a handle to the task immediately
  /// after durable local persistence.
  Future<UploadTask> enqueue(UploadRequest request) async {
    _checkInitialized();

    // 1. Validate request parameters
    request.validate(
      allowClearTextHttp: config.allowClearTextHttp,
      maxMetadataSizeBytes: config.maxMetadataSize,
    );

    // 2. Inspect and verify source file
    final verifiedFile = await FileValidator.verify(request.filePath);

    final now = clock.now;
    final record = PersistedTaskRecord(
      taskId: request.id,
      filePath: request.filePath,
      expectedFileSize: verifiedFile.size,
      expectedLastModifiedMs: verifiedFile.lastModifiedMs,
      uriString: request.uri.toString(),
      method: request.method,
      fileFieldName: request.fileFieldName,
      fileName: request.fileName,
      mimeType: request.mimeType,
      metadata: request.metadata,
      staticHeaders: request.headers,
      priority: request.priority,
      idempotencyKey: request.idempotencyKey,
      status: UploadStatus.queued,
      attemptCount: 0,
      createdAtMs: now.millisecondsSinceEpoch,
      updatedAtMs: now.millisecondsSinceEpoch,
      retryPolicy: request.retryPolicy,
      managedCopy: request.managedCopy,
      tags: request.tags,
    );

    // 3. Persist to storage
    await store.saveTask(record);

    if (request.credentialProvider != null) {
      _credentialProviders[request.id] = request.credentialProvider!;
    }

    final initialSnapshot = UploadTaskSnapshot(
      taskId: record.taskId,
      status: UploadStatus.queued,
      totalBytes: verifiedFile.size,
      createdAt: now,
      updatedAt: now,
      metadata: record.metadata,
    );
    _updateSnapshot(initialSnapshot);

    _scheduler.registerTask(record);

    final completer = Completer<UploadResult>();
    _resultCompleters[record.taskId] = completer;

    _scheduleNext();

    return UploadTask(
      id: record.taskId,
      result: completer.future,
      snapshots: watchTask(record.taskId),
      latestSnapshot: () => _snapshots[record.taskId] ?? initialSnapshot,
      onPause: () => pause(record.taskId),
      onResume: () => resume(record.taskId),
      onCancel: () => cancel(record.taskId),
      onRetry: () => retry(record.taskId),
    );
  }

  /// Enqueues multiple upload requests in batch.
  Future<List<UploadTask>> enqueueBatch(List<UploadRequest> requests) async {
    final tasks = <UploadTask>[];
    for (final req in requests) {
      tasks.add(await enqueue(req));
    }
    return tasks;
  }

  /// Observes real-time state and progress snapshots for a specific [taskId].
  Stream<UploadTaskSnapshot> watchTask(String taskId) {
    _checkInitialized();
    final controller = _taskControllers.putIfAbsent(
      taskId,
      () => StreamController<UploadTaskSnapshot>.broadcast(),
    );

    final current = _snapshots[taskId];
    if (current != null) {
      // Emit current snapshot on next microtask so new listener receives state
      scheduleMicrotask(() {
        if (!controller.isClosed) {
          controller.add(current);
        }
      });
    }

    return controller.stream;
  }

  /// Observes changes to all tasks in the queue.
  Stream<List<UploadTaskSnapshot>> watchQueue() {
    _checkInitialized();
    scheduleMicrotask(() {
      if (!_queueController.isClosed) {
        _queueController.add(_snapshots.values.toList());
      }
    });
    return _queueController.stream;
  }

  /// Retrieves the latest snapshot for [taskId], or null if not found.
  Future<UploadTaskSnapshot?> getTask(String taskId) async {
    _checkInitialized();
    return _snapshots[taskId];
  }

  /// Retrieves snapshots of all known tasks.
  Future<List<UploadTaskSnapshot>> getAllTasks() async {
    _checkInitialized();
    return _snapshots.values.toList();
  }

  /// Pauses an active or queued upload task.
  Future<bool> pause(String taskId) async {
    _checkInitialized();
    final record = await store.getTask(taskId);
    if (record == null) return false;

    if (!StateMachine.canTransition(
      current: record.status,
      next: UploadStatus.paused,
    )) {
      return false;
    }

    // If actively running, abort current transport request
    final cancellation = _activeCancellations[taskId];
    if (cancellation != null) {
      cancellation.cancel('Task paused by user');
    }

    _scheduler.removeTask(taskId);

    final now = clock.now;
    final updated = record.copyWith(
      status: UploadStatus.paused,
      updatedAtMs: now.millisecondsSinceEpoch,
    );
    await store.saveTask(updated);

    _updateSnapshot(
      (_snapshots[taskId] ??
              UploadTaskSnapshot(
                taskId: taskId,
                status: UploadStatus.paused,
                createdAt: DateTime.fromMillisecondsSinceEpoch(
                  updated.createdAtMs,
                ),
                updatedAt: now,
              ))
          .copyWith(status: UploadStatus.paused, updatedAt: now),
    );

    _scheduleNext();
    return true;
  }

  /// Resumes a paused upload task.
  Future<bool> resume(String taskId) async {
    _checkInitialized();
    final record = await store.getTask(taskId);
    if (record == null) return false;

    if (!StateMachine.canTransition(
      current: record.status,
      next: UploadStatus.queued,
    )) {
      return false;
    }

    final now = clock.now;
    final updated = record.copyWith(
      status: UploadStatus.queued,
      updatedAtMs: now.millisecondsSinceEpoch,
    );
    await store.saveTask(updated);

    _updateSnapshot(
      (_snapshots[taskId] ??
              UploadTaskSnapshot(
                taskId: taskId,
                status: UploadStatus.queued,
                createdAt: DateTime.fromMillisecondsSinceEpoch(
                  updated.createdAtMs,
                ),
                updatedAt: now,
              ))
          .copyWith(status: UploadStatus.queued, updatedAt: now),
    );

    _scheduler.registerTask(updated);
    _scheduleNext();
    return true;
  }

  /// Cancels an upload task.
  Future<bool> cancel(String taskId) async {
    _checkInitialized();
    final record = await store.getTask(taskId);
    if (record == null || record.status.isTerminal) return false;

    final cancellation = _activeCancellations[taskId];
    if (cancellation != null) {
      cancellation.cancel('Task cancelled by user');
    }

    _scheduler.removeTask(taskId);

    final now = clock.now;
    final updated = record.copyWith(
      status: UploadStatus.cancelled,
      updatedAtMs: now.millisecondsSinceEpoch,
    );
    await store.saveTask(updated);

    _updateSnapshot(
      (_snapshots[taskId] ??
              UploadTaskSnapshot(
                taskId: taskId,
                status: UploadStatus.cancelled,
                createdAt: DateTime.fromMillisecondsSinceEpoch(
                  updated.createdAtMs,
                ),
                updatedAt: now,
              ))
          .copyWith(status: UploadStatus.cancelled, updatedAt: now),
    );

    final completer = _resultCompleters.remove(taskId);
    if (completer != null && !completer.isCompleted) {
      completer.completeError(
        const CancellationException('Task cancelled by user'),
      );
    }

    _scheduleNext();
    return true;
  }

  /// Retries a previously failed or cancelled upload task.
  Future<bool> retry(String taskId) async {
    _checkInitialized();
    final record = await store.getTask(taskId);
    if (record == null) return false;

    if (!StateMachine.canTransition(
      current: record.status,
      next: UploadStatus.queued,
      isExplicitRetry: true,
    )) {
      return false;
    }

    final now = clock.now;
    final updated = record.copyWith(
      status: UploadStatus.queued,
      updatedAtMs: now.millisecondsSinceEpoch,
      lastError: null,
      nextRetryAtMs: null,
    );
    await store.saveTask(updated);

    _updateSnapshot(
      (_snapshots[taskId] ??
              UploadTaskSnapshot(
                taskId: taskId,
                status: UploadStatus.queued,
                createdAt: DateTime.fromMillisecondsSinceEpoch(
                  updated.createdAtMs,
                ),
                updatedAt: now,
              ))
          .copyWith(
            status: UploadStatus.queued,
            updatedAt: now,
            lastError: null,
            nextRetryAt: null,
          ),
    );

    _scheduler.registerTask(updated);
    _scheduleNext();
    return true;
  }

  /// Cleans up finished tasks older than [olderThan] from storage and memory.
  Future<int> cleanUp({Duration olderThan = const Duration(days: 7)}) async {
    _checkInitialized();
    final cutoff = clock.now.subtract(olderThan).millisecondsSinceEpoch;
    final all = await store.getAllTasks();
    var removedCount = 0;

    for (final task in all) {
      if (task.status.isTerminal && task.updatedAtMs < cutoff) {
        await store.deleteTask(task.taskId);
        _snapshots.remove(task.taskId);
        final ctrl = _taskControllers.remove(task.taskId);
        await ctrl?.close();
        _resultCompleters.remove(task.taskId);
        _credentialProviders.remove(task.taskId);
        removedCount++;
      }
    }

    if (removedCount > 0 && !_queueController.isClosed) {
      _queueController.add(_snapshots.values.toList());
    }

    return removedCount;
  }

  void _scheduleNext() {
    if (_disposed || !_initialized) return;

    final eligible = _scheduler.selectEligibleTasks();
    for (final task in eligible) {
      _executeTask(task);
    }
  }

  Future<void> _executeTask(PersistedTaskRecord task) async {
    _scheduler.markTaskStarted(task);

    final cancellation = CancellationSignal();
    _activeCancellations[task.taskId] = cancellation;

    try {
      final result = await _executor.execute(
        record: task,
        cancellation: cancellation,
        credentialProvider: _credentialProviders[task.taskId],
        onSnapshot: (snapshot) {
          _updateSnapshot(snapshot);
        },
      );

      final completer = _resultCompleters.remove(task.taskId);
      if (completer != null && !completer.isCompleted) {
        completer.complete(result);
      }
    } catch (error) {
      final latest = _snapshots[task.taskId];
      if (latest?.status == UploadStatus.retryScheduled) {
        // Keep the completer alive for the scheduled retry
      } else {
        final completer = _resultCompleters.remove(task.taskId);
        if (completer != null && !completer.isCompleted) {
          completer.completeError(error);
        }
      }
    } finally {
      _activeCancellations.remove(task.taskId);
      _scheduler.markTaskFinished(task.taskId);
      _scheduleNext();
    }
  }

  void _onNetworkRestored() async {
    final all = await store.getAllTasks();
    final now = clock.now;
    for (final task in all) {
      if (task.status == UploadStatus.waitingForNetwork) {
        final updated = task.copyWith(
          status: UploadStatus.queued,
          updatedAtMs: now.millisecondsSinceEpoch,
        );
        await store.saveTask(updated);
        _updateSnapshot(
          (_snapshots[task.taskId] ??
                  UploadTaskSnapshot(
                    taskId: task.taskId,
                    status: UploadStatus.queued,
                    createdAt: DateTime.fromMillisecondsSinceEpoch(
                      task.createdAtMs,
                    ),
                    updatedAt: now,
                  ))
              .copyWith(status: UploadStatus.queued, updatedAt: now),
        );

        _scheduler.registerTask(updated);
      }
    }
    _scheduleNext();
  }

  void _checkScheduledRetries() async {
    if (_disposed || !_initialized) return;

    final all = await store.getAllTasks();
    final now = clock.now;

    for (final task in all) {
      if (task.status == UploadStatus.retryScheduled &&
          task.nextRetryAtMs != null) {
        final retryTime = DateTime.fromMillisecondsSinceEpoch(
          task.nextRetryAtMs!,
        );
        if (now.isAfter(retryTime) || now.isAtSameMomentAs(retryTime)) {
          final updated = task.copyWith(
            status: UploadStatus.queued,
            updatedAtMs: now.millisecondsSinceEpoch,
          );
          await store.saveTask(updated);
          _updateSnapshot(
            (_snapshots[task.taskId] ??
                    UploadTaskSnapshot(
                      taskId: task.taskId,
                      status: UploadStatus.queued,
                      createdAt: DateTime.fromMillisecondsSinceEpoch(
                        task.createdAtMs,
                      ),
                      updatedAt: now,
                    ))
                .copyWith(status: UploadStatus.queued, updatedAt: now),
          );

          _scheduler.registerTask(updated);
          _scheduleNext();
        }
      }
    }
  }

  void _updateSnapshot(UploadTaskSnapshot snapshot) {
    _snapshots[snapshot.taskId] = snapshot;

    if (snapshot.status == UploadStatus.retryScheduled &&
        snapshot.nextRetryAt != null) {
      _scheduleRetryTimer(snapshot.taskId, snapshot.nextRetryAt!);
    } else {
      _scheduledRetryTimers.remove(snapshot.taskId)?.cancel();
    }

    final ctrl = _taskControllers[snapshot.taskId];
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(snapshot);
    }

    if (!_queueController.isClosed) {
      _queueController.add(_snapshots.values.toList());
    }
  }

  void _scheduleRetryTimer(String taskId, DateTime nextRetryAt) {
    _scheduledRetryTimers[taskId]?.cancel();
    final delay = nextRetryAt.difference(clock.now);
    final timerDelay = delay.isNegative ? Duration.zero : delay;

    _scheduledRetryTimers[taskId] = Timer(timerDelay, () async {
      _scheduledRetryTimers.remove(taskId);
      if (_disposed || !_initialized) return;

      final record = await store.getTask(taskId);
      if (record != null && record.status == UploadStatus.retryScheduled) {
        final now = clock.now;
        final updated = record.copyWith(
          status: UploadStatus.queued,
          updatedAtMs: now.millisecondsSinceEpoch,
        );
        await store.saveTask(updated);
        _updateSnapshot(
          (_snapshots[taskId] ??
                  UploadTaskSnapshot(
                    taskId: taskId,
                    status: UploadStatus.queued,
                    createdAt: DateTime.fromMillisecondsSinceEpoch(
                      record.createdAtMs,
                    ),
                    updatedAt: now,
                  ))
              .copyWith(status: UploadStatus.queued, updatedAt: now),
        );

        _scheduler.registerTask(updated);
        _scheduleNext();
      }
    });
  }

  /// Disposes the manager and releases active resources.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;

    _retryTimer?.cancel();
    for (final timer in _scheduledRetryTimers.values) {
      timer.cancel();
    }
    _scheduledRetryTimers.clear();
    await _connectivitySub?.cancel();

    // Cancel all active transfers
    for (final entry in _activeCancellations.entries) {
      entry.value.cancel('UploadManager disposed');
    }
    _activeCancellations.clear();

    for (final ctrl in _taskControllers.values) {
      await ctrl.close();
    }
    _taskControllers.clear();

    await _queueController.close();
    _scheduler.clear();
    await transport.dispose();
    await store.close();
    connectivity.dispose();
  }
}
