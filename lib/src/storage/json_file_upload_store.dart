import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/persisted_task_record.dart';
import '../ports/upload_store.dart';

/// File-backed persistent task store using atomic JSON file writes.
///
/// Each task is saved in its own file under `<directory>/tasks/<taskId>.json`.
/// Updates are written to `<taskId>.json.tmp` and atomically renamed to prevent corruption.
/// Any corrupt JSON files discovered during read or initialization are quarantined to
/// `<directory>/quarantine/` rather than throwing an unrecoverable exception.
class JsonFileUploadStore implements UploadStore {
  final Directory directory;
  late final Directory _tasksDir;
  late final Directory _quarantineDir;
  bool _initialized = false;

  JsonFileUploadStore({required this.directory});

  @override
  Future<void> initialize() async {
    if (_initialized) return;

    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    _tasksDir = Directory(p.join(directory.path, 'tasks'));
    if (!await _tasksDir.exists()) {
      await _tasksDir.create(recursive: true);
    }

    _quarantineDir = Directory(p.join(directory.path, 'quarantine'));
    if (!await _quarantineDir.exists()) {
      await _quarantineDir.create(recursive: true);
    }

    _initialized = true;
  }

  void _checkInitialized() {
    if (!_initialized) {
      throw StateError('JsonFileUploadStore must be initialized before use.');
    }
  }

  File _getTaskFile(String taskId) =>
      File(p.join(_tasksDir.path, '$taskId.json'));

  File _getTempFile(String taskId) =>
      File(p.join(_tasksDir.path, '$taskId.json.tmp'));

  @override
  Future<void> saveTask(PersistedTaskRecord record) async {
    _checkInitialized();

    final targetFile = _getTaskFile(record.taskId);
    final tempFile = _getTempFile(record.taskId);

    final jsonString = jsonEncode(record.toJson());

    // Atomic write pattern: write to .tmp then rename to target
    await tempFile.writeAsString(jsonString, flush: true);

    try {
      if (Platform.isWindows && await targetFile.exists()) {
        // Windows File.rename may fail if destination exists
        await targetFile.delete();
      }
      await tempFile.rename(targetFile.path);
    } catch (_) {
      // Fallback: copy and delete temp file
      await tempFile.copy(targetFile.path);
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    }
  }

  @override
  Future<PersistedTaskRecord?> getTask(String taskId) async {
    _checkInitialized();
    final file = _getTaskFile(taskId);
    if (!await file.exists()) return null;

    try {
      final content = await file.readAsString();
      final map = jsonDecode(content) as Map<String, dynamic>;
      return PersistedTaskRecord.fromJson(map);
    } catch (e) {
      await _quarantineCorruptFile(file, taskId);
      return null;
    }
  }

  @override
  Future<List<PersistedTaskRecord>> getAllTasks() async {
    _checkInitialized();
    final records = <PersistedTaskRecord>[];

    final entities = await _tasksDir.list().toList();
    for (final entity in entities) {
      if (entity is File && entity.path.endsWith('.json')) {
        final taskId = p.basenameWithoutExtension(entity.path);
        try {
          final content = await entity.readAsString();
          final map = jsonDecode(content) as Map<String, dynamic>;
          records.add(PersistedTaskRecord.fromJson(map));
        } catch (e) {
          await _quarantineCorruptFile(entity, taskId);
        }
      }
    }

    return records;
  }

  @override
  Future<void> deleteTask(String taskId) async {
    _checkInitialized();
    final file = _getTaskFile(taskId);
    if (await file.exists()) {
      await file.delete();
    }
    final tempFile = _getTempFile(taskId);
    if (await tempFile.exists()) {
      await tempFile.delete();
    }
  }

  @override
  Future<void> clear() async {
    _checkInitialized();
    final entities = await _tasksDir.list().toList();
    for (final entity in entities) {
      if (entity is File) {
        await entity.delete();
      }
    }
  }

  @override
  Future<void> close() async {
    _initialized = false;
  }

  Future<void> _quarantineCorruptFile(File corruptFile, String taskId) async {
    try {
      final destPath = p.join(
        _quarantineDir.path,
        '$taskId.${DateTime.now().millisecondsSinceEpoch}.corrupt',
      );
      await corruptFile.rename(destPath);
    } catch (_) {
      // If rename fails, try delete to prevent repeated crash
      try {
        await corruptFile.delete();
      } catch (_) {}
    }
  }
}
