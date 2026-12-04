import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Design System & Architecture Compliance', () {
    final libDir = Directory('lib');
    final dartFiles = libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    test('never imports deprecated flutter/material.dart or flutter/cupertino.dart', () {
      for (final file in dartFiles) {
        final content = file.readAsStringSync();
        expect(
          content.contains('package:flutter/material.dart'),
          isFalse,
          reason:
              '${file.path} imports deprecated package:flutter/material.dart',
        );
        expect(
          content.contains('package:flutter/cupertino.dart'),
          isFalse,
          reason:
              '${file.path} imports deprecated package:flutter/cupertino.dart',
        );
      }
    });

    test('no raw Color(...) literals outside lib/design_system/tokens/', () {
      final rawColor = RegExp(r'\bColor\s*\(');
      for (final file in dartFiles) {
        final norm = file.path.replaceAll('\\', '/');
        if (norm.contains('lib/design_system/tokens/')) continue;
        final content = file.readAsStringSync();
        expect(
          rawColor.hasMatch(content),
          isFalse,
          reason: '$norm contains a raw Color(...) literal outside tokens/',
        );
      }
    });

    test('no hard-coded fontSize outside lib/design_system/tokens/', () {
      final hardFontSize = RegExp(r'\bfontSize\s*:');
      for (final file in dartFiles) {
        final norm = file.path.replaceAll('\\', '/');
        if (norm.contains('lib/design_system/tokens/')) continue;
        final content = file.readAsStringSync();
        expect(
          hardFontSize.hasMatch(content),
          isFalse,
          reason: '$norm contains hard-coded fontSize outside tokens/',
        );
      }
    });

    test('no Platform.isX checks inside features or design_system', () {
      final platformCheck = RegExp(r'\bPlatform\.is[A-Z]');
      for (final file in dartFiles) {
        final norm = file.path.replaceAll('\\', '/');
        if (norm.contains('lib/features/') ||
            norm.contains('lib/design_system/')) {
          final content = file.readAsStringSync();
          expect(
            platformCheck.hasMatch(content),
            isFalse,
            reason: '$norm must not call Platform.isX directly',
          );
        }
      }
    });
  });
}
