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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Salary'),
        actions: [SalaryVisibilityButton(state: state)],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'salary-fab',
        onPressed: () => showSalaryEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Record'),
        elevation: 0,
      ),
      body: timings.isEmpty
          ? EmptyState(
              icon: Icons.payments_rounded,
              title: 'No salary recorded',
              message:
                  'Add what you were paid each month and Hisabh will tell you '
                  'how late it was against your pay day.',
              action: FilledButton.icon(
                onPressed: () => showSalaryEditor(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Record a salary'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                _summary(context, state, timings),
                const SizedBox(height: 22),
                const SectionHeader(title: 'By month'),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final t in timings) ...[
                        if (t != timings.first)
                          const Divider(height: 1, indent: 16),
                        _row(context, state, t),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _summary(
    BuildContext context,
    AppState state,
    List<SalaryTiming> timings,
  ) {
    final late = timings.where((t) => t.isLate).toList();
    // Averaged over every month, not just the late ones, so a run of on-time
    // pay actually pulls the number down.
    final avgLate =
        timings.fold<int>(0, (sum, t) => sum + t.daysLate) / timings.length;
    final worst = timings.reduce((a, b) => a.daysLate >= b.daysLate ? a : b);

    return Row(
      children: [
        Expanded(
          child: StatTile(
            label: 'Late months',
            value: '${late.length} of ${timings.length}',
            caption: late.isEmpty ? 'Always on time' : 'Paid after due date',
            color: late.isEmpty
                ? context.semantic.positive
                : context.semantic.warning,
            icon: Icons.event_busy_rounded,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: StatTile(
            label: 'Average',
            value: '${avgLate > 0 ? '+' : ''}${avgLate.toStringAsFixed(1)} d',
            caption: worst.isLate
                ? 'Worst ${worst.label.toLowerCase()}'
                : 'Never late',
            color: avgLate > 0
                ? context.semantic.negative
                : context.semantic.positive,
            icon: Icons.timelapse_rounded,
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, AppState state, SalaryTiming t) {
    final semantic = context.semantic;
    final color = t.isLate
        ? semantic.negative
        : t.isEarly
        ? semantic.positive
        : semantic.info;

    return ListTile(
      onTap: () => showSalaryEditor(context, month: t.entry.forMonth),
      title: Text(context.monthLabel(t.entry.forMonth)),
      subtitle: Text(
        'Paid ${context.fullDate(t.entry.receivedOn)} · due '
        '${context.fullDate(t.expectedOn)}',
        style: context.text.bodySmall,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            context.salaryMoney(t.entry.amount),
            style: context.text.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700)
                .numeric,
          ),
          const SizedBox(height: 2),
          Text(
            t.label,
            style: context.text.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
