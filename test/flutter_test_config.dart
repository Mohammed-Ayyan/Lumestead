import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Live integration tests must use real network connections.
  // Do not initialize TestWidgetsFlutterBinding for these tests.
  if (Platform.environment['LUMESTEAD_LIVE'] == '1') {
    await testMain();
    return;
  }

  TestWidgetsFlutterBinding.ensureInitialized();

  final interFile = File('assets/fonts/inter/Inter-Regular.ttf');
  if (interFile.existsSync()) {
    final loader = FontLoader('Inter');
    loader.addFont(
      Future.value(ByteData.sublistView(interFile.readAsBytesSync())),
    );
    await loader.load();
  }

  final frauncesFile = File('assets/fonts/fraunces/Fraunces.ttf');
  if (frauncesFile.existsSync()) {
    final loader = FontLoader('Fraunces');
    loader.addFont(
      Future.value(ByteData.sublistView(frauncesFile.readAsBytesSync())),
    );
    await loader.load();
  }

  try {
    final lucideBytes = await rootBundle.load(
      'packages/lucide_icons_flutter/assets/lucide.ttf',
    );
    final loader = FontLoader('packages/lucide_icons_flutter/Lucide');
    loader.addFont(Future.value(lucideBytes));
    await loader.load();
  } catch (_) {
    // Package font manifests may already be active depending on test runner.
  }

  await testMain();
}
