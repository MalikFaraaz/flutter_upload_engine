/// Utilities for calculating smoothed upload speeds and estimated time of arrival (ETA).
class ProgressCalculator {
  final double alpha; // Smoothing factor for Exponential Moving Average (EMA)
  double? _emaSpeed; // in bytes per second
  int? _lastBytes;
  DateTime? _lastTime;

  ProgressCalculator({this.alpha = 0.25});

  /// Updates the progress tracking and returns the smoothed speed in bytes/sec.
  double? update(int currentBytes, DateTime currentTime) {
    if (_lastBytes == null || _lastTime == null) {
      _lastBytes = currentBytes;
      _lastTime = currentTime;
      return _emaSpeed;
    }

    final timeDeltaMs = currentTime.difference(_lastTime!).inMilliseconds;
    if (timeDeltaMs <= 0) return _emaSpeed;

    final bytesDelta = currentBytes - _lastBytes!;
    if (bytesDelta < 0) {
      // Stream was reset or restarted
      _lastBytes = currentBytes;
      _lastTime = currentTime;
      return _emaSpeed;
    }

    final instantSpeed = (bytesDelta / timeDeltaMs) * 1000.0;
    if (_emaSpeed == null) {
      _emaSpeed = instantSpeed;
    } else {
      _emaSpeed = (alpha * instantSpeed) + ((1.0 - alpha) * _emaSpeed!);
    }

    _lastBytes = currentBytes;
    _lastTime = currentTime;
    return _emaSpeed;
  }

  /// Calculates ETA given the smoothed speed and remaining bytes.
  /// Returns null if speed is not available or remaining bytes is unknown.
  static Duration? calculateEta({
    required int bytesSent,
    required int totalBytes,
    required double? speed,
  }) {
    if (totalBytes <= 0 ||
        bytesSent >= totalBytes ||
        speed == null ||
        speed <= 1.0) {
      return null;
    }

    final remainingBytes = totalBytes - bytesSent;
    final secondsRemaining = remainingBytes / speed;
    if (secondsRemaining.isInfinite ||
        secondsRemaining.isNaN ||
        secondsRemaining < 0) {
      return null;
    }

    // Cap ETA display at 24 hours to avoid absurd values during temporary stalls
    if (secondsRemaining > 86400) return const Duration(hours: 24);

    return Duration(milliseconds: (secondsRemaining * 1000).round());
  }

  /// Returns progress ratio clamped strictly between 0.0 and 1.0.
  static double calculateProgress(int bytesSent, int totalBytes) {
    if (totalBytes <= 0) return 0.0;
    if (bytesSent <= 0) return 0.0;
    if (bytesSent >= totalBytes) return 1.0;
    return (bytesSent / totalBytes).clamp(0.0, 1.0);
  }
}
