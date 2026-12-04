import 'package:flutter/widgets.dart';

/// Authoritative colour token definitions for Lumestead.
///
/// Raw `Color(...)` literals are strictly confined to `lib/design_system/tokens/`.
@immutable
class LumesteadColorTokens {
  const LumesteadColorTokens({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.textPrimary,
    required this.textSecondary,
    required this.accentPrimary,
    required this.accentPrimaryInk,
    required this.accentPrimarySubtle,
    required this.accentSecondary,
    required this.accentSecondaryInk,
    required this.accentSecondarySubtle,
    required this.danger,
    required this.dangerInk,
    required this.dangerSubtle,
    required this.warning,
    required this.warningInk,
    required this.scrim,
    required this.overlaySurface,
    required this.overlayInk,
    required this.hairline,
    required this.focusRing,
  });

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color textPrimary;
  final Color textSecondary;
  final Color accentPrimary;
  final Color accentPrimaryInk;
  final Color accentPrimarySubtle;
  final Color accentSecondary;
  final Color accentSecondaryInk;
  final Color accentSecondarySubtle;
  final Color danger;
  final Color dangerInk;
  final Color dangerSubtle;
  final Color warning;
  final Color warningInk;
  final Color scrim;
  final Color overlaySurface;
  final Color overlayInk;
  final Color hairline;
  final Color focusRing;

  /// Studio Dark Mode — verified WCAG AA (`>= 4.5:1` for all text/surface pairs).
  static const LumesteadColorTokens dark = LumesteadColorTokens(
    brightness: Brightness.dark,
    background: Color(0xFF17191B),
    surface: Color(0xFF202326),
    surfaceRaised: Color(0xFF292D30),
    textPrimary: Color(0xFFF4F3EF),
    textSecondary: Color(0xFFA5AAAD),
    accentPrimary: Color(0xFFA8D8B9),
    accentPrimaryInk: Color(0xFF17191B),
    accentPrimarySubtle: Color(0x26A8D8B9),
    accentSecondary: Color(0xFFC9B8F0),
    accentSecondaryInk: Color(0xFF17191B),
    accentSecondarySubtle: Color(0x26C9B8F0),
    danger: Color(0xFFF28B82),
    dangerInk: Color(0xFF17191B),
    dangerSubtle: Color(0x29F28B82),
    warning: Color(0xFFF4C97A),
    warningInk: Color(0xFF17191B),
    scrim: Color(0xCC0F1113),
    overlaySurface: Color(0xB817191B),
    overlayInk: Color(0xFFF4F3EF),
    hairline: Color(0x1AF4F3EF),
    focusRing: Color(0xFFC9B8F0),
  );

  /// Gallery Light Mode — `textSecondary`, `accentPrimary`, and `accentSecondary`
  /// darkened slightly from starting values so every surface passes WCAG AA 4.5:1.
  static const LumesteadColorTokens light = LumesteadColorTokens(
    brightness: Brightness.light,
    background: Color(0xFFF4F3EF),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFEBEAE5),
    textPrimary: Color(0xFF202326),
    textSecondary: Color(0xFF5E6368),
    accentPrimary: Color(0xFF3F6D51),
    accentPrimaryInk: Color(0xFFFFFFFF),
    accentPrimarySubtle: Color(0x24578A6B),
    accentSecondary: Color(0xFF68519A),
    accentSecondaryInk: Color(0xFFFFFFFF),
    accentSecondarySubtle: Color(0x248871BB),
    danger: Color(0xFFB3261E),
    dangerInk: Color(0xFFFFFFFF),
    dangerSubtle: Color(0x1FB3261E),
    warning: Color(0xFF7A4E00),
    warningInk: Color(0xFFFFFFFF),
    scrim: Color(0xD9F4F3EF),
    overlaySurface: Color(0xCC17191B),
    overlayInk: Color(0xFFF4F3EF),
    hairline: Color(0x1F202326),
    focusRing: Color(0xFF68519A),
  );
}
