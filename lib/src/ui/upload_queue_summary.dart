import 'package:flutter/material.dart';

import '../models/upload_status.dart';
import '../models/upload_task_snapshot.dart';

/// A dashboard widget summarizing the aggregate counts and progress of all queue tasks.
class UploadQueueSummary extends StatelessWidget {
  final List<UploadTaskSnapshot> snapshots;

  const UploadQueueSummary({super.key, required this.snapshots});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    var active = 0;
    var queued = 0;
    var succeeded = 0;
    var failed = 0;
    var paused = 0;

    for (final s in snapshots) {
      switch (s.status) {
        case UploadStatus.uploading:
        case UploadStatus.preparing:
          active++;
          break;
        case UploadStatus.queued:
        case UploadStatus.retryScheduled:
        case UploadStatus.waitingForNetwork:
          queued++;
          break;
        case UploadStatus.succeeded:
          succeeded++;
          break;
        case UploadStatus.failed:
        case UploadStatus.cancelled:
          failed++;
          break;
        case UploadStatus.paused:
          paused++;
          break;
      }
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      elevation: 0.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildStatItem('Active', active, theme.colorScheme.primary, theme),
            _buildStatItem(
              'Queued',
              queued,
              theme.colorScheme.secondary,
              theme,
            ),
            _buildStatItem('Paused', paused, Colors.orange, theme),
            _buildStatItem('Done', succeeded, Colors.green, theme),
            _buildStatItem('Failed', failed, theme.colorScheme.error, theme),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, int count, Color color, ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$count',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 4.0),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
        ),
      ],
    );
  }
}
