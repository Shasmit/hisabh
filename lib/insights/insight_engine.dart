import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../utils/calendar.dart';
import '../utils/formatters.dart';

/// How strongly an insight should read.
enum InsightTone { good, neutral, watch, alert }

class Insight {
  const Insight({
    required this.id,
    required this.title,
    required this.body,
    required this.tone,
    required this.icon,
    this.priority = 50,
    this.metric,
  });

  final String id;
  final String title;

  /// The actual opinion — a full sentence or two, with the numbers in it.
  final String body;
  final InsightTone tone;
  final IconData icon;

  /// Higher shows first.
  final int priority;

  /// Optional short figure rendered on the right of the card.
  final String? metric;
}

/// A 0-100 read on how the month is going, with the pieces that made it.
class HealthScore {
  const HealthScore({required this.value, required this.parts});

  final int value;
  final List<ScorePart> parts;

  String get label => switch (value) {
    >= 85 => 'Excellent',
    >= 70 => 'Healthy',
    >= 55 => 'Okay',
    >= 40 => 'Strained',
    _ => 'Needs work',
  };
}

class ScorePart {
  const ScorePart({
    required this.label,
    required this.earned,
    required this.outOf,
    required this.detail,
  });

  final String label;
  final double earned;
  final double outOf;
  final String detail;
}

/// Turns raw spending into plain-language opinions.
///
/// Everything here is deterministic and rule-based: each check looks at one
/// slice of the data, and only fires when it has enough of it to be fair.
class InsightEngine {
  InsightEngine(this.state) {
    final now = DateTime.now();
    cal = state.settings.calendar;
    // Every boundary below follows the user's calendar, so in Nepali mode the
    // budget and the comparisons run Bhadra-to-Bhadra, not August-to-August.
    monthStart = cal.monthStart(now);
    nextMonthStart = cal.monthStep(monthStart, 1);
    daysInMonth = nextMonthStart.difference(monthStart).inDays;
    dayOfMonth = cal.dayOfMonth(now);
    thisMonth = state.expensesInMonth(now);
    lastMonth = state.expensesInMonth(cal.monthStep(now, -1));
    // Same stretch of last month, so a comparison mid-month is like-for-like.
    lastMonthToDate = lastMonth
        .where((e) => cal.dayOfMonth(e.date) <= dayOfMonth)
        .toList();
    spentThisMonth = AppState.netTotal(thisMonth);
    spentLastMonth = AppState.netTotal(lastMonth);
    spentLastMonthToDate = AppState.netTotal(lastMonthToDate);
  }

  final AppState state;

  late final AppCalendar cal;
  late final DateTime monthStart;
  late final DateTime nextMonthStart;
  late final int daysInMonth;
  late final int dayOfMonth;
  late final List<Expense> thisMonth;
  late final List<Expense> lastMonth;
  late final List<Expense> lastMonthToDate;
  late final double spentThisMonth;
  late final double spentLastMonth;
  late final double spentLastMonthToDate;

  String get _sym => state.settings.currencySymbol;

  /// Insight prose quotes figures constantly, so it has to respect the
  /// hide-amounts switch too — masking the totals on the dashboard while the
  /// card right under them reads "Rs 42,300 spent so far" would defeat it.
  String _m(double v) => state.settings.expensesHidden
      ? kHiddenAmount
      : formatMoney(v, symbol: _sym);

  /// Spend at the current pace, extrapolated to the end of the month.
  double get projectedMonthEnd =>
      dayOfMonth == 0 ? 0 : spentThisMonth / dayOfMonth * daysInMonth;

  double get dailyPace => dayOfMonth == 0 ? 0 : spentThisMonth / dayOfMonth;

  /// Categories a person can realistically dial down in a month.
  static const _discretionary = {
    ExpenseCategory.food,
    ExpenseCategory.entertainment,
    ExpenseCategory.shopping,
    ExpenseCategory.travel,
    ExpenseCategory.gifts,
  };

  static const _fixed = {
    ExpenseCategory.rent,
    ExpenseCategory.bills,
    ExpenseCategory.health,
    ExpenseCategory.education,
  };

  double get discretionaryThisMonth => AppState.netTotal(
    thisMonth.where((e) => _discretionary.contains(e.category)),
  );

  double get fixedThisMonth =>
      AppState.netTotal(thisMonth.where((e) => _fixed.contains(e.category)));

  /// The single best line to put at the top of the dashboard.
  String headline() {
    if (state.expenses.isEmpty) {
      return 'Add your first expense and I will start reading your habits.';
    }
    if (thisMonth.isEmpty) {
      return 'Nothing logged this month yet — a clean slate for ${formatMonth(monthStart, cal)}.';
    }
    final s = state.settings;
    if (s.hasBudget) {
      final expected = s.monthlyBudget / daysInMonth * dayOfMonth;
      final diff = spentThisMonth - expected;
      final pct = (diff.abs() / (expected == 0 ? 1 : expected)) * 100;
      if (diff > 0 && pct >= 8) {
        return 'You are ${_m(diff)} ahead of budget pace — at this rate ${formatMonth(monthStart, cal)} ends near ${_m(projectedMonthEnd)}.';
      }
      if (diff < 0 && pct >= 8) {
        return 'Nicely under pace: ${_m(diff.abs())} below where the budget expects you on day $dayOfMonth.';
      }
      return 'You are tracking almost exactly on budget — ${_m(spentThisMonth)} spent of ${_m(s.monthlyBudget)}.';
    }
    if (spentLastMonthToDate > 0) {
      final change =
          (spentThisMonth - spentLastMonthToDate) / spentLastMonthToDate * 100;
      if (change > 10) {
        return 'You are spending ${change.round()}% more than the same point last month.';
      }
      if (change < -10) {
        return 'You are ${change.abs().round()}% lighter than the same point last month. Keep it there.';
      }
    }
    return '${_m(spentThisMonth)} spent so far in ${formatMonth(monthStart, cal)}, about ${_m(dailyPace)} a day.';
  }

  /// Salary timing, and what is left of it once the month's spending is out.
  ///
  /// Both checks stay quiet until there is pay recorded — an empty salary log
  /// is not the same as being paid nothing, and guessing between the two would
  /// put a wrong number in front of the user.
  List<Insight> _salaryInsights() {
    final out = <Insight>[];
    final thisMonthPay = state.salaryForMonth(monthStart);

    if (thisMonthPay != null) {
      final timing = state.timingOf(thisMonthPay);
      if (timing.isLate) {
        out.add(
          Insight(
            id: 'salary-late',
            title:
                '${formatMonth(monthStart, cal)} pay was ${timing.label.toLowerCase()}',
            body:
                'It was due ${formatFullDate(timing.expectedOn, cal)} and '
                'arrived ${formatFullDate(thisMonthPay.receivedOn, cal)}. If '
                'bills fall due in that gap, moving them a few days later is '
                'cheaper than covering them on credit.',
            tone: InsightTone.watch,
            icon: Icons.schedule_rounded,
            priority: 72,
            metric: timing.label,
          ),
        );
      }

      final goal = state.settings.savingsGoalPercent;
      // This one spells the salary out in its body, so it stays off while the
      // user has salary hidden — masking the card but printing the figure two
      // cards down would defeat the switch.
      final hidden = state.settings.salaryHidden;
      if (!hidden && goal > 0 && thisMonthPay.amount > 0) {
        final kept = thisMonthPay.amount - spentThisMonth;
        final keptPercent = kept / thisMonthPay.amount * 100;
        final target = thisMonthPay.amount * goal / 100;
        final onTrack = keptPercent >= goal;
        out.add(
          Insight(
            id: 'savings-goal',
            title: onTrack
                ? 'Savings goal on track'
                : 'Behind your ${goal.round()}% savings goal',
            body: onTrack
                ? 'You have kept ${_m(kept)} of ${_m(thisMonthPay.amount)}, '
                      '${keptPercent.round()}% against a ${goal.round()}% '
                      'target. Holding this to month end clears it.'
                : 'You have kept ${_m(kept)} of ${_m(thisMonthPay.amount)}, '
                      '${keptPercent.round()}% against a ${goal.round()}% '
                      'target. Getting there means ending the month '
                      '${_m(target - kept)} lighter than the current pace.',
            tone: onTrack ? InsightTone.good : InsightTone.watch,
            icon: Icons.savings_rounded,
            priority: onTrack ? 55 : 74,
            metric: '${keptPercent.round()}%',
          ),
        );
      }
    }

    // A repeated pattern says more than any single month.
    final timings = state.salaryTimings;
    if (timings.length >= 3) {
      final late = timings.where((t) => t.isLate).length;
      if (late * 2 > timings.length) {
        final avg =
            timings.fold<int>(0, (sum, t) => sum + t.daysLate) / timings.length;
        out.add(
          Insight(
            id: 'salary-often-late',
            title: 'Pay is usually late',
            body:
                '$late of the last ${timings.length} months arrived after your '
                'pay day, averaging ${avg.toStringAsFixed(1)} days. Budgeting '
                'from the date it actually lands, rather than the date it is '
                'due, removes the squeeze at the start of each month.',
            tone: InsightTone.watch,
            icon: Icons.event_repeat_rounded,
            priority: 60,
            metric: '$late/${timings.length}',
          ),
        );
      }
    }
    return out;
  }

  /// Every opinion worth showing, strongest first.
  List<Insight> generate() {
    final out = <Insight>[
      ..._budgetInsights(),
      ..._trendInsights(),
      ..._categoryInsights(),
      ..._habitInsights(),
      ..._ledgerInsights(),
      ..._salaryInsights(),
    ];
    if (state.expenses.length < 5) {
      out.add(
        const Insight(
          id: 'more-data',
          title: 'Still warming up',
          body:
              'With a handful more entries the comparisons get sharper — a couple '
              'of weeks of honest logging is usually enough to see real patterns.',
          tone: InsightTone.neutral,
          icon: Icons.auto_graph_rounded,
          priority: 5,
        ),
      );
    }
    out.sort((a, b) => b.priority.compareTo(a.priority));
    return out;
  }

  // ---------------------------------------------------------------------------
  // Budget & pace
  // ---------------------------------------------------------------------------

  List<Insight> _budgetInsights() {
    final s = state.settings;
    if (!s.hasBudget || thisMonth.isEmpty) return const [];
    final budget = s.monthlyBudget;
    final expected = budget / daysInMonth * dayOfMonth;
    final projected = projectedMonthEnd;
    final left = budget - spentThisMonth;
    final daysLeft = (daysInMonth - dayOfMonth).clamp(0, daysInMonth);
    final perDayLeft = daysLeft == 0 ? left : left / daysLeft;

    if (spentThisMonth > budget) {
      return [
        Insight(
          id: 'over-budget',
          title: 'Over budget with $daysLeft days to go',
          body:
              'You have spent ${_m(spentThisMonth)} against a ${_m(budget)} budget. '
              'The overspend is ${_m(spentThisMonth - budget)}. Freezing '
              'discretionary categories for the rest of the month is the only '
              'lever left that works this cycle.',
          tone: InsightTone.alert,
          icon: Icons.error_outline_rounded,
          priority: 100,
          metric: '${(spentThisMonth / budget * 100).round()}%',
        ),
      ];
    }
    if (projected > budget * 1.05) {
      return [
        Insight(
          id: 'pace-hot',
          title: 'Your pace overshoots the budget',
          body:
              'At ${_m(dailyPace)} a day you land near ${_m(projected)}, about '
              '${_m(projected - budget)} over. To finish on budget you have '
              '${_m(left)} for $daysLeft days — roughly ${_m(perDayLeft)} a day.',
          tone: InsightTone.watch,
          icon: Icons.speed_rounded,
          priority: 92,
          metric: _m(perDayLeft),
        ),
      ];
    }
    if (spentThisMonth < expected * 0.9 && dayOfMonth >= 7) {
      return [
        Insight(
          id: 'pace-cool',
          title: 'Comfortably under pace',
          body:
              'By day $dayOfMonth the budget expects ${_m(expected)}; you are at '
              '${_m(spentThisMonth)}. If the rest of the month behaves you '
              'finish around ${_m(projected)} and keep ${_m(budget - projected)}.',
          tone: InsightTone.good,
          icon: Icons.trending_down_rounded,
          priority: 70,
          metric: _m(budget - projected),
        ),
      ];
    }
    return [
      Insight(
        id: 'pace-ok',
        title: 'On budget, on pace',
        body:
            '${_m(spentThisMonth)} of ${_m(budget)} used on day $dayOfMonth. '
            'You have ${_m(left)} left, which is ${_m(perDayLeft)} a day for the '
            'remaining $daysLeft.',
        tone: InsightTone.good,
        icon: Icons.check_circle_outline_rounded,
        priority: 60,
        metric: '${(spentThisMonth / budget * 100).round()}%',
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Month-over-month
  // ---------------------------------------------------------------------------

  List<Insight> _trendInsights() {
    if (spentLastMonthToDate < 1 || thisMonth.isEmpty) return const [];
    final change = (spentThisMonth - spentLastMonthToDate);
    final pct = change / spentLastMonthToDate * 100;
    if (pct.abs() < 8) {
      return [
        Insight(
          id: 'trend-flat',
          title: 'Steady month over month',
          body:
              'Day-for-day you are within ${pct.abs().round()}% of last month '
              '(${_m(spentThisMonth)} vs ${_m(spentLastMonthToDate)}). Predictable '
              'spending is the easiest kind to budget against.',
          tone: InsightTone.good,
          icon: Icons.horizontal_rule_rounded,
          priority: 45,
          metric: '${pct >= 0 ? '+' : ''}${pct.round()}%',
        ),
      ];
    }
    final worse = pct > 0;
    return [
      Insight(
        id: 'trend-shift',
        title: worse
            ? 'Up ${pct.round()}% on last month'
            : 'Down ${pct.abs().round()}% on last month',
        body: worse
            ? 'Through day $dayOfMonth you are ${_m(change)} heavier than the same '
                  'stretch of ${formatMonth(cal.monthStep(monthStart, -1), cal)}. '
                  '${_biggestCategoryShift() ?? 'Worth a look at where the extra went.'}'
            : 'Through day $dayOfMonth you are ${_m(change.abs())} lighter than the '
                  'same stretch of last month. '
                  '${_biggestCategoryShift() ?? 'Whatever you changed, it is working.'}',
        tone: worse ? InsightTone.watch : InsightTone.good,
        icon: worse ? Icons.trending_up_rounded : Icons.trending_down_rounded,
        priority: worse ? 88 : 66,
        metric: '${pct >= 0 ? '+' : ''}${pct.round()}%',
      ),
    ];
  }

  /// "Food alone is up Rs 3,200." — the one category that moved the most.
  String? _biggestCategoryShift() {
    if (lastMonthToDate.isEmpty) return null;
    final now = state.categoryTotals(thisMonth);
    final then = state.categoryTotals(lastMonthToDate);
    ExpenseCategory? top;
    var topDelta = 0.0;
    for (final cat in ExpenseCategory.values) {
      final delta = (now[cat] ?? 0) - (then[cat] ?? 0);
      if (delta.abs() > topDelta.abs()) {
        topDelta = delta;
        top = cat;
      }
    }
    if (top == null || topDelta.abs() < 200) return null;
    return topDelta > 0
        ? '${top.label} alone accounts for ${_m(topDelta)} of the difference.'
        : '${top.label} is down ${_m(topDelta.abs())}, the biggest single saving.';
  }

  // ---------------------------------------------------------------------------
  // Category shape
  // ---------------------------------------------------------------------------

  List<Insight> _categoryInsights() {
    if (thisMonth.isEmpty || spentThisMonth <= 0) return const [];
    final out = <Insight>[];
    final totals = state.categoryTotals(thisMonth);
    final ranked = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = ranked.first;
    final share = top.value / spentThisMonth * 100;

    if (share >= 40 && top.key != ExpenseCategory.rent) {
      out.add(
        Insight(
          id: 'concentration',
          title: '${top.key.label} is eating the month',
          body:
              '${share.round()}% of everything you spent this month — ${_m(top.value)} '
              'across ${pluralize(thisMonth.where((e) => e.category == top.key).length, 'entry', 'entries')} '
              '— sits in one category. A single category that dominates is also the '
              'single easiest place to find savings.',
          tone: InsightTone.watch,
          icon: top.key.icon,
          priority: 80,
          metric: '${share.round()}%',
        ),
      );
    }

    final disc = discretionaryThisMonth;
    final discShare = disc / spentThisMonth * 100;
    if (thisMonth.length >= 6) {
      if (discShare >= 55) {
        out.add(
          Insight(
            id: 'discretionary-high',
            title: 'Wants are outweighing needs',
            body:
                '${discShare.round()}% of this month (${_m(disc)}) went to food out, '
                'shopping, entertainment, travel and gifts. That is the flexible '
                'half of your spending — trimming it by a fifth would free '
                '${_m(disc * 0.2)} without touching a single bill.',
            tone: InsightTone.watch,
            icon: Icons.shopping_bag_rounded,
            priority: 78,
            metric: '${discShare.round()}%',
          ),
        );
      } else if (discShare <= 30) {
        out.add(
          Insight(
            id: 'discretionary-low',
            title: 'Mostly essentials',
            body:
                'Only ${discShare.round()}% of your spending is discretionary; the rest '
                'is rent, bills and other fixed costs. Your month is disciplined, but '
                'it also means big savings now have to come from renegotiating fixed '
                'costs rather than cutting treats.',
            tone: InsightTone.good,
            icon: Icons.verified_rounded,
            priority: 50,
            metric: '${discShare.round()}%',
          ),
        );
      }
    }

    // Eating out, specifically — the most common leak and the easiest to act on.
    final foodOut = thisMonth
        .where((e) => e.category == ExpenseCategory.food)
        .toList();
    if (foodOut.length >= 6) {
      final total = AppState.netTotal(foodOut);
      final avg = total / foodOut.length;
      final perWeek = foodOut.length / (dayOfMonth / 7).clamp(1, 5);
      out.add(
        Insight(
          id: 'eating-out',
          title: 'About ${perWeek.round()} food purchases a week',
          body:
              '${foodOut.length} food entries this month totalling ${_m(total)}, '
              'averaging ${_m(avg)} each. Replacing two of them a week with '
              'something from home saves roughly ${_m(avg * 2 * 4)} a month.',
          tone: total > spentThisMonth * 0.25
              ? InsightTone.watch
              : InsightTone.neutral,
          icon: Icons.restaurant_rounded,
          priority: 74,
          metric: _m(total),
        ),
      );
    }

    return out;
  }

  // ---------------------------------------------------------------------------
  // Habits: leaks, spikes, quiet days, subscriptions
  // ---------------------------------------------------------------------------

  List<Insight> _habitInsights() {
    final out = <Insight>[];
    final last30 = state.expensesBetween(
      DateTime.now().subtract(const Duration(days: 30)),
      DateTime.now().add(const Duration(days: 1)),
    );

    // Small, frequent purchases.
    final smallCutoff = _smallPurchaseCutoff();
    final small = last30.where(
      (e) => e.myShare > 0 && e.myShare <= smallCutoff,
    );
    if (small.length >= 8) {
      final total = AppState.netTotal(small);
      out.add(
        Insight(
          id: 'small-leaks',
          title: '${small.length} small purchases added up',
          body:
              'Everything under ${_m(smallCutoff)} came to ${_m(total)} over the last '
              '30 days. Individually none of these felt like a decision, which is '
              'exactly why they are worth watching — that total is '
              '${(total / (spentThisMonth == 0 ? total : spentThisMonth) * 100).round()}% '
              'the size of your month.',
          tone: InsightTone.watch,
          icon: Icons.water_drop_rounded,
          priority: 72,
          metric: _m(total),
        ),
      );
    }

    // Biggest single hit of the month.
    if (thisMonth.isNotEmpty) {
      final biggest = thisMonth.reduce(
        (a, b) => a.myShare >= b.myShare ? a : b,
      );
      if (spentThisMonth > 0 && biggest.myShare / spentThisMonth >= 0.25) {
        out.add(
          Insight(
            id: 'big-ticket',
            title: 'One purchase carried the month',
            body:
                '"${biggest.title}" on ${formatDate(biggest.date, cal)} cost ${_m(biggest.myShare)} '
                '— ${(biggest.myShare / spentThisMonth * 100).round()}% of everything you '
                'spent. If it was a one-off, your underlying month is actually '
                '${_m(spentThisMonth - biggest.myShare)}.',
            tone: InsightTone.neutral,
            icon: Icons.local_fire_department_rounded,
            priority: 68,
            metric: _m(biggest.myShare),
          ),
        );
      }
    }

    // No-spend days over the trailing four weeks.
    final daily = state.dailyTotals(28);
    final quiet = daily.where((d) => d.value == 0).length;
    if (state.expenses.length >= 10) {
      if (quiet >= 8) {
        out.add(
          Insight(
            id: 'no-spend',
            title: '$quiet no-spend days in four weeks',
            body:
                'You went a full day without spending $quiet times out of 28. That '
                'habit does more for a budget than any single cut, because it breaks '
                'the daily-purchase reflex.',
            tone: InsightTone.good,
            icon: Icons.spa_rounded,
            priority: 55,
            metric: '$quiet days',
          ),
        );
      } else if (quiet <= 2) {
        out.add(
          Insight(
            id: 'no-spend-few',
            title: 'Money left your pocket almost every day',
            body:
                'Only ${pluralize(quiet, 'day')} out of the last 28 had zero spending. '
                'Try deliberately picking two no-spend days a week — it is a smaller '
                'ask than a budget and usually lands harder.',
            tone: InsightTone.watch,
            icon: Icons.event_busy_rounded,
            priority: 62,
            metric: '$quiet/28',
          ),
        );
      }
    }

    // Weekend skew.
    if (last30.length >= 10) {
      final weekend = last30.where((e) => e.date.weekday >= DateTime.saturday);
      final weekendTotal = AppState.netTotal(weekend);
      final total = AppState.netTotal(last30);
      if (total > 0) {
        final share = weekendTotal / total * 100;
        // Two of seven days is ~29% of the week by time.
        if (share >= 45) {
          out.add(
            Insight(
              id: 'weekend-skew',
              title: 'Weekends carry ${share.round()}% of your spending',
              body:
                  'Saturday and Sunday are only two days in seven, but they take '
                  '${_m(weekendTotal)} of your last ${_m(total)}. Deciding the weekend '
                  'number on Friday is usually easier than resisting in the moment.',
              tone: InsightTone.watch,
              icon: Icons.weekend_rounded,
              priority: 64,
              metric: '${share.round()}%',
            ),
          );
        }
      }
    }

    // Repeat charges that look like subscriptions.
    final recurring = _recurringCandidates();
    if (recurring.isNotEmpty) {
      final monthly = recurring.values.fold<double>(0, (s, v) => s + v);
      out.add(
        Insight(
          id: 'recurring',
          title: '${pluralize(recurring.length, 'recurring charge')} detected',
          body:
              '${recurring.keys.take(3).join(', ')}${recurring.length > 3 ? ' and others' : ''} '
              'show up month after month for about ${_m(monthly)} a month — '
              '${_m(monthly * 12)} a year. Recurring costs deserve a yearly review, '
              'not a monthly shrug.',
          tone: InsightTone.neutral,
          icon: Icons.autorenew_rounded,
          priority: 58,
          metric: '${_m(monthly)}/mo',
        ),
      );
    }

    return out;
  }

  /// Scales what counts as "small" to the size of the user's month, so the
  /// check means the same thing at any income level.
  double _smallPurchaseCutoff() {
    final reference = spentLastMonth > 0 ? spentLastMonth : spentThisMonth;
    if (reference <= 0) return 300;
    final scaled = reference * 0.01;
    return scaled.clamp(100, 1000).roundToDouble();
  }

  /// Titles that appear in at least two different months at a similar amount.
  Map<String, double> _recurringCandidates() {
    final byTitle = <String, List<Expense>>{};
    for (final e in state.expenses) {
      final key = e.title.trim().toLowerCase();
      if (key.isEmpty) continue;
      byTitle.putIfAbsent(key, () => []).add(e);
    }
    final out = <String, double>{};
    byTitle.forEach((key, items) {
      if (items.length < 2) return;
      final months = items.map((e) => '${e.date.year}-${e.date.month}').toSet();
      if (months.length < 2) return;
      final avg = AppState.grossTotal(items) / items.length;
      final consistent = items.every(
        (e) => (e.amount - avg).abs() <= avg * 0.2,
      );
      if (!consistent) return;
      out[items.first.title] = avg;
    });
    return out;
  }

  // ---------------------------------------------------------------------------
  // Money out with friends
  // ---------------------------------------------------------------------------

  List<Insight> _ledgerInsights() {
    final out = <Insight>[];
    final receivable = state.totalReceivable;
    final payable = state.totalPayable;
    final owing = state.balances.where((b) => b.owesMe).toList();

    if (receivable > 0) {
      final monthRef = spentLastMonth > 0 ? spentLastMonth : spentThisMonth;
      final share = monthRef > 0 ? receivable / monthRef * 100 : 0;
      final oldest = owing
          .map((b) => b.oldestUnsettled)
          .whereType<DateTime>()
          .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
      final age = oldest == null ? 0 : DateTime.now().difference(oldest).inDays;
      out.add(
        Insight(
          id: 'receivable',
          title: '${_m(receivable)} is sitting with friends',
          body: [
            '${pluralize(owing.length, 'friend')} have money of yours',
            if (share >= 10) ', about ${share.round()}% of a typical month',
            '.',
            if (age >= 30)
              ' The oldest has been outstanding for $age days — long enough that a '
                  'friendly reminder costs you less than the awkwardness of waiting '
                  'longer.',
            if (age > 0 && age < 30)
              ' The oldest is $age days old, still comfortably in reminder-free '
                  'territory.',
          ].join(),
          tone: age >= 30 ? InsightTone.watch : InsightTone.neutral,
          icon: Icons.groups_rounded,
          priority: age >= 30 ? 86 : 52,
          metric: _m(receivable),
        ),
      );
    }

    if (payable > 0) {
      out.add(
        Insight(
          id: 'payable',
          title: '${_m(payable)} for you to return',
          body:
              'Across ${pluralize(state.balances.where((b) => b.iOwe).length, 'friend')}. '
              'This is real money already spent — sending it back now keeps your '
              'khata honest and your next month from carrying a hidden cost.',
          tone: InsightTone.watch,
          icon: Icons.call_made_rounded,
          priority: 76,
          metric: _m(payable),
        ),
      );
    }

    return out;
  }

  // ---------------------------------------------------------------------------
  // Health score
  // ---------------------------------------------------------------------------

  /// Five weighted checks. Each returns a fraction of its weight, so the score
  /// degrades gracefully when there is not much data.
  HealthScore healthScore() {
    final parts = <ScorePart>[];

    // 1. Budget or trend adherence — 35 points.
    const budgetWeight = 35.0;
    if (state.settings.hasBudget && thisMonth.isNotEmpty) {
      final ratio = projectedMonthEnd / state.settings.monthlyBudget;
      final earned = ratio <= 0.85
          ? budgetWeight
          : ratio <= 1.0
          ? budgetWeight * 0.85
          : ratio <= 1.15
          ? budgetWeight * 0.5
          : budgetWeight * 0.15;
      parts.add(
        ScorePart(
          label: 'Budget pace',
          earned: earned,
          outOf: budgetWeight,
          detail:
              'Projected ${_m(projectedMonthEnd)} against '
              '${_m(state.settings.monthlyBudget)}',
        ),
      );
    } else if (spentLastMonthToDate > 0) {
      final change =
          (spentThisMonth - spentLastMonthToDate) / spentLastMonthToDate;
      final earned = change <= -0.1
          ? budgetWeight
          : change <= 0.05
          ? budgetWeight * 0.8
          : change <= 0.25
          ? budgetWeight * 0.5
          : budgetWeight * 0.2;
      parts.add(
        ScorePart(
          label: 'Month trend',
          earned: earned,
          outOf: budgetWeight,
          detail:
              '${change >= 0 ? '+' : ''}${(change * 100).round()}% vs last month',
        ),
      );
    } else {
      parts.add(
        const ScorePart(
          label: 'Budget pace',
          earned: budgetWeight * 0.6,
          outOf: budgetWeight,
          detail: 'No budget set — set one for a sharper score',
        ),
      );
    }

    // 2. Discretionary share — 25 points.
    const discWeight = 25.0;
    if (spentThisMonth > 0) {
      final share = discretionaryThisMonth / spentThisMonth;
      final earned = share <= 0.3
          ? discWeight
          : share <= 0.45
          ? discWeight * 0.8
          : share <= 0.6
          ? discWeight * 0.5
          : discWeight * 0.2;
      parts.add(
        ScorePart(
          label: 'Needs vs wants',
          earned: earned,
          outOf: discWeight,
          detail: '${(share * 100).round()}% discretionary',
        ),
      );
    } else {
      parts.add(
        const ScorePart(
          label: 'Needs vs wants',
          earned: discWeight * 0.6,
          outOf: discWeight,
          detail: 'Nothing logged this month yet',
        ),
      );
    }

    // 3. No-spend days — 15 points.
    const quietWeight = 15.0;
    final quiet = state.dailyTotals(28).where((d) => d.value == 0).length;
    parts.add(
      ScorePart(
        label: 'No-spend days',
        earned: (quiet / 8).clamp(0, 1) * quietWeight,
        outOf: quietWeight,
        detail: '$quiet of the last 28 days',
      ),
    );

    // 4. Consistency — 15 points. Days that blow past the daily average hurt.
    const steadyWeight = 15.0;
    final daily = state.dailyTotals(28).map((e) => e.value).toList();
    final avg = daily.isEmpty
        ? 0
        : daily.fold<double>(0, (s, v) => s + v) / daily.length;
    final spikes = avg == 0 ? 0 : daily.where((v) => v > avg * 3).length;
    parts.add(
      ScorePart(
        label: 'Steadiness',
        earned: (1 - (spikes / 5).clamp(0, 1)) * steadyWeight,
        outOf: steadyWeight,
        detail: spikes == 0
            ? 'No runaway days'
            : '${pluralize(spikes, 'spike day')} in four weeks',
      ),
    );

    // 5. Ledger hygiene — 10 points.
    const ledgerWeight = 10.0;
    final oldest = state.balances
        .map((b) => b.oldestUnsettled)
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    final age = oldest == null ? 0 : DateTime.now().difference(oldest).inDays;
    final earnedLedger = state.totalPayable > 0
        ? ledgerWeight * 0.4
        : age >= 45
        ? ledgerWeight * 0.4
        : age >= 21
        ? ledgerWeight * 0.7
        : ledgerWeight;
    parts.add(
      ScorePart(
        label: 'Ledger hygiene',
        earned: earnedLedger,
        outOf: ledgerWeight,
        detail: state.totalReceivable == 0 && state.totalPayable == 0
            ? 'All square with friends'
            : 'Coming back ${_m(state.totalReceivable)} · to return '
                  '${_m(state.totalPayable)}',
      ),
    );

    final total = parts.fold<double>(0, (s, p) => s + p.earned);
    return HealthScore(value: total.round().clamp(0, 100), parts: parts);
  }
}
