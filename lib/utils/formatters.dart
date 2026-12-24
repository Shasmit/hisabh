import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:nepali_utils/nepali_utils.dart';

import '../data/app_state.dart';
import '../theme/app_theme.dart';
import 'calendar.dart';

final _grouped = NumberFormat('#,##0');
final _groupedDecimal = NumberFormat('#,##0.00');
final _dayMonth = DateFormat('d MMM');
final _dayMonthYear = DateFormat('d MMM yyyy');
final _monthYear = DateFormat('MMMM yyyy');
final _shortMonth = DateFormat('MMM');
final _weekday = DateFormat('EEEE');
final _time = DateFormat('h:mm a');

String formatAmount(double value, {bool decimals = false}) =>
    decimals ? _groupedDecimal.format(value) : _grouped.format(value.round());

String formatMoney(
  double value, {
  required String symbol,
  bool decimals = false,
  bool compact = false,
}) {
  if (compact && value.abs() >= 100000) {
    return '$symbol ${(value / 100000).toStringAsFixed(1)}L';
  }
  if (compact && value.abs() >= 1000) {
    return '$symbol ${(value / 1000).toStringAsFixed(1)}k';
  }
  return '$symbol ${formatAmount(value, decimals: decimals)}';
}

// Bikram Sambat month abbreviations ("Bha", "Aso") are too cryptic to read as
// a date, so the full name is used wherever there is room for it. Only the
// chart axis, which has none, falls back to the short form.
String formatDate(DateTime d, AppCalendar cal) => cal.isNepali
    ? NepaliDateFormat('d MMMM').format(toBikramSambat(d))
    : _dayMonth.format(d);

String formatFullDate(DateTime d, AppCalendar cal) => cal.isNepali
    ? NepaliDateFormat('d MMMM y').format(toBikramSambat(d))
    : _dayMonthYear.format(d);

String formatMonth(DateTime d, AppCalendar cal) => cal.isNepali
    ? NepaliDateFormat('MMMM y').format(toBikramSambat(d))
    : _monthYear.format(d);

String formatShortMonth(DateTime d, AppCalendar cal) => cal.isNepali
    ? NepaliDateFormat('MMM').format(toBikramSambat(d))
    : _shortMonth.format(d);

/// Calendar-independent: switching calendars renames the month, never the day
/// of the week. 29 August 2026 and 13 Bhadra 2083 are both a Saturday.
String formatWeekday(DateTime d) => _weekday.format(d);

/// Clock time is calendar-independent.
String formatTime(DateTime d) => _time.format(d);

/// "Today", "Yesterday", "Tuesday" for this week, else "12 Mar".
///
/// The relative part is pure day arithmetic and reads the same in both
/// calendars; only the fallback formats and the "is it this year" test depend
/// on which calendar is in play.
String friendlyDate(DateTime date, AppCalendar cal) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(date.year, date.month, date.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff > 1 && diff < 7) return formatWeekday(date);
  if (cal.yearOf(date) == cal.yearOf(now)) return formatDate(date, cal);
  return formatFullDate(date, cal);
}

String pluralize(int count, String one, [String? many]) =>
    count == 1 ? '$count $one' : '$count ${many ?? '${one}s'}';

extension MoneyContext on BuildContext {
  /// Formats using the currency symbol the user picked in settings.
  String money(double value, {bool decimals = false, bool compact = false}) =>
      formatMoney(
        value,
        symbol: AppScope.of(this).settings.currencySymbol,
        decimals: decimals,
        compact: compact,
      );
}

/// Stand-in for a figure the user has chosen to hide. Fixed width so toggling
/// it does not reflow the layout around it.
const kHiddenAmount = '••••••';

extension AmountPrivacy on BuildContext {
  bool get salaryHidden => AppScope.of(this).settings.salaryHidden;
  bool get expensesHidden => AppScope.of(this).settings.expensesHidden;

  /// A salary figure, or dots when salary is hidden.
  String salaryMoney(double value, {bool compact = false}) =>
      salaryHidden ? kHiddenAmount : money(value, compact: compact);

  /// A spending figure, or dots when expenses are hidden. Anything derived
  /// from what was spent goes through here — a masked month total next to an
  /// unmasked day total would give the game away.
  String expenseMoney(double value, {bool compact = false}) =>
      expensesHidden ? kHiddenAmount : money(value, compact: compact);

  /// Pay minus spending. Either switch masks it: shown next to an unmasked
  /// salary it gives back the spend, and next to an unmasked spend total it
  /// gives back the salary.
  bool get payLeftHidden => salaryHidden || expensesHidden;

  String payLeftMoney(double value) =>
      payLeftHidden ? kHiddenAmount : money(value);
}

/// Dates rendered in whichever calendar the user picked, so widgets never have
/// to reach for the setting themselves.
extension CalendarContext on BuildContext {
  AppCalendar get calendar => AppScope.of(this).settings.calendar;

  String date(DateTime d) => formatDate(d, calendar);
  String fullDate(DateTime d) => formatFullDate(d, calendar);
  String monthLabel(DateTime d) => formatMonth(d, calendar);
  String shortMonth(DateTime d) => formatShortMonth(d, calendar);
  String friendly(DateTime d) => friendlyDate(d, calendar);
}

/// Applies the numeric face to a style. Use on ledger amounts, never on prose.
/// Large figures stay on the display face the text theme already gives them.
extension NumericTextStyle on TextStyle {
  TextStyle get numeric => copyWith(
    fontFamily: AppTheme.numericFontFamily,
    fontFamilyFallback: AppTheme.fontFamilyFallback,
    letterSpacing: -0.2,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// A money amount, formatted with the user's currency symbol and set in the
/// numeric face. Equivalent to `Text(context.money(v), style: s.numeric)`,
/// which is the pattern it replaces everywhere amounts stand on their own.
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.value, {
    super.key,
    this.style,
    this.decimals = false,
    this.compact = false,
    this.color,
    this.overflow,
    this.textAlign,
  });

  final double value;
  final TextStyle? style;
  final bool decimals;
  final bool compact;
  final Color? color;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    return Text(
      context.money(value, decimals: decimals, compact: compact),
      style: color == null ? base.numeric : base.numeric.copyWith(color: color),
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}
