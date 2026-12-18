import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

@immutable
class AppThemeTokens extends ThemeExtension<AppThemeTokens> {
  const AppThemeTokens({
    required this.background,
    required this.card,
    required this.elevated,
    required this.border,
    required this.accent,
    required this.accentSecondary,
    required this.textPrimary,
    required this.textSecondary,
    required this.danger,
    required this.logoBackground,
    required this.logoGradientStart,
    required this.logoGradientMid,
    required this.logoGradientEnd,
  });

  final Color background;
  final Color card;
  final Color elevated;
  final Color border;
  final Color accent;
  final Color accentSecondary;
  final Color textPrimary;
  final Color textSecondary;
  final Color danger;
  final Color logoBackground;
  final Color logoGradientStart;
  final Color logoGradientMid;
  final Color logoGradientEnd;

  static const AppThemeTokens light = AppThemeTokens(
    background: Color(0xFFF6F6FA),
    card: Color(0xFFFFFFFF),
    elevated: Color(0xFFEFEAFF),
    border: Color(0xFFDCD9E8),
    accent: Color(0xFF7C5CFF),
    accentSecondary: Color(0xFF0D9488),
    textPrimary: Color(0xFF181426),
    textSecondary: Color(0xFF5F5A73),
    danger: Color(0xFFDC2626),
    logoBackground: Color(0xFFEFEAFF),
    logoGradientStart: Color(0xFF7C5CFF),
    logoGradientMid: Color(0xFF5B3BE8),
    logoGradientEnd: Color(0xFF0D9488),
  );

  static const AppThemeTokens dark = AppThemeTokens(
    background: Color(0xFF0D0A14),
    card: Color(0xFF161122),
    elevated: Color(0xFF1F1830),
    border: Color(0xFF32284A),
    accent: Color(0xFF8A6EFF),
    accentSecondary: Color(0xFF2EE6D6),
    textPrimary: Color(0xFFF4F2FA),
    textSecondary: Color(0xFFA89EC2),
    danger: Color(0xFFF87171),
    logoBackground: Color(0xFF1A132B),
    logoGradientStart: Color(0xFF8A6EFF),
    logoGradientMid: Color(0xFF7C5CFF),
    logoGradientEnd: Color(0xFF2EE6D6),
  );

  @override
  AppThemeTokens copyWith({
    Color? background,
    Color? card,
    Color? elevated,
    Color? border,
    Color? accent,
    Color? accentSecondary,
    Color? textPrimary,
    Color? textSecondary,
    Color? danger,
    Color? logoBackground,
    Color? logoGradientStart,
    Color? logoGradientMid,
    Color? logoGradientEnd,
  }) {
    return AppThemeTokens(
      background: background ?? this.background,
      card: card ?? this.card,
      elevated: elevated ?? this.elevated,
      border: border ?? this.border,
      accent: accent ?? this.accent,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      danger: danger ?? this.danger,
      logoBackground: logoBackground ?? this.logoBackground,
      logoGradientStart: logoGradientStart ?? this.logoGradientStart,
      logoGradientMid: logoGradientMid ?? this.logoGradientMid,
      logoGradientEnd: logoGradientEnd ?? this.logoGradientEnd,
    );
  }

  @override
  AppThemeTokens lerp(ThemeExtension<AppThemeTokens>? other, double t) {
    if (other is! AppThemeTokens) return this;
    return AppThemeTokens(
      background: Color.lerp(background, other.background, t)!,
      card: Color.lerp(card, other.card, t)!,
      elevated: Color.lerp(elevated, other.elevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSecondary: Color.lerp(accentSecondary, other.accentSecondary, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      logoBackground: Color.lerp(logoBackground, other.logoBackground, t)!,
      logoGradientStart:
          Color.lerp(logoGradientStart, other.logoGradientStart, t)!,
      logoGradientMid: Color.lerp(logoGradientMid, other.logoGradientMid, t)!,
      logoGradientEnd: Color.lerp(logoGradientEnd, other.logoGradientEnd, t)!,
    );
  }
}

class AppTheme {
  const AppTheme._();

  static const double pillRadius = 999.0;
  static const double cardRadius = 16.0;
  static const double borderWidth = 1.0;

  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static AppThemeTokens tokensOf(BuildContext context) {
    final ext = Theme.of(context).extension<AppThemeTokens>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark
        ? AppThemeTokens.dark
        : AppThemeTokens.light;
  }

  static TextStyle tabular(TextStyle? base) {
    return (base ?? const TextStyle()).copyWith(
      fontFeatures: tabularFigures,
    );
  }

  static SystemUiOverlayStyle systemUiOverlayStyleFor(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final tokens = isDark ? AppThemeTokens.dark : AppThemeTokens.light;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: tokens.background,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );
  }

  static ThemeData light() => _build(
        brightness: Brightness.light,
        tokens: AppThemeTokens.light,
      );

  static ThemeData dark() => _build(
        brightness: Brightness.dark,
        tokens: AppThemeTokens.dark,
      );

  static ThemeData _build({
    required Brightness brightness,
    required AppThemeTokens tokens,
  }) {
    final isDark = brightness == Brightness.dark;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: tokens.accent,
      brightness: brightness,
    );

    final colorScheme = baseScheme.copyWith(
      primary: tokens.accent,
      onPrimary: Colors.white,
      secondary: tokens.accentSecondary,
      onSecondary: isDark ? const Color(0xFF06211F) : Colors.white,
      secondaryContainer: tokens.elevated,
      onSecondaryContainer: tokens.textPrimary,
      surface: tokens.card,
      onSurface: tokens.textPrimary,
      onSurfaceVariant: tokens.textSecondary,
      surfaceContainerHighest: tokens.elevated,
      surfaceContainerHigh: tokens.elevated,
      outline: tokens.border,
      outlineVariant: tokens.border,
      error: tokens.danger,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.background,
      extensions: <ThemeExtension<dynamic>>[tokens],
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: tokens.background,
        foregroundColor: tokens.textPrimary,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: systemUiOverlayStyleFor(brightness),
        titleSpacing: 16,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        color: tokens.card,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: tokens.border, width: borderWidth),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.border,
        thickness: borderWidth,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          elevation: 0,
          shape: const StadiumBorder(),
          side: BorderSide(color: tokens.border, width: borderWidth),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: ChipThemeData(
        elevation: 0,
        pressElevation: 0,
        shape: const StadiumBorder(),
        side: BorderSide(color: tokens.border, width: borderWidth),
        backgroundColor: tokens.card,
        selectedColor: tokens.elevated,
        labelStyle: TextStyle(
          color: tokens.textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? tokens.elevated : tokens.background,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.border, width: borderWidth),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.border, width: borderWidth),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.accent, width: 1.5),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        elevation: 2,
        color: tokens.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: tokens.border, width: borderWidth),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? tokens.elevated : tokens.textPrimary,
        contentTextStyle: TextStyle(
          color: isDark ? tokens.textPrimary : Colors.white,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: isDark
              ? BorderSide(color: tokens.border, width: borderWidth)
              : BorderSide.none,
        ),
      ),
    );
  }
}
