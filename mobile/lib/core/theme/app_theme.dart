import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

const _font = 'PlusJakartaSans';

/// Numeric styling for prices: tabular figures keep columns of amounts aligned while they animate.
const tabularFigures = [FontFeature.tabularFigures()];

ThemeData buildQuickBiteTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: QbColors.tangerine,
    onPrimary: QbColors.charcoal,
    primaryContainer: QbColors.tangerineSoft,
    onPrimaryContainer: QbColors.charcoal,
    secondary: QbColors.charcoal,
    onSecondary: QbColors.cream,
    secondaryContainer: QbColors.tangerineSoft,
    onSecondaryContainer: QbColors.charcoal,
    tertiary: QbColors.green,
    onTertiary: Colors.white,
    error: QbColors.error,
    onError: Colors.white,
    errorContainer: QbColors.errorSoft,
    onErrorContainer: QbColors.error,
    surface: QbColors.cream,
    onSurface: QbColors.charcoal,
    onSurfaceVariant: QbColors.muted,
    surfaceContainerLowest: QbColors.surface,
    surfaceContainerLow: QbColors.surface,
    surfaceContainer: QbColors.surface,
    surfaceContainerHigh: QbColors.surface,
    surfaceContainerHighest: QbColors.skeleton,
    outline: QbColors.border,
    outlineVariant: QbColors.border,
    inverseSurface: QbColors.charcoal,
    onInverseSurface: QbColors.cream,
    shadow: Color(0x33221C18),
  );

  const text = TextTheme(
    displaySmall: TextStyle(
      fontSize: 32,
      height: 1.1,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
    ),
    headlineMedium: TextStyle(
      fontSize: 26,
      height: 1.15,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5,
    ),
    headlineSmall: TextStyle(
      fontSize: 22,
      height: 1.2,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.3,
    ),
    titleLarge: TextStyle(
      fontSize: 19,
      height: 1.25,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.2,
    ),
    titleMedium: TextStyle(
      fontSize: 16,
      height: 1.3,
      fontWeight: FontWeight.w700,
    ),
    titleSmall: TextStyle(
      fontSize: 14,
      height: 1.3,
      fontWeight: FontWeight.w700,
    ),
    bodyLarge: TextStyle(
      fontSize: 16,
      height: 1.45,
      fontWeight: FontWeight.w500,
    ),
    bodyMedium: TextStyle(
      fontSize: 14,
      height: 1.45,
      fontWeight: FontWeight.w500,
    ),
    bodySmall: TextStyle(
      fontSize: 12.5,
      height: 1.4,
      fontWeight: FontWeight.w500,
    ),
    labelLarge: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.1,
    ),
    labelMedium: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    labelSmall: TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.3,
    ),
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: _font,
    textTheme: text.apply(
      bodyColor: QbColors.charcoal,
      displayColor: QbColors.charcoal,
    ),
    scaffoldBackgroundColor: QbColors.cream,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );

  final roundedButton = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(QbRadius.md),
  );

  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: QbColors.cream,
      foregroundColor: QbColors.charcoal,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(
        fontFamily: _font,
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: QbColors.charcoal,
        letterSpacing: -0.2,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: QbColors.tangerine,
        foregroundColor: QbColors.charcoal,
        disabledBackgroundColor: QbColors.skeleton,
        disabledForegroundColor: QbColors.muted,
        minimumSize: const Size(64, 54),
        shape: roundedButton,
        textStyle: const TextStyle(
          fontFamily: _font,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: QbColors.charcoal,
        side: const BorderSide(color: QbColors.border, width: 1.5),
        minimumSize: const Size(64, 50),
        shape: roundedButton,
        textStyle: const TextStyle(
          fontFamily: _font,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: QbColors.tangerineDeep,
        minimumSize: const Size(48, kMinTouchTarget),
        textStyle: const TextStyle(
          fontFamily: _font,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: QbColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: const TextStyle(
        color: QbColors.muted,
        fontWeight: FontWeight.w500,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(QbRadius.md),
        borderSide: const BorderSide(color: QbColors.border, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(QbRadius.md),
        borderSide: const BorderSide(color: QbColors.border, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(QbRadius.md),
        borderSide: const BorderSide(color: QbColors.charcoal, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(QbRadius.md),
        borderSide: const BorderSide(color: QbColors.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(QbRadius.md),
        borderSide: const BorderSide(color: QbColors.error, width: 1.8),
      ),
    ),
    cardTheme: const CardThemeData(
      color: QbColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: QbRadius.card,
        side: BorderSide(color: QbColors.border),
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: QbColors.surface,
      side: BorderSide(color: QbColors.border),
      labelStyle: TextStyle(
        fontFamily: _font,
        fontWeight: FontWeight.w700,
        color: QbColors.charcoal,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: QbColors.border,
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: QbColors.charcoal,
      contentTextStyle: TextStyle(
        fontFamily: _font,
        color: QbColors.cream,
        fontWeight: FontWeight.w600,
      ),
      actionTextColor: QbColors.tangerine,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: QbColors.cream,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: QbRadius.sheet),
      showDragHandle: true,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: QbColors.cream,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(QbRadius.lg),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: QbColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: QbColors.tangerineSoft,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: _font,
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
          color: states.contains(WidgetState.selected) ? QbColors.charcoal : QbColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? QbColors.tangerineDeep : QbColors.muted,
        ),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: QbColors.tangerine,
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? QbColors.tangerineDeep : QbColors.muted,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? QbColors.tangerineDeep : Colors.transparent,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
  );
}
