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

    final now = DateTime.now();
    final empty = state.expenses.isEmpty;

    return StatementPage(
      title: 'Insights',
      caption: context.monthLabel(now),
      barActions: [ExpenseVisibilityButton(state: state)],
      header: empty
          ? null
          : (context) => Padding(
              padding: const EdgeInsets.only(top: 22),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (context, t, _) => HealthScale(
                  value: score.value,
                  label: score.label,
                  progress: t,
                  size: 88,
                ),
              ),
            ),
      children: empty
          ? const [
              EmptyState(
                title: 'No opinions yet',
                message:
                    'Log a few expenses and this page fills up with an honest '
                    'read on your habits — where the money goes, what is '
                    'drifting, and what is worth changing.',
              ),
            ]
          : [
              SectionPair(
                first: StatementSection(
                  title: 'What makes up the score',
                  subtitle: engine.headline(),
                  child: Column(
                    children: [
                      for (final part in score.parts) _scorePart(context, part),
                    ],
                  ),
                ),
                second: StatementSection(
                  title: 'Six-month trend',
                  subtitle: 'What each month actually cost you',
                  child: _monthlyTrend(context, state),
                ),
              ),
              StatementSection(
                title: 'Spending patterns',
                subtitle: pluralize(insights.length, 'observation'),
                child: Column(
                  children: [
                    const Divider(),
                    for (final insight in insights)
                      InsightCard(insight: insight),
                  ],
                ),
              ),
              ?_movers(context, state, engine),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: pageGutter(context),
                  vertical: 24,
                ),
                child: Text(
                  'Every observation here is computed from your own entries — '
                  'no data leaves the device.',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
    );
  }

  Widget _scorePart(BuildContext context, ScorePart part) {
    final fraction = part.outOf == 0 ? 0.0 : part.earned / part.outOf;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(part.label, style: context.text.titleSmall)),
              Text(
                '${part.earned.round()} / ${part.outOf.round()}',
                style: ledgerAmountStyle(context),
              ),
            ],
          ),
          const SizedBox(height: 9),
          MeterBar(fraction: fraction, color: context.colors.onSurface),
          const SizedBox(height: 8),
          Text(
            part.detail,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _monthlyTrend(BuildContext context, AppState state) {
    final months = state.monthlyTotals(6);
    final max = months.fold<double>(0, (m, e) => e.value > m ? e.value : m);
    final average = months.isEmpty
        ? 0.0
        : months.fold<double>(0, (s, e) => s + e.value) / months.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FigureColumns(
          children: [
            StatTile(label: 'Average', value: context.expenseMoney(average)),
            StatTile(label: 'Peak', value: context.expenseMoney(max)),
          ],
        ),
        const SizedBox(height: 18),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => BarTrendChart(
            height: 180,
            progress: t,
            axisLabel: (v) => context.expensesHidden ? '—' : axisAmount(v),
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
      ],
    );
  }

  /// Category-by-category change against the same stretch of last month.
  Widget? _movers(BuildContext context, AppState state, InsightEngine engine) {
    final now = state.categoryTotals(engine.thisMonth);
    final then = state.categoryTotals(engine.lastMonthToDate);
    final rows = <({ExpenseCategory cat, double delta, double now})>[];
    for (final cat in ExpenseCategory.values) {
      final a = now[cat] ?? 0;
      final b = then[cat] ?? 0;
      if (a == 0 && b == 0) continue;
      rows.add((cat: cat, delta: a - b, now: a));
    }
    if (rows.isEmpty) return null;
    rows.sort((x, y) => y.delta.abs().compareTo(x.delta.abs()));

    return StatementSection(
      title: 'Category changes',
      subtitle: 'This month against the same days last month',
      divider: false,
      child: Column(
        children: [
          const LedgerHeading(left: 'Category', right: 'This month'),
          for (final row in rows.take(6))
            LedgerRow(
              leading: CategoryDot(category: row.cat, size: 9),
              title: row.cat.label,
              amount: context.expenseMoney(row.now),
              amountNote: row.delta == 0
                  ? 'no change'
                  : '${context.expenseMoney(row.delta.abs(), compact: true)} '
                        '${row.delta > 0 ? 'more' : 'less'}',
              amountNoteColor: row.delta == 0
                  ? null
                  : row.delta > 0
                  ? context.semantic.warning
                  : context.semantic.positive,
            ),
        ],
      ),
    );
  }
}
