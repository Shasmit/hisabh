import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'statement.dart';

/// One column in the bar chart.
class BarDatum {
  const BarDatum({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final double value;
  final bool highlight;
}

/// Square-ended columns on thin gridlines, with the scale at the right.
/// Drawn by hand so the app carries no charting dependency.
class BarTrendChart extends StatelessWidget {
  const BarTrendChart({
    super.key,
    required this.data,
    required this.axisLabel,
    this.height = 170,
    this.averageLine = true,
    this.labelEvery = 1,
    this.progress = 1,
    this.valueFormatter,
  });

  final List<BarDatum> data;

  /// The plot's height, excluding the labels under it.
  final double height;
  final bool averageLine;

  /// Draw every Nth label, so 30-day charts stay readable. Counted back from
  /// the last column, which is the one people look for.
  final int labelEvery;

  /// 0-1 reveal, for the entry animation.
  final double progress;
  final String Function(double) axisLabel;
  final String Function(double)? valueFormatter;

  /// The round step that covers [max] in about four gridlines.
  static double stepFor(double max) {
    if (max <= 0) return 1;
    final raw = max / 4;
    final magnitude = math
        .pow(10, (math.log(raw) / math.ln10).floor())
        .toDouble();
    for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
      // Whole units only: a gridline at Rs 0.25 helps nobody.
      if (magnitude * m >= raw) return math.max(1, magnitude * m);
    }
    return magnitude * 10;
  }

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return SizedBox(height: height);
    final max = data.fold<double>(0, (m, d) => math.max(m, d.value));
    final avg = data.fold<double>(0, (s, d) => s + d.value) / data.length;
    final step = stepFor(max);
    final steps = max <= 0 ? 4 : (max / step).ceil();
    final top = step * steps;
    final scaler = displayScaler(context);
    final axisWidth = scaler.scale(44);
    final tick = context.text.labelSmall?.copyWith(
      fontSize: 11,
      color: context.colors.onSurfaceVariant,
    );
    final style = context.statement;

    return LayoutBuilder(
      builder: (context, constraints) {
        final slot = (constraints.maxWidth - axisWidth) / data.length;
        final barWidth = math.min(34.0, slot * 0.66);
        return SizedBox(
          height: height + scaler.scale(28),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i <= steps; i++) ...[
                Positioned(
                  left: 0,
                  right: axisWidth,
                  top: height - height * i / steps,
                  child: Container(
                    height: 1,
                    color: i == 0 ? style.rule : context.semantic.subtleBorder,
                  ),
                ),
                if (max > 0)
                  Positioned(
                    right: 0,
                    top: height - height * i / steps - scaler.scale(8),
                    child: Text(
                      axisLabel(step * i),
                      textScaler: scaler,
                      style: tick,
                    ),
                  ),
              ],
              for (var i = 0; i < data.length; i++) ...[
                Positioned(
                  left: slot * i,
                  width: slot,
                  top: 0,
                  height: height,
                  child: _column(context, data[i], top, barWidth),
                ),
                if ((data.length - 1 - i) % labelEvery == 0)
                  Positioned(
                    left: slot * i - 20,
                    width: slot + 40,
                    top: height + 8,
                    child: Text(
                      data[i].label,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      textScaler: scaler,
                      style: data[i].highlight
                          ? tick?.copyWith(color: context.colors.onSurface)
                          : tick,
                    ),
                  ),
              ],
              if (averageLine && avg > 0)
                Positioned(
                  left: 0,
                  right: axisWidth,
                  top: height - height * avg / top,
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _DashedLinePainter(
                        color: context.colors.onSurfaceVariant,
                      ),
                      size: const Size(double.infinity, 1),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _column(
    BuildContext context,
    BarDatum datum,
    double top,
    double width,
  ) {
    final fraction = (datum.value / top * progress).clamp(0.0, 1.0);
    final bar = Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        width: width,
        // Something was spent, so something shows, however small.
        height: datum.value <= 0 ? 0 : math.max(2, height * fraction),
        color: datum.highlight
            ? context.statement.barPeak
            : context.statement.bar,
      ),
    );
    final value = valueFormatter?.call(datum.value);
    if (value == null) return bar;
    return Tooltip(
      message: '${datum.label} · $value',
      triggerMode: TooltipTriggerMode.tap,
      child: ColoredBox(color: Colors.transparent, child: bar),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  _DashedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dash = 4.0;
    const gap = 4.0;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(math.min(x + dash, size.width), 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter old) => old.color != color;
}

/// The money-health score: one large number, a word for it, and where it falls
/// on a plain 0–100 ruler. Works on the dark header and on the canvas.
class HealthScale extends StatelessWidget {
  const HealthScale({
    super.key,
    required this.value,
    required this.label,
    this.progress = 1,
    this.size = 76,
  });

  final int value;
  final String label;
  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = context.semantic;
    final color = switch (value) {
      >= 70 => s.positive,
      >= 50 => s.warning,
      _ => s.negative,
    };
    final scaler = displayScaler(context);
    final tick = context.text.labelSmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return Semantics(
      label: 'Money health $value out of 100, $label',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$value',
                textScaler: scaler,
                style: context.text.displayLarge?.copyWith(
                  fontSize: size,
                  letterSpacing: size * -0.06,
                  height: 1,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: size * 0.1),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusTag(label, color: color),
                      const SizedBox(height: 3),
                      Text(
                        'out of 100',
                        style: context.statement.caption.copyWith(fontSize: 18),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          CustomPaint(
            size: const Size(double.infinity, 22),
            painter: _RulerPainter(
              fraction: (value / 100 * progress).clamp(0.0, 1.0),
              ink: context.colors.onSurface,
              line: context.statement.strongLine,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final n in const ['0', '50', '100'])
                Text(n, textScaler: scaler, style: tick),
            ],
          ),
        ],
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter({
    required this.fraction,
    required this.ink,
    required this.line,
  });

  final double fraction;
  final Color ink;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 0.5;
    final thin = Paint()
      ..color = line
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, base), Offset(size.width, base), thin);
    for (var i = 0; i <= 10; i++) {
      final x = (size.width - 1) * i / 10 + 0.5;
      canvas.drawLine(
        Offset(x, base),
        Offset(x, base - (i % 5 == 0 ? 11 : 6)),
        thin,
      );
    }
    final mark = Paint()..color = ink;
    final x = size.width * fraction;
    canvas.drawRect(Rect.fromLTRB(0, base - 2.5, x, base + 0.5), mark);
    canvas.drawRect(
      Rect.fromLTRB(
        (x - 1).clamp(0, size.width - 2),
        0,
        (x + 1).clamp(2, size.width),
        base,
      ),
      mark,
    );
  }

  @override
  bool shouldRepaint(covariant _RulerPainter old) =>
      old.fraction != fraction || old.ink != ink || old.line != line;
}

/// Shares of a whole as one flat strip. The list under it names them.
class ShareStrip extends StatelessWidget {
  const ShareStrip({super.key, required this.parts, this.height = 34});

  final List<({Color color, double value})> parts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final total = parts.fold<double>(0, (s, p) => s + p.value);
    if (total <= 0) return SizedBox(height: height);
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            for (final p in parts)
              if (p.value > 0)
                Expanded(
                  // Flex is whole numbers; a sliver still gets one.
                  flex: math.max(1, (p.value / total * 1000).round()),
                  child: ColoredBox(
                    color: p.color,
                    child: const SizedBox.expand(),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// How much of something, as a thin square-ended line.
class MeterBar extends StatelessWidget {
  const MeterBar({super.key, required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: LinearProgressIndicator(
      value: fraction.clamp(0, 1),
      minHeight: 3,
      borderRadius: BorderRadius.zero,
      backgroundColor: context.semantic.subtleBorder,
      valueColor: AlwaysStoppedAnimation(color),
      // The Material 3 bar otherwise adds a dot and a gap of its own.
      stopIndicatorColor: Colors.transparent,
      trackGap: 0,
    ),
  );
}
