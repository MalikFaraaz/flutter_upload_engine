/// Clock abstraction for deterministic time handling and testing.
abstract interface class Clock {
  /// Returns the current date and time.
  DateTime get now;
}

/// Default system clock using [DateTime.now].
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime get now => DateTime.now();
}
