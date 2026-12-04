import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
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

  final iconsFile = File('assets/fonts/icons/MaterialIcons-Regular.otf');
  if (iconsFile.existsSync()) {
    final loader = FontLoader('MaterialIcons');
    loader.addFont(
      Future.value(ByteData.sublistView(iconsFile.readAsBytesSync())),
    );
    await loader.load();
  }

  await testMain();
}
