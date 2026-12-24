import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The brand palette, shared with the website.
///
/// Everything below — both schemes, the masthead, the semantic tints — is one
/// of these or a dark-mode counterpart of one of them.
abstract final class AppPalette {
  /// Dark teal: headers, primary buttons on light, main text on pale yellow.
  static const ink = Color(0xFF092328);

  /// Pale yellow: the canvas, and text or primary buttons on dark teal.
  static const paper = Color(0xFFFBFDD8);

  /// Warm white: inputs and controls.
  static const warmWhite = Color(0xFFFFFFEE);
  static const pressed = Color(0xFFF1F5D6);

  static const mutedOnPaper = Color(0xFF52635B);
  static const mutedOnInk = Color(0xFFBDC9B4);

  static const line = Color(0xFFDCE1BD);
  static const strongLine = Color(0xFFB9C4A6);
  static const lineOnInk = Color(0xFF426064);

  static const bar = Color(0xFF879E85);

  static const positive = Color(0xFF405F4A);
  static const warning = Color(0xFF855528);
  static const error = Color(0xFFA03946);

  static const darkCanvas = Color(0xFF10292D);
  static const darkSurface = Color(0xFF173236);
}

/// Colours that carry meaning rather than brand — money in, money out,
/// warnings. Defined per-brightness so they stay readable in both themes, and
/// always paired with a word: none of them is the only sign of anything.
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
    positive: AppPalette.positive,
    positiveSurface: Color(0xFFE7EEE2),
    negative: AppPalette.error,
    negativeSurface: Color(0xFFF9E8E8),
    warning: AppPalette.warning,
    warningSurface: Color(0xFFF5EAD6),
    info: AppPalette.mutedOnPaper,
    infoSurface: AppPalette.pressed,
    subtleBorder: AppPalette.line,
  );

  static const dark = SemanticColors(
    positive: Color(0xFFBBD5B2),
    positiveSurface: Color(0xFF364635),
    negative: Color(0xFFF1A5AD),
    negativeSurface: Color(0xFF472C32),
    warning: Color(0xFFEDC38E),
    warningSurface: Color(0xFF4D3D2C),
    info: Color(0xFFBAC9B5),
    infoSurface: Color(0xFF233D3C),
    subtleBorder: Color(0xFF40575A),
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

/// The parts of the financial-statement look [ColorScheme] has no slot for:
/// the rules between things, the chart bars, and the italic caption face.
@immutable
class StatementStyle extends ThemeExtension<StatementStyle> {
  const StatementStyle({
    required this.strongLine,
    required this.rule,
    required this.pressed,
    required this.bar,
    required this.barPeak,
    required this.caption,
  });

  /// Between sections. The lighter rule between rows is
  /// [SemanticColors.subtleBorder].
  final Color strongLine;

  /// Under column headings and along the foot of a chart.
  final Color rule;
  final Color pressed;
  final Color bar;
  final Color barPeak;

  /// Newsreader Italic. Short captions only — "You've spent", the selected
  /// month, an empty state's headline.
  final TextStyle caption;

  static const light = StatementStyle(
    strongLine: AppPalette.strongLine,
    rule: AppPalette.ink,
    pressed: AppPalette.pressed,
    bar: AppPalette.bar,
    barPeak: AppPalette.ink,
    caption: TextStyle(
      fontFamily: AppTheme.captionFontFamily,
      fontStyle: FontStyle.italic,
      fontSize: 20,
      height: 1.25,
      color: AppPalette.mutedOnPaper,
    ),
  );

  static const dark = StatementStyle(
    strongLine: Color(0xFF587075),
    rule: AppPalette.paper,
    pressed: Color(0xFF233D3C),
    bar: AppPalette.bar,
    barPeak: AppPalette.paper,
    caption: TextStyle(
      fontFamily: AppTheme.captionFontFamily,
      fontStyle: FontStyle.italic,
      fontSize: 20,
      height: 1.25,
      color: Color(0xFFBAC9B5),
    ),
  );

  static const masthead = StatementStyle(
    strongLine: AppPalette.lineOnInk,
    rule: AppPalette.lineOnInk,
    pressed: Color(0xFF15383D),
    bar: AppPalette.bar,
    barPeak: AppPalette.paper,
    caption: TextStyle(
      fontFamily: AppTheme.captionFontFamily,
      fontStyle: FontStyle.italic,
      fontSize: 20,
      height: 1.25,
      color: AppPalette.mutedOnInk,
    ),
  );

  @override
  StatementStyle copyWith({
    Color? strongLine,
    Color? rule,
    Color? pressed,
    Color? bar,
    Color? barPeak,
    TextStyle? caption,
  }) => StatementStyle(
    strongLine: strongLine ?? this.strongLine,
    rule: rule ?? this.rule,
    pressed: pressed ?? this.pressed,
    bar: bar ?? this.bar,
    barPeak: barPeak ?? this.barPeak,
    caption: caption ?? this.caption,
  );

  @override
  StatementStyle lerp(covariant StatementStyle? other, double t) {
    if (other == null) return this;
    return StatementStyle(
      strongLine: Color.lerp(strongLine, other.strongLine, t)!,
      rule: Color.lerp(rule, other.rule, t)!,
      pressed: Color.lerp(pressed, other.pressed, t)!,
      bar: Color.lerp(bar, other.bar, t)!,
      barPeak: Color.lerp(barPeak, other.barPeak, t)!,
      caption: TextStyle.lerp(caption, other.caption, t)!,
    );
  }
}

extension SemanticTheme on BuildContext {
  SemanticColors get semantic =>
      Theme.of(this).extension<SemanticColors>() ?? SemanticColors.light;

  StatementStyle get statement =>
      Theme.of(this).extension<StatementStyle>() ?? StatementStyle.light;

  ColorScheme get colors => Theme.of(this).colorScheme;

  TextTheme get text => Theme.of(this).textTheme;
}

class AppTheme {
  /// Body text, navigation, inputs and buttons. Bundled in `assets/fonts` like
  /// the rest, so everything renders identically offline.
  static const fontFamily = 'Geist';

  static const fontFamilyFallback = <String>[
    'SF Pro Text',
    'Roboto',
    'Helvetica Neue',
  ];

  /// Screen titles, section headings and large financial figures.
  static const displayFontFamily = 'Funnel Display';

  /// Ledger amounts, dates, chart ticks and table headers. Monospaced, so a
  /// column of amounts lines up digit under digit; deliberately not used for
  /// prose, including sentences that happen to contain an amount.
  static const numericFontFamily = 'Geist Mono';

  /// Short captions, always italic. See [StatementStyle.caption].
  static const captionFontFamily = 'Newsreader';

  /// Inputs, menus and other small controls.
  static const controlRadius = 4.0;

  /// Between a field's square corner and a button's pill.
  static const chipRadius = 10.0;

  static const _tabular = [FontFeature.tabularFigures()];

  static ThemeData light() => _light;

  static ThemeData dark() => _dark;

  /// What sits on a dark teal header, in either brightness. Wrapping the header
  /// in a theme of its own is what lets it hold ordinary buttons and text.
  static ThemeData get masthead => _masthead;

  static final _light = _build(
    _lightScheme,
    SemanticColors.light,
    StatementStyle.light,
  );
  static final _dark = _build(
    _darkScheme,
    SemanticColors.dark,
    StatementStyle.dark,
  );
  static final _masthead = _build(
    _mastheadScheme,
    SemanticColors.dark.copyWith(subtleBorder: AppPalette.lineOnInk),
    StatementStyle.masthead,
  );

  static const _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppPalette.ink,
    onPrimary: AppPalette.paper,
    primaryContainer: AppPalette.pressed,
    onPrimaryContainer: AppPalette.ink,
    secondary: AppPalette.mutedOnPaper,
    onSecondary: AppPalette.paper,
    secondaryContainer: AppPalette.pressed,
    onSecondaryContainer: AppPalette.ink,
    tertiary: AppPalette.bar,
    onTertiary: AppPalette.ink,
    tertiaryContainer: AppPalette.pressed,
    onTertiaryContainer: AppPalette.ink,
    error: AppPalette.error,
    onError: AppPalette.warmWhite,
    errorContainer: Color(0xFFF9E8E8),
    onErrorContainer: Color(0xFF7F2330),
    surface: AppPalette.paper,
    onSurface: AppPalette.ink,
    onSurfaceVariant: AppPalette.mutedOnPaper,
    surfaceContainerLowest: AppPalette.paper,
    surfaceContainerLow: AppPalette.warmWhite,
    surfaceContainer: AppPalette.warmWhite,
    surfaceContainerHigh: AppPalette.warmWhite,
    surfaceContainerHighest: AppPalette.pressed,
    outline: AppPalette.strongLine,
    outlineVariant: AppPalette.line,
    inverseSurface: AppPalette.ink,
    onInverseSurface: AppPalette.paper,
    inversePrimary: AppPalette.paper,
    surfaceTint: Colors.transparent,
  );

  static const _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppPalette.paper,
    onPrimary: AppPalette.ink,
    primaryContainer: Color(0xFF274140),
    onPrimaryContainer: AppPalette.paper,
    secondary: Color(0xFFBAC9B5),
    onSecondary: AppPalette.ink,
    secondaryContainer: Color(0xFF274140),
    onSecondaryContainer: AppPalette.paper,
    tertiary: AppPalette.bar,
    onTertiary: AppPalette.ink,
    tertiaryContainer: Color(0xFF274140),
    onTertiaryContainer: AppPalette.paper,
    error: Color(0xFFF1A5AD),
    onError: AppPalette.ink,
    errorContainer: Color(0xFF472C32),
    onErrorContainer: Color(0xFFF1A5AD),
    surface: AppPalette.darkCanvas,
    onSurface: AppPalette.paper,
    onSurfaceVariant: Color(0xFFBAC9B5),
    surfaceContainerLowest: AppPalette.darkCanvas,
    surfaceContainerLow: AppPalette.darkSurface,
    surfaceContainer: AppPalette.darkSurface,
    surfaceContainerHigh: AppPalette.darkSurface,
    surfaceContainerHighest: Color(0xFF233D3C),
    outline: Color(0xFF587075),
    outlineVariant: Color(0xFF40575A),
    inverseSurface: AppPalette.paper,
    onInverseSurface: AppPalette.ink,
    inversePrimary: AppPalette.ink,
    surfaceTint: Colors.transparent,
  );

  static final _mastheadScheme = _darkScheme.copyWith(
    surface: AppPalette.ink,
    onSurfaceVariant: AppPalette.mutedOnInk,
    surfaceContainerLowest: AppPalette.ink,
    outline: AppPalette.lineOnInk,
    outlineVariant: AppPalette.lineOnInk,
  );

  /// Large type is light and tight; the smaller it gets, the closer it returns
  /// to normal weight and spacing.
  static TextTheme _textTheme(Color ink) {
    TextStyle display(double size, FontWeight weight, double tracking) =>
        TextStyle(
          fontFamily: displayFontFamily,
          fontFamilyFallback: fontFamilyFallback,
          fontSize: size,
          fontWeight: weight,
          letterSpacing: size * tracking,
          height: 1.08,
          color: ink,
          fontFeatures: _tabular,
        );
    TextStyle body(double size, FontWeight weight, double height) => TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontSize: size,
      fontWeight: weight,
      letterSpacing: 0,
      height: height,
      color: ink,
    );
    TextStyle mono(double size) => TextStyle(
      fontFamily: numericFontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontSize: size,
      fontWeight: FontWeight.w400,
      letterSpacing: 0.2,
      height: 1.35,
      color: ink,
      fontFeatures: _tabular,
    );

    return TextTheme(
      displayLarge: display(76, FontWeight.w300, -0.07),
      displayMedium: display(52, FontWeight.w300, -0.06),
      displaySmall: display(36, FontWeight.w300, -0.05),
      headlineLarge: display(32, FontWeight.w300, -0.05),
      headlineMedium: display(28, FontWeight.w300, -0.045),
      headlineSmall: display(26, FontWeight.w500, -0.04),
      titleLarge: display(22, FontWeight.w500, -0.035),
      titleMedium: body(16, FontWeight.w600, 1.3),
      titleSmall: body(15, FontWeight.w500, 1.35),
      bodyLarge: body(16, FontWeight.w400, 1.4),
      bodyMedium: body(15, FontWeight.w400, 1.45),
      bodySmall: body(14, FontWeight.w400, 1.45),
      labelLarge: body(15, FontWeight.w500, 1.3),
      labelMedium: mono(13),
      labelSmall: mono(11.5),
    );
  }

  static ThemeData _build(
    ColorScheme scheme,
    SemanticColors semantic,
    StatementStyle statement,
  ) {
    final text = _textTheme(scheme.onSurface);
    final input = OutlineInputBorder(
      borderRadius: BorderRadius.circular(controlRadius),
      borderSide: BorderSide(color: statement.strongLine),
    );
    OutlineInputBorder border(Color color, [double width = 1]) =>
        input.copyWith(
          borderSide: BorderSide(color: color, width: width),
        );
    final control = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(controlRadius),
      side: BorderSide(color: statement.strongLine),
    );
    final button = text.labelLarge;

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      hoverColor: statement.pressed,
      highlightColor: statement.pressed,
      splashColor: statement.pressed,
      splashFactory: InkRipple.splashFactory,
      extensions: [semantic, statement],
      appBarTheme: AppBarTheme(
        backgroundColor: AppPalette.ink,
        foregroundColor: AppPalette.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: text.titleLarge?.copyWith(color: AppPalette.paper),
        systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(),
      ),
      dividerTheme: DividerThemeData(
        color: semantic.subtleBorder,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        color: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : states.contains(WidgetState.pressed) ||
                    states.contains(WidgetState.hovered)
              ? statement.pressed
              : scheme.surfaceContainer,
        ),
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : semantic.subtleBorder,
          ),
        ),
        labelStyle: text.bodySmall?.copyWith(
          fontWeight: FontWeight.w500,
          height: 1.4,
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onPrimary
                : scheme.onSurface,
          ),
        ),
        iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 18),
        checkmarkColor: scheme.onPrimary,
        // 40 tall: a 24 line plus 7 and the border, above and below.
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        labelPadding: const EdgeInsets.symmetric(horizontal: 6),
        elevation: 0,
        pressElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(chipRadius),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainer,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        labelStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        prefixStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        helperStyle: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        errorStyle: text.bodySmall?.copyWith(color: scheme.error),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        border: input,
        enabledBorder: input,
        disabledBorder: border(semantic.subtleBorder),
        focusedBorder: border(scheme.primary, 1.6),
        errorBorder: border(scheme.error),
        focusedErrorBorder: border(scheme.error, 1.6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          shape: const StadiumBorder(),
          textStyle: button,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: BorderSide(color: statement.strongLine),
          shape: const StadiumBorder(),
          textStyle: button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.onSurface,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: const StadiumBorder(),
          textStyle: button,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurface,
          minimumSize: const Size(48, 48),
          iconSize: 21,
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: text.titleSmall,
        subtitleTextStyle: text.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(2)),
        ),
        side: BorderSide(color: scheme.onSurfaceVariant, width: 1.4),
        checkColor: WidgetStatePropertyAll(scheme.onPrimary),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : statement.strongLine,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : statement.pressed,
        ),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.onSurfaceVariant,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: WidgetStatePropertyAll(BorderSide(color: statement.strongLine)),
          shape: const WidgetStatePropertyAll(StadiumBorder()),
          textStyle: WidgetStatePropertyAll(text.bodySmall),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onPrimary
                : scheme.onSurface,
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.surfaceContainer,
          ),
        ),
      ),
      dataTableTheme: DataTableThemeData(
        dividerThickness: 1,
        horizontalMargin: 0,
        headingTextStyle: text.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        dataTextStyle: text.bodyMedium,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: control,
        textStyle: text.bodyMedium,
        labelTextStyle: WidgetStatePropertyAll(text.bodyMedium),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        modalBarrierColor: AppPalette.ink.withValues(alpha: 0.66),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        // The sheet's own dark title area carries the handle.
        showDragHandle: false,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.onSurface,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.bodySmall?.copyWith(
            fontSize: 12.5,
            height: 1.3,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w500
                : FontWeight.w400,
            color: states.contains(WidgetState.selected)
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 2,
        backgroundColor: scheme.brightness == Brightness.dark
            ? const Color(0xFF24413E)
            : AppPalette.ink,
        contentTextStyle: text.bodySmall?.copyWith(color: AppPalette.paper),
        actionTextColor: AppPalette.paper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(controlRadius),
        ),
        textStyle: text.bodySmall?.copyWith(color: scheme.onInverseSurface),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: semantic.subtleBorder,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        barrierColor: AppPalette.ink.withValues(alpha: 0.66),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        contentTextStyle: text.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: statement.strongLine),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppPalette.ink,
        headerForegroundColor: AppPalette.paper,
        headerHeadlineStyle: text.headlineLarge,
        dayStyle: text.labelMedium,
        weekdayStyle: text.labelSmall,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: statement.strongLine),
        ),
      ),
    );
  }
}
