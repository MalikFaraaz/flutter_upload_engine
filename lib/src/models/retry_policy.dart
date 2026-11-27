import 'dart:math';

import 'package:flutter/foundation.dart';

/// Configuration for retry behavior and exponential backoff with jitter.
@immutable
class RetryPolicy {
  /// Maximum number of attempts allowed for a single task (including initial attempt).
  final int maxAttempts;

  /// Initial delay before the first retry attempt.
  final Duration initialDelay;

  /// Maximum ceiling delay between retry attempts.
  final Duration maxDelay;

  /// Exponential backoff multiplier.
  final double backoffMultiplier;

  /// Jitter factor between 0.0 (no jitter) and 1.0 (full jitter).
  final double jitterFactor;

  const RetryPolicy({
    this.maxAttempts = 4,
    this.initialDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(minutes: 2),
    this.backoffMultiplier = 2.0,
    this.jitterFactor = 1.0,
  }) : assert(maxAttempts >= 1, 'maxAttempts must be at least 1'),
       assert(backoffMultiplier >= 1.0, 'backoffMultiplier must be >= 1.0'),
       assert(
         jitterFactor >= 0.0 && jitterFactor <= 1.0,
         'jitterFactor must be in range [0.0, 1.0]',
       );

  /// Computes the backoff delay for the given [attempt] (1-based index).
  ///
  /// If the server supplied [retryAfter], that value is prioritized up to [maxDelay].
  /// Otherwise, computes bounded exponential backoff with full or partial jitter:
  /// `cap = min(maxDelay, initialDelay * backoffMultiplier^(attempt - 1))`
  /// `actualDelay = cap * (1 - jitterFactor) + cap * jitterFactor * random(0..1)`
  Duration calculateDelay(int attempt, {Duration? retryAfter, Random? random}) {
    if (retryAfter != null) {
      if (retryAfter > maxDelay) {
        return maxDelay;
      }
      return retryAfter < Duration.zero ? Duration.zero : retryAfter;
    }

    final rand = random ?? Random();
    final exponent = (attempt - 1).clamp(0, 30);
    final calculatedMs =
        initialDelay.inMilliseconds * pow(backoffMultiplier, exponent);
    final capMs = min(maxDelay.inMilliseconds.toDouble(), calculatedMs);

    final fixedComponent = capMs * (1.0 - jitterFactor);
    final jitterComponent = capMs * jitterFactor * rand.nextDouble();
    final delayMs = (fixedComponent + jitterComponent).round();

    return Duration(milliseconds: delayMs.clamp(0, maxDelay.inMilliseconds));
  }

  Map<String, dynamic> toJson() => {
    'maxAttempts': maxAttempts,
    'initialDelayMs': initialDelay.inMilliseconds,
    'maxDelayMs': maxDelay.inMilliseconds,
    'backoffMultiplier': backoffMultiplier,
    'jitterFactor': jitterFactor,
  };

  factory RetryPolicy.fromJson(Map<String, dynamic> json) => RetryPolicy(
    maxAttempts: json['maxAttempts'] as int? ?? 4,
    initialDelay: Duration(
      milliseconds: json['initialDelayMs'] as int? ?? 2000,
    ),
    maxDelay: Duration(milliseconds: json['maxDelayMs'] as int? ?? 120000),
    backoffMultiplier: (json['backoffMultiplier'] as num?)?.toDouble() ?? 2.0,
    jitterFactor: (json['jitterFactor'] as num?)?.toDouble() ?? 1.0,
  );
}
