import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'design_system/icons/lumestead_icons.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LumesteadIcons.warmUpTreeShaking();
  runApp(const ProviderScope(child: LumesteadApp()));
}
