import 'package:flutter/material.dart';

import '../models/upload_task_snapshot.dart';

/// A reusable Flutter progress bar for an upload task with accessibility semantics.
class UploadProgressBar extends StatelessWidget {
  /// The task snapshot containing progress and status data.
  final UploadTaskSnapshot snapshot;

  /// Custom height of the progress bar track.
  final double height;

  /// Custom color for the progress bar.
  final Color? color;

  /// Custom background color for the uncompleted track.
  final Color? backgroundColor;

  const UploadProgressBar({
    super.key,
    required this.snapshot,
    this.height = 6.0,
    this.color,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveColor = color ?? theme.colorScheme.primary;
    final effectiveBackground =
        backgroundColor ?? theme.colorScheme.surfaceContainerHighest;

    return Semantics(
      label: 'Upload progress for task ${snapshot.taskId}',
      value: '${snapshot.progressPercent}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: height,
          child: LinearProgressIndicator(
            value: snapshot.progress > 0 ? snapshot.progress : null,
            valueColor: AlwaysStoppedAnimation<Color>(effectiveColor),
            backgroundColor: effectiveBackground,
          ),
        ),
      ),
    );
  }
}
