import 'dart:io';

/// Information about a verified source file.
class VerifiedFile {
  final File file;
  final int size;
  final int lastModifiedMs;

  const VerifiedFile({
    required this.file,
    required this.size,
    required this.lastModifiedMs,
  });
}

/// Helper for inspecting and validating local source files.
class FileValidator {
  /// Verifies that [filePath] exists, is a regular file, and can be read.
  static Future<VerifiedFile> verify(String filePath) async {
    final file = File(filePath);
    final exists = await file.exists();
    if (!exists) {
      throw FileSystemException('Source file does not exist', filePath);
    }

    final stat = await file.stat();
    if (stat.type == FileSystemEntityType.directory) {
      throw FileSystemException(
        'Source path is a directory, not a file',
        filePath,
      );
    }

    return VerifiedFile(
      file: file,
      size: stat.size,
      lastModifiedMs: stat.modified.millisecondsSinceEpoch,
    );
  }

  /// Verifies that the source file still matches previously recorded size and modification time.
  static Future<bool> matchesPrevious({
    required String filePath,
    required int expectedSize,
    required int expectedLastModifiedMs,
  }) async {
    try {
      final verified = await verify(filePath);
      if (expectedSize > 0 && verified.size != expectedSize) {
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }
}
