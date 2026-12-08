import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() {
  return integrationDriver(
    responseDataCallback: (Map<String, dynamic>? data) async {
      if (data == null) return;
      final outDir = Directory('docs/development/evidence/android');
      if (!outDir.existsSync()) outDir.createSync(recursive: true);
      for (final entry in data.entries) {
        if (!entry.key.endsWith('.png') || entry.value is! String) continue;
        final bytes = base64Decode(entry.value as String);
        final outFile = File(
          '${outDir.path}${Platform.pathSeparator}${entry.key}',
        );
        await outFile.writeAsBytes(bytes, flush: true);
      }
    },
  );
}
