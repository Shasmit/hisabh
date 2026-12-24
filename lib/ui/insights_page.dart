import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../insights/insight_engine.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/amount_visibility_button.dart';
import 'widgets/charts.dart';
import 'widgets/common.dart';

/// The opinion tab: a score, the reasoning behind it, and every insight the
/// engine is confident enough to state.
class InsightsPage extends StatelessWidget {
  const InsightsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final engine = InsightEngine(state);
    final insights = engine.generate();
    final score = engine.healthScore();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Insights'),
        actions: [ExpenseVisibilityButton(state: state)],
      ),
      body: state.expenses.isEmpty
          ? const EmptyState(
              icon: Icons.psychology_alt_rounded,
              title: 'No opinions yet',
              message:
                  'Log a few expenses and this page fills up with an honest read '
                  'on your habits — where the money goes, what is drifting, and '
                  'what is worth changing.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                _scoreCard(context, score, engine),
                const SizedBox(height: 22),
                const SectionHeader(
                  title: 'Six-month trend',
                  subtitle: 'What each month actually cost you',
                ),
                _monthlyTrend(context, state),
                const SizedBox(height: 22),
                SectionHeader(
                  title: 'The read',
                  subtitle: pluralize(insights.length, 'observation'),
                ),
                for (final insight in insights)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InsightCard(insight: insight),
                  ),
                const SizedBox(height: 12),
                _movers(context, state, engine),
                const SizedBox(height: 24),
                Text(
                  'Every observation here is computed from your own entries — no '
                  'data leaves the device.',
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
    );
  }

  Widget _scoreCard(
    BuildContext context,
    HealthScore score,
    InsightEngine engine,
  ) {
    final color = switch (score.value) {
      >= 70 => context.semantic.positive,
      >= 50 => context.semantic.warning,
      _ => context.semantic.negative,
    };
    return AppCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        children: [
          Text(
            'Spending health',
            style: context.text.labelLarge?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => ScoreGauge(
              value: score.value,
              label: score.label,
              color: color,
              progress: t,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            engine.headline(),
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(height: 1.45),
          ),
          const Divider(height: 30),
          for (final part in score.parts)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _scorePart(context, part),
            ),
        ],
      ),
    );
  }

  Widget _scorePart(BuildContext context, ScorePart part) {
    final fraction = part.outOf == 0 ? 0.0 : part.earned / part.outOf;
    final color = fraction >= 0.8
        ? context.semantic.positive
        : fraction >= 0.5
        ? context.semantic.warning
        : context.semantic.negative;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(part.label, style: context.text.bodyMedium)),
            Text(
              '${part.earned.round()}/${part.outOf.round()}',
              style: context.text.labelMedium?.copyWith(color: color),
            ),
          ],
        ),
        const SizedBox(height: 5),
        MeterBar(fraction: fraction, color: color, height: 6),
        const SizedBox(height: 4),
        Text(
          part.detail,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _monthlyTrend(BuildContext context, AppState state) {
    final months = state.monthlyTotals(6);
    final max = months.fold<double>(0, (m, e) => e.value > m ? e.value : m);
    return AppCard(
      child: Column(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => BarTrendChart(
              height: 160,
              progress: t,
              valueFormatter: (v) => context.expenseMoney(v),
              data: [
                for (final m in months)
                  BarDatum(
                    label: context.shortMonth(m.key),
                    value: m.value,
                    highlight: m.value == max && max > 0,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Average ${context.expenseMoney(months.isEmpty ? 0 : months.fold<double>(0, (s, e) => s + e.value) / months.length)}',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              Text(
                'Peak ${context.expenseMoney(max)}',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Category-by-category change against the same stretch of last month.
  Widget _movers(BuildContext context, AppState state, InsightEngine engine) {
    if (engine.lastMonthToDate.isEmpty && engine.thisMonth.isEmpty) {
      return const SizedBox.shrink();
    }
    final now = state.categoryTotals(engine.thisMonth);
    final then = state.categoryTotals(engine.lastMonthToDate);
    final rows = <({ExpenseCategory cat, double delta, double now})>[];
    for (final cat in ExpenseCategory.values) {
      final a = now[cat] ?? 0;
      final b = then[cat] ?? 0;
      if (a == 0 && b == 0) continue;
      rows.add((cat: cat, delta: a - b, now: a));
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    rows.sort((x, y) => y.delta.abs().compareTo(x.delta.abs()));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Movers',
          subtitle: 'This month against the same days last month',
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              for (final row in rows.take(6))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      CategoryAvatar(category: row.cat, size: 32),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          row.cat.label,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyMedium,
                        ),
                      ),
                      Text(
                        context.expenseMoney(row.now),
                        style: context.text.bodyMedium?.numeric,
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 86,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: BalancePill(
                            text: row.delta == 0
                                ? '—'
                                : '${row.delta > 0 ? '+' : '−'}'
                                      '${context.expenseMoney(row.delta.abs(), compact: true)}',
                            positive: row.delta < 0,
                            neutral: row.delta == 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
