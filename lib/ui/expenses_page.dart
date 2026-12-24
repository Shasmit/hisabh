import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'expense_editor.dart';
import 'widgets/amount_visibility_button.dart';
import 'widgets/common.dart';
import 'widgets/confirm_sheet.dart';

/// Month-by-month list of everything spent, grouped by day.
class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  /// Any day inside the month being shown. Kept as a loose anchor rather than
  /// a month start so that switching calendars re-resolves it to whichever
  /// month now contains it, instead of stranding the view on a boundary that
  /// only made sense in the old calendar.
  DateTime _anchor = DateTime.now();
  ExpenseCategory? _category;
  String _query = '';
  bool _searching = false;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final cal = context.calendar;
    final month = cal.monthStart(_anchor);
    final isCurrentMonth = month == cal.monthStart(DateTime.now());
    final monthExpenses = state.expensesInMonth(month);
    final filtered = monthExpenses.where((e) {
      if (_category != null && e.category != _category) return false;
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return e.title.toLowerCase().contains(q) ||
          e.note.toLowerCase().contains(q) ||
          e.category.label.toLowerCase().contains(q);
    }).toList();

    final grouped = <DateTime, List<Expense>>{};
    for (final e in filtered) {
      final key = DateTime(e.date.year, e.date.month, e.date.day);
      grouped.putIfAbsent(key, () => []).add(e);
    }
    final days = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    final total = AppState.netTotal(monthExpenses);
    final shared = AppState.grossTotal(monthExpenses) - total;

    return StatementPage(
      title: 'Expenses',
      bar: _searching
          ? TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search expenses',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              onChanged: (v) => setState(() => _query = v),
            )
          : null,
      barActions: [
        ExpenseVisibilityButton(state: state),
        IconButton(
          tooltip: _searching ? 'Close search' : 'Search',
          onPressed: () => setState(() {
            _searching = !_searching;
            if (!_searching) _query = '';
          }),
          icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
        ),
      ],
      subheader: (context) => MonthStepper(
        label: context.monthLabel(month),
        onPrevious: () => setState(() => _anchor = cal.monthStep(month, -1)),
        onNext: isCurrentMonth
            ? null
            : () => setState(() => _anchor = cal.monthStep(month, 1)),
      ),
      action: PageAction(
        label: 'Add expense',
        onPressed: () => showExpenseEditor(context),
      ),
      header: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MoneyFigure(context.expenseMoney(total), size: 60),
          const SizedBox(height: 4),
          Text(
            shared > 0
                ? '${pluralize(monthExpenses.length, 'entry', 'entries')} · '
                      '${context.expenseMoney(shared)} more to come back from friends'
                : pluralize(monthExpenses.length, 'entry', 'entries'),
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
      children: [
        _categoryBar(context, state, monthExpenses),
        if (days.isEmpty)
          monthExpenses.isEmpty
              ? EmptyState(
                  title: 'Nothing logged in ${context.monthLabel(month)}',
                  message:
                      'Add the first one above. Two weeks of honest logging '
                      'is enough to see real patterns.',
                )
              : const EmptyState(
                  title: 'No matches',
                  message: 'Try a different search or category filter.',
                )
        else
          for (final day in days)
            _daySection(
              context,
              state,
              day,
              grouped[day]!..sort((a, b) => b.date.compareTo(a.date)),
            ),
      ],
    );
  }

  Widget _categoryBar(
    BuildContext context,
    AppState state,
    List<Expense> monthExpenses,
  ) {
    final used =
        state
            .categoryTotals(monthExpenses)
            .entries
            .where((e) => e.value > 0)
            .toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    if (used.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: UnderlineTabs<ExpenseCategory?>(
        padding: EdgeInsets.symmetric(horizontal: pageGutter(context)),
        items: [
          (value: null, label: 'All'),
          for (final e in used) (value: e.key, label: e.key.label),
        ],
        selected: _category,
        onSelected: (c) =>
            setState(() => _category = _category == c ? null : c),
      ),
    );
  }

  Widget _daySection(
    BuildContext context,
    AppState state,
    DateTime day,
    List<Expense> items,
  ) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        pageGutter(context),
        24,
        pageGutter(context),
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LedgerHeading.total(
            left: context.friendly(day),
            total: context.expenseMoney(AppState.netTotal(items)),
          ),
          for (final e in items) ExpenseTile(expense: e, state: state),
        ],
      ),
    );
  }
}

/// One expense row. Swipe to delete (confirmed, with undo), tap to edit.
class ExpenseTile extends StatelessWidget {
  const ExpenseTile({
    super.key,
    required this.expense,
    required this.state,
    this.dense = false,
  });

  final Expense expense;
  final AppState state;
  final bool dense;

  /// Slide-to-delete is easy to trigger by accident, and deleting a shared
  /// expense also clears what friends owed on it — worth a beat to confirm,
  /// and worth showing the row itself so there is no doubt which one it is.
  Future<bool> _confirmDelete(BuildContext context) => showConfirmSheet(
    context,
    title: 'Delete this expense?',
    message: expense.isShared
        ? 'The ${pluralize(expense.splits.length, 'share')} coming back to '
              'you on it will be cleared from the khata too. This cannot be '
              'undone once the undo prompt goes.'
        : 'It will be removed from this month\'s totals.',
    preview: ConfirmPreview(
      title: expense.title,
      detail: '${expense.category.label} · ${context.friendly(expense.date)}',
      amount: context.expenseMoney(expense.amount),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final friends = expense.splits
        .map((s) => state.friendById(s.friendId)?.name)
        .whereType<String>()
        .toList();

    return Dismissible(
      key: ValueKey(expense.id),
      direction: DismissDirection.endToStart,
      background: const DeleteBackground(),
      confirmDismiss: (_) => _confirmDelete(context),
      onDismissed: (_) async {
        final removed = expense;
        await state.deleteExpense(expense.id);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Deleted "${removed.title}"'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => state.addExpense(
                  title: removed.title,
                  amount: removed.amount,
                  category: removed.category,
                  date: removed.date,
                  note: removed.note,
                  method: removed.method,
                  splits: removed.splits,
                ),
              ),
            ),
          );
      },
      child: LedgerRow(
        onTap: () => showExpenseEditor(context, existing: expense),
        title: expense.title,
        metaLeading: CategoryDot(category: expense.category),
        meta: [
          if (dense) context.friendly(expense.date),
          expense.category.label,
          if (friends.isNotEmpty) 'split with ${friends.join(', ')}',
          if (expense.note.isNotEmpty && friends.isEmpty) expense.note,
        ].join(' · '),
        amount: context.expenseMoney(expense.myShare),
        amountNote: expense.isShared
            ? 'of ${context.expenseMoney(expense.amount)}'
            : null,
      ),
    );
  }
}
