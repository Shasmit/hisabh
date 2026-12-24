import 'package:nepali_utils/nepali_utils.dart';

/// Which calendar the user reads and enters dates in.
///
/// This is purely a presentation choice. Every date in the app stays a real
/// [DateTime] — one true instant — and Bikram Sambat is derived on the way in
/// and out. Switching calendars re-renders existing records, it never rewrites
/// them, so an expense logged on 29 August is the same expense whether it
/// reads "29 Aug 2026" or "13 Bhadra 2083".
enum AppCalendar {
  english('English', 'AD'),
  nepali('Nepali', 'BS');

  const AppCalendar(this.label, this.abbreviation);

  final String label;
  final String abbreviation;

  bool get isNepali => this == AppCalendar.nepali;

  static AppCalendar fromName(String? name) => AppCalendar.values.firstWhere(
    (c) => c.name == name,
    orElse: () => AppCalendar.english,
  );

  /// nepali_utils only carries month-length data for these Bikram Sambat
  /// years; anything outside would throw on conversion.
  static const minBsYear = 1970;
  static const maxBsYear = 2100;

  /// The calendar year [d] falls in — 2026 in AD, 2083 in BS.
  int yearOf(DateTime d) => isNepali ? toBikramSambat(d).year : d.year;

  /// The day of the month, which drifts between the two calendars: 29 August
  /// 2026 is the 29th in AD but the 13th of Bhadra in BS.
  int dayOfMonth(DateTime d) => isNepali ? toBikramSambat(d).day : d.day;

  /// Midnight on the first day of the month containing [d].
  DateTime monthStart(DateTime d) {
    if (!isNepali) return DateTime(d.year, d.month);
    final bs = toBikramSambat(d);
    return fromBikramSambat(NepaliDateTime(bs.year, bs.month));
  }

  /// The start of the month [delta] months away from the one containing [d].
  /// Negative steps backwards. Always lands on a month start.
  DateTime monthStep(DateTime d, int delta) {
    if (!isNepali) return DateTime(d.year, d.month + delta);
    final bs = toBikramSambat(d);
    final total = bs.year * 12 + (bs.month - 1) + delta;
    final year = (total ~/ 12).clamp(minBsYear, maxBsYear);
    return fromBikramSambat(NepaliDateTime(year, total % 12 + 1));
  }

  /// How many days the month containing [d] runs to. Bikram Sambat months are
  /// 29-32 days and vary year to year, so this cannot be derived arithmetically.
  int daysInMonth(DateTime d) {
    if (!isNepali) {
      final start = DateTime(d.year, d.month);
      return DateTime(d.year, d.month + 1).difference(start).inDays;
    }
    return toBikramSambat(d).totalDays;
  }

  /// True when both fall in the same month of *this* calendar.
  bool sameMonth(DateTime a, DateTime b) => monthStart(a) == monthStart(b);
}

/// Converts on date components rather than the raw instant.
///
/// Nepal's UTC offset changed historically (it was +05:30 until 1986), so
/// round-tripping a full [DateTime] through Bikram Sambat can drift by minutes
/// for old dates. Only the calendar date is ever meaningful here, so both
/// directions are pinned to local midnight and the drift cannot accumulate.
NepaliDateTime toBikramSambat(DateTime d) =>
    DateTime(d.year, d.month, d.day).toNepaliDateTime();

DateTime fromBikramSambat(NepaliDateTime d) {
  final ad = d.toDateTime();
  return DateTime(ad.year, ad.month, ad.day);
}
