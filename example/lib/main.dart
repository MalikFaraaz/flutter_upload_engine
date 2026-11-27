import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_upload_engine/flutter_upload_engine.dart';
import 'package:flutter_upload_engine/flutter_upload_engine_ui.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const UploadEngineExampleApp());
}

class UploadEngineExampleApp extends StatelessWidget {
  const UploadEngineExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Upload Engine Demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const UploadDemoScreen(),
    );
  }
}

class UploadDemoScreen extends StatefulWidget {
  const UploadDemoScreen({super.key});

  @override
  State<UploadDemoScreen> createState() => _UploadDemoScreenState();
}

class _UploadDemoScreenState extends State<UploadDemoScreen> {
  late final UploadManager _uploader;
  bool _initialized = false;
  String _serverUrl = 'http://127.0.0.1:8080/upload';

  @override
  void initState() {
    super.initState();
    _initEngine();
  }

  Future<void> _initEngine() async {
    _uploader = UploadManager(
      config: const UploadConfig(
        maxConcurrentUploads: 2,
        allowClearTextHttp: true, // For local test server
        retryPolicy: RetryPolicy(
          maxAttempts: 3,
          initialDelay: Duration(seconds: 1),
          maxDelay: Duration(seconds: 5),
        ),
      ),
      transport: HttpUploadTransport(),
    );

    await _uploader.initialize();
    if (mounted) {
      setState(() {
        _initialized = true;
      });
    }
  }

  @override
  void dispose() {
    _uploader.dispose();
    super.dispose();
  }

  Future<File> _createDummyFile(String name, int sizeKb) async {
    final tempDir = Directory.systemTemp;
    final file = File('${tempDir.path}/$name');
    final content = 'X' * (sizeKb * 1024);
    await file.writeAsString(content);
    return file;
  }

  Future<void> _enqueueStandardUpload() async {
    final file = await _createDummyFile(
      'document_${DateTime.now().millisecondsSinceEpoch}.txt',
      500,
    );
    await _uploader.enqueue(
      UploadRequest(
        file: file,
        uri: Uri.parse(_serverUrl),
        method: UploadMethod.multipart,
        metadata: {'category': 'documents'},
      ),
    );
  }

  Future<void> _enqueueRateLimitedUpload() async {
    final file = await _createDummyFile(
      'rate_limited_${DateTime.now().millisecondsSinceEpoch}.txt',
      250,
    );
    await _uploader.enqueue(
      UploadRequest(
        file: file,
        uri: Uri.parse('$_serverUrl?simulate=429'),
        metadata: {'test': '429_retry'},
      ),
    );
  }

  Future<void> _enqueueBatchUpload() async {
    final requests = <UploadRequest>[];
    for (var i = 1; i <= 3; i++) {
      final file = await _createDummyFile(
        'batch_${i}_${DateTime.now().millisecondsSinceEpoch}.txt',
        300,
      );
      requests.add(
        UploadRequest(
          file: file,
          uri: Uri.parse(_serverUrl),
          priority: i == 1 ? UploadPriority.high : UploadPriority.normal,
          metadata: {'batchIndex': '$i'},
        ),
      );
    }
    await _uploader.enqueueBatch(requests);
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Upload Engine Demo'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: 'Clean up finished tasks',
            onPressed: () async {
              final count = await _uploader.cleanUp(olderThan: Duration.zero);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Cleaned up $count finished tasks.')),
                );
              }
            },
          ),
        ],
      ),
      body: StreamBuilder<List<UploadTaskSnapshot>>(
        stream: _uploader.watchQueue(),
        builder: (context, snapshot) {
          final tasks = snapshot.data ?? [];

          return Column(
            children: [
              UploadQueueSummary(snapshots: tasks),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 4.0,
                ),
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'Target Upload URL',
                    helperText: 'Local mock server or remote API endpoint',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  controller: TextEditingController(text: _serverUrl),
                  onChanged: (val) {
                    _serverUrl = val;
                  },
                ),
              ),
              const SizedBox(height: 8.0),
              Expanded(
                child: tasks.isEmpty
                    ? Center(
                        child: Text(
                          'No upload tasks in queue.\nTap a button below to enqueue an upload!',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(color: Theme.of(context).hintColor),
                        ),
                      )
                    : ListView.builder(
                        itemCount: tasks.length,
                        itemBuilder: (context, index) {
                          final task = tasks[index];
                          return UploadTaskTile(
                            snapshot: task,
                            onPause: () => _uploader.pause(task.taskId),
                            onResume: () => _uploader.resume(task.taskId),
                            onCancel: () => _uploader.cancel(task.taskId),
                            onRetry: () => _uploader.retry(task.taskId),
                          );
                        },
                      ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Wrap(
                    spacing: 8.0,
                    runSpacing: 8.0,
                    alignment: WrapAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _enqueueStandardUpload,
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Enqueue Upload'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _enqueueRateLimitedUpload,
                        icon: const Icon(Icons.timer_outlined),
                        label: const Text('Test 429 Retry'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _enqueueBatchUpload,
                        icon: const Icon(Icons.queue),
                        label: const Text('Batch (3 Files)'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
