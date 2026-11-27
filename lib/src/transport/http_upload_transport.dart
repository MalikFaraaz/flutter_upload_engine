import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/upload_method.dart';
import '../ports/cancellation_signal.dart';
import '../ports/upload_transport.dart';
import '../utils/uuid.dart';

/// Default HTTP streaming transport using Dart's native [HttpClient].
///
/// Streams file bytes directly from disk without buffering entire payloads into RAM,
/// satisfying bounded-memory streaming requirements for large files.
class HttpUploadTransport implements UploadTransport {
  final HttpClient _client;
  final Duration connectionTimeout;
  final bool _ownsClient;

  HttpUploadTransport({
    HttpClient? client,
    this.connectionTimeout = const Duration(seconds: 30),
  }) : _client = client ?? HttpClient(),
       _ownsClient = client == null {
    _client.connectionTimeout = connectionTimeout;
  }

  @override
  Future<UploadTransportResult> send(
    UploadTransportRequest request, {
    required void Function(int sentBytes, int totalBytes) onProgress,
    required CancellationSignal cancellation,
  }) async {
    cancellation.throwIfCancelled();

    final file = File(request.filePath);
    final fileStat = await file.stat();
    final fileSize = fileStat.size;

    HttpClientRequest httpRequest;
    try {
      httpRequest = await _openRequest(request.method, request.uri);
    } catch (e) {
      cancellation.throwIfCancelled();
      rethrow;
    }

    // Attach cancellation listener to abort HTTP connection immediately
    void cancelListener(String? reason) {
      httpRequest.abort();
    }

    cancellation.addListener(cancelListener);

    try {
      cancellation.throwIfCancelled();

      // Apply request headers
      for (final entry in request.headers.entries) {
        httpRequest.headers.set(entry.key, entry.value);
      }

      if (request.method == UploadMethod.multipart) {
        return await _sendMultipart(
          httpRequest: httpRequest,
          request: request,
          file: file,
          fileSize: fileSize,
          onProgress: onProgress,
          cancellation: cancellation,
        );
      } else {
        return await _sendBinary(
          httpRequest: httpRequest,
          request: request,
          file: file,
          fileSize: fileSize,
          onProgress: onProgress,
          cancellation: cancellation,
        );
      }
    } finally {
      cancellation.removeListener(cancelListener);
    }
  }

  Future<HttpClientRequest> _openRequest(UploadMethod method, Uri uri) {
    return switch (method) {
      UploadMethod.multipart => _client.postUrl(uri),
      UploadMethod.binaryPut => _client.putUrl(uri),
      UploadMethod.binaryPost => _client.postUrl(uri),
    };
  }

  Future<UploadTransportResult> _sendMultipart({
    required HttpClientRequest httpRequest,
    required UploadTransportRequest request,
    required File file,
    required int fileSize,
    required void Function(int sentBytes, int totalBytes) onProgress,
    required CancellationSignal cancellation,
  }) async {
    final boundary =
        '----UploadEngineBoundary${UuidUtil.generate().replaceAll('-', '')}';
    httpRequest.headers.contentType = ContentType(
      'multipart',
      'form-data',
      parameters: {'boundary': boundary},
    );

    // 1. Build form field parts prefix
    final prefixBuffer = BytesBuilder();
    for (final entry in request.metadata.entries) {
      prefixBuffer.add(utf8.encode('--$boundary\r\n'));
      prefixBuffer.add(
        utf8.encode(
          'Content-Disposition: form-data; name="${entry.key}"\r\n\r\n',
        ),
      );
      prefixBuffer.add(utf8.encode('${entry.value}\r\n'));
    }

    // 2. Build file header part
    final mimeType = request.mimeType ?? 'application/octet-stream';
    prefixBuffer.add(utf8.encode('--$boundary\r\n'));
    prefixBuffer.add(
      utf8.encode(
        'Content-Disposition: form-data; name="${request.fileFieldName}"; filename="${request.fileName}"\r\n',
      ),
    );
    prefixBuffer.add(utf8.encode('Content-Type: $mimeType\r\n\r\n'));

    final prefixBytes = prefixBuffer.takeBytes();
    final trailerBytes = utf8.encode('\r\n--$boundary--\r\n');

    final totalPayloadBytes =
        prefixBytes.length + fileSize + trailerBytes.length;
    httpRequest.contentLength = totalPayloadBytes;

    var sentBytes = 0;

    // Send prefix
    httpRequest.add(prefixBytes);
    sentBytes += prefixBytes.length;
    onProgress(sentBytes, totalPayloadBytes);

    // Stream file bytes
    final stream = file.openRead();
    await for (final chunk in stream) {
      cancellation.throwIfCancelled();
      httpRequest.add(chunk);
      sentBytes += chunk.length;
      onProgress(sentBytes, totalPayloadBytes);
    }

    // Send trailer
    cancellation.throwIfCancelled();
    httpRequest.add(trailerBytes);
    sentBytes += trailerBytes.length;
    onProgress(sentBytes, totalPayloadBytes);

    final response = await httpRequest.close();
    return _parseResponse(response);
  }

  Future<UploadTransportResult> _sendBinary({
    required HttpClientRequest httpRequest,
    required UploadTransportRequest request,
    required File file,
    required int fileSize,
    required void Function(int sentBytes, int totalBytes) onProgress,
    required CancellationSignal cancellation,
  }) async {
    httpRequest.contentLength = fileSize;
    if (request.mimeType != null) {
      httpRequest.headers.set(HttpHeaders.contentTypeHeader, request.mimeType!);
    } else {
      httpRequest.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/octet-stream',
      );
    }

    var sentBytes = 0;
    onProgress(0, fileSize);

    final stream = file.openRead();
    await for (final chunk in stream) {
      cancellation.throwIfCancelled();
      httpRequest.add(chunk);
      sentBytes += chunk.length;
      onProgress(sentBytes, fileSize);
    }

    final response = await httpRequest.close();
    return _parseResponse(response);
  }

  Future<UploadTransportResult> _parseResponse(
    HttpClientResponse response,
  ) async {
    final responseBody = await utf8.decoder.bind(response).join();
    final responseHeaders = <String, String>{};
    response.headers.forEach((name, values) {
      responseHeaders[name] = values.join(', ');
    });

    return UploadTransportResult(
      statusCode: response.statusCode,
      headers: responseHeaders,
      body: responseBody.isEmpty ? null : responseBody,
    );
  }

  @override
  Future<void> dispose() async {
    if (_ownsClient) {
      _client.close(force: true);
    }
  }
}
