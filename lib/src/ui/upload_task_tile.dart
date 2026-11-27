import 'package:flutter/material.dart';

import '../models/upload_status.dart';
import '../models/upload_task_snapshot.dart';
import 'upload_progress_bar.dart';

/// A card tile widget displaying real-time upload progress, speed, ETA, and actions.
class UploadTaskTile extends StatelessWidget {
  final UploadTaskSnapshot snapshot;
  final String? title;
  final VoidCallback? onPause;
  final VoidCallback? onResume;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;

  const UploadTaskTile({
    super.key,
    required this.snapshot,
    this.title,
    this.onPause,
    this.onResume,
    this.onCancel,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = _statusColor(theme);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
      elevation: 1.0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_statusIcon(), color: statusColor, size: 20.0),
                const SizedBox(width: 8.0),
                Expanded(
                  child: Text(
                    title ??
                        'Task ${snapshot.taskId.substring(0, snapshot.taskId.length > 8 ? 8 : snapshot.taskId.length)}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8.0,
                    vertical: 3.0,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8.0),
                  ),
                  child: Text(
                    snapshot.status.name,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10.0),
            UploadProgressBar(snapshot: snapshot),
            const SizedBox(height: 8.0),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${snapshot.progressPercent}% (${_formatBytes(snapshot.bytesSent)} / ${_formatBytes(snapshot.totalBytes)})',
                  style: theme.textTheme.bodySmall,
                ),
                if (snapshot.speed != null && snapshot.isUploading)
                  Text(
                    '${_formatSpeed(snapshot.speed!)} • ${_formatEta(snapshot.eta)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.hintColor,
                    ),
                  ),
              ],
            ),
            if (snapshot.lastError != null) ...[
              const SizedBox(height: 6.0),
              Text(
                snapshot.lastError!.message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 6.0),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (snapshot.isUploading && onPause != null)
                  TextButton.icon(
                    onPressed: onPause,
                    icon: const Icon(Icons.pause, size: 16.0),
                    label: const Text('Pause'),
                  ),
                if (snapshot.isPaused && onResume != null)
                  TextButton.icon(
                    onPressed: onResume,
                    icon: const Icon(Icons.play_arrow, size: 16.0),
                    label: const Text('Resume'),
                  ),
                if ((snapshot.status == UploadStatus.failed ||
                        snapshot.status == UploadStatus.cancelled) &&
                    onRetry != null)
                  TextButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh, size: 16.0),
                    label: const Text('Retry'),
                  ),
                if (!snapshot.isTerminal && onCancel != null)
                  TextButton.icon(
                    onPressed: onCancel,
                    icon: const Icon(Icons.close, size: 16.0),
                    label: const Text('Cancel'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _statusColor(ThemeData theme) {
    return switch (snapshot.status) {
      UploadStatus.succeeded => Colors.green,
      UploadStatus.failed => theme.colorScheme.error,
      UploadStatus.uploading => theme.colorScheme.primary,
      UploadStatus.paused => Colors.orange,
      UploadStatus.waitingForNetwork => Colors.amber.shade800,
      UploadStatus.retryScheduled => Colors.deepOrange,
      _ => theme.colorScheme.secondary,
    };
  }

  IconData _statusIcon() {
    return switch (snapshot.status) {
      UploadStatus.succeeded => Icons.check_circle_outline,
      UploadStatus.failed => Icons.error_outline,
      UploadStatus.uploading => Icons.cloud_upload_outlined,
      UploadStatus.paused => Icons.pause_circle_outline,
      UploadStatus.waitingForNetwork => Icons.wifi_off_outlined,
      UploadStatus.retryScheduled => Icons.schedule_outlined,
      UploadStatus.cancelled => Icons.cancel_outlined,
      _ => Icons.hourglass_empty,
    };
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _formatSpeed(double bytesPerSec) {
    if (bytesPerSec < 1024) return '${bytesPerSec.toStringAsFixed(0)} B/s';
    if (bytesPerSec < 1024 * 1024) {
      return '${(bytesPerSec / 1024).toStringAsFixed(1)} KB/s';
    }
    return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s';
  }

  String _formatEta(Duration? eta) {
    if (eta == null) return '--';
    if (eta.inSeconds < 60) return '${eta.inSeconds}s left';
    return '${eta.inMinutes}m ${eta.inSeconds % 60}s left';
  }
}
