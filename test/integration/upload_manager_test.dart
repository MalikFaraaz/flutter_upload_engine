import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:upload_engine/upload_engine.dart';

void main() {
  group('UploadManager Integration', () {
    late Directory tempDir;
    late File testFile;
    late InMemoryUploadStore store;
    late FakeUploadTransport transport;
    late UploadManager manager;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('upload_manager_test_');
      testFile = File('${tempDir.path}/test_file.txt');
      await testFile.writeAsString('Integration Test File Content');

      store = InMemoryUploadStore();
      transport = FakeUploadTransport(simulatedChunkSteps: 4);
      manager = UploadManager(
        config: const UploadConfig(
          maxConcurrentUploads: 2,
          progressUpdateInterval: Duration(milliseconds: 10),
          allowClearTextHttp: true,
        ),
        transport: transport,
        store: store,
      );
      await manager.initialize();
    });

    tearDown(() async {
      await manager.dispose();
      try {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    });

    test(
      'enqueues task and completes with progress events and result',
      () async {
        final snapshots = <UploadTaskSnapshot>[];

        final task = await manager.enqueue(
          UploadRequest(
            file: testFile,
            uri: Uri.parse('https://api.example.com/upload'),
          ),
        );

        final sub = manager.watchTask(task.id).listen((s) {
          snapshots.add(s);
        });

        final result = await task.result;
        expect(result.statusCode, 200);

        await Future.delayed(const Duration(milliseconds: 50));
        await sub.cancel();

        expect(snapshots, isNotEmpty);
        expect(snapshots.first.status, UploadStatus.queued);
        expect(snapshots.last.status, UploadStatus.succeeded);
        expect(snapshots.last.progress, 1.0);
      },
    );

    test(
      'executes dynamic credentialProvider immediately before upload',
      () async {
        var credentialCalled = false;

        final task = await manager.enqueue(
          UploadRequest(
            file: testFile,
            uri: Uri.parse('https://api.example.com/upload'),
            credentialProvider: () async {
              credentialCalled = true;
              return {'Authorization': 'Bearer dynamic_token_123'};
            },
          ),
        );

        await task.result;
        expect(credentialCalled, isTrue);

        final sentRequest = transport.recordedRequests.firstWhere(
          (r) => r.taskId == task.id,
        );
        expect(
          sentRequest.headers['Authorization'],
          'Bearer dynamic_token_123',
        );
        expect(sentRequest.headers['Idempotency-Key'], isNotEmpty);
      },
    );

    test('cancels an active upload task', () async {
      final slowTransport = FakeUploadTransport(
        simulatedLatency: const Duration(milliseconds: 100),
        simulatedChunkSteps: 10,
      );
      final slowManager = UploadManager(
        transport: slowTransport,
        store: store,
        config: const UploadConfig(allowClearTextHttp: true),
      );
      await slowManager.initialize();

      final task = await slowManager.enqueue(
        UploadRequest(
          file: testFile,
          uri: Uri.parse('https://api.example.com/upload'),
        ),
      );

      // Cancel shortly after start
      Future.delayed(const Duration(milliseconds: 20), () {
        task.cancel();
      });

      expect(() => task.result, throwsA(isA<CancellationException>()));

      await Future.delayed(const Duration(milliseconds: 50));
      final snapshot = task.latestSnapshot;
      expect(snapshot.status, UploadStatus.cancelled);

      await slowManager.dispose();
    });

    test('handles transient failure and schedules retry', () async {
      var attempt = 0;
      final retryTransport = FakeUploadTransport(
        customHandler: (req, onProgress, cancellation) async {
          attempt++;
          if (attempt == 1) {
            // First attempt returns 500
            return const UploadTransportResult(
              statusCode: 500,
              headers: {},
              body: 'Internal Server Error',
            );
          }
          // Second attempt succeeds
          return const UploadTransportResult(
            statusCode: 200,
            headers: {},
            body: 'OK',
          );
        },
      );

      final retryStore = InMemoryUploadStore();
      final retryManager = UploadManager(
        transport: retryTransport,
        store: retryStore,
        config: const UploadConfig(
          allowClearTextHttp: true,
          retryPolicy: RetryPolicy(
            maxAttempts: 3,
            initialDelay: Duration(milliseconds: 50),
            maxDelay: Duration(milliseconds: 100),
            jitterFactor: 0.0,
          ),
        ),
      );
      await retryManager.initialize();

      final task = await retryManager.enqueue(
        UploadRequest(
          file: testFile,
          uri: Uri.parse('https://api.example.com/upload'),
        ),
      );

      // Result should succeed on the retry attempt
      final result = await task.result;
      expect(result.statusCode, 200);
      expect(attempt, 2);

      await retryManager.dispose();
    });
  });
}
