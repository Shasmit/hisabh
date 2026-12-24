import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The Hisabh wordmark, in the variant that reads on the current theme.
///
/// Two assets rather than a runtime tint: the mark is two-tone, and the dark
/// slate it uses for the lettering only manages 2.3:1 on the dark background.
/// A single [ColorFilter] would flatten the green out along with it, so the
/// dark variant recolours just the lettering and keeps the accent.
///
/// Both are derived from `assets/images/icon.svg`; see the generator note in
/// the README of that folder if the source mark ever changes.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.height = 28, this.semanticLabel = 'Hisabh'});

  final double height;
  final String semanticLabel;

  /// The wordmark's own proportions, so callers can size by height alone.
  static const aspectRatio = 1325 / 372;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SvgPicture.asset(
      isDark
          ? 'assets/images/logo_wordmark_dark.svg'
          : 'assets/images/logo_wordmark.svg',
      height: height,
      semanticsLabel: semanticLabel,
      // Reserve the right box while the asset decodes, so nothing jumps.
      placeholderBuilder: (_) =>
          SizedBox(height: height, width: height * aspectRatio),
    );
  }
}
