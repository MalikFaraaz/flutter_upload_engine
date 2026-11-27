import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_upload_engine/flutter_upload_engine.dart';

void main() {
  group('Local HttpServer Integration', () {
    late HttpServer server;
    late Uri serverUri;
    late Directory tempDir;
    late File sampleFile;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('server_test_');
      sampleFile = File('${tempDir.path}/sample_file.txt');
      await sampleFile.writeAsString('Real bytes streamed to local HttpServer');

      // Bind local server on random available loopback port
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      serverUri = Uri.parse('http://${server.address.address}:${server.port}');
    });

    tearDown(() async {
      await server.close(force: true);
      try {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    });

    test(
      'HttpUploadTransport streams multipart request to local server',
      () async {
        var serverReceivedBytes = 0;
        String? receivedContentType;

        server.listen((HttpRequest request) async {
          receivedContentType = request.headers.value(
            HttpHeaders.contentTypeHeader,
          );
          await for (final chunk in request) {
            serverReceivedBytes += chunk.length;
          }
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType.json;
          request.response.write('{"status": "received"}');
          await request.response.close();
        });

        final transport = HttpUploadTransport();
        final cancellation = CancellationSignal();
        var clientReportedTotal = 0;

        final result = await transport.send(
          UploadTransportRequest(
            taskId: 'local_multipart_1',
            uri: serverUri.replace(path: '/upload'),
            method: UploadMethod.multipart,
            filePath: sampleFile.path,
            fileFieldName: 'upload_file',
            fileName: 'sample_file.txt',
            headers: {'X-Custom-Client': 'Flutter'},
            metadata: {'user_id': '42'},
          ),
          onProgress: (sent, total) {
            clientReportedTotal = total;
          },
          cancellation: cancellation,
        );

        expect(result.statusCode, 200);
        expect(result.body, contains('received'));
        expect(receivedContentType, contains('multipart/form-data'));
        expect(serverReceivedBytes, equals(clientReportedTotal));
        expect(serverReceivedBytes, greaterThan(0));

        await transport.dispose();
      },
    );

    test(
      'HttpUploadTransport streams raw binary PUT to local server',
      () async {
        var serverReceivedBytes = 0;

        server.listen((HttpRequest request) async {
          expect(request.method, 'PUT');
          await for (final chunk in request) {
            serverReceivedBytes += chunk.length;
          }
          request.response.statusCode = HttpStatus.created;
          request.response.write('{"status": "created"}');
          await request.response.close();
        });

        final transport = HttpUploadTransport();
        final cancellation = CancellationSignal();

        final result = await transport.send(
          UploadTransportRequest(
            taskId: 'local_binary_1',
            uri: serverUri.replace(path: '/files/item.bin'),
            method: UploadMethod.binaryPut,
            filePath: sampleFile.path,
            fileFieldName: 'file',
            fileName: 'item.bin',
            mimeType: 'text/plain',
            headers: const {},
          ),
          onProgress: (_, _) {},
          cancellation: cancellation,
        );

        expect(result.statusCode, 201);
        final localFileSize = await sampleFile.length();
        expect(serverReceivedBytes, equals(localFileSize));

        await transport.dispose();
      },
    );

    test('HttpUploadTransport receives 429 and Retry-After header', () async {
      server.listen((HttpRequest request) async {
        await request.drain();
        request.response.statusCode = HttpStatus.tooManyRequests;
        request.response.headers.set('Retry-After', '5');
        request.response.write('Rate limit exceeded');
        await request.response.close();
      });

      final transport = HttpUploadTransport();
      final cancellation = CancellationSignal();

      final result = await transport.send(
        UploadTransportRequest(
          taskId: 'local_rate_limited',
          uri: serverUri.replace(path: '/upload'),
          method: UploadMethod.multipart,
          filePath: sampleFile.path,
          fileFieldName: 'file',
          fileName: 'sample.txt',
          headers: const {},
        ),
        onProgress: (_, _) {},
        cancellation: cancellation,
      );

      expect(result.statusCode, 429);
      expect(result.headers['retry-after'], '5');

      await transport.dispose();
    });
  });
}
