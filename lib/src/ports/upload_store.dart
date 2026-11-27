import '../models/persisted_task_record.dart';

/// Contract for durable local task storage and lifecycle recovery.
abstract interface class UploadStore {
  /// Initializes the storage engine, applying schema migrations if necessary.
  Future<void> initialize();

  /// Persists or updates the task record atomically.
  Future<void> saveTask(PersistedTaskRecord record);

  /// Retrieves a task by its unique [taskId], or null if not found.
  Future<PersistedTaskRecord?> getTask(String taskId);

  /// Retrieves all persisted task records.
  Future<List<PersistedTaskRecord>> getAllTasks();

  /// Deletes a persisted task record by [taskId].
  Future<void> deleteTask(String taskId);

  /// Clears all tasks from storage.
  Future<void> clear();

  /// Closes any open file handles or resources.
  Future<void> close();
}
