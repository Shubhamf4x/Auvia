import 'package:flutter/material.dart';

class Palette {
  final bool isLight;
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color surfaceHigh;
  final Color border;
  final Color borderSoft;
  final Color accent;
  final Color accentDeep;
  final Color accentSoft;
  final Color accentDim;
  final Color textPrimary;
  final Color textSecondary;
  final Color textFaint;
  final Color success;
  final Color warning;
  final Color danger;
  final List<Color> aiGrad;
  final List<Color> glow;

  const Palette({
    required this.isLight,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceHigh,
    required this.border,
    required this.borderSoft,
    required this.accent,
    required this.accentDeep,
    required this.accentSoft,
    required this.accentDim,
    required this.textPrimary,
    required this.textSecondary,
    required this.textFaint,
    required this.success,
    required this.warning,
    required this.danger,
    required this.aiGrad,
    required this.glow,
  });
}

const Map<String, Palette> palettes = {
  'light': Palette(
    isLight: true,
    bg: Color(0xFFF6F7FB),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF1F3FA),
    surfaceHigh: Color(0xFFE7EAF5),
    border: Color(0xFFDFE3EF),
    borderSoft: Color(0xFFE9ECF4),
    accent: Color(0xFF7C5CFC),
    accentDeep: Color(0xFF5B34E8),
    accentSoft: Color(0xFF6D4DF2),
    accentDim: Color(0x1A7C5CFC),
    textPrimary: Color(0xFF171B26),
    textSecondary: Color(0xFF5A6478),
    textFaint: Color(0xFF727B92),
    success: Color(0xFF16A34A),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
    aiGrad: [Color(0xFF8B5CF6), Color(0xFF6236E8)],
    glow: [Color(0xFF6D4DF2), Color(0xFF7C5CFC), Color(0xFF5B34E8)],
  ),
  'dark': Palette(
    isLight: false,
    bg: Color(0xFF050505),
    surface: Color(0xFF111111),
    surfaceAlt: Color(0xFF1A1A1A),
    surfaceHigh: Color(0xFF242424),
    border: Color(0xFF2E2E2E),
    borderSoft: Color(0xFF1E1E1E),
    accent: Color(0xFF7C5CFC),
    accentDeep: Color(0xFF5B34E8),
    accentSoft: Color(0xFF9F7BFF),
    accentDim: Color(0x337C5CFC),
    textPrimary: Color(0xFFF5F5F5),
    textSecondary: Color(0xFFA0A0A8),
    textFaint: Color(0xFF85858D),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    aiGrad: [Color(0xFF6D3BF5), Color(0xFF4C2BC4)],
    glow: [Color(0xFF9F7BFF), Color(0xFF7C5CFC), Color(0xFF5B34E8)],
  ),
};

class AppColors {
  static const defaultTheme = 'light';
  static Palette _p = palettes[defaultTheme]!;

  static bool get isLight => _p.isLight;

  static void apply(String theme) =>
      _p = palettes[theme] ?? palettes[defaultTheme]!;

  static Color get bg => _p.bg;
  static Color get surface => _p.surface;
  static Color get surfaceAlt => _p.surfaceAlt;
  static Color get surfaceHigh => _p.surfaceHigh;
  static Color get border => _p.border;
  static Color get borderSoft => _p.borderSoft;

  static Color get accent => _p.accent;
  static Color get accentDeep => _p.accentDeep;
  static Color get accentSoft => _p.accentSoft;
  static Color get accentDim => _p.accentDim;

  static Color get textPrimary => _p.textPrimary;
  static Color get textSecondary => _p.textSecondary;
  static Color get textFaint => _p.textFaint;

  static Color get success => _p.success;
  static Color get warning => _p.warning;
  static Color get danger => _p.danger;

  static Color get card =>
      isLight ? const Color(0xB3FFFFFF) : const Color(0x12FFFFFF);

  static Color get pill => isLight ? _p.textPrimary : Colors.white;
  static Color get onPill => isLight ? Colors.white : const Color(0xFF17141A);

  static Color get highlight => isLight ? _p.accent : const Color(0xFFEFF274);

  static List<Color> get glow => _p.glow;

  static Color get aiGradStart => _p.aiGrad.first;

  static LinearGradient get aiGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _p.aiGrad,
      );
}

class AppRadius {
  static const card = 28.0;
  static const field = 24.0;
  static const button = 28.0;
}

class AppPadding {
  static const card = EdgeInsets.all(18);
}

abstract class AppText {
  static const family = 'Manrope';

  static const _untracked = {'ar', 'ur', 'hi', 'bn', 'ta', 'th'};
  static bool _tight = true;

  static void applyLanguage(String code) =>
      _tight = !_untracked.contains(code);

  static TextStyle _style(
          double size, FontWeight weight, Color color, double tracking,
          [double? height]) =>
      TextStyle(
        fontFamily: family,
        fontSize: size,
        height: height,
        fontWeight: weight,
        letterSpacing: _tight ? size * tracking : 0,
        color: color,
      );

  static TextStyle get display =>
      _style(32, FontWeight.w500, AppColors.textPrimary, -0.045, 1.12);

  static TextStyle get pageTitle =>
      _style(28, FontWeight.w500, AppColors.textPrimary, -0.045, 1.18);

  static TextStyle get sectionHeading =>
      _style(18, FontWeight.w500, AppColors.textPrimary, -0.04);

  static TextStyle get cardTitle =>
      _style(15.5, FontWeight.w500, AppColors.textPrimary, -0.035);

  static TextStyle get body =>
      _style(14, FontWeight.w400, AppColors.textSecondary, -0.025, 1.45);

  static TextStyle get bodyStrong =>
      _style(14.5, FontWeight.w500, AppColors.textPrimary, -0.03, 1.4);

  static TextStyle get caption =>
      _style(12.5, FontWeight.w400, AppColors.textSecondary, -0.02);

  static TextStyle get label =>
      _style(13, FontWeight.w500, AppColors.textSecondary, -0.025);

  static TextStyle get button =>
      _style(15.5, FontWeight.w600, AppColors.onPill, -0.03);
}

class AppTheme {
  static ThemeData get current {
    final base = ThemeData(
      useMaterial3: true,
      brightness: AppColors.isLight ? Brightness.light : Brightness.dark,
      fontFamily: AppText.family,
      colorScheme: ColorScheme(
        brightness: AppColors.isLight ? Brightness.light : Brightness.dark,
        primary: AppColors.accent,
        onPrimary: Colors.white,
        secondary: AppColors.accentSoft,
        onSecondary: Colors.white,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
        error: AppColors.danger,
        onError: Colors.white,
      ),
      scaffoldBackgroundColor: AppColors.bg,
      iconTheme: IconThemeData(
          color: AppColors.textPrimary, size: 22, weight: 300, opticalSize: 24),
    );
    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        bodyLarge: AppText.body,
        bodyMedium: AppText.body,
        labelLarge: AppText.button,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.card,
        hintStyle: AppText.body.copyWith(color: AppColors.textFaint),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
          borderSide: BorderSide(color: AppColors.borderSoft),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
          borderSide: BorderSide(color: AppColors.borderSoft),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
          borderSide: BorderSide(color: AppColors.textSecondary, width: 1.2),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: AppColors.borderSoft,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceHigh,
        contentTextStyle: AppText.bodyStrong,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.textPrimary,
        selectionColor: AppColors.accentDim,
        selectionHandleColor: AppColors.accent,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          textStyle: AppText.bodyStrong,
          shape: const StadiumBorder(),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.pill,
          foregroundColor: AppColors.onPill,
          textStyle: AppText.button.copyWith(fontSize: 14.5),
          shape: const StadiumBorder(),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        modalBackgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: AppColors.borderSoft),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? AppColors.onPill
                : AppColors.textSecondary),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? AppColors.pill
                : AppColors.card),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? Colors.transparent
                : AppColors.border),
      ),
      progressIndicatorTheme:
          ProgressIndicatorThemeData(color: AppColors.textPrimary),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AppColors.surface,
        headerForegroundColor: AppColors.textPrimary,
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: AppColors.surface,
      ),
    );
  }
}
