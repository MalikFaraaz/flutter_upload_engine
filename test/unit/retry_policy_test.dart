import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_upload_engine/flutter_upload_engine.dart';

class DeterministicRandom implements Random {
  final double value;
  DeterministicRandom(this.value);

  @override
  double nextDouble() => value;

  @override
  bool nextBool() => true;

  @override
  int nextInt(int max) => (max * value).floor();
}

void main() {
  group('RetryPolicy', () {
    test('computes exponential backoff accurately without jitter', () {
      const policy = RetryPolicy(
        maxAttempts: 5,
        initialDelay: Duration(seconds: 2),
        maxDelay: Duration(seconds: 60),
        backoffMultiplier: 2.0,
        jitterFactor: 0.0, // No jitter
      );

      // attempt 1: 2 * 2^0 = 2s
      expect(policy.calculateDelay(1).inSeconds, 2);
      // attempt 2: 2 * 2^1 = 4s
      expect(policy.calculateDelay(2).inSeconds, 4);
      // attempt 3: 2 * 2^2 = 8s
      expect(policy.calculateDelay(3).inSeconds, 8);
      // attempt 4: 2 * 2^3 = 16s
      expect(policy.calculateDelay(4).inSeconds, 16);
      // attempt 5: 2 * 2^4 = 32s
      expect(policy.calculateDelay(5).inSeconds, 32);
    });

    test('enforces maxDelay cap', () {
      const policy = RetryPolicy(
        maxAttempts: 10,
        initialDelay: Duration(seconds: 10),
        maxDelay: Duration(seconds: 30),
        backoffMultiplier: 2.0,
        jitterFactor: 0.0,
      );

      // 10 * 2^3 = 80s > 30s cap
      expect(policy.calculateDelay(4).inSeconds, 30);
      expect(policy.calculateDelay(10).inSeconds, 30);
    });

    test('applies full jitter deterministically within [0, cap]', () {
      const policy = RetryPolicy(
        initialDelay: Duration(seconds: 10),
        maxDelay: Duration(seconds: 60),
        backoffMultiplier: 2.0,
        jitterFactor: 1.0, // Full jitter
      );

      final zeroRand = DeterministicRandom(0.0);
      final halfRand = DeterministicRandom(0.5);
      final fullRand = DeterministicRandom(1.0);

      // attempt 1 cap = 10s
      expect(policy.calculateDelay(1, random: zeroRand).inMilliseconds, 0);
      expect(policy.calculateDelay(1, random: halfRand).inMilliseconds, 5000);
      expect(policy.calculateDelay(1, random: fullRand).inMilliseconds, 10000);
    });

    test('prioritizes server Retry-After duration subject to maxDelay', () {
      const policy = RetryPolicy(maxDelay: Duration(seconds: 60));

      expect(
        policy
            .calculateDelay(1, retryAfter: const Duration(seconds: 15))
            .inSeconds,
        15,
      );

      // Exceeding maxDelay is capped
      expect(
        policy
            .calculateDelay(1, retryAfter: const Duration(seconds: 120))
            .inSeconds,
        60,
      );
    });
  });
}
