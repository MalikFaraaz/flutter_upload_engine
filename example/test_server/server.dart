import 'dart:convert';
import 'dart:io';

/// A lightweight, zero-dependency local mock upload server for development and testing.
///
/// Features:
/// - Accepts standard HTTP multipart/form-data and raw binary PUT/POST.
/// - Simulates failures on demand via query parameters:
///   - `?simulate=429` -> HTTP 429 with `Retry-After: 3`
///   - `?simulate=500` -> HTTP 500 Internal Server Error
///   - `?simulate=401` -> HTTP 401 Unauthorized
///   - `?delay=2000`   -> Artificial 2-second network latency
void main(List<String> args) async {
  final port = args.isNotEmpty ? int.tryParse(args[0]) ?? 8080 : 8080;
  final uploadsDir = Directory(
    '${Directory.systemTemp.path}/upload_engine_server_uploads',
  );
  if (!await uploadsDir.exists()) {
    await uploadsDir.create(recursive: true);
  }

  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  stdout.writeln('========================================================');
  stdout.writeln('Upload Engine Mock Reference Server');
  stdout.writeln('Running on: http://localhost:$port');
  stdout.writeln('Uploads directory: ${uploadsDir.path}');
  stdout.writeln('========================================================\n');

  await for (final request in server) {
    _handleRequest(request, uploadsDir);
  }
}

Future<void> _handleRequest(HttpRequest request, Directory uploadsDir) async {
  // Enable CORS for local testing
  request.response.headers.set('Access-Control-Allow-Origin', '*');
  request.response.headers.set(
    'Access-Control-Allow-Methods',
    'GET, POST, PUT, OPTIONS',
  );
  request.response.headers.set('Access-Control-Allow-Headers', '*');

  if (request.method == 'OPTIONS') {
    request.response.statusCode = HttpStatus.ok;
    await request.response.close();
    return;
  }

  final uri = request.uri;
  final simulate = uri.queryParameters['simulate'];
  final delayMs = int.tryParse(uri.queryParameters['delay'] ?? '0') ?? 0;

  if (delayMs > 0) {
    await Future.delayed(Duration(milliseconds: delayMs));
  }

  // Handle simulated error modes
  if (simulate == '429') {
    request.response.statusCode = HttpStatus.tooManyRequests;
    request.response.headers.set('Retry-After', '3');
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      jsonEncode({'error': 'Rate limited', 'retryAfter': 3}),
    );
    await request.response.close();
    stdout.writeln(
      '[HTTP 429] Simulated rate limit triggered for ${request.uri.path}',
    );
    return;
  }

  if (simulate == '500') {
    request.response.statusCode = HttpStatus.internalServerError;
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      jsonEncode({'error': 'Simulated internal server error'}),
    );
    await request.response.close();
    stdout.writeln(
      '[HTTP 500] Simulated server error triggered for ${request.uri.path}',
    );
    return;
  }

  if (simulate == '401') {
    final authHeader = request.headers.value(HttpHeaders.authorizationHeader);
    if (authHeader == null || !authHeader.startsWith('Bearer valid_')) {
      request.response.statusCode = HttpStatus.unauthorized;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({'error': 'Unauthorized, invalid token'}),
      );
      await request.response.close();
      stdout.writeln(
        '[HTTP 401] Simulated unauthorized triggered for ${request.uri.path}',
      );
      return;
    }
  }

  if (request.method == 'POST' || request.method == 'PUT') {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final targetFile = File('${uploadsDir.path}/upload_$timestamp.bin');
    final sink = targetFile.openWrite();

    var receivedBytes = 0;
    await for (final chunk in request) {
      receivedBytes += chunk.length;
      sink.add(chunk);
    }
    await sink.flush();
    await sink.close();

    final idempotencyKey = request.headers.value('Idempotency-Key') ?? 'none';
    stdout.writeln(
      '[SUCCESS] Received ${request.method} ($receivedBytes bytes, Idempotency-Key: $idempotencyKey) -> ${targetFile.path}',
    );

    request.response.statusCode = HttpStatus.ok;
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      jsonEncode({
        'success': true,
        'receivedBytes': receivedBytes,
        'fileId': 'file_$timestamp',
        'idempotencyKey': idempotencyKey,
        'url':
            'http://localhost:${request.connectionInfo?.localPort ?? 8080}/files/file_$timestamp',
      }),
    );
    await request.response.close();
  } else {
    request.response.statusCode = HttpStatus.methodNotAllowed;
    request.response.write('Method not supported');
    await request.response.close();
  }
}
