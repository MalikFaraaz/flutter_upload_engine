import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_upload_engine/flutter_upload_engine.dart';

void main() {
  group('UploadTransport Contract', () {
    late FakeUploadTransport transport;

    setUp(() {
      transport = FakeUploadTransport(simulatedChunkSteps: 5);
    });

    test(
      'reports progressive byte updates and completes successfully',
      () async {
        final progressUpdates = <int>[];
        final cancellation = CancellationSignal();

        final request = UploadTransportRequest(
          taskId: 't1',
          uri: Uri.parse('https://example.com/api'),
          method: UploadMethod.multipart,
          filePath: '/tmp/dummy.bin',
          fileFieldName: 'file',
          fileName: 'dummy.bin',
          headers: {'X-Test': '1'},
        );

        final result = await transport.send(
          request,
          onProgress: (sent, total) {
            progressUpdates.add(sent);
          },
          cancellation: cancellation,
        );

        expect(result.statusCode, 200);
        expect(result.body, contains('success'));
        expect(progressUpdates, isNotEmpty);
        expect(
          progressUpdates.last,
          1000,
        ); // 1000 bytes sent in FakeUploadTransport
      },
    );

    test('aborts immediately when cancellation is requested', () async {
      final cancellation = CancellationSignal();
      final transportWithLatency = FakeUploadTransport(
        simulatedLatency: const Duration(milliseconds: 50),
        simulatedChunkSteps: 10,
      );

      final request = UploadTransportRequest(
        taskId: 't2',
        uri: Uri.parse('https://example.com/api'),
        method: UploadMethod.binaryPut,
        filePath: '/tmp/dummy.bin',
        fileFieldName: 'file',
        fileName: 'dummy.bin',
        headers: const {},
      );

      // Cancel after 10ms
      Future.delayed(const Duration(milliseconds: 10), () {
        cancellation.cancel('User aborted');
      });

      expect(
        () => transportWithLatency.send(
          request,
          onProgress: (_, _) {},
          cancellation: cancellation,
        ),
        throwsA(isA<CancellationException>()),
      );
    });
  });
}
