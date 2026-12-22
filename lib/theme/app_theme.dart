import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  const AppColors._();

  /// Warm creamy off-white primary background.
  static const Color background = Color(0xFFF7F3EC);

  /// Warm pure white elevated cards & number keys.
  static const Color surface = Color(0xFFFFFFFF);

  /// Soft warm sand operator keys & pill tracks.
  static const Color sand = Color(0xFFECE6DC);

  /// Subtle pressed tint for sand keys.
  static const Color sandPressed = Color(0xFFE1D9CC);

  /// Deep rich cobalt navy blue primary text, digits & icons (no pure black).
  static const Color primary = Color(0xFF143A66);

  /// Soft slate blue muted secondary text & icons.
  static const Color muted = Color(0xFF6B7E96);

  /// Soft light blue input placeholder.
  static const Color placeholder = Color(0xFF7FA3C7);

  /// Burnt terracotta orange primary accent.
  static const Color accent = Color(0xFFD95D2B);

  /// Soft warm terracotta tint for subtle result/badge surfaces.
  static const Color accentSoft = Color(0xFFFCEFE9);

  /// Soft warm divider / input border.
  static const Color border = Color(0xFFE4DDD1);

  /// Subtle soft cobalt-tinted elevation shadow (rgba(20, 58, 102, 0.06)).
  static const Color shadow = Color(0x0F143A66);

  /// Subtle deeper cobalt-tinted shadow for floating sheets/modals.
  static const Color shadowStrong = Color(0x1A143A66);

  /// Calm green indicator for verified API key status.
  static const Color success = Color(0xFF2B8A5B);
}

class AppTheme {
  const AppTheme._();

  static const SystemUiOverlayStyle systemUiOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: AppColors.background,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarDividerColor: Colors.transparent,
  );

  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  static TextStyle displayStyle({
    double fontSize = 48,
    FontWeight fontWeight = FontWeight.w700,
    Color color = AppColors.primary,
    double height = 1.1,
    double letterSpacing = -0.8,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures: tabularFigures,
    );
  }

  static TextStyle textStyle({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w500,
    Color color = AppColors.primary,
    double? height,
    double? letterSpacing,
    bool tabular = false,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures: tabular ? tabularFigures : null,
    );
  }

  static List<BoxShadow> softShadow({double blur = 14, double offsetY = 4}) {
    return [
      BoxShadow(
        color: AppColors.shadow,
        blurRadius: blur,
        offset: Offset(0, offsetY),
      ),
    ];
  }

  static BoxDecoration cardDecoration({
    Color color = AppColors.surface,
    double radius = 22,
    Border? border,
    bool elevated = true,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: border ?? Border.all(color: AppColors.border.withValues(alpha: 0.55), width: 1),
      boxShadow: elevated ? softShadow() : null,
    );
  }

  static ThemeData light() {
    final baseTextTheme = GoogleFonts.plusJakartaSansTextTheme().apply(
      bodyColor: AppColors.primary,
      displayColor: AppColors.primary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.light(
        primary: AppColors.accent,
        onPrimary: Colors.white,
        secondary: AppColors.primary,
        onSecondary: Colors.white,
        surface: AppColors.surface,
        onSurface: AppColors.primary,
        error: AppColors.accent,
        onError: Colors.white,
      ),
      textTheme: baseTextTheme,
      splashColor: AppColors.primary.withValues(alpha: 0.05),
      highlightColor: AppColors.primary.withValues(alpha: 0.03),
      dividerColor: AppColors.border,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.accent,
        selectionColor: AppColors.accent.withValues(alpha: 0.18),
        selectionHandleColor: AppColors.accent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.primary,
        contentTextStyle: GoogleFonts.plusJakartaSans(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}
