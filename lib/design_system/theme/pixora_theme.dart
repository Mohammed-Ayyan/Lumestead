import 'package:flutter/widgets.dart';

import '../tokens/pixora_colors.dart';
import '../tokens/pixora_spacing.dart';
import '../tokens/pixora_typography.dart';

/// Resolved theme data combining colour tokens, responsive typography, and
/// current viewport breakpoint class.
@immutable
class PixoraThemeData {
  const PixoraThemeData({
    required this.colors,
    required this.typography,
    required this.viewport,
  });

  final PixoraColorTokens colors;
  final PixoraTypographyTokens typography;
  final PixoraViewportClass viewport;

  bool get isDark => colors.brightness == Brightness.dark;
  bool get isCompact => viewport == PixoraViewportClass.compact;
  bool get isMedium => viewport == PixoraViewportClass.medium;
  bool get isExpanded => viewport == PixoraViewportClass.expanded;

  static PixoraThemeData resolve({
    required Brightness brightness,
    required double viewportWidth,
  }) {
    final colors = brightness == Brightness.dark
        ? PixoraColorTokens.dark
        : PixoraColorTokens.light;
    final viewport = PixoraBreakpoints.ofWidth(viewportWidth);
    final typography = PixoraTypographyTokens.build(
      colors: colors,
      isCompact: viewport == PixoraViewportClass.compact,
    );
    return PixoraThemeData(
      colors: colors,
      typography: typography,
      viewport: viewport,
    );
  }
}

/// Inherited theme provider for all PIXORA design-system widgets and screens.
class PixoraTheme extends InheritedWidget {
  const PixoraTheme({super.key, required this.data, required super.child});

  final PixoraThemeData data;

  static PixoraThemeData of(BuildContext context) {
    final inherited = context.dependOnInheritedWidgetOfExactType<PixoraTheme>();
    assert(inherited != null, 'No PixoraTheme found in widget tree');
    return inherited!.data;
  }

  static PixoraThemeData? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<PixoraTheme>()?.data;
  }

  @override
  bool updateShouldNotify(PixoraTheme oldWidget) {
    return data.colors.brightness != oldWidget.data.colors.brightness ||
        data.viewport != oldWidget.data.viewport;
  }
}
