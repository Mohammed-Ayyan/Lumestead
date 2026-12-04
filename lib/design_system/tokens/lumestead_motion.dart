import 'package:flutter/widgets.dart';

/// Authoritative motion duration & easing tokens.
///
/// Honours platform reduced-motion settings automatically via [effectiveDuration].
class LumesteadMotion {
  const LumesteadMotion._();

  static const Duration instant = Duration(milliseconds: 80);
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration normal = Duration(milliseconds: 220);
  static const Duration deliberate = Duration(milliseconds: 320);
  static const Duration hero = Duration(milliseconds: 360);
  static const Duration skeletonCycle = Duration(milliseconds: 1400);

  static const Curve standard = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Curve decelerate = Cubic(0.05, 0.7, 0.1, 1.0);
  static const Curve accelerate = Cubic(0.3, 0.0, 0.8, 0.15);

  static Duration effectiveDuration(BuildContext context, Duration base) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Duration.zero;
    }
    return base;
  }
}
