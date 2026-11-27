import '../models/persisted_task_record.dart';
import '../ports/upload_store.dart';

/// In-memory implementation of [UploadStore] primarily used for unit testing.
class InMemoryUploadStore implements UploadStore {
  final Map<String, PersistedTaskRecord> _tasks = {};
  bool _initialized = false;

  @override
  Future<void> initialize() async {
    _initialized = true;
  }

  void _checkInitialized() {
    if (!_initialized) {
      throw StateError('InMemoryUploadStore must be initialized before use.');
    }
  }

  @override
  Future<void> saveTask(PersistedTaskRecord record) async {
    _checkInitialized();
    _tasks[record.taskId] = record;
  }

  @override
  Future<PersistedTaskRecord?> getTask(String taskId) async {
    _checkInitialized();
    return _tasks[taskId];
  }

  @override
  Future<List<PersistedTaskRecord>> getAllTasks() async {
    _checkInitialized();
    return _tasks.values.toList();
  }

  @override
  Future<void> deleteTask(String taskId) async {
    _checkInitialized();
    _tasks.remove(taskId);
  }

  @override
  Future<void> clear() async {
    _checkInitialized();
    _tasks.clear();
  }

  @override
  Future<void> close() async {
    _initialized = false;
  }
}
