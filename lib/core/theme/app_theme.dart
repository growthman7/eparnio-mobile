import 'package:flutter/material.dart';

import 'tokens.dart';

ThemeData buildTheme() {
  const font = 'Manrope';
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: font);
  TextStyle t(double size, FontWeight w, {Color c = Tone.text, double? h, double ls = 0}) =>
      TextStyle(fontFamily: font, fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls,
          fontFeatures: const [FontFeature.tabularFigures()]);
  return base.copyWith(
    scaffoldBackgroundColor: Tone.bg,
    colorScheme: const ColorScheme.dark(
      primary: Tone.lime,
      onPrimary: Tone.onLime,
      secondary: Tone.lime,
      surface: Tone.surface,
      onSurface: Tone.text,
      error: Tone.danger,
    ),
    textTheme: TextTheme(
      displayLarge: t(44, FontWeight.w700, h: 1.05, ls: -1.6),
      displayMedium: t(34, FontWeight.w700, h: 1.1, ls: -1.1),
      headlineMedium: t(26, FontWeight.w700, h: 1.15, ls: -0.6),
      titleLarge: t(20, FontWeight.w700, ls: -0.3),
      titleMedium: t(16, FontWeight.w600),
      bodyLarge: t(16, FontWeight.w500, h: 1.45),
      bodyMedium: t(14, FontWeight.w500, c: Tone.muted, h: 1.4),
      labelLarge: t(15, FontWeight.w700),
      labelMedium: t(13, FontWeight.w600, c: Tone.muted),
      labelSmall: t(11, FontWeight.w700, c: Tone.muted, ls: 0.2),
    ),
    splashFactory: InkSparkle.splashFactory,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Tone.lime,
      selectionColor: Tone.lime.withValues(alpha: 0.3),
      selectionHandleColor: Tone.lime,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Tone.surfaceHigh,
      hintStyle: t(15, FontWeight.w500, c: Tone.faint),
      labelStyle: t(14, FontWeight.w600, c: Tone.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.field), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.field),
        borderSide: const BorderSide(color: Tone.lime, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.field),
        borderSide: const BorderSide(color: Tone.danger, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Tone.lime,
        foregroundColor: Tone.onLime,
        disabledBackgroundColor: Tone.surfaceHigh,
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.chip)),
        textStyle: t(16, FontWeight.w700, c: Tone.onLime),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Tone.lime, textStyle: t(14, FontWeight.w700)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Tone.surface,
      showDragHandle: true,
      dragHandleColor: Tone.line,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.card))),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Tone.surfaceHigh,
      contentTextStyle: t(14, FontWeight.w600),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerColor: Tone.line,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {}),
  );
}
