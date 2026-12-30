import 'package:material_ui/material_ui.dart';

class AppTheme {
  // Refined matte studio palette — strictly no neon
  static const Color bgColor = Color(0xFF0E0E10);
  static const Color surfaceColor = Color(0xFF17171B);
  static const Color elevatedColor = Color(0xFF222228);
  static const Color borderColor = Color(0xFF2B2B33);
  static const Color accentColor = Color(0xFFE5A93C);
  static const Color accentSurface = Color(0xFF262015);
  static const Color textPrimary = Color(0xFFF5F4F0);
  static const Color textSecondary = Color(0xFF9A99A0);
  static const Color dangerColor = Color(0xFFE05A5A);
  static const Color successColor = Color(0xFF4BBF8B);

  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      surface: surfaceColor,
      primary: accentColor,
      secondary: accentColor,
      error: dangerColor,
      onSurface: textPrimary,
      onPrimary: bgColor,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bgColor,
      canvasColor: bgColor,
      cardColor: surfaceColor,
      dividerColor: borderColor,
      appBarTheme: const AppBarTheme(
        backgroundColor: bgColor,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: surfaceColor,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderColor, width: 0.9),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceColor,
        hintStyle: const TextStyle(color: textSecondary, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: accentColor, width: 1.3),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: elevatedColor,
        contentTextStyle: const TextStyle(color: textPrimary, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: borderColor),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: borderColor),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 6,
        activeTrackColor: accentColor,
        inactiveTrackColor: elevatedColor,
        trackShape: const RoundedRectSliderTrackShape(),
        thumbColor: textPrimary,
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 7,
          elevation: 2,
          pressedElevation: 4,
        ),
        overlayColor: accentColor.withAlpha(42),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return bgColor;
          return textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accentColor;
          return elevatedColor;
        }),
        trackOutlineColor: WidgetStateProperty.all(borderColor),
      ),
    );
  }
}
