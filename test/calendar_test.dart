import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/data/settings.dart';
import 'package:hisabh/models/models.dart';
import 'package:hisabh/ui/widgets/calendar_picker.dart';
import 'package:hisabh/utils/calendar.dart';
import 'package:hisabh/utils/formatters.dart';

Future<AppState> _freshState() async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();
  return state;
}

/// The calendar segments sit low enough in Settings to fall under the bottom
/// navigation bar, so scroll them clear before tapping.
Future<void> _tapSegment(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.dragUntilVisible(
    finder,
    find.byType(Scrollable).first,
    const Offset(0, -80),
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const en = AppCalendar.english;
  const np = AppCalendar.nepali;

  group('bikram sambat conversion', () {
    test('matches known anchor dates', () {
      // 1 Baishakh 2000 and 1 Baishakh 2080 are fixed points of the calendar.
      expect(toBikramSambat(DateTime(1943, 4, 14)).year, 2000);
      expect(toBikramSambat(DateTime(1943, 4, 14)).month, 1);
      expect(toBikramSambat(DateTime(1943, 4, 14)).day, 1);

      expect(toBikramSambat(DateTime(2023, 4, 14)).year, 2080);
      expect(toBikramSambat(DateTime(2023, 4, 14)).month, 1);
      expect(toBikramSambat(DateTime(2023, 4, 14)).day, 1);

      // The date on the Bhadra khata sheet.
      final bhadra = toBikramSambat(DateTime(2026, 8, 29));
      expect([bhadra.year, bhadra.month, bhadra.day], [2083, 5, 13]);
    });

    test(
      'round-trips without drifting, even before the 1986 offset change',
      () {
        for (final ad in [
          DateTime(1943, 4, 14),
          DateTime(1975, 11, 2),
          DateTime(2026, 8, 29),
          DateTime(2044, 1, 1),
        ]) {
          expect(fromBikramSambat(toBikramSambat(ad)), ad, reason: '$ad');
        }
      },
    );
  });

  group('calendar month arithmetic', () {
    test('nepali months start and end on their real boundaries', () {
      // Bhadra 2083 runs 17 Aug - 16 Sep 2026 inclusive: 31 days.
      final anyDayInBhadra = DateTime(2026, 8, 29);
      expect(np.monthStart(anyDayInBhadra), DateTime(2026, 8, 17));
      expect(np.daysInMonth(anyDayInBhadra), 31);
      expect(np.monthStep(anyDayInBhadra, 1), DateTime(2026, 9, 17));
      expect(np.monthStep(anyDayInBhadra, -1), DateTime(2026, 7, 17));

      // The same instant in the Gregorian calendar.
      expect(en.monthStart(anyDayInBhadra), DateTime(2026, 8));
      expect(en.daysInMonth(anyDayInBhadra), 31);
    });

    test('day of month differs between the calendars', () {
      final d = DateTime(2026, 8, 29);
      expect(en.dayOfMonth(d), 29);
      expect(np.dayOfMonth(d), 13);
      expect(en.yearOf(d), 2026);
      expect(np.yearOf(d), 2083);
    });

    test('stepping a year lands back in the same month', () {
      var d = DateTime(2026, 8, 29);
      final start = np.monthStart(d);
      for (var i = 0; i < 12; i++) {
        d = np.monthStep(d, 1);
      }
      expect(toBikramSambat(d).month, toBikramSambat(start).month);
      expect(toBikramSambat(d).year, toBikramSambat(start).year + 1);
    });

    test('month starts are stable under repeated normalisation', () {
      final d = DateTime(2026, 8, 29);
      expect(np.monthStart(np.monthStart(d)), np.monthStart(d));
      expect(en.monthStart(en.monthStart(d)), en.monthStart(d));
    });
  });

  group('formatting', () {
    test('renders the same instant in either calendar', () {
      final d = DateTime(2026, 8, 29);
      expect(formatFullDate(d, en), '29 Aug 2026');
      expect(formatFullDate(d, np), '13 Bhadra 2083');
      expect(formatDate(d, en), '29 Aug');
      expect(formatDate(d, np), '13 Bhadra');
      expect(formatMonth(d, en), 'August 2026');
      expect(formatMonth(d, np), 'Bhadra 2083');
      expect(formatShortMonth(d, en), 'Aug');
      expect(formatShortMonth(d, np), 'Bha');
      // Same real day, so the weekday is not calendar-dependent at all.
      expect(formatWeekday(d), 'Saturday');
      // Clock time is calendar-independent.
      expect(
        formatTime(DateTime(2026, 8, 29, 14, 5)),
        formatTime(DateTime(2020, 1, 1, 14, 5)),
      );
    });
  });

  group('switching calendars keeps the data true', () {
    test('an expense keeps its instant and its month membership', () async {
      final state = await _freshState();
      final logged = DateTime(2026, 8, 29, 10, 30);
      final expense = await state.addExpense(
        title: 'Momo',
        amount: 450,
        category: ExpenseCategory.food,
        date: logged,
      );

      await state.updateSettings(
        state.settings.copyWith(calendar: AppCalendar.english),
      );
      expect(state.expenses.single.date, logged);
      expect(state.expensesInMonth(DateTime(2026, 8, 10)), hasLength(1));

      await state.updateSettings(
        state.settings.copyWith(calendar: AppCalendar.nepali),
      );
      // Identical record, re-read through a different calendar.
      expect(state.expenses.single.date, logged);
      expect(state.expenses.single.id, expense.id);
      expect(state.expenses.single.amount, 450);

      // 10 August is in Shrawan, not Bhadra, so the same query now misses it.
      expect(state.expensesInMonth(DateTime(2026, 8, 10)), isEmpty);
      expect(state.expensesInMonth(DateTime(2026, 8, 29)), hasLength(1));
    });

    test('month boundaries move with the calendar', () async {
      final state = await _freshState();
      // 20 August is Bhadra; 10 August is still Shrawan.
      for (final day in [DateTime(2026, 8, 10), DateTime(2026, 8, 20)]) {
        await state.addExpense(
          title: 'Tea',
          amount: 100,
          category: ExpenseCategory.food,
          date: day,
        );
      }

      await state.updateSettings(
        state.settings.copyWith(calendar: AppCalendar.english),
      );
      expect(state.expensesInMonth(DateTime(2026, 8, 15)), hasLength(2));

      await state.updateSettings(
        state.settings.copyWith(calendar: AppCalendar.nepali),
      );
      expect(state.expensesInMonth(DateTime(2026, 8, 20)), hasLength(1));
      expect(state.expensesInMonth(DateTime(2026, 8, 10)), hasLength(1));
    });

    test('the setting survives a reload', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.load();
      await state.updateSettings(const Settings(calendar: AppCalendar.nepali));

      final reloaded = AppState();
      await reloaded.load();
      expect(reloaded.settings.calendar, AppCalendar.nepali);
    });

    test('an unknown stored value falls back to english', () {
      expect(AppCalendar.fromName(null), AppCalendar.english);
      expect(AppCalendar.fromName('gibberish'), AppCalendar.english);
      expect(AppCalendar.fromName('nepali'), AppCalendar.nepali);
    });
  });

  group('the toggle drives the whole UI', () {
    testWidgets('switching in settings re-renders dates and months', (
      tester,
    ) async {
      final state = await _freshState();
      await state.addExpense(
        title: 'Momo',
        amount: 450,
        category: ExpenseCategory.food,
        date: DateTime(2026, 8, 29),
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Calendar'), findsOneWidget);

      await _tapSegment(tester, 'Nepali (BS)');
      expect(state.settings.calendar, AppCalendar.nepali);

      // The Expenses tab month header should now be a Bikram Sambat month.
      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
      final bs = toBikramSambat(DateTime.now());
      expect(
        find.text(formatMonth(DateTime.now(), AppCalendar.nepali)),
        findsWidgets,
        reason: 'expected the ${bs.month} month header',
      );

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await _tapSegment(tester, 'English (AD)');
      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
      expect(
        find.text(formatMonth(DateTime.now(), AppCalendar.english)),
        findsWidgets,
      );
    });

    testWidgets('the nepali date picker opens without extra localizations', (
      tester,
    ) async {
      final state = await _freshState();
      await state.updateSettings(const Settings(calendar: AppCalendar.nepali));

      DateTime? result;
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async => result = await pickAppDate(
                      context: context,
                      initial: DateTime(2026, 8, 29),
                      first: DateTime(2015),
                      last: DateTime(2027),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The picker is showing Bhadra 2083, not August 2026.
      expect(find.textContaining('2083'), findsWidgets);
      expect(find.textContaining('Bhadra'), findsWidgets);

      // Confirming hands back an ordinary DateTime, unchanged.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(result, DateTime(2026, 8, 29));
    });
  });
}
