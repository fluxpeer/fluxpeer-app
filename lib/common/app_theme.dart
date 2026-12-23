// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import 'design/tokens.dart';

/// Builds the RF Mobile ("Grok Titanium" Palette F) Material 3 theme for either
/// [dark] override or the currently-active [Fx] scheme.
ThemeData buildFluxpeerTheme({bool? dark}) {
  final isDark = dark ?? Fx.isDark;
  final s = Fx.schemeFor(isDark);
  final base = isDark
      ? ThemeData.dark(useMaterial3: true)
      : ThemeData.light(useMaterial3: true);
  final scheme = ColorScheme(
    brightness: isDark ? Brightness.dark : Brightness.light,
    primary: s.brand,
    onPrimary: s.fgOnBrand,
    secondary: s.accent,
    onSecondary: Colors.white,
    error: s.danger,
    onError: s.onDanger,
    surface: s.bgSurface,
    onSurface: s.fgPrimary,
    outline: s.border,
    surfaceContainerHighest: s.bgSurfaceSubtle,
  );
  return base.copyWith(
    scaffoldBackgroundColor: s.bgCanvas,
    colorScheme: scheme,
    textTheme: base.textTheme.apply(
      fontFamily: FxText.sansFamily,
      bodyColor: s.fgPrimary,
      displayColor: s.fgPrimary,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: s.bgCanvas,
      surfaceTintColor: Colors.transparent,
      foregroundColor: s.fgPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: FxText.sansFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: s.fgPrimary,
      ),
      shape: Border(
        bottom: BorderSide(color: s.border, width: FxRadius.hairline),
      ),
    ),
    cardTheme: CardThemeData(
      color: s.bgSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FxRadius.md),
        side: BorderSide(color: s.border, width: FxRadius.hairline),
      ),
      margin: EdgeInsets.zero,
    ),
    dividerTheme: DividerThemeData(
      color: s.border,
      thickness: FxRadius.hairline,
      space: 1,
    ),
    dividerColor: s.border,
    iconTheme: IconThemeData(color: s.fgSecondary),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: s.brand,
        foregroundColor: s.fgOnBrand,
        disabledBackgroundColor: s.bgSurfaceSubtle,
        disabledForegroundColor: s.fgMuted,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: FxSpace.x5, vertical: FxSpace.x3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FxRadius.xs),
        ),
        textStyle: const TextStyle(
          fontFamily: FxText.sansFamily,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: s.fgPrimary,
        side: BorderSide(color: s.lineStrong, width: 1),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: FxSpace.x4, vertical: FxSpace.x2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FxRadius.xs),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: s.fgPrimary,
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FxRadius.xs),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: s.bgInput,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: FxSpace.x3,
        vertical: FxSpace.x3,
      ),
      hintStyle: TextStyle(color: s.fgMuted),
      labelStyle: TextStyle(color: s.fgSecondary),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(FxRadius.xs),
        borderSide: BorderSide(color: s.inputBorder, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(FxRadius.xs),
        borderSide: BorderSide(color: s.focus, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(FxRadius.xs),
        borderSide: BorderSide(color: s.danger, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(FxRadius.xs),
        borderSide: BorderSide(color: s.danger, width: 2),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return s.fgOnBrand;
        return s.bgSurface;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return s.brand;
        return s.lineStrong;
      }),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: s.bgOverlay,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FxRadius.lg),
        side: BorderSide(color: s.overlayBorder, width: 1),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: s.bgOverlay,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(FxRadius.lg),
        ),
        side: BorderSide(color: s.overlayBorder, width: FxRadius.hairline),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return s.bgSurface;
          return s.bgSurfaceSubtle;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return s.fgPrimary;
          return s.fgSecondary;
        }),
        side: WidgetStateProperty.all(
          BorderSide(color: s.border, width: 1),
        ),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FxRadius.sm),
          ),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: s.bgOverlay,
      contentTextStyle: TextStyle(color: s.fgPrimary),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FxRadius.md),
        side: BorderSide(color: s.overlayBorder),
      ),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: s.bgSurface,
      selectedItemColor: s.brand,
      unselectedItemColor: s.fgMuted,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
    ),
  );
}
