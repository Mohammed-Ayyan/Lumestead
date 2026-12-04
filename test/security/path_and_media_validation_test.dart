import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/core/config/app_config.dart';
import 'package:lumestead/core/security/media_validator.dart';

void main() {
  group('MediaValidator', () {
    test('rejects path traversal, leading slash, backslashes, and .git', () {
      expect(
        MediaValidator.validateUpload(
          relativePath: '../secret/photo.jpg',
          sizeBytes: 1024,
        ).isAllowed,
        isFalse,
      );
      expect(
        MediaValidator.validateUpload(
          relativePath: '/abs/photo.jpg',
          sizeBytes: 1024,
        ).isAllowed,
        isFalse,
      );
      expect(
        MediaValidator.validateUpload(
          relativePath: 'photos\\2026\\a.jpg',
          sizeBytes: 1024,
        ).isAllowed,
        isFalse,
      );
      expect(
        MediaValidator.validateUpload(
          relativePath: '.git/hooks/post-commit.jpg',
          sizeBytes: 1024,
        ).isAllowed,
        isFalse,
      );
    });

    test('blocks SVG/HTML scripts and enforces 100 MiB Git limit', () {
      expect(
        MediaValidator.validateUpload(
          relativePath: 'photos/xss.svg',
          sizeBytes: 512,
        ).isAllowed,
        isFalse,
      );
      expect(
        MediaValidator.validateUpload(
          relativePath: 'videos/huge.mp4',
          sizeBytes: AppConfig.maxUploadFileBytes + 1,
        ).issues,
        contains(MediaValidationIssue.exceeds100MiBLimit),
      );
      final warnRes = MediaValidator.validateUpload(
        relativePath: 'videos/medium.mp4',
        sizeBytes: AppConfig.warnUploadFileBytes + 1024,
      );
      expect(warnRes.isAllowed, isTrue);
      expect(warnRes.has50MiBWarning, isTrue);
    });
  });
}
