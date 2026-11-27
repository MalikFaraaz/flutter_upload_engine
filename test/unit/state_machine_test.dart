import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_upload_engine/flutter_upload_engine.dart';
import 'package:flutter_upload_engine/src/core/state_machine.dart';

void main() {
  group('StateMachine', () {
    test('allows valid happy-path lifecycle transitions', () {
      expect(
        () => StateMachine.validateTransition(
          taskId: 't1',
          current: UploadStatus.queued,
          next: UploadStatus.preparing,
        ),
        returnsNormally,
      );

      expect(
        () => StateMachine.validateTransition(
          taskId: 't1',
          current: UploadStatus.preparing,
          next: UploadStatus.uploading,
        ),
        returnsNormally,
      );

      expect(
        () => StateMachine.validateTransition(
          taskId: 't1',
          current: UploadStatus.uploading,
          next: UploadStatus.succeeded,
        ),
        returnsNormally,
      );
    });

    test('allows pause, retry, and network waiting transitions', () {
      // Pause from queued
      expect(
        () => StateMachine.validateTransition(
          taskId: 't1',
          current: UploadStatus.queued,
          next: UploadStatus.paused,
        ),
        returnsNormally,
      );

      // Resume from paused
      expect(
        () => StateMachine.validateTransition(
          taskId: 't1',
          current: UploadStatus.paused,
          next: UploadStatus.queued,
        ),
        returnsNormally,
      );

      // RetryScheduled to queued
      expect(
        () => StateMachine.validateTransition(
          taskId: 't1',
          current: UploadStatus.retryScheduled,
          next: UploadStatus.queued,
        ),
        returnsNormally,
      );

      // WaitingForNetwork to queued
      expect(
        () => StateMachine.validateTransition(
          taskId: 't1',
          current: UploadStatus.waitingForNetwork,
          next: UploadStatus.queued,
        ),
        returnsNormally,
      );
    });

    test('allows cancellation from any non-terminal state', () {
      final nonTerminalStates = [
        UploadStatus.queued,
        UploadStatus.waitingForNetwork,
        UploadStatus.preparing,
        UploadStatus.uploading,
        UploadStatus.paused,
        UploadStatus.retryScheduled,
      ];

      for (final state in nonTerminalStates) {
        expect(
          () => StateMachine.validateTransition(
            taskId: 't1',
            current: state,
            next: UploadStatus.cancelled,
          ),
          returnsNormally,
          reason: 'Should be able to cancel from ${state.name}',
        );
      }
    });

    test('rejects cancellation from terminal states', () {
      final terminalStates = [
        UploadStatus.succeeded,
        UploadStatus.failed,
        UploadStatus.cancelled,
      ];

      for (final state in terminalStates) {
        expect(
          () => StateMachine.validateTransition(
            taskId: 't1',
            current: state,
            next: UploadStatus.cancelled,
          ),
          throwsA(isA<InvalidStateTransitionException>()),
          reason: 'Cannot cancel from terminal ${state.name}',
        );
      }
    });

    test('rejects illegal transitions from succeeded state', () {
      for (final next in UploadStatus.values) {
        if (next == UploadStatus.succeeded) continue;
        expect(
          () => StateMachine.validateTransition(
            taskId: 't1',
            current: UploadStatus.succeeded,
            next: next,
          ),
          throwsA(isA<InvalidStateTransitionException>()),
        );
      }
    });

    test('allows explicit retry only from failed or cancelled', () {
      expect(
        () => StateMachine.validateTransition(
          taskId: 't1',
          current: UploadStatus.failed,
          next: UploadStatus.queued,
          isExplicitRetry: true,
        ),
        returnsNormally,
      );

      expect(
        () => StateMachine.validateTransition(
          taskId: 't1',
          current: UploadStatus.cancelled,
          next: UploadStatus.queued,
          isExplicitRetry: true,
        ),
        returnsNormally,
      );

      expect(
        () => StateMachine.validateTransition(
          taskId: 't1',
          current: UploadStatus.succeeded,
          next: UploadStatus.queued,
          isExplicitRetry: true,
        ),
        throwsA(isA<InvalidStateTransitionException>()),
      );
    });
  });
}
