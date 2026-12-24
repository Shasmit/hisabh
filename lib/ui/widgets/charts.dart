import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';

/// One slice of the donut.
class DonutSlice {
  const DonutSlice({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;
}

/// A ring chart with a caption in the hole. Drawn by hand so the app carries
/// no charting dependency and the styling matches the rest of the UI exactly.
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.slices,
    this.size = 168,
    this.thickness = 22,
    this.centerTop,
    this.centerBottom,
    this.progress = 1,
  });

  final List<DonutSlice> slices;
  final double size;
  final double thickness;
  final String? centerTop;
  final String? centerBottom;

  /// 0-1 reveal, for the entry animation.
  final double progress;

  @override
  Widget build(BuildContext context) {
    final total = slices.fold<double>(0, (s, e) => s + e.value);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DonutPainter(
          slices: total <= 0
              ? [
                  DonutSlice(
                    label: 'Empty',
                    value: 1,
                    color: context.semantic.subtleBorder,
                  ),
                ]
              : slices,
          thickness: thickness,
          progress: progress,
          trackColor: context.semantic.subtleBorder.withValues(alpha: 0.4),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (centerTop != null)
                Text(
                  centerTop!,
                  style: context.text.labelMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              if (centerBottom != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    centerBottom!,
                    style: context.text.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)
                        .numeric,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.slices,
    required this.thickness,
    required this.progress,
    required this.trackColor,
  });

  final List<DonutSlice> slices;
  final double thickness;
  final double progress;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = (math.min(size.width, size.height) - thickness) / 2;
    final total = slices.fold<double>(0, (s, e) => s + e.value);
    if (total <= 0) return;

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..color = trackColor;
    canvas.drawCircle(center, radius, track);

    const gap = 0.018;
    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = (slice.value / total) * math.pi * 2 * progress;
      if (sweep <= 0) continue;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..strokeCap = slices.length == 1 ? StrokeCap.butt : StrokeCap.round
        ..color = slice.color;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start + gap,
        math.max(sweep - gap * 2, 0.001),
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.progress != progress ||
      old.slices != slices ||
      old.thickness != thickness;
}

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

/// A compact column chart with an optional dashed average line.
class BarTrendChart extends StatelessWidget {
  const BarTrendChart({
    super.key,
    required this.data,
    this.height = 150,
    this.averageLine = true,
    this.labelEvery = 1,
    this.progress = 1,
    this.valueFormatter,
  });

  final List<BarDatum> data;
  final double height;
  final bool averageLine;

  /// Draw every Nth label, so 30-day charts stay readable.
  final int labelEvery;
  final double progress;
  final String Function(double)? valueFormatter;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return SizedBox(height: height);
    final max = data.fold<double>(0, (m, d) => math.max(m, d.value));
    final avg = data.fold<double>(0, (s, d) => s + d.value) / data.length;
    final scheme = context.colors;

    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotWidth = constraints.maxWidth / data.length;
          final barWidth = math.min(22.0, math.max(4.0, slotWidth - 8));
          return Stack(
            children: [
              if (averageLine && avg > 0 && max > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 22 + (height - 22) * (avg / max) - 1,
                  child: CustomPaint(
                    painter: _DashedLinePainter(
                      color: context.semantic.subtleBorder,
                    ),
                    size: const Size(double.infinity, 1),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < data.length; i++)
                    Expanded(
                      child: _Bar(
                        datum: data[i],
                        max: max,
                        width: barWidth,
                        progress: progress,
                        showLabel: i % labelEvery == 0 || i == data.length - 1,
                        color: data[i].highlight
                            ? scheme.primary
                            : scheme.primary.withValues(alpha: 0.32),
                        tooltip: valueFormatter?.call(data[i].value),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.datum,
    required this.max,
    required this.width,
    required this.progress,
    required this.showLabel,
    required this.color,
    this.tooltip,
  });

  final BarDatum datum;
  final double max;
  final double width;
  final double progress;
  final bool showLabel;
  final Color color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final fraction = max <= 0 ? 0.0 : (datum.value / max) * progress;
    final bar = Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Expanded(
          child: FractionallySizedBox(
            alignment: Alignment.bottomCenter,
            heightFactor: fraction.clamp(0.0, 1.0) == 0
                ? 0.012
                : fraction.clamp(0.012, 1.0),
            child: Container(
              width: width,
              decoration: BoxDecoration(
                color: datum.value == 0 ? context.semantic.subtleBorder : color,
                borderRadius: BorderRadius.circular(width / 2.4),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 22,
          child: showLabel
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    datum.label,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: context.text.labelSmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                )
              : null,
        ),
      ],
    );
    if (tooltip == null) return bar;
    return Tooltip(
      message: '${datum.label} · $tooltip',
      waitDuration: const Duration(milliseconds: 300),
      child: bar,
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
    const dash = 5.0;
    const gap = 4.0;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + dash, 0), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter old) => old.color != color;
}

/// A thin horizontal meter used for category breakdowns and score parts.
class MeterBar extends StatelessWidget {
  const MeterBar({
    super.key,
    required this.fraction,
    required this.color,
    this.height = 8,
    this.background,
  });

  final double fraction;
  final Color color;
  final double height;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: fraction.clamp(0, 1),
        minHeight: height,
        backgroundColor:
            background ?? context.semantic.subtleBorder.withValues(alpha: 0.6),
        valueColor: AlwaysStoppedAnimation(color),
      ),
    );
  }
}

/// The semicircular gauge on the Insights tab.
class ScoreGauge extends StatelessWidget {
  const ScoreGauge({
    super.key,
    required this.value,
    required this.label,
    required this.color,
    this.progress = 1,
    this.size = 190,
  });

  final int value;
  final String label;
  final Color color;
  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.62,
      child: CustomPaint(
        painter: _GaugePainter(
          fraction: (value / 100) * progress,
          color: color,
          track: context.semantic.subtleBorder,
        ),
        child: Padding(
          padding: EdgeInsets.only(top: size * 0.18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$value',
                style: context.text.displaySmall
                    ?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                      height: 1,
                    )
                    .numeric,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: context.text.labelLarge?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.fraction,
    required this.color,
    required this.track,
  });

  final double fraction;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final radius = (size.width - stroke) / 2;
    final center = Offset(size.width / 2, size.height - stroke / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = track,
    );
    canvas.drawArc(
      rect,
      math.pi,
      math.pi * fraction.clamp(0, 1),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: math.pi,
          endAngle: math.pi * 2,
          colors: [color.withValues(alpha: 0.55), color],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.fraction != fraction || old.color != color;
}
