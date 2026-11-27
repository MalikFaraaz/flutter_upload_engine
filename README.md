# Flutter Upload Engine

A dependable, backend-agnostic foreground upload engine for Flutter with persistent queueing, bounded concurrency, streaming progress tracking, and jittered exponential backoff retries.

[![Pub Version](https://img.shields.io/badge/pub-v0.0.1-blue.svg)](https://pub.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Flutter SDK](https://img.shields.io/badge/Flutter-%3E%3D1.17.0-02569B?logo=flutter)](https://flutter.dev)
[![Dart SDK](https://img.shields.io/badge/Dart-%3E%3D3.13.1-0175C2?logo=dart)](https://dart.dev)
[![Tests](https://img.shields.io/badge/tests-32%20passed-success.svg)]()

---

## 1. Why We Built It (The Problem)

In real-world mobile applications, uploading files is rarely as simple as firing a one-off HTTP `POST` request. Production mobile apps face challenging network realities and edge cases:

- **Unstable Mobile Networks:** Users drive through tunnels, switch between Wi-Fi and 5G, or experience dropped sockets mid-upload. Raw HTTP requests fail silently or require messy retry spaghetti code scattered across UI screens.
- **Out-of-Memory (OOM) Crashes:** Many generic upload solutions buffer the entire file into device RAM before building multipart boundaries. Uploading multiple photos, a 500 MB video, or a large PDF will quickly trigger OS memory pressure and crash the app.
- **Process Termination & Lost Work:** When a user leaves an upload screen, minimizes the app, or the operating system restarts the app process, in-memory queues vanish completely, forcing users to re-select and re-upload files from scratch.
- **Duplicate Uploads & Lack of Idempotency:** If the network drops *after* the server accepted a file but *before* the client received the HTTP 200 confirmation, a blind retry creates duplicate files on the server unless there is strict idempotency tracking.
- **Credential Leakage:** Many transfer managers persist raw auth headers, Bearer tokens, or cookies inside local task databases, creating security vulnerabilities if files or databases are inspected.

---

## 2. Why It Is Needed (Ecosystem Gap Analysis)

The Flutter ecosystem already contains packages like `background_downloader`, `smart_upload_manager`, and cloud provider SDKs (Firebase Storage, AWS Amplify, Supabase). However, existing solutions leave significant gaps:

| Feature / Consideration | Generic HTTP Clients | Cloud Provider SDKs | Heavy Transfer Plugins | **Flutter Upload Engine** |
| :--- | :---: | :---: | :---: | :---: |
| **Backend Agnostic** | ✅ Yes | ❌ Vendor Lock-in (Firebase/AWS only) | ⚠️ Partial | ✅ **100% Backend Agnostic** (REST, S3, local, any backend) |
| **Bounded Memory Streaming** | ❌ Usually loads into RAM | ⚠️ Varies | ⚠️ Varies | ✅ **Streamed directly from disk in bounded chunks** |
| **Crash & Restart Recovery** | ❌ Lost on process exit | ❌ Lost on process exit | ⚠️ Complex native setups | ✅ **Automatic local queue recovery via atomic JSON** |
| **Safe Credential Handling** | ⚠️ Often hardcoded | ⚠️ Bound to provider auth | ❌ Often persists tokens to disk | ✅ **Just-in-time dynamic resolver (never persisted)** |
| **Offline Testing Harness** | ❌ Requires internet/mocking | ❌ Paid cloud accounts | ❌ Difficult to mock | ✅ **Built-in `FakeUploadTransport` & local test server** |
| **Zero Heavy Native Overhead** | ✅ Pure Dart/Flutter | ❌ Heavy native SDKs | ❌ Heavy method channels | ✅ **Lightweight, clean, dependency-conscious** |

---

## 3. Key Architecture & Features

```text
Application Code
   │ enqueue(request) / watchTask(taskId)
   ▼
UploadManager (Public Facade)
   │
   ├─► QueueScheduler ──────── Concurrency limits (Global & Per-Host) / Priority / FIFO
   │        │
   │        └─► RetryPolicy + ConnectivityGate (Exponential backoff with full jitter)
   │
   ├─► TaskRepository ──────── Durable atomic JSON snapshots (.tmp -> .json with quarantine)
   │
   └─► UploadExecutor ──────── Bounded-memory streaming executor
            │
            └─► UploadTransport ── Default HTTP (dart:io) / Custom / Fake for tests
```

- **Priority Queues (FIFO):** Dispatches tasks based on priority (`high`, `normal`, `low`) and arrival sequence.
- **Per-Host & Global Concurrency:** Prevents flooding individual target servers while maximizing throughput.
- **Jittered Exponential Backoff:** Employs `cap = min(maxDelay, initialDelay * 2^(attempt - 1))` with full random jitter to eliminate thundering-herd spikes, strictly parsing and respecting HTTP `Retry-After` headers.
- **Corrupt File Quarantine:** If corrupted storage records are detected during app restart recovery, they are automatically quarantined to prevent initialization crashes.

---

## 4. Platform Support Matrix

| Platform | Foreground Queue | Persistence Recovery | Bounded Streaming | Pause / Cancel | Native Background Worker |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Android** | ✅ Yes | ✅ Yes | ✅ Yes | ✅ Yes | 🔄 Planned (v0.3 WorkManager) |
| **iOS** | ✅ Yes | ✅ Yes | ✅ Yes | ✅ Yes | 🔄 Planned (v0.4 URLSession) |
| **Windows** | ✅ Yes | ✅ Yes | ✅ Yes | ✅ Yes | N/A |
| **macOS** | ✅ Yes | ✅ Yes | ✅ Yes | ✅ Yes | N/A |
| **Linux** | ✅ Yes | ✅ Yes | ✅ Yes | ✅ Yes | N/A |
| **Web** | 🔄 Later Phase | 🔄 Later Phase | 🔄 Later Phase | 🔄 Later Phase | N/A |

> **Honest Engineering Note:** Version 0.1 is a **Foreground Engine**. Transfers execute reliably while the app process remains active. If the OS kills the process, unfinished tasks are persisted and seamlessly recover to `queued` state the next time the app opens.

---

## 5. Installation

Add `upload_engine` to your `pubspec.yaml`:

```yaml
dependencies:
  upload_engine: ^0.0.1
  path_provider: ^2.1.2 # Recommended for persistent production storage
```

---

## 6. Quick Start & Production Usage

### Initialize the Engine

```dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:upload_engine/upload_engine.dart';

late final UploadManager uploadManager;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final appDir = await getApplicationSupportDirectory();
  final storageDir = Directory('${appDir.path}/upload_engine_store');

  uploadManager = UploadManager(
    config: const UploadConfig(
      maxConcurrentUploads: 2, // Maximum active concurrent transfers
      perHostLimit: 2,         // Maximum connections per destination host
      allowClearTextHttp: false, // Strictly enforce HTTPS in production
      retryPolicy: RetryPolicy(
        maxAttempts: 4,
        initialDelay: Duration(seconds: 2),
        maxDelay: Duration(minutes: 2),
        backoffMultiplier: 2.0,
        jitterFactor: 1.0, // Full random jitter
      ),
      progressUpdateInterval: Duration(milliseconds: 200), // Throttles UI updates to 4-5/sec
    ),
    store: JsonFileUploadStore(directory: storageDir),
  );

  // Idempotent: recovers any unfinished tasks from previous app sessions
  await uploadManager.initialize();

  runApp(const MyApp());
}
```

### Enqueue an Upload

```dart
final task = await uploadManager.enqueue(
  UploadRequest(
    file: File('/path/to/profile.jpg'),
    uri: Uri.parse('https://api.example.com/v1/uploads'),
    method: UploadMethod.multipart,
    fileFieldName: 'file',
    fileName: 'profile.jpg',
    priority: UploadPriority.high,
    metadata: {'user_id': 'user_102'},
    // Dynamic credentials resolved right before request (never saved to disk):
    credentialProvider: () async => {
      'Authorization': 'Bearer ${await authService.getFreshToken()}',
    },
  ),
);

// Listen to live progress, speed (EMA), and ETA
final sub = uploadManager.watchTask(task.id).listen((snapshot) {
  print('${snapshot.status.name}: ${snapshot.progressPercent}%');
  if (snapshot.speed != null) {
    print('Speed: ${(snapshot.speed! / 1024).toStringAsFixed(1)} KB/s');
    print('ETA: ${snapshot.eta?.inSeconds}s remaining');
  }
});

// Await the final terminal outcome
try {
  final result = await task.result;
  print('Uploaded successfully with HTTP ${result.statusCode}');
} on UploadFailure catch (e) {
  print('Permanent failure: ${e.message} (Category: ${e.category})');
} on CancellationException catch (_) {
  print('Upload was cancelled.');
} finally {
  await sub.cancel();
}
```

### Task Lifecycle Controls

```dart
// Pause an active upload
await task.pause();

// Resume a paused upload
await task.resume();

// Cancel an active or queued upload
await task.cancel();

// Explicit manual retry from failed or cancelled state
await task.retry();
```

---

## 7. Optional UI Widgets

Import ready-to-use widgets from `package:upload_engine/upload_engine_ui.dart`:

```dart
import 'package:upload_engine/upload_engine_ui.dart';

// 1. Progress Bar with WCAG accessibility semantics
UploadProgressBar(snapshot: taskSnapshot);

// 2. Complete Task Tile with status badges, speed, ETA, and Pause/Resume/Cancel buttons
UploadTaskTile(
  snapshot: taskSnapshot,
  onPause: () => uploadManager.pause(taskSnapshot.taskId),
  onResume: () => uploadManager.resume(taskSnapshot.taskId),
  onCancel: () => uploadManager.cancel(taskSnapshot.taskId),
  onRetry: () => uploadManager.retry(taskSnapshot.taskId),
);

// 3. Queue Dashboard Summary (Active, Queued, Paused, Done, Failed counts)
UploadQueueSummary(snapshots: allTaskSnapshots);
```

---

## 8. Server Idempotency Contract

Every upload task includes an `Idempotency-Key` header with its persistent UUID:

```http
POST /v1/uploads HTTP/1.1
Host: api.example.com
Idempotency-Key: c9d78426-3844-4f24-9b88-1bfd9bc561fa
Content-Type: multipart/form-data; boundary=----UploadEngineBoundary...
```

If a network timeout occurs after the server saves the file but before the client receives the HTTP response, the engine retries with the same `Idempotency-Key`. The server can detect the duplicate key and acknowledge success without storing duplicate files.

---

## 9. Local Development & Mock Server

Test multipart and binary uploads offline without paid cloud accounts:

```bash
# Start local mock server on http://localhost:8080
dart run example/test_server/server.dart
```

Simulate real-world conditions:
- Normal Upload: `http://localhost:8080/upload`
- Simulate 429 Rate Limit: `http://localhost:8080/upload?simulate=429`
- Simulate 500 Server Error: `http://localhost:8080/upload?simulate=500`
- Simulate Slow 3G Latency: `http://localhost:8080/upload?delay=2000`

---

## 10. Documentation Links

- [PRD (Product Requirements Document)](doc/PRD.md)
- [TRD (Technical Requirements Document)](doc/TRD.md)
- [Server Contract & Protocol](doc/SERVER_CONTRACT.md)
- [Platform Capabilities & Limitations](doc/PLATFORM_LIMITATIONS.md)
- [Security Guidelines](doc/SECURITY.md)

---

## 11. Roadmap

- [x] **v0.1 - Core MVP:** Foreground upload queue, multipart/raw streaming, persistence, restart recovery, retry policy with jitter, throttled progress.
- [ ] **v0.2 - Protocol Layer:** Resumable adapter contract, TUS 1.0 protocol implementation with offset acknowledgment and chunk checksums.
- [ ] **v0.3 - Android Background:** Native WorkManager and foreground notification service integration.
- [ ] **v0.4 - iOS Background:** Native background `URLSessionUploadTask` integration with relaunch reconciliation.
- [ ] **v1.0 - Stable Release:** Federated platform plugins, migration guide, stable semver API.

---

## 12. License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
