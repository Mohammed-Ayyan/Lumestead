import 'package:flutter/widgets.dart';

/// Semantic spacing, radii, breakpoints, icon sizes, and component dimensions.
class LumesteadSpacing {
  const LumesteadSpacing._();

  static const double xxs = 4;
  static const double gridGapCompact = 4;
  static const double gridGapExpanded = 6;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
  static const double xxxl = 64;
}

class LumesteadRadius {
  const LumesteadRadius._();

  static const double none = 0;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;

  static const BorderRadius xsAll = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius gridTileAll = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));
}

enum LumesteadViewportClass { compact, medium, expanded }

class LumesteadBreakpoints {
  const LumesteadBreakpoints._();

  static const double compactMax = 600;
  static const double mediumMax = 1024;

  static LumesteadViewportClass ofWidth(double width) {
    if (width < compactMax) return LumesteadViewportClass.compact;
    if (width < mediumMax) return LumesteadViewportClass.medium;
    return LumesteadViewportClass.expanded;
  }
}

class LumesteadSizes {
  const LumesteadSizes._();

  static const double minTouchTarget = 48;
  static const double buttonHeight = 48;
  static const double compactButtonHeight = 48;
  static const double inputHeight = 48;
  static const double compactChipHeight = 34;
  static const double desktopSidebarWidth = 236;
  static const double tabletRailWidth = 72;
  static const double bottomNavHeight = 64;
  static const double topToolbarHeight = 52;
  static const double inspectorPanelWidth = 340;

  static const double iconSm = 16;
  static const double iconMd = 20;
  static const double iconLg = 24;
  static const double iconXl = 36;

  static const double borderHairline = 1;
  static const double focusRingWidth = 2;
}

class LumesteadOpacity {
  const LumesteadOpacity._();

  static const double disabled = 0.42;
  static const double subtleHover = 0.08;
  static const double pressed = 0.14;
  static const double scrimLight = 0.35;
}
