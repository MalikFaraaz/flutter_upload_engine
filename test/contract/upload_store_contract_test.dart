import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_upload_engine/flutter_upload_engine.dart';

void main() {
  group('UploadStore Contract', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('store_test_');
    });

    tearDown(() async {
      try {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    });

    PersistedTaskRecord makeSampleRecord(String id) {
      return PersistedTaskRecord(
        taskId: id,
        filePath: '/data/files/$id.jpg',
        expectedFileSize: 1024,
        expectedLastModifiedMs: 50000,
        uriString: 'https://api.example.com/upload',
        method: UploadMethod.multipart,
        fileFieldName: 'photo',
        fileName: '$id.jpg',
        priority: UploadPriority.normal,
        idempotencyKey: id,
        status: UploadStatus.queued,
        createdAtMs: 1000,
        updatedAtMs: 1000,
      );
    }

    test(
      'JsonFileUploadStore performs atomic writes and task retrieval',
      () async {
        final store = JsonFileUploadStore(directory: tempDir);
        await store.initialize();

        final record1 = makeSampleRecord('task_1');
        await store.saveTask(record1);

        final retrieved = await store.getTask('task_1');
        expect(retrieved, isNotNull);
        expect(retrieved!.taskId, 'task_1');
        expect(retrieved.fileName, 'task_1.jpg');
        expect(retrieved.expectedFileSize, 1024);

        // Verify getAllTasks
        final all = await store.getAllTasks();
        expect(all.length, 1);
        expect(all.first.taskId, 'task_1');

        // Update task
        final updated = record1.copyWith(
          status: UploadStatus.uploading,
          attemptCount: 1,
        );
        await store.saveTask(updated);

        final retrievedUpdated = await store.getTask('task_1');
        expect(retrievedUpdated!.status, UploadStatus.uploading);
        expect(retrievedUpdated.attemptCount, 1);

        // Delete task
        await store.deleteTask('task_1');
        expect(await store.getTask('task_1'), isNull);
        expect(await store.getAllTasks(), isEmpty);

        await store.close();
      },
    );

    test(
      'JsonFileUploadStore quarantines corrupt records without crashing',
      () async {
        final store = JsonFileUploadStore(directory: tempDir);
        await store.initialize();

        // Write a valid task
        await store.saveTask(makeSampleRecord('valid_task'));

        // Manually create a corrupt JSON file in tasks dir
        final tasksDir = Directory('${tempDir.path}/tasks');
        final corruptFile = File('${tasksDir.path}/corrupt_task.json');
        await corruptFile.writeAsString('{{INVALID_JSON::CORRUPT_BYTES}}');

        // getAllTasks should retrieve the valid task and quarantine the corrupt one
        final all = await store.getAllTasks();
        expect(all.length, 1);
        expect(all.first.taskId, 'valid_task');

        // Check quarantine folder contains the corrupt file
        final quarantineDir = Directory('${tempDir.path}/quarantine');
        final quarantinedFiles = await quarantineDir.list().toList();
        expect(quarantinedFiles, isNotEmpty);

        await store.close();
      },
    );

    test('InMemoryUploadStore satisfies storage contract', () async {
      final store = InMemoryUploadStore();
      await store.initialize();

      final record = makeSampleRecord('mem_1');
      await store.saveTask(record);

      expect(await store.getTask('mem_1'), isNotNull);
      expect(await store.getAllTasks(), hasLength(1));

      await store.deleteTask('mem_1');
      expect(await store.getTask('mem_1'), isNull);
      await store.close();
    });
  });
}
