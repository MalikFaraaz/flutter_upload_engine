/// Contract for observing device network reachability.
abstract interface class ConnectivityMonitor {
  /// Whether an active network connection is currently available.
  Future<bool> get isConnected;

  /// Stream emitting connectivity state changes (true = online, false = offline).
  Stream<bool> get onConnectivityChanged;

  /// Releases resources used by the monitor.
  void dispose();
}

/// A default connectivity monitor that assumes always-connected state
/// unless overridden by a custom or platform-specific implementation.
class DefaultConnectivityMonitor implements ConnectivityMonitor {
  DefaultConnectivityMonitor();

  @override
  Future<bool> get isConnected => Future.value(true);

  @override
  Stream<bool> get onConnectivityChanged => const Stream.empty();

  @override
  void dispose() {}
}
