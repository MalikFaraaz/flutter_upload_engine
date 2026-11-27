import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_upload_engine/flutter_upload_engine.dart';

void main() {
  group('Restart Recovery Integration', () {
    late Directory tempDir;
    late File testFile;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('recovery_test_');
      testFile = File('${tempDir.path}/recovery_payload.txt');
      await testFile.writeAsString(
        'Payload to be recovered after process exit',
      );
    });

    tearDown(() async {
      try {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    });

    test('recovers interrupted uploading task upon new manager initialization', () async {
      final store = JsonFileUploadStore(directory: tempDir);
      await store.initialize();

      final stat = await testFile.stat();

      // Simulate a task that was left in "uploading" state when process crashed
      final crashedTask = PersistedTaskRecord(
        taskId: 'crashed_task_42',
        filePath: testFile.path,
        expectedFileSize: stat.size,
        expectedLastModifiedMs: stat.modified.millisecondsSinceEpoch,
        uriString: 'https://api.example.com/upload',
        method: UploadMethod.multipart,
        fileFieldName: 'file',
        fileName: 'recovery_payload.txt',
        priority: UploadPriority.high,
        idempotencyKey: 'idemp_key_42',
        status: UploadStatus.uploading, // Interrupted while uploading
        attemptCount: 1,
        createdAtMs: DateTime.now().millisecondsSinceEpoch - 5000,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch - 1000,
      );

      await store.saveTask(crashedTask);
      await store.close();

      // Now create a new manager instance simulating an app restart
      final restartedStore = JsonFileUploadStore(directory: tempDir);
      final transport = FakeUploadTransport();
      final manager = UploadManager(
        store: restartedStore,
        transport: transport,
        config: const UploadConfig(allowClearTextHttp: true),
      );

      await manager.initialize();

      // The crashed task should be recovered and executed
      final recoveredTask = await manager.getTask('crashed_task_42');
      expect(recoveredTask, isNotNull);

      // Wait for the task to finish execution and reach terminal state
      final terminalSnapshot = await manager
          .watchTask('crashed_task_42')
          .firstWhere((s) => s.isTerminal);

      expect(terminalSnapshot.status, UploadStatus.succeeded);
      expect(
        transport.recordedRequests.any((r) => r.taskId == 'crashed_task_42'),
        isTrue,
      );

      await manager.dispose();
    });
  });
}
