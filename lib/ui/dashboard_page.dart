import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../insights/insight_engine.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'detected_expenses_sheet.dart';
import 'expense_editor.dart';
import 'expenses_page.dart';
import 'salary_editor.dart';
import 'salary_page.dart';
import 'settings_page.dart';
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
    final now = DateTime.now();

    if (state.expenses.isEmpty &&
        state.friends.isEmpty &&
        state.salaries.isEmpty &&
        // Someone with bank alerts waiting is past the welcome screen: burying
        // the prompt behind it would hide the one thing they need to act on.
        state.smsPending.isEmpty) {
      return _firstRun(context);
    }

    final engine = InsightEngine(state);
    final count = engine.thisMonth.length;
    final spent = engine.spentThisMonth;

    return StatementPage(
      title: 'Overview',
      showTitle: false,
      leadingBar: const AppLogo(height: 25),
      barActions: [ExpenseVisibilityButton(state: state)],
      eyebrow:
          '${_greeting(now)} — ${formatWeekday(now)} ${context.fullDate(now)}',
      subheader: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.smsPending.isNotEmpty) _detectedPrompt(context, state),
          const SizedBox(height: 14),
          Text("You've spent", style: context.statement.caption),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: spent),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => MoneyFigure(
              context.expenseMoney(value),
              // Sized for where it lands, so it does not step as it counts.
              size: leadFigureSize(context.expenseMoney(spent)),
            ),
          ),
          Text(
            'in ${context.monthLabel(now)}, across '
            '${pluralize(count, 'expense')}.',
            style: context.statement.caption,
          ),
        ],
      ),
      action: PageAction(
        label: 'Add expense',
        onPressed: () => showExpenseEditor(context),
      ),
      header: (context) => Padding(
        padding: EdgeInsets.only(top: isWide(context) ? 0 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _budgetRow(context, state, spent),
            _friendsRow(context, state),
            ..._salaryRows(context, state, now),
          ],
        ),
      ),
      children: [
        SectionPair(
          first: StatementSection(
            title: 'Daily spending',
            subtitle: 'Last 14 days, dashed line is your average',
            child: _daily(context, state),
          ),
          second: StatementSection(
            title: 'Money health',
            action: TextButton(
              onPressed: onOpenInsights,
              child: const Text('All insights'),
            ),
            child: _health(context, state, engine),
          ),
        ),
        SectionPair(
          first: StatementSection(
            title: 'Recent expenses',
            action: TextButton(
              onPressed: onOpenExpenses,
              child: const Text('See all'),
            ),
            child: _recent(context, state),
          ),
          second: StatementSection(
            title: 'By category',
            subtitle: context.monthLabel(now),
            child: _categories(context, state, engine),
          ),
        ),
      ],
    );
  }

  Widget _firstRun(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.ink,
    body: OnInk(
      child: SafeArea(
        child: Builder(
          builder: (context) => ListView(
            padding: EdgeInsets.fromLTRB(
              pageGutter(context),
              18,
              pageGutter(context),
              32,
            ),
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: AppLogo(height: 28),
              ),
              const SizedBox(height: 72),
              const DisplayTitle('Welcome to Hisabh'),
              const SizedBox(height: 18),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Text(
                  'Log what you spend, keep track of what friends still have '
                  'of yours, and get a straight opinion on how the month is '
                  'going.',
                  style: context.text.bodyLarge?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () => showExpenseEditor(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add your first expense'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  String _greeting(DateTime now) => now.hour < 12
      ? 'Good morning'
      : now.hour < 17
      ? 'Good afternoon'
      : 'Good evening';

  /// Spends read out of bank alerts, waiting to be confirmed. Sits above the
  /// month's figures because it is the one thing on this screen that is asking
  /// the user for something rather than telling them.
  Widget _detectedPrompt(BuildContext context, AppState state) {
    final pending = state.smsPending;
    final total = pending.fold<double>(0, (sum, t) => sum + t.amount);
    return Container(
      decoration: BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: context.statement.strongLine),
        ),
      ),
      child: InkWell(
        onTap: () => showDetectedExpenses(pageContext(context)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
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
                        fontSize: 13,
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

  Widget _budgetRow(BuildContext context, AppState state, double spent) {
    final settings = state.settings;
    if (!settings.hasBudget) {
      return RuledFigure(
        label: 'Budget',
        note: 'Not set for this month',
        trailing: OutlinedButton(
          onPressed: () => showBudgetEditor(pageContext(context), state),
          child: const Text('Set budget'),
        ),
      );
    }
    final budget = settings.monthlyBudget;
    final over = spent > budget;
    return RuledFigure(
      label: over ? 'Over budget' : 'Budget left',
      note:
          '${(spent / budget * 100).round()}% of ${context.money(budget)} used',
      value: context.expenseMoney((budget - spent).abs()),
      // Colour would give away which side of the budget a hidden figure is on;
      // the label already says so in words when it is on show.
      valueColor: over && !context.expensesHidden
          ? context.semantic.negative
          : null,
    );
  }

  Widget _friendsRow(BuildContext context, AppState state) {
    final open = state.balances.where((b) => b.owesMe).length;
    final payable = state.totalPayable;
    return RuledFigure(
      label: 'Friends owe you',
      note: [
        open == 0 ? 'Nothing open' : pluralize(open, 'open balance'),
        if (payable > 0) '${context.money(payable)} to return',
      ].join(' · '),
      value: context.money(state.totalReceivable),
      onTap: onOpenLedger,
    );
  }

  /// This month's pay: whether it has landed, how it sat against the day it
  /// was due, and what is left of it.
  List<Widget> _salaryRows(BuildContext context, AppState state, DateTime now) {
    final entry = state.salaryForMonth(now);
    final semantic = context.semantic;
    void history() => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const SalaryPage()));

    if (entry == null) {
      final due = state.expectedPayDate(now);
      final overdue = DateTime.now().difference(due).inDays;
      return [
        RuledFigure(
          label: 'Salary',
          note: 'Not recorded yet',
          tag: StatusTag(
            overdue > 0
                ? 'Due ${context.date(due)}, ${pluralize(overdue, 'day')} ago'
                : 'Due ${context.date(due)}',
            color: overdue > 0
                ? semantic.warning
                : context.colors.onSurfaceVariant,
          ),
          trailing: OutlinedButton(
            onPressed: () => showSalaryEditor(pageContext(context), month: now),
            child: const Text('Record'),
          ),
          onTap: history,
        ),
      ];
    }

    final timing = state.timingOf(entry);
    final left = entry.amount - AppState.netTotal(state.expensesInMonth(now));
    return [
      RuledFigure(
        label: 'Salary',
        note: 'Paid ${context.fullDate(entry.receivedOn)}',
        tag: StatusTag(
          timing.label,
          color: timing.isLate
              ? semantic.negative
              : timing.isEarly
              ? semantic.positive
              : semantic.info,
        ),
        labelAction: SalaryVisibilityButton(state: state),
        value: context.salaryMoney(entry.amount),
        onTap: history,
      ),
      RuledFigure(
        label: 'Left of it',
        note: left < 0 && !context.payLeftHidden
            ? 'Spent more than came in'
            : 'After this month’s spending',
        value: context.payLeftMoney(left),
        // Colour would leak whether the month is underwater, so it goes
        // neutral along with the figure.
        valueColor: context.payLeftHidden || left >= 0
            ? null
            : semantic.negative,
      ),
    ];
  }

  Widget _daily(BuildContext context, AppState state) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final weekStart = today.subtract(Duration(days: now.weekday - 1));
    final daily = state.dailyTotals(14);
    final max = daily.fold<double>(0, (m, e) => e.value > m ? e.value : m);
    final data = [
      for (final entry in daily)
        BarDatum(
          label: '${context.calendar.dayOfMonth(entry.key)}',
          value: entry.value,
          highlight: entry.value == max && max > 0,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FigureColumns(
          children: [
            StatTile(
              label: 'Today',
              value: context.expenseMoney(
                AppState.netTotal(state.expensesBetween(today, tomorrow)),
              ),
            ),
            StatTile(
              label: 'This week',
              value: context.expenseMoney(
                AppState.netTotal(state.expensesBetween(weekStart, tomorrow)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => BarTrendChart(
            data: data,
            progress: t,
            labelEvery: 2,
            axisLabel: (v) => context.expensesHidden ? '—' : axisAmount(v),
            valueFormatter: (v) => context.expenseMoney(v),
          ),
        ),
      ],
    );
  }

  Widget _health(BuildContext context, AppState state, InsightEngine engine) {
    if (state.expenses.isEmpty) {
      return const EmptyState(
        padding: EdgeInsets.zero,
        title: 'No score yet',
        message:
            'Log a few expenses and an honest read on the month appears here.',
      );
    }
    final score = engine.healthScore();
    final insights = engine.generate().take(2).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) =>
              HealthScale(value: score.value, label: score.label, progress: t),
        ),
        const SizedBox(height: 18),
        Text(engine.headline(), style: context.text.bodyMedium),
        if (insights.isNotEmpty) ...[
          const SizedBox(height: 18),
          const Divider(),
          for (final insight in insights) InsightCard(insight: insight),
        ],
      ],
    );
  }

  Widget _recent(BuildContext context, AppState state) {
    final recent = state.expenses.take(5).toList();
    if (recent.isEmpty) {
      return const EmptyState(
        padding: EdgeInsets.zero,
        title: 'Nothing logged yet',
        message: 'What you spend shows up here, newest first.',
      );
    }
    return Column(
      children: [
        const LedgerHeading(left: 'Description', right: 'Amount'),
        for (final e in recent)
          ExpenseTile(expense: e, state: state, dense: true),
      ],
    );
  }

  Widget _categories(
    BuildContext context,
    AppState state,
    InsightEngine engine,
  ) {
    final totals = state.categoryTotals(engine.thisMonth).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (totals.isEmpty) {
      return const EmptyState(
        padding: EdgeInsets.zero,
        title: 'No spending this month',
        message: 'The breakdown fills in with the first expense.',
      );
    }
    final total = totals.fold<double>(0, (s, e) => s + e.value);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShareStrip(
          parts: [for (final e in totals) (color: e.key.color, value: e.value)],
        ),
        const SizedBox(height: 18),
        const LedgerHeading(left: 'Category', right: 'Amount'),
        for (final e in totals.take(6))
          LedgerRow(
            leading: CategoryDot(category: e.key, size: 9),
            title: e.key.label,
            amount: context.expenseMoney(e.value),
            amountNote: '${total == 0 ? 0 : (e.value / total * 100).round()}%',
          ),
        if (totals.length > 6)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              '+ ${pluralize(totals.length - 6, 'more category', 'more categories')}',
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
