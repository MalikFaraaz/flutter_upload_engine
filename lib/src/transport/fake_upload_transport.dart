import 'dart:async';

import '../ports/cancellation_signal.dart';
import '../ports/upload_transport.dart';

/// Handler callback for scripting responses in [FakeUploadTransport].
typedef FakeRequestHandler = FutureOr<UploadTransportResult> Function(
  UploadTransportRequest request,
  void Function(int sentBytes, int totalBytes) onProgress,
  CancellationSignal cancellation,
);

/// A programmable in-memory transport for deterministic testing of edge cases,
/// network drops, rate limits (429), timeouts, and auth refreshes (401).
class FakeUploadTransport implements UploadTransport {
  final List<UploadTransportRequest> recordedRequests = [];
  FakeRequestHandler? customHandler;
  Duration simulatedLatency;
  int simulatedChunkSteps;

  FakeUploadTransport({
    this.customHandler,
    this.simulatedLatency = Duration.zero,
    this.simulatedChunkSteps = 4,
  });

  @override
  Future<UploadTransportResult> send(
    UploadTransportRequest request, {
    required void Function(int sentBytes, int totalBytes) onProgress,
    required CancellationSignal cancellation,
  }) async {
    recordedRequests.add(request);
    cancellation.throwIfCancelled();

    if (customHandler != null) {
      return await customHandler!(request, onProgress, cancellation);
    }

    // Default simulation: report progressive chunks up to 1000 bytes
    const totalBytes = 1000;
    final stepSize = (totalBytes / simulatedChunkSteps).round();

    for (var i = 1; i <= simulatedChunkSteps; i++) {
      if (simulatedLatency > Duration.zero) {
        await Future.delayed(simulatedLatency ~/ simulatedChunkSteps);
      }
      cancellation.throwIfCancelled();
      final sent = (i * stepSize).clamp(0, totalBytes);
      onProgress(sent, totalBytes);
    }

    return const UploadTransportResult(
      statusCode: 200,
      headers: {'content-type': 'application/json'},
      body: '{"success": true}',
    );
  }

  @override
  Future<void> dispose() async {
    recordedRequests.clear();
  }
}
