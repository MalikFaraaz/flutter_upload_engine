import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_upload_engine/flutter_upload_engine.dart';
import 'package:flutter_upload_engine/src/utils/file_validator.dart';

void main() {
  group('UploadRequest & FileValidator', () {
    late Directory tempDir;
    late File testFile;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('upload_test_');
      testFile = File('${tempDir.path}/test_upload.txt');
      await testFile.writeAsString('Hello Upload Engine! 1234567890');
    });

    tearDown(() async {
      try {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    });

    test('validates file existence and attributes via FileValidator', () async {
      final verified = await FileValidator.verify(testFile.path);
      expect(verified.size, greaterThan(0));
      expect(verified.lastModifiedMs, greaterThan(0));

      // Non-existent file throws FileSystemException
      expect(
        () => FileValidator.verify('${tempDir.path}/missing.txt'),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('enforces HTTPS scheme by default', () {
      final insecureRequest = UploadRequest(
        file: testFile,
        uri: Uri.parse('http://insecure.example.com/api'),
      );

      // Should fail without flag
      expect(
        () => insecureRequest.validate(allowClearTextHttp: false),
        throwsA(isA<ArgumentError>()),
      );

      // Should succeed with flag
      expect(
        () => insecureRequest.validate(allowClearTextHttp: true),
        returnsNormally,
      );

      final secureRequest = UploadRequest(
        file: testFile,
        uri: Uri.parse('https://secure.example.com/api'),
      );
      expect(
        () => secureRequest.validate(allowClearTextHttp: false),
        returnsNormally,
      );
    });

    test('enforces metadata size limits', () {
      final largeMetadata = <String, String>{'key': 'A' * 200};

      final request = UploadRequest(
        file: testFile,
        uri: Uri.parse('https://secure.example.com/api'),
        metadata: largeMetadata,
      );

      expect(
        () => request.validate(maxMetadataSizeBytes: 100),
        throwsA(isA<ArgumentError>()),
      );

      expect(
        () => request.validate(maxMetadataSizeBytes: 500),
        returnsNormally,
      );
    });
  });
}
