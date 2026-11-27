/// A token used to signal and observe cancellation requests for an upload task.
class CancellationSignal {
  CancellationSignal();

  bool _isCancelled = false;
  String? _reason;
  final List<void Function(String? reason)> _listeners = [];

  /// Whether cancellation has been requested.
  bool get isCancelled => _isCancelled;

  /// The reason provided when cancellation was requested, if any.
  String? get reason => _reason;

  /// Request cancellation of the operation.
  void cancel([String? reason]) {
    if (_isCancelled) return;
    _isCancelled = true;
    _reason = reason;
    for (final listener in List.of(_listeners)) {
      listener(reason);
    }
    _listeners.clear();
  }

  /// Registers a callback to be invoked when cancellation is requested.
  /// If already cancelled, the callback is invoked immediately.
  void addListener(void Function(String? reason) listener) {
    if (_isCancelled) {
      listener(_reason);
    } else {
      _listeners.add(listener);
    }
  }

  /// Removes a previously registered cancellation listener.
  void removeListener(void Function(String? reason) listener) {
    _listeners.remove(listener);
  }

  /// Throws [CancellationException] if this signal has been cancelled.
  void throwIfCancelled() {
    if (_isCancelled) {
      throw CancellationException(_reason ?? 'Operation cancelled by caller');
    }
  }
}

/// Thrown when an operation is aborted via a [CancellationSignal].
class CancellationException implements Exception {
  final String message;

  const CancellationException(this.message);

  @override
  String toString() => 'CancellationException: $message';
}
