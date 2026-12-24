# Hisabh

A personal expense book with a friends ledger and an opinion of its own.

- **Expenses** — log what you spend, categorised, searchable, month by month.
- **Friends** — a khata of who owes whom, as a ledger or a spreadsheet-style sheet.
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
  theme/app_theme.dart      Palette, type scale, light/dark themes, theme extensions
  ui/
    home_shell.dart         Bottom navigation
    dashboard_page.dart     Month total, ruled key figures, 14-day trend, top insights
    expenses_page.dart      Month list grouped by day, filters, search
    ledger_page.dart        Friend balances, sheet view, clipboard export
    friend_detail_page.dart One friend's history with a running balance
    insights_page.dart      Health score, six-month trend, all insights, movers
    settings_page.dart      Currency, budget, theme, backup, sample data
    expense_editor.dart     Add/edit an expense, including splitting it with friends
    ledger_editor.dart      Record a lend / borrow / repayment
    widgets/statement.dart  Shared page header, ledger rows, figures, tabs, empty states
    widgets/sheets.dart     Shared frame for forms, dialogs and option sheets
    widgets/chips.dart      Category, person and option chips
    widgets/charts.dart     Hand-drawn bar chart, 0-100 scale, category strip
```

## Look

Dark teal header, pale yellow canvas, thin rules. New screens should start from
`StatementPage` and new forms from `FormSheet`. Colours come from `ColorScheme`
plus the `SemanticColors` and `StatementStyle` theme extensions, not literals.

Four bundled typefaces, each with its OFL licence in `assets/fonts/`: Funnel
Display (titles, large figures), Geist (text and controls), Geist Mono (ledger
amounts, dates, chart ticks) and Newsreader Italic (short captions).

## How the money maths works

An expense stores the **full bill**. Any friend shares recorded on it are
subtracted, so `myShare` is what the expense actually cost you — that is the
number every chart and insight uses. Each share is written to that friend's
ledger as money they owe you, and it disappears again if you delete or edit the
expense.

Ledger entries are signed against "what this friend owes me": lending and
repaying them increases it, borrowing and being repaid decreases it. A friend's
balance is just the sum, so settling up is one closing entry.
