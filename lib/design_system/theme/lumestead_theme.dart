import 'package:flutter/widgets.dart';

import '../tokens/lumestead_colors.dart';
import '../tokens/lumestead_spacing.dart';
import '../tokens/lumestead_typography.dart';

/// Resolved theme data combining colour tokens, responsive typography, and
/// current viewport breakpoint class.
@immutable
class LumesteadThemeData {
  const LumesteadThemeData({
    required this.colors,
    required this.typography,
    required this.viewport,
  });

  final LumesteadColorTokens colors;
  final LumesteadTypographyTokens typography;
  final LumesteadViewportClass viewport;

  bool get isDark => colors.brightness == Brightness.dark;
  bool get isCompact => viewport == LumesteadViewportClass.compact;
  bool get isMedium => viewport == LumesteadViewportClass.medium;
  bool get isExpanded => viewport == LumesteadViewportClass.expanded;

  static LumesteadThemeData resolve({
    required Brightness brightness,
    required double viewportWidth,
  }) {
    final colors = brightness == Brightness.dark
        ? LumesteadColorTokens.dark
        : LumesteadColorTokens.light;
    final viewport = LumesteadBreakpoints.ofWidth(viewportWidth);
    final typography = LumesteadTypographyTokens.build(
      colors: colors,
      isCompact: viewport == LumesteadViewportClass.compact,
    );
    return LumesteadThemeData(
      colors: colors,
      typography: typography,
      viewport: viewport,
    );
  }
}

/// Inherited theme provider for all Lumestead design-system widgets and screens.
class LumesteadTheme extends InheritedWidget {
  const LumesteadTheme({super.key, required this.data, required super.child});

  final LumesteadThemeData data;

  static LumesteadThemeData of(BuildContext context) {
    final inherited = context
        .dependOnInheritedWidgetOfExactType<LumesteadTheme>();
    assert(inherited != null, 'No LumesteadTheme found in widget tree');
    return inherited!.data;
  }

  static LumesteadThemeData? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<LumesteadTheme>()?.data;
  }

  @override
  bool updateShouldNotify(LumesteadTheme oldWidget) {
    return data.colors.brightness != oldWidget.data.colors.brightness ||
        data.viewport != oldWidget.data.viewport;
  }
}
