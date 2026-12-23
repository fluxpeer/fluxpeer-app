// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

/// Raw color tokens aligned with the Sylvode / Ramflux "Grok Titanium"
/// (Palette F) design system.
class FxColors {
  FxColors._();

  // Light Titanium scale
  static const lightBg = Color(0xFFF7F8FA);
  static const lightNav = Color(0xFFEFF1F5);
  static const lightSurface = Color(0xFFE7EAF0);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightSelected = Color(0xFFDFE4EC);
  static const lightLineSoft = Color(0xFFE6EAF1);
  static const lightLine = Color(0xFFD5DBE5);
  static const lightLineStrong = Color(0xFFBAC2D0);
  static const lightInputBorder = Color(0xFF7E8696);
  static const lightText = Color(0xFF0F1115);
  static const lightPrimaryHover = Color(0xFF1F2430);
  static const lightSecondary = Color(0xFF525866);
  static const lightControl = Color(0xFF666D7C);

  // Dark Titanium scale
  static const darkBg = Color(0xFF0A0B0E);
  static const darkNav = Color(0xFF111318);
  static const darkSurface = Color(0xFF181B22);
  static const darkCard = Color(0xFF1E222B);
  static const darkInput = Color(0xFF151820);
  static const darkSelected = Color(0xFF262B36);
  static const darkLineSoft = Color(0xFF1C2029);
  static const darkLine = Color(0xFF272C37);
  static const darkOverlayBorder = Color(0xFF323846);
  static const darkLineStrong = Color(0xFF3E4554);
  static const darkInputBorder = Color(0xFF626B7D);
  static const darkText = Color(0xFFF5F7FA);
  static const darkPrimaryHover = Color(0xFFE6EAF2);
  static const darkSecondary = Color(0xFF98A0AE);
  static const darkControl = Color(0xFF8B93A3);

  // Semantic & chart-1 info blue
  static const lightSuccess = Color(0xFF16794F);
  static const lightSuccessBg = Color(0xFFE6F4EC);
  static const darkSuccess = Color(0xFF34C77B);
  static const darkSuccessBg = Color(0xFF11261B);

  static const lightWarning = Color(0xFFB25E09);
  static const lightWarningBg = Color(0xFFFDF2E2);
  static const darkWarning = Color(0xFFF0A33A);
  static const darkWarningBg = Color(0xFF2B2010);

  static const lightDanger = Color(0xFFC62828);
  static const lightDangerBg = Color(0xFFFDECEC);
  static const darkDanger = Color(0xFFF05252);
  static const darkDangerBg = Color(0xFF2E1618);

  static const lightInfo = Color(0xFF2A78D6);
  static const darkInfo = Color(0xFF3987E5);
}

/// A resolved semantic color set (one per brightness).
class FxScheme {
  final Color bgCanvas,
      bgNav,
      bgSurfaceSubtle,
      bgSurface,
      bgElevated,
      bgOverlay,
      bgInput,
      bgSelected,
      border,
      lineSoft,
      lineStrong,
      overlayBorder,
      inputBorder,
      focus,
      brand,
      brandGlow,
      accent,
      fgPrimary,
      fgSecondary,
      fgMuted,
      fgOnBrand,
      success,
      successBg,
      warning,
      warningBg,
      danger,
      dangerBg,
      onDanger,
      scrim,
      shadow;

  const FxScheme({
    required this.bgCanvas,
    required this.bgNav,
    required this.bgSurfaceSubtle,
    required this.bgSurface,
    required this.bgElevated,
    required this.bgOverlay,
    required this.bgInput,
    required this.bgSelected,
    required this.border,
    required this.lineSoft,
    required this.lineStrong,
    required this.overlayBorder,
    required this.inputBorder,
    required this.focus,
    required this.brand,
    required this.brandGlow,
    required this.accent,
    required this.fgPrimary,
    required this.fgSecondary,
    required this.fgMuted,
    required this.fgOnBrand,
    required this.success,
    required this.successBg,
    required this.warning,
    required this.warningBg,
    required this.danger,
    required this.dangerBg,
    required this.onDanger,
    required this.scrim,
    required this.shadow,
  });
}

const _fxDark = FxScheme(
  bgCanvas: FxColors.darkBg,
  bgNav: FxColors.darkNav,
  bgSurfaceSubtle: FxColors.darkSurface,
  bgSurface: FxColors.darkCard,
  bgElevated: FxColors.darkCard,
  bgOverlay: FxColors.darkCard,
  bgInput: FxColors.darkInput,
  bgSelected: FxColors.darkSelected,
  border: FxColors.darkLine,
  lineSoft: FxColors.darkLineSoft,
  lineStrong: FxColors.darkLineStrong,
  overlayBorder: FxColors.darkOverlayBorder,
  inputBorder: FxColors.darkInputBorder,
  focus: FxColors.darkText,
  brand: FxColors.darkText,
  brandGlow: FxColors.darkPrimaryHover,
  accent: FxColors.darkInfo,
  fgPrimary: FxColors.darkText,
  fgSecondary: FxColors.darkSecondary,
  fgMuted: FxColors.darkControl,
  fgOnBrand: FxColors.darkBg,
  success: FxColors.darkSuccess,
  successBg: FxColors.darkSuccessBg,
  warning: FxColors.darkWarning,
  warningBg: FxColors.darkWarningBg,
  danger: FxColors.darkDanger,
  dangerBg: FxColors.darkDangerBg,
  onDanger: FxColors.darkBg,
  scrim: Color(0x8C000000),
  shadow: Color(0x7A000000),
);

const _fxLight = FxScheme(
  bgCanvas: FxColors.lightBg,
  bgNav: FxColors.lightNav,
  bgSurfaceSubtle: FxColors.lightSurface,
  bgSurface: FxColors.lightCard,
  bgElevated: FxColors.lightCard,
  bgOverlay: FxColors.lightCard,
  bgInput: FxColors.lightCard,
  bgSelected: FxColors.lightSelected,
  border: FxColors.lightLine,
  lineSoft: FxColors.lightLineSoft,
  lineStrong: FxColors.lightLineStrong,
  overlayBorder: Color(0xFFD2D8E3),
  inputBorder: FxColors.lightInputBorder,
  focus: FxColors.lightText,
  brand: FxColors.lightText,
  brandGlow: FxColors.lightPrimaryHover,
  accent: FxColors.lightInfo,
  fgPrimary: FxColors.lightText,
  fgSecondary: FxColors.lightSecondary,
  fgMuted: FxColors.lightControl,
  fgOnBrand: FxColors.lightCard,
  success: FxColors.lightSuccess,
  successBg: FxColors.lightSuccessBg,
  warning: FxColors.lightWarning,
  warningBg: FxColors.lightWarningBg,
  danger: FxColors.lightDanger,
  dangerBg: FxColors.lightDangerBg,
  onDanger: FxColors.lightCard,
  scrim: Color(0x4D000000),
  shadow: Color(0x1F000000),
);

/// Semantic tokens, resolved against the currently-active [FxScheme].
/// Swap with [Fx.applyDark]; values are getters so widgets pick up the change
/// on the next rebuild.
class Fx {
  Fx._();
  static FxScheme _s = _fxDark;
  static bool _dark = true;
  static bool get isDark => _dark;
  static FxScheme schemeFor(bool dark) => dark ? _fxDark : _fxLight;

  static void applyDark(bool dark) {
    _dark = dark;
    _s = schemeFor(dark);
  }

  static Color get bgCanvas => _s.bgCanvas;
  static Color get bgNav => _s.bgNav;
  static Color get bgSurfaceSubtle => _s.bgSurfaceSubtle;
  static Color get bgSurface => _s.bgSurface;
  static Color get bgElevated => _s.bgElevated;
  static Color get bgOverlay => _s.bgOverlay;
  static Color get bgInput => _s.bgInput;
  static Color get bgSelected => _s.bgSelected;
  static Color get border => _s.border;
  static Color get lineSoft => _s.lineSoft;
  static Color get lineStrong => _s.lineStrong;
  static Color get overlayBorder => _s.overlayBorder;
  static Color get inputBorder => _s.inputBorder;
  static Color get focus => _s.focus;
  static Color get brand => _s.brand;
  static Color get brandGlow => _s.brandGlow;
  static Color get accent => _s.accent;
  static Color get fgPrimary => _s.fgPrimary;
  static Color get fgSecondary => _s.fgSecondary;
  static Color get fgMuted => _s.fgMuted;
  static Color get fgOnBrand => _s.fgOnBrand;
  static Color get success => _s.success;
  static Color get successBg => _s.successBg;
  static Color get warning => _s.warning;
  static Color get warningBg => _s.warningBg;
  static Color get danger => _s.danger;
  static Color get dangerBg => _s.dangerBg;
  static Color get onDanger => _s.onDanger;
  static Color get scrim => _s.scrim;
  static Color get shadow => _s.shadow;
}

class FxSpace {
  FxSpace._();
  static const x1 = 4.0,
      x2 = 8.0,
      x3 = 12.0,
      x4 = 16.0,
      x5 = 20.0,
      x6 = 24.0,
      x8 = 32.0,
      x10 = 40.0,
      x12 = 48.0,
      x16 = 64.0;
}

/// RF Mobile corner radii: 4dp controls/inputs/chips, 6dp icon-tile/checkbox,
/// 8dp cards/tracks, 12dp sheets/modals, 30dp floating capsule tab bar.
class FxRadius {
  FxRadius._();
  static const xs = 4.0,
      sm = 6.0,
      md = 8.0,
      lg = 12.0,
      xl = 16.0,
      xl2 = 12.0,
      tabCapsule = 30.0,
      pill = 999.0;
  static const hairline = 0.5;
}

class FxMotion {
  FxMotion._();
  static const fast = Duration(milliseconds: 150);
  static const tab = Duration(milliseconds: 180);
  static const base = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 320);
}

/// RF Mobile type scale — bundled Hanken Grotesk (UI/display) + JetBrains Mono
/// (addresses/keys). Loaded offline from app assets with zero network fetches.
class FxText {
  FxText._();
  static const String sansFamily = 'HankenGrotesk';
  static const String monoFamily = 'JetBrainsMono';

  static TextStyle get display => TextStyle(
      fontFamily: sansFamily,
      fontSize: 32,
      fontWeight: FontWeight.w700,
      height: 1.25,
      color: Fx.fgPrimary);
  static TextStyle get title => TextStyle(
      fontFamily: sansFamily,
      fontSize: 20,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: Fx.fgPrimary);
  static TextStyle get heading => TextStyle(
      fontFamily: sansFamily,
      fontSize: 17,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: Fx.fgPrimary);
  static TextStyle get body => TextStyle(
      fontFamily: sansFamily,
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.45,
      color: Fx.fgPrimary);
  static TextStyle get label => TextStyle(
      fontFamily: sansFamily,
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 1.4,
      color: Fx.fgSecondary);
  static TextStyle get caption => TextStyle(
      fontFamily: sansFamily,
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.35,
      color: Fx.fgSecondary);
  static TextStyle get micro => TextStyle(
      fontFamily: sansFamily,
      fontSize: 11,
      fontWeight: FontWeight.w500,
      height: 1.3,
      color: Fx.fgMuted);
  static TextStyle get mono => TextStyle(
      fontFamily: monoFamily,
      fontSize: 13,
      height: 1.4,
      color: Fx.fgPrimary);
  static TextStyle get monoMuted => TextStyle(
      fontFamily: monoFamily,
      fontSize: 12,
      height: 1.35,
      color: Fx.fgSecondary);
}
