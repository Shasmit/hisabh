import 'package:flutter/material.dart';

/// The brand palette, in the two brightnesses the app ships.
///
/// These five roles are the source of truth — every scheme colour below is
/// either one of them or a tint/shade derived from them.
@immutable
class AppPalette {
  const AppPalette({
    required this.text,
    required this.background,
    required this.primary,
    required this.secondary,
    required this.accent,
  });

  final Color text;
  final Color background;
  final Color primary;
  final Color secondary;
  final Color accent;

  static const light = AppPalette(
    text: Color(0xFF050606),
    background: Color(0xFFF9FBFA),
    primary: Color(0xFF789788),
    secondary: Color(0xFFB1C3C2),
    accent: Color(0xFF8FA4A8),
  );

  static const dark = AppPalette(
    text: Color(0xFFF9FAFA),
    background: Color(0xFF040605),
    primary: Color(0xFF688778),
    secondary: Color(0xFF3C4E4D),
    accent: Color(0xFF576C70),
  );
}

/// Colours that carry meaning rather than brand — money in, money out,
/// warnings. Defined per-brightness so they stay readable in both themes.
@immutable
class SemanticColors extends ThemeExtension<SemanticColors> {
  const SemanticColors({
    required this.positive,
    required this.positiveSurface,
    required this.negative,
    required this.negativeSurface,
    required this.warning,
    required this.warningSurface,
    required this.info,
    required this.infoSurface,
    required this.subtleBorder,
  });

  final Color positive;
  final Color positiveSurface;
  final Color negative;
  final Color negativeSurface;
  final Color warning;
  final Color warningSurface;
  final Color info;
  final Color infoSurface;
  final Color subtleBorder;

  static const light = SemanticColors(
    positive: Color(0xFF157F5B),
    positiveSurface: Color(0xFFE2F1EA),
    negative: Color(0xFFC0392B),
    negativeSurface: Color(0xFFFAEAE7),
    warning: Color(0xFF9A6600),
    warningSurface: Color(0xFFF7EEDD),
    info: Color(0xFF2B5FD9),
    infoSurface: Color(0xFFE6ECF7),
    subtleBorder: Color(0xFFE1E8E6),
  );

  static const dark = SemanticColors(
    positive: Color(0xFF5BD3A4),
    positiveSurface: Color(0xFF0F2B22),
    negative: Color(0xFFFF8A80),
    negativeSurface: Color(0xFF2E1A18),
    warning: Color(0xFFF5C168),
    warningSurface: Color(0xFF2E2513),
    info: Color(0xFF8FB0FF),
    infoSurface: Color(0xFF16203A),
    subtleBorder: Color(0xFF1E2523),
  );

  @override
  SemanticColors copyWith({
    Color? positive,
    Color? positiveSurface,
    Color? negative,
    Color? negativeSurface,
    Color? warning,
    Color? warningSurface,
    Color? info,
    Color? infoSurface,
    Color? subtleBorder,
  }) => SemanticColors(
    positive: positive ?? this.positive,
    positiveSurface: positiveSurface ?? this.positiveSurface,
    negative: negative ?? this.negative,
    negativeSurface: negativeSurface ?? this.negativeSurface,
    warning: warning ?? this.warning,
    warningSurface: warningSurface ?? this.warningSurface,
    info: info ?? this.info,
    infoSurface: infoSurface ?? this.infoSurface,
    subtleBorder: subtleBorder ?? this.subtleBorder,
  );

  @override
  SemanticColors lerp(covariant SemanticColors? other, double t) {
    if (other == null) return this;
    return SemanticColors(
      positive: Color.lerp(positive, other.positive, t)!,
      positiveSurface: Color.lerp(positiveSurface, other.positiveSurface, t)!,
      negative: Color.lerp(negative, other.negative, t)!,
      negativeSurface: Color.lerp(negativeSurface, other.negativeSurface, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningSurface: Color.lerp(warningSurface, other.warningSurface, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoSurface: Color.lerp(infoSurface, other.infoSurface, t)!,
      subtleBorder: Color.lerp(subtleBorder, other.subtleBorder, t)!,
    );
  }
}

extension SemanticTheme on BuildContext {
  SemanticColors get semantic =>
      Theme.of(this).extension<SemanticColors>() ?? SemanticColors.light;

  ColorScheme get colors => Theme.of(this).colorScheme;

  TextTheme get text => Theme.of(this).textTheme;
}

class AppTheme {
  /// Bundled in `assets/fonts`, so it renders identically offline.
  static const fontFamily = 'Inter';

  static const fontFamilyFallback = <String>[
    'SF Pro Text',
    'Roboto',
    'Helvetica Neue',
  ];

  /// Money figures only. Space Grotesk's digits are wider-set and more
  /// distinct than Inter's, which is what you want on a number you are
  /// scanning for; it is deliberately not used for prose, including sentences
  /// in the insight bodies that happen to contain an amount.
  static const numericFontFamily = 'Space Grotesk';

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  /// Both palettes are muted greens, so `primary`, `secondary` and `accent`
  /// all sit mid-luminance — dark text reads on them in either brightness.
  static const _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF789788),
    onPrimary: Color(0xFF050606),
    primaryContainer: Color(0xFFDCE6E0),
    onPrimaryContainer: Color(0xFF22302A),
    secondary: Color(0xFFB1C3C2),
    onSecondary: Color(0xFF050606),
    secondaryContainer: Color(0xFFDDE6E5),
    onSecondaryContainer: Color(0xFF26302F),
    tertiary: Color(0xFF8FA4A8),
    onTertiary: Color(0xFF050606),
    tertiaryContainer: Color(0xFFDEE7E9),
    onTertiaryContainer: Color(0xFF253134),
    error: Color(0xFFC0392B),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFAEAE7),
    onErrorContainer: Color(0xFF5C160F),
    surface: Color(0xFFF9FBFA),
    onSurface: Color(0xFF050606),
    onSurfaceVariant: Color(0xFF5A6664),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFFFFFFF),
    surfaceContainerHigh: Color(0xFFF1F5F3),
    surfaceContainerHighest: Color(0xFFEAF0EE),
    outline: Color(0xFFC2CECB),
    outlineVariant: Color(0xFFE1E8E6),
    inverseSurface: Color(0xFF1B2220),
    onInverseSurface: Color(0xFFF9FBFA),
    inversePrimary: Color(0xFF688778),
    surfaceTint: Color(0xFF789788),
  );

  static const _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFF688778),
    onPrimary: Color(0xFF040605),
    primaryContainer: Color(0xFF24332C),
    onPrimaryContainer: Color(0xFFC4DACD),
    secondary: Color(0xFF3C4E4D),
    onSecondary: Color(0xFFF9FAFA),
    secondaryContainer: Color(0xFF2A3736),
    onSecondaryContainer: Color(0xFFCBD9D8),
    tertiary: Color(0xFF576C70),
    onTertiary: Color(0xFFF9FAFA),
    tertiaryContainer: Color(0xFF2E3B3E),
    onTertiaryContainer: Color(0xFFCBDADD),
    error: Color(0xFFFF8A80),
    onError: Color(0xFF040605),
    errorContainer: Color(0xFF2E1A18),
    onErrorContainer: Color(0xFFFFD5D1),
    surface: Color(0xFF040605),
    onSurface: Color(0xFFF9FAFA),
    onSurfaceVariant: Color(0xFFA9B5B2),
    surfaceContainerLowest: Color(0xFF020403),
    surfaceContainerLow: Color(0xFF0A0E0D),
    surfaceContainer: Color(0xFF0E1312),
    surfaceContainerHigh: Color(0xFF151B19),
    surfaceContainerHighest: Color(0xFF1C2321),
    outline: Color(0xFF3A4442),
    outlineVariant: Color(0xFF1E2523),
    inverseSurface: Color(0xFFF9FAFA),
    onInverseSurface: Color(0xFF040605),
    inversePrimary: Color(0xFF789788),
    surfaceTint: Color(0xFF688778),
  );

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = isDark ? _darkScheme : _lightScheme;
    final semantic = isDark ? SemanticColors.dark : SemanticColors.light;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      scaffoldBackgroundColor: scheme.surface,
    );

    return base.copyWith(
      extensions: [semantic],
      textTheme: base.textTheme
          .apply(fontFamily: fontFamily, fontFamilyFallback: fontFamilyFallback)
          .copyWith(
            displaySmall: base.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
            ),
            headlineMedium: base.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
            ),
            headlineSmall: base.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
            titleLarge: base.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
            titleMedium: base.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            labelLarge: base.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFamilyFallback,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: semantic.subtleBorder),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: semantic.subtleBorder,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        side: BorderSide(color: semantic.subtleBorder),
        backgroundColor: scheme.surfaceContainer,
        selectedColor: scheme.primaryContainer,
        labelStyle: base.textTheme.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainer,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: semantic.subtleBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: semantic.subtleBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.error, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFamilyFallback,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          side: BorderSide(color: semantic.subtleBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.28 : 0.24),
        elevation: 0,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStatePropertyAll(
          base.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    );
  }
}
