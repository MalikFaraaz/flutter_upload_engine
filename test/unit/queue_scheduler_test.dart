import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_upload_engine/flutter_upload_engine.dart';
import 'package:flutter_upload_engine/src/core/queue_scheduler.dart';

void main() {
  group('QueueScheduler', () {
    late QueueScheduler scheduler;

    setUp(() {
      scheduler = QueueScheduler(maxConcurrentUploads: 2, perHostLimit: 1);
    });

    PersistedTaskRecord makeRecord({
      required String id,
      required UploadPriority priority,
      required int createdAtMs,
      String uri = 'https://api.example.com/upload',
    }) {
      return PersistedTaskRecord(
        taskId: id,
        filePath: '/tmp/$id.txt',
        expectedFileSize: 100,
        expectedLastModifiedMs: 1000,
        uriString: uri,
        method: UploadMethod.multipart,
        fileFieldName: 'file',
        fileName: '$id.txt',
        priority: priority,
        idempotencyKey: id,
        status: UploadStatus.queued,
        createdAtMs: createdAtMs,
        updatedAtMs: createdAtMs,
      );
    }

    test('orders tasks by priority (high > normal > low)', () {
      final low = makeRecord(
        id: 'low',
        priority: UploadPriority.low,
        createdAtMs: 100,
      );
      final normal = makeRecord(
        id: 'norm',
        priority: UploadPriority.normal,
        createdAtMs: 200,
      );
      final high = makeRecord(
        id: 'high',
        priority: UploadPriority.high,
        createdAtMs: 300,
      );

      scheduler.registerTask(low);
      scheduler.registerTask(high);
      scheduler.registerTask(normal);

      final eligible = scheduler.selectEligibleTasks();
      expect(
        eligible.length,
        1,
      ); // 1 because perHostLimit = 1 on api.example.com
      expect(eligible.first.taskId, 'high');
    });

    test('enforces FIFO ordering within the same priority level', () {
      final t1 = makeRecord(
        id: 't1',
        priority: UploadPriority.normal,
        createdAtMs: 100,
        uri: 'https://host1.com/up',
      );
      final t2 = makeRecord(
        id: 't2',
        priority: UploadPriority.normal,
        createdAtMs: 200,
        uri: 'https://host2.com/up',
      );
      final t3 = makeRecord(
        id: 't3',
        priority: UploadPriority.normal,
        createdAtMs: 300,
        uri: 'https://host3.com/up',
      );

      scheduler.registerTask(t3);
      scheduler.registerTask(t1);
      scheduler.registerTask(t2);

      final eligible = scheduler.selectEligibleTasks();
      expect(eligible.length, 2); // maxConcurrentUploads = 2
      expect(eligible[0].taskId, 't1');
      expect(eligible[1].taskId, 't2');
    });

    test('respects per-host concurrency limits', () {
      final hostA1 = makeRecord(
        id: 'a1',
        priority: UploadPriority.normal,
        createdAtMs: 100,
        uri: 'https://server-a.com/up',
      );
      final hostA2 = makeRecord(
        id: 'a2',
        priority: UploadPriority.normal,
        createdAtMs: 200,
        uri: 'https://server-a.com/up',
      );
      final hostB = makeRecord(
        id: 'b1',
        priority: UploadPriority.normal,
        createdAtMs: 300,
        uri: 'https://server-b.com/up',
      );

      scheduler.registerTask(hostA1);
      scheduler.registerTask(hostA2);
      scheduler.registerTask(hostB);

      final eligible = scheduler.selectEligibleTasks();
      // Even though hostA2 was enqueued before hostB, hostA already has hostA1 selected!
      // So hostB is selected instead of hostA2.
      expect(eligible.map((e) => e.taskId).toList(), ['a1', 'b1']);
    });
  });
}
