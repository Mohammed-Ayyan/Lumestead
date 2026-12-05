import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'app/app.dart';
import 'design_system/icons/lumestead_icons.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSize = 250;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 * 1024 * 1024;
  try {
    MediaKit.ensureInitialized();
  } catch (_) {}
  LumesteadIcons.warmUpTreeShaking();
  runApp(const ProviderScope(child: LumesteadApp()));
}
