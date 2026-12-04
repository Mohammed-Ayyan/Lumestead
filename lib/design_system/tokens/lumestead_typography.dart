import 'package:flutter/widgets.dart';

import 'lumestead_colors.dart';

/// Authoritative typography scale using bundled `Inter` and `Fraunces` faces.
///
/// Uses four weights (`400`, `500`, `600`, `700`) and clamps system text scale
/// between `1.0` and `2.0`.
@immutable
class LumesteadTypographyTokens {
  const LumesteadTypographyTokens({
    required this.displayHero,
    required this.headlineLarge,
    required this.titleMedium,
    required this.bodyMedium,
    required this.labelMedium,
    required this.caption,
    required this.micro,
  });

  final TextStyle displayHero;
  final TextStyle headlineLarge;
  final TextStyle titleMedium;
  final TextStyle bodyMedium;
  final TextStyle labelMedium;
  final TextStyle caption;
  final TextStyle micro;

  static const String uiFontFamily = 'Inter';
  static const String displayFontFamily = 'Fraunces';

  static TextScaler clampTextScaler(TextScaler scaler) {
    return scaler.clamp(minScaleFactor: 1.0, maxScaleFactor: 2.0);
  }

  static LumesteadTypographyTokens build({
    required LumesteadColorTokens colors,
    required bool isCompact,
  }) {
    return LumesteadTypographyTokens(
      displayHero: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: isCompact ? 28 : 36,
        height: 1.15,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 600)],
        letterSpacing: -0.6,
        color: colors.textPrimary,
      ),
      headlineLarge: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: isCompact ? 22 : 26,
        height: 1.20,
        fontWeight: FontWeight.w500,
        fontVariations: const [FontVariation('wght', 500)],
        letterSpacing: -0.4,
        color: colors.textPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 17,
        height: 1.30,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 600)],
        letterSpacing: -0.2,
        color: colors.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 14,
        height: 1.45,
        fontWeight: FontWeight.w400,
        fontVariations: const [FontVariation('wght', 400)],
        letterSpacing: 0.0,
        color: colors.textPrimary,
      ),
      labelMedium: TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 13,
        height: 1.25,
        fontWeight: FontWeight.w500,
        fontVariations: const [FontVariation('wght', 500)],
        letterSpacing: 0.1,
        color: colors.textPrimary,
      ),
      caption: TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 12,
        height: 1.30,
        fontWeight: FontWeight.w400,
        fontVariations: const [FontVariation('wght', 400)],
        letterSpacing: 0.2,
        color: colors.textSecondary,
      ),
      micro: TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 11,
        height: 1.20,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 600)],
        letterSpacing: 0.4,
        color: colors.textSecondary,
      ),
    );
  }
}
