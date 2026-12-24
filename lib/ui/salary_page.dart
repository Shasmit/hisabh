import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'salary_editor.dart';
import 'widgets/common.dart';
import 'widgets/amount_visibility_button.dart';

/// Every month's pay, and how close each one landed to its due date.
class SalaryPage extends StatelessWidget {
  const SalaryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final timings = state.salaryTimings;

    return StatementPage(
      title: 'Salary',
      caption: 'Due on day ${state.settings.expectedPayDay} of the month.',
      barActions: [SalaryVisibilityButton(state: state)],
      action: PageAction(
        label: timings.isEmpty ? 'Record a salary' : 'Record',
        onPressed: () => showSalaryEditor(context),
      ),
      header: timings.isEmpty
          ? null
          : (context) => Padding(
              padding: const EdgeInsets.only(top: 24),
              child: _summary(context, timings),
            ),
      children: [
        if (timings.isEmpty)
          const EmptyState(
            title: 'No salary recorded',
            message:
                'Add what you were paid each month and Hisabh will tell you '
                'how late it was against your pay day.',
          )
        else
          StatementSection(
            title: 'By month',
            divider: false,
            child: Column(
              children: [
                const LedgerHeading(left: 'Month', right: 'Amount'),
                for (final t in timings) _row(context, t),
              ],
            ),
          ),
      ],
    );
  }

  Widget _summary(BuildContext context, List<SalaryTiming> timings) {
    final late = timings.where((t) => t.isLate).toList();
    // Averaged over every month, not just the late ones, so a run of on-time
    // pay actually pulls the number down.
    final avgLate =
        timings.fold<int>(0, (sum, t) => sum + t.daysLate) / timings.length;
    final worst = timings.reduce((a, b) => a.daysLate >= b.daysLate ? a : b);

    return FigureColumns(
      children: [
        StatTile(
          label: 'Late months',
          value: '${late.length} of ${timings.length}',
          caption: late.isEmpty ? 'Always on time' : 'Paid after due date',
          color: late.isEmpty
              ? context.semantic.positive
              : context.semantic.warning,
        ),
        StatTile(
          label: 'Average',
          value: '${avgLate > 0 ? '+' : ''}${avgLate.toStringAsFixed(1)} days',
          caption: worst.isLate
              ? 'Worst ${worst.label.toLowerCase()}'
              : 'Never late',
          color: avgLate > 0
              ? context.semantic.negative
              : context.semantic.positive,
        ),
      ],
    );
  }

  Widget _row(BuildContext context, SalaryTiming t) {
    final semantic = context.semantic;
    return LedgerRow(
      onTap: () => showSalaryEditor(context, month: t.entry.forMonth),
      title: context.monthLabel(t.entry.forMonth),
      meta:
          'Paid ${context.date(t.entry.receivedOn)} · due '
          '${context.date(t.expectedOn)}',
      amount: context.salaryMoney(t.entry.amount),
      amountNote: t.label,
      amountNoteColor: t.isLate
          ? semantic.negative
          : t.isEarly
          ? semantic.positive
          : semantic.info,
    );
  }
}
