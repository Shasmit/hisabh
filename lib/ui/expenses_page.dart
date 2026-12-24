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

    return Scaffold(
      appBar: AppBar(
        title: _searching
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
            : const Text('Expenses'),
        actions: [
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
      ),
      // Tabs live together in an IndexedStack, so every FAB needs its own
      // hero tag — the default tag is shared and collides.
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'expenses-fab',
        onPressed: () => showExpenseEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Expense'),
        elevation: 0,
      ),
      body: Column(
        children: [
          _monthBar(context, monthExpenses, month, isCurrentMonth),
          _categoryBar(state, monthExpenses),
          const SizedBox(height: 4),
          Expanded(
            child: days.isEmpty
                ? EmptyState(
                    icon: Icons.receipt_long_rounded,
                    title: monthExpenses.isEmpty
                        ? 'Nothing logged in ${context.monthLabel(month)}'
                        : 'No matches',
                    message: monthExpenses.isEmpty
                        ? 'Tap the button below to add the first one. Two weeks '
                              'of honest logging is enough to see real patterns.'
                        : 'Try a different search or category filter.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
                    itemCount: days.length,
                    itemBuilder: (context, i) {
                      final day = days[i];
                      final items = grouped[day]!
                        ..sort((a, b) => b.date.compareTo(a.date));
                      return _daySection(context, state, day, items);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _monthBar(
    BuildContext context,
    List<Expense> monthExpenses,
    DateTime month,
    bool isCurrentMonth,
  ) {
    final total = AppState.netTotal(monthExpenses);
    final gross = AppState.grossTotal(monthExpenses);
    final shared = gross - total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => setState(
                    () => _anchor = context.calendar.monthStep(month, -1),
                  ),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    context.monthLabel(month),
                    textAlign: TextAlign.center,
                    style: context.text.titleMedium,
                  ),
                ),
                IconButton(
                  onPressed: isCurrentMonth
                      ? null
                      : () => setState(
                          () => _anchor = context.calendar.monthStep(month, 1),
                        ),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            Text(
              context.expenseMoney(total),
              style: context.text.displaySmall?.numeric,
            ),
            const SizedBox(height: 6),
            Text(
              shared > 0
                  ? '${pluralize(monthExpenses.length, 'entry', 'entries')} · '
                        '${context.expenseMoney(shared)} of it recoverable from friends'
                  : pluralize(monthExpenses.length, 'entry', 'entries'),
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryBar(AppState state, List<Expense> monthExpenses) {
    final used =
        state
            .categoryTotals(monthExpenses)
            .entries
            .where((e) => e.value > 0)
            .toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    if (used.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              selected: _category == null,
              onSelected: (_) => setState(() => _category = null),
              label: const Text('All'),
              showCheckmark: false,
            ),
          ),
          for (final entry in used)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                selected: _category == entry.key,
                onSelected: (_) => setState(
                  () => _category = _category == entry.key ? null : entry.key,
                ),
                avatar: Icon(entry.key.icon, size: 15, color: entry.key.color),
                label: Text(entry.key.label),
                selectedColor: entry.key.color.withValues(alpha: 0.16),
                showCheckmark: false,
              ),
            ),
        ],
      ),
    );
  }

  Widget _daySection(
    BuildContext context,
    AppState state,
    DateTime day,
    List<Expense> items,
  ) {
    final dayTotal = AppState.netTotal(items);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 14, 6, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.friendly(day),
                  style: context.text.labelLarge?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                context.expenseMoney(dayTotal),
                style: context.text.labelLarge
                    ?.copyWith(color: context.colors.onSurfaceVariant)
                    .numeric,
              ),
            ],
          ),
        ),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                ExpenseTile(expense: items[i], state: state),
                if (i != items.length - 1) const Divider(height: 1, indent: 70),
              ],
            ],
          ),
        ),
      ],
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
    preview: Row(
      children: [
        CategoryAvatar(category: expense.category),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                expense.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.titleSmall,
              ),
              const SizedBox(height: 1),
              Text(
                '${expense.category.label} · ${context.friendly(expense.date)}',
                style: context.text.labelSmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          context.expenseMoney(expense.amount),
          style: context.text.titleSmall
              ?.copyWith(fontWeight: FontWeight.w700)
              .numeric,
        ),
      ],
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
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: context.semantic.negativeSurface,
        child: Icon(
          Icons.delete_outline_rounded,
          color: context.semantic.negative,
        ),
      ),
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
      child: ListTile(
        onTap: () => showExpenseEditor(context, existing: expense),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CategoryAvatar(category: expense.category),
        title: Text(
          expense.title,
          style: context.text.bodyLarge,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          [
            expense.category.label,
            if (dense) context.friendly(expense.date),
            if (friends.isNotEmpty) 'split with ${friends.join(', ')}',
            if (expense.note.isNotEmpty && friends.isEmpty) expense.note,
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              context.expenseMoney(expense.myShare),
              style: context.text.titleSmall?.numeric,
            ),
            if (expense.isShared)
              Text(
                'of ${context.expenseMoney(expense.amount)}',
                style: context.text.labelSmall
                    ?.copyWith(color: context.colors.onSurfaceVariant)
                    .numeric,
              ),
          ],
        ),
      ),
    );
  }
}
