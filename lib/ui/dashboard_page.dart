import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../insights/insight_engine.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'detected_expenses_sheet.dart';
import 'expense_editor.dart';
import 'expenses_page.dart';
import 'salary_editor.dart';
import 'salary_page.dart';
import 'widgets/amount_visibility_button.dart';
import 'widgets/app_logo.dart';
import 'widgets/charts.dart';
import 'widgets/common.dart';

/// The landing tab: where the month stands, at a glance.
class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.onOpenExpenses,
    required this.onOpenInsights,
    required this.onOpenLedger,
  });

  final VoidCallback onOpenExpenses;
  final VoidCallback onOpenInsights;
  final VoidCallback onOpenLedger;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final engine = InsightEngine(state);
    final now = DateTime.now();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child:
            state.expenses.isEmpty &&
                state.friends.isEmpty &&
                state.salaries.isEmpty &&
                // Someone with bank alerts waiting is past the welcome screen:
                // burying the prompt behind it would hide the one thing they
                // need to act on.
                state.smsPending.isEmpty
            ? _firstRun(context)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                children: [
                  _greeting(context, now),
                  const SizedBox(height: 14),
                  if (state.smsPending.isNotEmpty) ...[
                    _detectedPrompt(context, state),
                    const SizedBox(height: 14),
                  ],
                  _heroCard(context, state, engine),
                  const SizedBox(height: 14),
                  _statRow(context, state, engine),
                  const SizedBox(height: 22),
                  SectionHeader(
                    title: 'Salary',
                    subtitle: context.monthLabel(now),
                    action: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SalaryVisibilityButton(state: state),
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SalaryPage(),
                            ),
                          ),
                          child: const Text('History'),
                        ),
                      ],
                    ),
                  ),
                  _salaryCard(context, state, now),
                  const SizedBox(height: 22),
                  SectionHeader(
                    title: 'Last 14 days',
                    subtitle: 'Daily spending, dashed line is your average',
                  ),
                  _trendCard(context, state),
                  const SizedBox(height: 22),
                  SectionHeader(
                    title: 'Where it went',
                    subtitle: context.monthLabel(now),
                  ),
                  _categoryCard(context, state, engine),
                  const SizedBox(height: 22),
                  _topInsight(context, engine),
                  const SizedBox(height: 22),
                  SectionHeader(
                    title: 'Recent',
                    action: TextButton(
                      onPressed: onOpenExpenses,
                      child: const Text('See all'),
                    ),
                  ),
                  _recent(context, state),
                ],
              ),
      ),
      // Tabs live together in an IndexedStack, so every FAB needs its own
      // hero tag — the default tag is shared and collides.
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'dashboard-fab',
        onPressed: () => showExpenseEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add expense'),
        elevation: 0,
      ),
    );
  }

  /// Spends read out of bank alerts, waiting to be confirmed. Sits above the
  /// month's figures because it is the one thing on this screen that is asking
  /// the user for something rather than telling them.
  Widget _detectedPrompt(BuildContext context, AppState state) {
    final pending = state.smsPending;
    final total = pending.fold<double>(0, (sum, t) => sum + t.amount);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => showDetectedExpenses(context),
        child: AppCard(
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: context.colors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.sms_rounded,
                  size: 20,
                  color: context.colors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${pluralize(pending.length, 'spend')} found in your '
                      'bank alerts',
                      style: context.text.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${context.expenseMoney(total)} in total — review before '
                      'anything is added',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: context.colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _firstRun(BuildContext context) {
    return EmptyState(
      icon: Icons.account_balance_wallet_rounded,
      title: 'Welcome to Hisabh',
      message:
          'Log what you spend, keep track of what friends still have of '
          'yours, and get a straight opinion on how the month is going.',
      action: FilledButton.icon(
        onPressed: () => showExpenseEditor(context),
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('Add your first expense'),
      ),
    );
  }

  /// This month's pay: whether it has landed, and how it sat against the day
  /// it was due.
  Widget _salaryCard(BuildContext context, AppState state, DateTime now) {
    final entry = state.salaryForMonth(now);
    final semantic = context.semantic;

    if (entry == null) {
      final due = state.expectedPayDate(now);
      final overdue = DateTime.now().difference(due).inDays;
      return AppCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Not recorded yet', style: context.text.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    overdue > 0
                        ? 'Due ${context.fullDate(due)} — $overdue '
                              '${overdue == 1 ? 'day' : 'days'} ago'
                        : 'Due ${context.fullDate(due)}',
                    style: context.text.bodySmall?.copyWith(
                      color: overdue > 0
                          ? semantic.warning
                          : context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: () => showSalaryEditor(context, month: now),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Record'),
            ),
          ],
        ),
      );
    }

    final timing = state.timingOf(entry);
    final spent = AppState.netTotal(state.expensesInMonth(now));
    final left = entry.amount - spent;
    final color = timing.isLate
        ? semantic.negative
        : timing.isEarly
        ? semantic.positive
        : semantic.info;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.salaryMoney(entry.amount),
                      style: context.text.headlineSmall?.numeric,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Paid ${context.fullDate(entry.receivedOn)}',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: timing.isLate
                      ? semantic.negativeSurface
                      : timing.isEarly
                      ? semantic.positiveSurface
                      : semantic.infoSurface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  timing.label,
                  style: context.text.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _miniStat(context, 'Spent', context.expenseMoney(spent)),
              ),
              Expanded(
                child: _miniStat(
                  context,
                  'Left',
                  context.payLeftMoney(left),
                  // Colour would leak whether the month is underwater, so it
                  // goes neutral along with the figure.
                  color: context.payLeftHidden
                      ? null
                      : left < 0
                      ? semantic.negative
                      : semantic.positive,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStat(
    BuildContext context,
    String label,
    String value, {
    Color? color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.text.labelSmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: context.text.titleSmall
              ?.copyWith(fontWeight: FontWeight.w700, color: color)
              .numeric,
        ),
      ],
    );
  }

  Widget _greeting(BuildContext context, DateTime now) {
    final hour = now.hour;
    final part = hour < 12
        ? 'Good morning'
        : hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            part,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          const AppLogo(height: 30),
        ],
      ),
    );
  }

  Widget _heroCard(BuildContext context, AppState state, InsightEngine engine) {
    final settings = state.settings;
    final spent = engine.spentThisMonth;
    final budget = settings.monthlyBudget;
    final fraction = settings.hasBudget
        ? (spent / budget).clamp(0.0, 1.5)
        : 0.0;
    final over = settings.hasBudget && spent > budget;

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spent in ${context.shortMonth(DateTime.now())}',
                      style: context.text.labelLarge?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: spent),
                      duration: const Duration(milliseconds: 650),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => Text(
                        context.expenseMoney(value),
                        style: context.text.displaySmall?.numeric,
                      ),
                    ),
                  ],
                ),
              ),
              // The chip and the eye ride together, centred on each other:
              // the button keeps a full-size tap target, and letting the row
              // align them stops that box from sitting the icon low against
              // the shorter chip.
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (settings.hasBudget)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: over
                            ? context.semantic.negativeSurface
                            : context.semantic.positiveSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${(spent / budget * 100).round()}% of budget',
                        style: context.text.labelMedium?.copyWith(
                          color: over
                              ? context.semantic.negative
                              : context.semantic.positive,
                        ),
                      ),
                    ),
                  // Sits on the card carrying the figure it masks, so the
                  // switch is where you look when you want the number gone.
                  ExpenseVisibilityButton(state: state),
                ],
              ),
            ],
          ),
          if (settings.hasBudget) ...[
            const SizedBox(height: 16),
            MeterBar(
              fraction: fraction,
              height: 10,
              color: over
                  ? context.semantic.negative
                  : fraction > 0.8
                  ? context.semantic.warning
                  : context.colors.primary,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  over
                      ? '${context.expenseMoney(spent - budget)} over'
                      : '${context.expenseMoney(budget - spent)} left',
                  style: context.text.labelMedium?.numeric,
                ),
                const Spacer(),
                Text(
                  'of ${context.money(budget)}',
                  style: context.text.labelMedium
                      ?.copyWith(color: context.colors.onSurfaceVariant)
                      .numeric,
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.psychology_alt_rounded,
                  size: 19,
                  color: context.colors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    engine.headline(),
                    style: context.text.bodyMedium?.copyWith(height: 1.45),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statRow(BuildContext context, AppState state, InsightEngine engine) {
    final now = DateTime.now();
    final today = AppState.netTotal(
      state.expensesBetween(
        DateTime(now.year, now.month, now.day),
        DateTime(now.year, now.month, now.day + 1),
      ),
    );
    final weekStart = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    final week = AppState.netTotal(
      state.expensesBetween(
        weekStart,
        DateTime(now.year, now.month, now.day + 1),
      ),
    );

    return Row(
      children: [
        Expanded(
          child: StatTile(
            label: 'Today',
            value: context.expenseMoney(today),
            icon: Icons.today_rounded,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: StatTile(
            label: 'This week',
            value: context.expenseMoney(week),
            icon: Icons.date_range_rounded,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            onTap: onOpenLedger,
            child: StatTile(
              label: 'To collect',
              value: context.money(state.totalReceivable),
              color: context.semantic.positive,
              icon: Icons.groups_rounded,
            ),
          ),
        ),
      ],
    );
  }

  Widget _trendCard(BuildContext context, AppState state) {
    final daily = state.dailyTotals(14);
    final max = daily.fold<double>(0, (m, e) => e.value > m ? e.value : m);
    final data = [
      for (final entry in daily)
        BarDatum(
          label: '${entry.key.day}',
          value: entry.value,
          highlight: entry.value == max && max > 0,
        ),
    ];
    return AppCard(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => BarTrendChart(
          data: data,
          progress: t,
          labelEvery: 2,
          valueFormatter: (v) => context.expenseMoney(v),
        ),
      ),
    );
  }

  Widget _categoryCard(
    BuildContext context,
    AppState state,
    InsightEngine engine,
  ) {
    final totals = state.categoryTotals(engine.thisMonth).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (totals.isEmpty) {
      return const AppCard(child: Text('No spending recorded this month yet.'));
    }
    final total = totals.fold<double>(0, (s, e) => s + e.value);
    final top = totals.take(5).toList();

    return AppCard(
      child: Column(
        children: [
          Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutCubic,
                builder: (context, t, _) => DonutChart(
                  size: 132,
                  thickness: 18,
                  progress: t,
                  centerTop: 'Total',
                  centerBottom: context.expenseMoney(total, compact: true),
                  slices: [
                    for (final e in totals)
                      DonutSlice(
                        label: e.key.label,
                        value: e.value,
                        color: e.key.color,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    for (final entry in top)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _legendRow(context, entry, total),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (totals.length > 5)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '+ ${totals.length - 5} more categories',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _legendRow(
    BuildContext context,
    MapEntry<ExpenseCategory, double> entry,
    double total,
  ) {
    final share = total == 0 ? 0.0 : entry.value / total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: entry.key.color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                entry.key.label,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall,
              ),
            ),
            Text(
              '${(share * 100).round()}%',
              style: context.text.labelSmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              context.expenseMoney(entry.value, compact: true),
              style: context.text.labelMedium?.numeric,
            ),
          ],
        ),
        const SizedBox(height: 5),
        MeterBar(fraction: share, color: entry.key.color, height: 5),
      ],
    );
  }

  Widget _topInsight(BuildContext context, InsightEngine engine) {
    final insights = engine.generate();
    if (insights.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SectionHeader(
          title: 'What I make of it',
          action: TextButton(
            onPressed: onOpenInsights,
            child: const Text('All insights'),
          ),
        ),
        InsightCard(insight: insights.first),
        if (insights.length > 1) ...[
          const SizedBox(height: 10),
          InsightCard(insight: insights[1]),
        ],
      ],
    );
  }

  Widget _recent(BuildContext context, AppState state) {
    final recent = state.expenses.take(5).toList();
    if (recent.isEmpty) {
      return const AppCard(child: Text('Nothing logged yet.'));
    }
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < recent.length; i++) ...[
            ExpenseTile(expense: recent[i], state: state, dense: true),
            if (i != recent.length - 1) const Divider(height: 1, indent: 70),
          ],
        ],
      ),
    );
  }
}
