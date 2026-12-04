import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/ and pubspec.yaml contain zero mock providers, demo accounts, or bundled demo assets', () {
    final libDir = Directory('lib');
    expect(libDir.existsSync(), isTrue);

    final forbiddenPatterns = <RegExp>[
      RegExp(r'\bFakeStorageProvider\b'),
      RegExp(r"import\s+['\x22][^'\x22]*test/"),
      RegExp(r'assets/demo'),
      RegExp(r'studio-lumestead'),
      RegExp(r'memories-archive'),
      RegExp(r'field-notes-public'),
      RegExp(r'Skip to demo'),
      RegExp(r'Browse 44 sample items'),
    ];

    final violations = <String>[];
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final content = entity.readAsStringSync();
      for (final pattern in forbiddenPatterns) {
        if (pattern.hasMatch(content)) {
          violations.add('${entity.path} matched ${pattern.pattern}');
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason: 'Mock artifacts found in lib/: $violations',
    );

    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      pubspec.contains('assets/demo'),
      isFalse,
      reason: 'pubspec.yaml must not bundle assets/demo/',
    );
  });
}
