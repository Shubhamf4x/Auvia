import 'package:flutter/material.dart';

class Palette {
  final String label;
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
  final List<Color> orb;

  const Palette({
    required this.label,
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
    required this.orb,
  });
}

const Map<String, Palette> palettes = {
  'light': Palette(
    label: 'themeLight',
    isLight: true,
    bg: Color(0xFFF6F6FA),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF1F1F7),
    surfaceHigh: Color(0xFFE8E8F1),
    border: Color(0xFFE2E2EC),
    borderSoft: Color(0xFFECECF3),
    accent: Color(0xFF6F63E8),
    accentDeep: Color(0xFF5D51D6),
    accentSoft: Color(0xFF5D51D6),
    accentDim: Color(0x146F63E8),
    textPrimary: Color(0xFF1E1D28),
    textSecondary: Color(0xFF5C5B6B),
    textFaint: Color(0xFF727182),
    success: Color(0xFF16A34A),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
    aiGrad: [Color(0xFF8A7BF4), Color(0xFF5D51D6)],
    glow: [Color(0xFFFFCDB8), Color(0xFFC9C2FF), Color(0xFFDAD6FF)],
    orb: [
      Color(0xFFFFB3DC),
      Color(0xFF9A7BF7),
      Color(0xFF5560E4),
      Color(0xFFFFB184),
    ],
  ),
  'dark': Palette(
    label: 'themeDark',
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
    orb: [
      Color(0xFFF7A8D8),
      Color(0xFF8F6BF2),
      Color(0xFF4B55DD),
      Color(0xFFFFB08A),
    ],
  ),
  'aurora': Palette(
    label: 'themeAurora',
    isLight: false,
    bg: Color(0xFF131215),
    surface: Color(0xFF1F1B22),
    surfaceAlt: Color(0xFF2A252E),
    surfaceHigh: Color(0xFF38313D),
    border: Color(0x38FFFFFF),
    borderSoft: Color(0x1FFFFFFF),
    accent: Color(0xFFC76BB6),
    accentDeep: Color(0xFF7A3D92),
    accentSoft: Color(0xFFF1B0DE),
    accentDim: Color(0x33C76BB6),
    textPrimary: Color(0xFFFAF7FA),
    textSecondary: Color(0xFFB4AEB8),
    textFaint: Color(0xFF979099),
    success: Color(0xFF8FE0B0),
    warning: Color(0xFFF3B06B),
    danger: Color(0xFFFF8D8D),
    aiGrad: [Color(0xFF47235A), Color(0xFF84407F), Color(0xFFAA5788)],
    glow: [Color(0xFFDC93B7), Color(0xFF9A4591), Color(0xFFC8753F)],
    orb: [
      Color(0xFFF6B7E4),
      Color(0xFFB659B0),
      Color(0xFF6B3292),
      Color(0xFFF0935F),
    ],
  ),
  'midnight': Palette(
    label: 'themeMidnight',
    isLight: false,
    bg: Color(0xFF04060C),
    surface: Color(0xFF0B0F1A),
    surfaceAlt: Color(0xFF121724),
    surfaceHigh: Color(0xFF19202F),
    border: Color(0xFF1C2434),
    borderSoft: Color(0xFF141A28),
    accent: Color(0xFF8B5CF6),
    accentDeep: Color(0xFF6D3BF5),
    accentSoft: Color(0xFFA78BFA),
    accentDim: Color(0x2E8B5CF6),
    textPrimary: Color(0xFFE9EBF2),
    textSecondary: Color(0xFFA3ABBE),
    textFaint: Color(0xFF7D879D),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    aiGrad: [Color(0xFF7C3AED), Color(0xFF4C1D95)],
    glow: [Color(0xFF6D28D9), Color(0xFF4C1D95), Color(0xFF3730A3)],
    orb: [
      Color(0xFFB9A4FF),
      Color(0xFF7A4DF0),
      Color(0xFF3A2FB0),
      Color(0xFF5FA8FF),
    ],
  ),
  'neon': Palette(
    label: 'themeNeon',
    isLight: false,
    bg: Color(0xFF0D0716),
    surface: Color(0xFF180F2B),
    surfaceAlt: Color(0xFF221543),
    surfaceHigh: Color(0xFF2E1C5C),
    border: Color(0xFF43286F),
    borderSoft: Color(0xFF271845),
    accent: Color(0xFFD946EF),
    accentDeep: Color(0xFFA21CAF),
    accentSoft: Color(0xFFE879F9),
    accentDim: Color(0x38D946EF),
    textPrimary: Color(0xFFF9F2FF),
    textSecondary: Color(0xFFC0A6E0),
    textFaint: Color(0xFF9C84C4),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFDE047),
    danger: Color(0xFFFB7185),
    aiGrad: [Color(0xFFD946EF), Color(0xFF7C3AED)],
    glow: [Color(0xFFE879F9), Color(0xFFA21CAF), Color(0xFF6D28D9)],
    orb: [
      Color(0xFFFF9AF5),
      Color(0xFFD946EF),
      Color(0xFF6D28D9),
      Color(0xFFFF6FA5),
    ],
  ),
  'emerald': Palette(
    label: 'themeEmerald',
    isLight: false,
    bg: Color(0xFF06110C),
    surface: Color(0xFF0C1D14),
    surfaceAlt: Color(0xFF12291D),
    surfaceHigh: Color(0xFF1A3A2A),
    border: Color(0xFF1F4A34),
    borderSoft: Color(0xFF14301F),
    accent: Color(0xFF10B981),
    accentDeep: Color(0xFF047857),
    accentSoft: Color(0xFF34D399),
    accentDim: Color(0x3310B981),
    textPrimary: Color(0xFFE9F7EF),
    textSecondary: Color(0xFF93BBAA),
    textFaint: Color(0xFF77A48E),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    aiGrad: [Color(0xFF10B981), Color(0xFF065F46)],
    glow: [Color(0xFF34D399), Color(0xFF059669), Color(0xFF0F766E)],
    orb: [
      Color(0xFFA7F3D0),
      Color(0xFF10B981),
      Color(0xFF0B6E62),
      Color(0xFFD9F27A),
    ],
  ),
  'electric': Palette(
    label: 'themeElectric',
    isLight: false,
    bg: Color(0xFF050A16),
    surface: Color(0xFF0C1526),
    surfaceAlt: Color(0xFF12213A),
    surfaceHigh: Color(0xFF1A2E50),
    border: Color(0xFF22395F),
    borderSoft: Color(0xFF152540),
    accent: Color(0xFF3B82F6),
    accentDeep: Color(0xFF1D4ED8),
    accentSoft: Color(0xFF60A5FA),
    accentDim: Color(0x333B82F6),
    textPrimary: Color(0xFFEDF3FF),
    textSecondary: Color(0xFF93A6C8),
    textFaint: Color(0xFF7C90B6),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    aiGrad: [Color(0xFF3B82F6), Color(0xFF1E40AF)],
    glow: [Color(0xFF60A5FA), Color(0xFF2563EB), Color(0xFF0891B2)],
    orb: [
      Color(0xFFA5D8FF),
      Color(0xFF3B82F6),
      Color(0xFF1D3FC4),
      Color(0xFF5EEAD4),
    ],
  ),
};

class AppColors {
  static const defaultTheme = 'light';
  static Palette _p = palettes[defaultTheme]!;

  static Palette get palette => _p;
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

  static Color get card => isLight ? _p.surface : const Color(0x12FFFFFF);
  static Color get hairline =>
      isLight ? const Color(0x0A1E1D28) : const Color(0x14FFFFFF);
  static List<BoxShadow> get shadow => isLight
      ? const [
          BoxShadow(
            color: Color(0x0F3A3570),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ]
      : const [];

  static Color get pill => _p.accentDeep;
  static Color get onPill => Colors.white;

  static List<Color> get orb => _p.orb;

  static LinearGradient get aiGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _p.aiGrad,
      );
}

class AppRadius {
  static const card = 24.0;
  static const field = 20.0;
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
      _style(32, FontWeight.w600, AppColors.textPrimary, -0.03, 1.18);

  static TextStyle get pageTitle =>
      _style(26, FontWeight.w600, AppColors.textPrimary, -0.028, 1.22);

  static TextStyle get sectionHeading =>
      _style(17.5, FontWeight.w600, AppColors.textPrimary, -0.022);

  static TextStyle get cardTitle =>
      _style(15, FontWeight.w600, AppColors.textPrimary, -0.015);

  static TextStyle get body =>
      _style(14, FontWeight.w400, AppColors.textSecondary, -0.008, 1.5);

  static TextStyle get bodyStrong =>
      _style(14.5, FontWeight.w500, AppColors.textPrimary, -0.01, 1.4);

  static TextStyle get caption =>
      _style(12.5, FontWeight.w400, AppColors.textSecondary, -0.005);

  static TextStyle get label =>
      _style(13, FontWeight.w500, AppColors.textSecondary, -0.008);

  static TextStyle get button =>
      _style(15.5, FontWeight.w600, AppColors.onPill, -0.012);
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
          borderSide: BorderSide(color: AppColors.accent, width: 1.4),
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
        cursorColor: AppColors.accentSoft,
        selectionColor: AppColors.accentDim,
        selectionHandleColor: AppColors.accent,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.accentSoft,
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
        backgroundColor: AppColors.isLight ? AppColors.bg : AppColors.surface,
        modalBackgroundColor:
            AppColors.isLight ? AppColors.bg : AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surfaceAlt,
        surfaceTintColor: Colors.transparent,
        textStyle: AppText.bodyStrong,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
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
                : AppColors.surfaceHigh),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? Colors.transparent
                : AppColors.border),
      ),
      progressIndicatorTheme:
          ProgressIndicatorThemeData(color: AppColors.accentSoft),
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
