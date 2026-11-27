import '../models/upload_status.dart';

/// Exception thrown when an invalid task state transition is attempted.
class InvalidStateTransitionException implements Exception {
  final UploadStatus from;
  final UploadStatus to;
  final String taskId;

  const InvalidStateTransitionException({
    required this.taskId,
    required this.from,
    required this.to,
  });

  @override
  String toString() =>
      'InvalidStateTransitionException: Task $taskId cannot transition from ${from.name} to ${to.name}';
}

/// Central validator for upload task state transitions.
///
/// Ensures all state changes strictly adhere to the transition graph
/// specified in the product specification (Section 6.3).
class StateMachine {
  /// Validates whether a transition from [current] to [next] is legally allowed.
  /// Throws [InvalidStateTransitionException] if illegal.
  static void validateTransition({
    required String taskId,
    required UploadStatus current,
    required UploadStatus next,
    bool isExplicitRetry = false,
  }) {
    // Cancellation is permitted from any non-terminal state, but never from a terminal state
    if (next == UploadStatus.cancelled) {
      if (current.isTerminal) {
        throw InvalidStateTransitionException(
          taskId: taskId,
          from: current,
          to: next,
        );
      }
      return;
    }

    if (current == next) return;

    // Explicit manual retry is allowed from terminal failed or cancelled state
    if (isExplicitRetry &&
        (current == UploadStatus.failed || current == UploadStatus.cancelled) &&
        next == UploadStatus.queued) {
      return;
    }

    final isValid = switch (current) {
      UploadStatus.queued => switch (next) {
        UploadStatus.preparing => true,
        UploadStatus.waitingForNetwork => true,
        UploadStatus.paused => true,
        _ => false,
      },
      UploadStatus.waitingForNetwork => switch (next) {
        UploadStatus.queued => true,
        UploadStatus.preparing => true,
        UploadStatus.paused => true,
        _ => false,
      },
      UploadStatus.preparing => switch (next) {
        UploadStatus.uploading => true,
        UploadStatus.retryScheduled => true,
        UploadStatus.waitingForNetwork => true,
        UploadStatus.failed => true,
        UploadStatus.paused => true,
        _ => false,
      },
      UploadStatus.uploading => switch (next) {
        UploadStatus.succeeded => true,
        UploadStatus.retryScheduled => true,
        UploadStatus.waitingForNetwork => true,
        UploadStatus.paused => true,
        UploadStatus.failed => true,
        _ => false,
      },
      UploadStatus.retryScheduled => switch (next) {
        UploadStatus.queued => true,
        UploadStatus.paused => true,
        _ => false,
      },
      UploadStatus.paused => switch (next) {
        UploadStatus.queued => true,
        _ => false,
      },
      UploadStatus.succeeded => false,
      UploadStatus.failed => false,
      UploadStatus.cancelled => false,
    };

    if (!isValid) {
      throw InvalidStateTransitionException(
        taskId: taskId,
        from: current,
        to: next,
      );
    }
  }

  /// Returns true if [current] can legally transition to [next].
  static bool canTransition({
    required UploadStatus current,
    required UploadStatus next,
    bool isExplicitRetry = false,
  }) {
    try {
      validateTransition(
        taskId: 'check',
        current: current,
        next: next,
        isExplicitRetry: isExplicitRetry,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
