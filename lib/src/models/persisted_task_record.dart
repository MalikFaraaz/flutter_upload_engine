import 'package:flutter/foundation.dart';

import 'upload_status.dart';
import 'upload_method.dart';
import 'upload_priority.dart';
import 'upload_failure.dart';
import 'retry_policy.dart';

/// Small, versioned record representing an upload task in durable storage.
@immutable
class PersistedTaskRecord {
  /// Schema version of the persisted model.
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String taskId;
  final String filePath;
  final String? stagedPath;
  final int expectedFileSize;
  final int expectedLastModifiedMs;
  final String uriString;
  final UploadMethod method;
  final String fileFieldName;
  final String fileName;
  final String? mimeType;
  final Map<String, String> metadata;
  final Map<String, String> staticHeaders;
  final UploadPriority priority;
  final String idempotencyKey;
  final UploadStatus status;
  final int attemptCount;
  final int createdAtMs;
  final int updatedAtMs;
  final int? nextRetryAtMs;
  final UploadFailure? lastError;
  final String? remoteSessionId;
  final RetryPolicy? retryPolicy;
  final bool managedCopy;
  final List<String> tags;

  const PersistedTaskRecord({
    this.schemaVersion = currentSchemaVersion,
    required this.taskId,
    required this.filePath,
    this.stagedPath,
    required this.expectedFileSize,
    required this.expectedLastModifiedMs,
    required this.uriString,
    required this.method,
    required this.fileFieldName,
    required this.fileName,
    this.mimeType,
    this.metadata = const {},
    this.staticHeaders = const {},
    required this.priority,
    required this.idempotencyKey,
    required this.status,
    this.attemptCount = 0,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.nextRetryAtMs,
    this.lastError,
    this.remoteSessionId,
    this.retryPolicy,
    this.managedCopy = false,
    this.tags = const [],
  });

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'taskId': taskId,
    'filePath': filePath,
    if (stagedPath != null) 'stagedPath': stagedPath,
    'expectedFileSize': expectedFileSize,
    'expectedLastModifiedMs': expectedLastModifiedMs,
    'uriString': uriString,
    'method': method.name,
    'fileFieldName': fileFieldName,
    'fileName': fileName,
    if (mimeType != null) 'mimeType': mimeType,
    'metadata': metadata,
    'staticHeaders': staticHeaders,
    'priority': priority.name,
    'idempotencyKey': idempotencyKey,
    'status': status.name,
    'attemptCount': attemptCount,
    'createdAtMs': createdAtMs,
    'updatedAtMs': updatedAtMs,
    if (nextRetryAtMs != null) 'nextRetryAtMs': nextRetryAtMs,
    if (lastError != null) 'lastError': lastError!.toJson(),
    if (remoteSessionId != null) 'remoteSessionId': remoteSessionId,
    if (retryPolicy != null) 'retryPolicy': retryPolicy!.toJson(),
    'managedCopy': managedCopy,
    'tags': tags,
  };

  factory PersistedTaskRecord.fromJson(Map<String, dynamic> json) {
    final version = json['schemaVersion'] as int? ?? 1;
    // Handle migrations here if version upgrades in the future.
    final methodStr = json['method'] as String?;
    final method = UploadMethod.values.firstWhere(
      (m) => m.name == methodStr,
      orElse: () => UploadMethod.multipart,
    );

    final priorityStr = json['priority'] as String?;
    final priority = UploadPriority.values.firstWhere(
      (p) => p.name == priorityStr,
      orElse: () => UploadPriority.normal,
    );

    final statusStr = json['status'] as String?;
    final status = UploadStatus.values.firstWhere(
      (s) => s.name == statusStr,
      orElse: () => UploadStatus.queued,
    );

    final lastErrorJson = json['lastError'] as Map<String, dynamic>?;
    final retryPolicyJson = json['retryPolicy'] as Map<String, dynamic>?;

    return PersistedTaskRecord(
      schemaVersion: version,
      taskId: json['taskId'] as String,
      filePath: json['filePath'] as String,
      stagedPath: json['stagedPath'] as String?,
      expectedFileSize: json['expectedFileSize'] as int? ?? -1,
      expectedLastModifiedMs: json['expectedLastModifiedMs'] as int? ?? 0,
      uriString: json['uriString'] as String,
      method: method,
      fileFieldName: json['fileFieldName'] as String? ?? 'file',
      fileName: json['fileName'] as String? ?? '',
      mimeType: json['mimeType'] as String?,
      metadata: Map<String, String>.from(json['metadata'] as Map? ?? const {}),
      staticHeaders: Map<String, String>.from(
        json['staticHeaders'] as Map? ?? const {},
      ),
      priority: priority,
      idempotencyKey:
          json['idempotencyKey'] as String? ?? json['taskId'] as String,
      status: status,
      attemptCount: json['attemptCount'] as int? ?? 0,
      createdAtMs: json['createdAtMs'] as int? ?? 0,
      updatedAtMs: json['updatedAtMs'] as int? ?? 0,
      nextRetryAtMs: json['nextRetryAtMs'] as int?,
      lastError: lastErrorJson != null
          ? UploadFailure.fromJson(lastErrorJson)
          : null,
      remoteSessionId: json['remoteSessionId'] as String?,
      retryPolicy: retryPolicyJson != null
          ? RetryPolicy.fromJson(retryPolicyJson)
          : null,
      managedCopy: json['managedCopy'] as bool? ?? false,
      tags: List<String>.from(json['tags'] as List? ?? const []),
    );
  }

  PersistedTaskRecord copyWith({
    UploadStatus? status,
    int? attemptCount,
    int? updatedAtMs,
    int? nextRetryAtMs,
    UploadFailure? lastError,
    String? remoteSessionId,
    String? stagedPath,
  }) {
    return PersistedTaskRecord(
      schemaVersion: schemaVersion,
      taskId: taskId,
      filePath: filePath,
      stagedPath: stagedPath ?? this.stagedPath,
      expectedFileSize: expectedFileSize,
      expectedLastModifiedMs: expectedLastModifiedMs,
      uriString: uriString,
      method: method,
      fileFieldName: fileFieldName,
      fileName: fileName,
      mimeType: mimeType,
      metadata: metadata,
      staticHeaders: staticHeaders,
      priority: priority,
      idempotencyKey: idempotencyKey,
      status: status ?? this.status,
      attemptCount: attemptCount ?? this.attemptCount,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      nextRetryAtMs: nextRetryAtMs ?? this.nextRetryAtMs,
      lastError: lastError ?? this.lastError,
      remoteSessionId: remoteSessionId ?? this.remoteSessionId,
      retryPolicy: retryPolicy,
      managedCopy: managedCopy,
      tags: tags,
    );
  }
}
