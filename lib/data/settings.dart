import '../utils/calendar.dart';

/// User-tweakable preferences that shape formatting and the insight engine.
class Settings {
  const Settings({
    this.currencySymbol = 'Rs',
    this.monthlyBudget = 0,
    this.savingsGoalPercent = 20,
    this.themeMode = 'system',
    this.calendar = AppCalendar.english,
    this.expectedPayDay = 1,
    this.salaryHidden = false,
    this.expensesHidden = false,
    this.smsCaptureEnabled = false,
  });

  final String currencySymbol;

  /// 0 means "no budget set" — insights fall back to comparing months.
  final double monthlyBudget;

  /// What share of the month's income the user wants to keep, 0-100.
  final double savingsGoalPercent;

  final String themeMode;

  /// Which calendar dates are shown and entered in. Display only — stored
  /// dates are always real instants, never Bikram Sambat components.
  final AppCalendar calendar;

  /// Which day of the month pay is due, in whichever calendar is active.
  /// Clamped to the real length of a month when a salary is measured, so 31
  /// still resolves inside a 29-day Bikram Sambat month.
  final int expectedPayDay;

  /// Masks salary figures on screen. A privacy setting, not a data one —
  /// nothing is deleted and every total still counts the salary.
  final bool salaryHidden;

  /// Masks spending figures on screen, the same way [salaryHidden] masks pay.
  /// Kept separate because the two are hidden for different reasons: salary is
  /// private from almost everyone, spending mostly from whoever is sitting
  /// next to you.
  final bool expensesHidden;

  /// Whether the app is watching bank SMS alerts for spending. Off until the
  /// user turns it on and the OS grants the permission — this is the app's
  /// own record of intent, not proof the permission is currently held.
  final bool smsCaptureEnabled;

  bool get hasBudget => monthlyBudget > 0;

  Settings copyWith({
    String? currencySymbol,
    double? monthlyBudget,
    double? savingsGoalPercent,
    String? themeMode,
    AppCalendar? calendar,
    int? expectedPayDay,
    bool? salaryHidden,
    bool? expensesHidden,
    bool? smsCaptureEnabled,
  }) => Settings(
    currencySymbol: currencySymbol ?? this.currencySymbol,
    monthlyBudget: monthlyBudget ?? this.monthlyBudget,
    savingsGoalPercent: savingsGoalPercent ?? this.savingsGoalPercent,
    themeMode: themeMode ?? this.themeMode,
    calendar: calendar ?? this.calendar,
    expectedPayDay: expectedPayDay ?? this.expectedPayDay,
    salaryHidden: salaryHidden ?? this.salaryHidden,
    expensesHidden: expensesHidden ?? this.expensesHidden,
    smsCaptureEnabled: smsCaptureEnabled ?? this.smsCaptureEnabled,
  );

  Map<String, dynamic> toJson() => {
    'currencySymbol': currencySymbol,
    'monthlyBudget': monthlyBudget,
    'savingsGoalPercent': savingsGoalPercent,
    'themeMode': themeMode,
    'calendar': calendar.name,
    'expectedPayDay': expectedPayDay,
    'salaryHidden': salaryHidden,
    'expensesHidden': expensesHidden,
    'smsCaptureEnabled': smsCaptureEnabled,
  };

  static Settings fromJson(Map<String, dynamic> json) => Settings(
    currencySymbol: (json['currencySymbol'] as String?) ?? 'Rs',
    monthlyBudget: (json['monthlyBudget'] as num?)?.toDouble() ?? 0,
    savingsGoalPercent: (json['savingsGoalPercent'] as num?)?.toDouble() ?? 20,
    themeMode: (json['themeMode'] as String?) ?? 'system',
    calendar: AppCalendar.fromName(json['calendar'] as String?),
    expectedPayDay: ((json['expectedPayDay'] as num?)?.toInt() ?? 1).clamp(
      1,
      32,
    ),
    salaryHidden: (json['salaryHidden'] as bool?) ?? false,
    expensesHidden: (json['expensesHidden'] as bool?) ?? false,
    smsCaptureEnabled: (json['smsCaptureEnabled'] as bool?) ?? false,
  );
}
