import 'dart:collection';

import '../models/persisted_task_record.dart';
import '../models/upload_status.dart';

/// Manages task priority ordering, FIFO queuing, and global / per-host concurrency limits.
class QueueScheduler {
  final int maxConcurrentUploads;
  final int perHostLimit;

  /// Internal queue of waiting tasks, sorted by priority and enqueue time.
  final SplayTreeSet<PersistedTaskRecord> _waitingQueue;

  /// Map of task IDs to their current persisted record.
  final Map<String, PersistedTaskRecord> _allTasks = {};

  /// Set of currently running task IDs.
  final Set<String> _activeTaskIds = {};

  /// Map of host name to currently active upload count.
  final Map<String, int> _activePerHost = {};

  QueueScheduler({
    required this.maxConcurrentUploads,
    required this.perHostLimit,
  }) : _waitingQueue = SplayTreeSet<PersistedTaskRecord>(_compareTasks);

  /// Comparator ordering: higher priority first; if equal priority, earlier createdAtMs first (FIFO).
  static int _compareTasks(PersistedTaskRecord a, PersistedTaskRecord b) {
    // Higher priority first
    final priorityCmp = b.priority.compareTo(a.priority);
    if (priorityCmp != 0) return priorityCmp;

    // Earlier creation time first (FIFO)
    final timeCmp = a.createdAtMs.compareTo(b.createdAtMs);
    if (timeCmp != 0) return timeCmp;

    // Fallback tie-breaker: taskId
    return a.taskId.compareTo(b.taskId);
  }

  /// Adds or updates a task in the scheduler.
  void registerTask(PersistedTaskRecord task) {
    final old = _allTasks[task.taskId];
    if (old != null) {
      _waitingQueue.remove(old);
    }
    _allTasks[task.taskId] = task;

    if (task.status == UploadStatus.queued &&
        !_activeTaskIds.contains(task.taskId)) {
      _waitingQueue.add(task);
    }
  }

  /// Removes a task from the scheduler.
  void removeTask(String taskId) {
    final task = _allTasks.remove(taskId);
    if (task != null) {
      _waitingQueue.remove(task);
      if (_activeTaskIds.contains(taskId)) {
        _decrementHost(task.uriString);
        _activeTaskIds.remove(taskId);
      }
    }
  }

  /// Selects the next batch of eligible tasks to run, subject to concurrency limits.
  List<PersistedTaskRecord> selectEligibleTasks() {
    final eligible = <PersistedTaskRecord>[];
    final availableGlobalSlots = maxConcurrentUploads - _activeTaskIds.length;
    if (availableGlobalSlots <= 0) return eligible;

    final skipped = <PersistedTaskRecord>[];
    final candidateHostCounts = Map<String, int>.from(_activePerHost);

    while (_waitingQueue.isNotEmpty && eligible.length < availableGlobalSlots) {
      final candidate = _waitingQueue.first;
      _waitingQueue.remove(candidate);

      final host = _extractHost(candidate.uriString);
      final currentHostActive = candidateHostCounts[host] ?? 0;

      if (currentHostActive < perHostLimit) {
        eligible.add(candidate);
        candidateHostCounts[host] = currentHostActive + 1;
      } else {
        // Host limit reached for this specific destination, defer this task
        skipped.add(candidate);
      }
    }

    // Re-insert deferred tasks back into the waiting queue
    _waitingQueue.addAll(skipped);

    return eligible;
  }

  /// Marks a task as actively executing.
  void markTaskStarted(PersistedTaskRecord task) {
    _waitingQueue.remove(task);
    _activeTaskIds.add(task.taskId);
    final host = _extractHost(task.uriString);
    _activePerHost[host] = (_activePerHost[host] ?? 0) + 1;
  }

  /// Marks a task as completed, releasing its concurrency slot and host lease.
  void markTaskFinished(String taskId) {
    final task = _allTasks[taskId];
    if (task != null) {
      _activeTaskIds.remove(taskId);
      _decrementHost(task.uriString);
    }
  }

  void _decrementHost(String uriString) {
    final host = _extractHost(uriString);
    final count = _activePerHost[host];
    if (count != null) {
      if (count <= 1) {
        _activePerHost.remove(host);
      } else {
        _activePerHost[host] = count - 1;
      }
    }
  }

  String _extractHost(String uriString) {
    try {
      final uri = Uri.parse(uriString);
      return uri.host.toLowerCase();
    } catch (_) {
      return 'unknown';
    }
  }

  /// Number of currently active (running) tasks.
  int get activeCount => _activeTaskIds.length;

  /// Number of tasks currently queued and waiting for an execution slot.
  int get waitingCount => _waitingQueue.length;

  /// Whether a specific task is actively running.
  bool isActive(String taskId) => _activeTaskIds.contains(taskId);

  /// Clears all scheduler state.
  void clear() {
    _waitingQueue.clear();
    _allTasks.clear();
    _activeTaskIds.clear();
    _activePerHost.clear();
  }
}
