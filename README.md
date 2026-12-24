# Hisabh

A personal expense book with a friends ledger and an opinion of its own.

- **Expenses** — log what you spend, categorised, searchable, month by month.
- **Friends** — a khata of who owes whom, as cards or a spreadsheet-style sheet.
- **Insights** — a rule-based read on your habits: pace against budget, category
  concentration, small leaks, recurring charges, and a 0-100 health score.

Everything is stored locally on the device (`shared_preferences`); nothing leaves it.

## Run

```bash
flutter run
```

```bash
flutter test
```

## Structure

```
lib/
  models/models.dart        Expense, ExpenseSplit, Friend, LedgerEntry, categories
  data/
    app_state.dart          ChangeNotifier holding all state + queries; AppScope
    store.dart              JSON persistence in shared_preferences
    settings.dart           Currency, monthly budget, theme
  insights/insight_engine.dart   Every opinion the app forms, plus the health score
  theme/app_theme.dart      Material 3 light/dark + semantic colours
  ui/
    home_shell.dart         Bottom navigation
    dashboard_page.dart     Month total, budget meter, 14-day trend, donut, top insights
    expenses_page.dart      Month list grouped by day, filters, search
    ledger_page.dart        Friend balances, sheet view, clipboard export
    friend_detail_page.dart One friend's history with a running balance
    insights_page.dart      Health score, six-month trend, all insights, movers
    settings_page.dart      Currency, budget, theme, backup, sample data
    expense_editor.dart     Add/edit an expense, including splitting it with friends
    ledger_editor.dart      Record a lend / borrow / repayment
    widgets/                Hand-drawn donut, bar and gauge charts; shared cards
```

## How the money maths works

An expense stores the **full bill**. Any friend shares recorded on it are
subtracted, so `myShare` is what the expense actually cost you — that is the
number every chart and insight uses. Each share is written to that friend's
ledger as money they owe you, and it disappears again if you delete or edit the
expense.

Ledger entries are signed against "what this friend owes me": lending and
repaying them increases it, borrowing and being repaid decreases it. A friend's
balance is just the sum, so settling up is one closing entry.
