import 'dart:math';

/// A secure, lightweight RFC 4122 version 4 UUID generator.
class UuidUtil {
  static final Random _secureRandom = Random.secure();

  /// Generates a cryptographically random RFC 4122 version 4 UUID.
  static String generate([Random? customRandom]) {
    final rand = customRandom ?? _secureRandom;
    final bytes = List<int>.generate(16, (_) => rand.nextInt(256));

    // Set version to 4 (0100 in high nibble of byte 6)
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    // Set variant to RFC 4122 (10xx in high 2 bits of byte 8)
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      if (i == 4 || i == 6 || i == 8 || i == 10) {
        buffer.write('-');
      }
      buffer.write(bytes[i].toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
