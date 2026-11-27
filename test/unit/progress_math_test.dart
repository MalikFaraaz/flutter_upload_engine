import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_upload_engine/src/utils/progress_math.dart';

void main() {
  group('ProgressMath', () {
    test('calculateProgress clamps values strictly to [0.0, 1.0]', () {
      expect(ProgressCalculator.calculateProgress(0, 100), 0.0);
      expect(ProgressCalculator.calculateProgress(50, 100), 0.5);
      expect(ProgressCalculator.calculateProgress(100, 100), 1.0);
      expect(ProgressCalculator.calculateProgress(150, 100), 1.0); // Over
      expect(ProgressCalculator.calculateProgress(-10, 100), 0.0); // Negative
      expect(
        ProgressCalculator.calculateProgress(50, -1),
        0.0,
      ); // Unknown total
    });

    test(
      'ProgressCalculator computes smoothed EMA speed across time steps',
      () {
        final calc = ProgressCalculator(alpha: 0.5);
        final t0 = DateTime(2026, 1, 1, 12, 0, 0);

        // First sample initializes baseline
        expect(calc.update(0, t0), isNull);

        // Second sample: 1000 bytes in 1 second -> 1000 B/s
        final t1 = t0.add(const Duration(seconds: 1));
        final speed1 = calc.update(1000, t1);
        expect(speed1, 1000.0);

        // Third sample: 2000 bytes sent in next 1 second (instant speed = 2000 B/s)
        // EMA = 0.5 * 2000 + 0.5 * 1000 = 1500 B/s
        final t2 = t1.add(const Duration(seconds: 1));
        final speed2 = calc.update(3000, t2);
        expect(speed2, 1500.0);
      },
    );

    test('calculateEta computes realistic remaining duration', () {
      // 1000 bytes remaining at 500 B/s -> 2 seconds
      final eta = ProgressCalculator.calculateEta(
        bytesSent: 1000,
        totalBytes: 2000,
        speed: 500.0,
      );
      expect(eta, const Duration(seconds: 2));

      // Returns null when speed is <= 1.0 or remaining is 0
      expect(
        ProgressCalculator.calculateEta(
          bytesSent: 1000,
          totalBytes: 2000,
          speed: 0.0,
        ),
        isNull,
      );

      expect(
        ProgressCalculator.calculateEta(
          bytesSent: 2000,
          totalBytes: 2000,
          speed: 1000.0,
        ),
        isNull,
      );
    });
  });
}
