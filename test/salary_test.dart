import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/data/settings.dart';
import 'package:hisabh/insights/insight_engine.dart';
import 'package:hisabh/models/models.dart';
import 'package:hisabh/utils/calendar.dart';
import 'package:hisabh/utils/formatters.dart';

Future<AppState> _freshState({
  AppCalendar calendar = AppCalendar.english,
  int payDay = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();
  await state.updateSettings(
    Settings(calendar: calendar, expectedPayDay: payDay),
  );
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('lateness', () {
    test('the example from the sheet: 1 Shrawan then 2 Bhadra', () async {
      final state = await _freshState(calendar: AppCalendar.nepali);
      // Shrawan 2083 starts 17 July 2026; Bhadra 2083 starts 17 August.
      await state.setSalary(
        forMonth: DateTime(2026, 7, 20),
        receivedOn: DateTime(2026, 7, 17), // 1 Shrawan
        amount: 60000,
      );
      await state.setSalary(
        forMonth: DateTime(2026, 8, 20),
        receivedOn: DateTime(2026, 8, 18), // 2 Bhadra
        amount: 60000,
      );

      final shrawan = state.timingOf(
        state.salaryForMonth(DateTime(2026, 7, 20))!,
      );
      final bhadra = state.timingOf(
        state.salaryForMonth(DateTime(2026, 8, 20))!,
      );

      expect(shrawan.daysLate, 0);
      expect(shrawan.label, 'On time');
      expect(bhadra.daysLate, 1);
      expect(bhadra.label, '1 day late');
    });

    test('drift that a month-on-month comparison would hide', () async {
      final state = await _freshState(payDay: 1);
      // Paid on the 1st, 3rd, 5th, 7th: never more than 2 days later than the
      // month before, but 6 days late by April.
      final days = {1: 1, 2: 3, 3: 5, 4: 7};
      for (final entry in days.entries) {
        await state.setSalary(
          forMonth: DateTime(2026, entry.key),
          receivedOn: DateTime(2026, entry.key, entry.value),
          amount: 50000,
        );
      }
      final april = state.timingOf(state.salaryForMonth(DateTime(2026, 4))!);
      expect(april.daysLate, 6);
      expect(april.label, '6 days late');
    });

    test('early and on-time read correctly', () async {
      final state = await _freshState(payDay: 10);
      await state.setSalary(
        forMonth: DateTime(2026, 3),
        receivedOn: DateTime(2026, 3, 8),
        amount: 1,
      );
      final t = state.timingOf(state.salaries.single);
      expect(t.daysLate, -2);
      expect(t.isEarly, isTrue);
      expect(t.label, '2 days early');
    });

    test(
      'pay arriving in the following month still counts against its own',
      () async {
        final state = await _freshState(payDay: 1);
        await state.setSalary(
          forMonth: DateTime(2026, 3),
          receivedOn: DateTime(2026, 4, 2), // a month and a day late
          amount: 50000,
        );
        final t = state.timingOf(state.salaries.single);
        expect(t.expectedOn, DateTime(2026, 3, 1));
        expect(t.daysLate, 32);
      },
    );

    test(
      'a pay day past the end of a short month clamps to its last day',
      () async {
        final state = await _freshState(payDay: 31);
        // February 2026 has 28 days.
        expect(state.expectedPayDate(DateTime(2026, 2)), DateTime(2026, 2, 28));

        final bs = await _freshState(calendar: AppCalendar.nepali, payDay: 32);
        // Poush 2083 is a 29-day month; a 32nd pay day cannot exist in it.
        final poush = DateTime(2026, 12, 20);
        final start = AppCalendar.nepali.monthStart(poush);
        final days = AppCalendar.nepali.daysInMonth(poush);
        expect(
          bs.expectedPayDate(poush),
          DateTime(start.year, start.month, start.day + days - 1),
        );
      },
    );
  });

  group('one entry per month', () {
    test('recording the same month again replaces it', () async {
      final state = await _freshState();
      final first = await state.setSalary(
        forMonth: DateTime(2026, 5),
        receivedOn: DateTime(2026, 5, 1),
        amount: 50000,
      );
      final second = await state.setSalary(
        forMonth: DateTime(2026, 5, 20),
        receivedOn: DateTime(2026, 5, 4),
        amount: 55000,
      );
      expect(state.salaries, hasLength(1));
      expect(second.id, first.id);
      expect(state.salaries.single.amount, 55000);
    });

    test('a month is matched in whichever calendar is active', () async {
      final state = await _freshState(calendar: AppCalendar.nepali);
      await state.setSalary(
        forMonth: DateTime(2026, 8, 29), // 13 Bhadra
        receivedOn: DateTime(2026, 8, 18),
        amount: 60000,
      );
      // 20 August is also Bhadra, so it finds the same entry.
      expect(state.salaryForMonth(DateTime(2026, 8, 20)), isNotNull);
      // 10 August is Shrawan, so it does not.
      expect(state.salaryForMonth(DateTime(2026, 8, 10)), isNull);
    });
  });

  group('persistence', () {
    test('salaries and the pay day survive a reload', () async {
      final state = await _freshState(payDay: 7);
      await state.setSalary(
        forMonth: DateTime(2026, 6),
        receivedOn: DateTime(2026, 6, 9),
        amount: 42000,
        note: 'with overtime',
      );

      final reloaded = AppState();
      await reloaded.load();
      expect(reloaded.settings.expectedPayDay, 7);
      expect(reloaded.salaries, hasLength(1));
      expect(reloaded.salaries.single.amount, 42000);
      expect(reloaded.salaries.single.note, 'with overtime');
      expect(reloaded.timingOf(reloaded.salaries.single).daysLate, 2);
    });

    test('backups carry salaries both ways', () async {
      final state = await _freshState();
      await state.setSalary(
        forMonth: DateTime(2026, 6),
        receivedOn: DateTime(2026, 6, 3),
        amount: 42000,
      );
      final json = await state.store.exportJson();

      final fresh = await _freshState();
      final result = await fresh.importJson(json);
      expect(result.salaries, 1);
      expect(fresh.salaries.single.amount, 42000);
      expect(fresh.timingOf(fresh.salaries.single).daysLate, 2);

      // Merging on id, so a second import changes nothing.
      expect((await fresh.importJson(json)).isEmpty, isTrue);
      expect(fresh.salaries, hasLength(1));
    });

    test('deleting removes it', () async {
      final state = await _freshState();
      final entry = await state.setSalary(
        forMonth: DateTime(2026, 6),
        receivedOn: DateTime(2026, 6, 1),
        amount: 1,
      );
      await state.deleteSalary(entry.id);
      expect(state.salaries, isEmpty);
      expect(state.incomeForMonth(DateTime(2026, 6)), 0);
    });
  });

  group('insights', () {
    test('stay quiet when no salary is recorded', () async {
      final state = await _freshState();
      final ids = InsightEngine(state).generate().map((i) => i.id);
      expect(ids, isNot(contains('salary-late')));
      expect(ids, isNot(contains('savings-goal')));
    });

    test('flag a late month and a run of late months', () async {
      final state = await _freshState(payDay: 1);
      final now = DateTime.now();
      for (var i = 0; i < 4; i++) {
        final month = DateTime(now.year, now.month - i);
        await state.setSalary(
          forMonth: month,
          receivedOn: DateTime(month.year, month.month, 6),
          amount: 50000,
        );
      }
      final ids = InsightEngine(state).generate().map((i) => i.id).toList();
      expect(ids, contains('salary-late'));
      expect(ids, contains('salary-often-late'));
    });

    test('the savings goal reads against actual pay', () async {
      final state = await _freshState(payDay: 1);
      final now = DateTime.now();
      await state.setSalary(
        forMonth: now,
        receivedOn: DateTime(now.year, now.month, 1),
        amount: 100000,
      );
      await state.updateSettings(
        state.settings.copyWith(savingsGoalPercent: 20),
      );

      // Nothing spent yet: 100% kept, comfortably on track.
      var goal = InsightEngine(
        state,
      ).generate().firstWhere((i) => i.id == 'savings-goal');
      expect(goal.tone, InsightTone.good);

      await state.addExpense(
        title: 'Rent',
        amount: 90000,
        category: ExpenseCategory.rent,
        date: now,
      );
      goal = InsightEngine(
        state,
      ).generate().firstWhere((i) => i.id == 'savings-goal');
      expect(goal.tone, InsightTone.watch);
      expect(goal.metric, '10%');
    });
  });

  group('salary UI', () {
    testWidgets('the dashboard prompts, then shows the recorded month', (
      tester,
    ) async {
      final state = await _freshState(payDay: 1);
      final now = DateTime.now();
      await state.addExpense(
        title: 'Momo',
        amount: 450,
        category: ExpenseCategory.food,
        date: now,
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      expect(find.text('Not recorded yet'), findsOneWidget);

      await state.setSalary(
        forMonth: now,
        receivedOn: DateTime(now.year, now.month, 4),
        amount: 60000,
      );
      await tester.pumpAndSettle();

      expect(find.text('Not recorded yet'), findsNothing);
      expect(find.text('3 days late'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a salary alone is enough to leave the welcome screen', (
      tester,
    ) async {
      final state = await _freshState();
      await state.setSalary(
        forMonth: DateTime.now(),
        receivedOn: DateTime.now(),
        amount: 60000,
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      expect(find.text('Welcome to Hisabh'), findsNothing);
      expect(find.text('Salary'), findsWidgets);
    });
  });

  group('hiding salary', () {
    testWidgets('the eye masks the figure and survives a reload', (
      tester,
    ) async {
      final state = await _freshState(payDay: 1);
      final now = DateTime.now();
      await state.setSalary(
        forMonth: now,
        receivedOn: DateTime(now.year, now.month, 4),
        amount: 60000,
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      expect(find.text('Rs 60,000'), findsWidgets);
      expect(find.text(kHiddenAmount), findsNothing);

      await tester.tap(find.byTooltip('Hide salary'));
      await tester.pumpAndSettle();

      expect(find.text('Rs 60,000'), findsNothing);
      expect(find.text(kHiddenAmount), findsWidgets);
      expect(state.settings.salaryHidden, isTrue);

      // A privacy switch that forgets itself is not one.
      final reloaded = AppState();
      await reloaded.load();
      expect(reloaded.settings.salaryHidden, isTrue);

      await tester.tap(find.byTooltip('Show salary'));
      await tester.pumpAndSettle();
      expect(find.text('Rs 60,000'), findsWidgets);
    });

    testWidgets('"Left" is masked too, since spent stays visible', (
      tester,
    ) async {
      final state = await _freshState(payDay: 1);
      final now = DateTime.now();
      await state.setSalary(
        forMonth: now,
        receivedOn: DateTime(now.year, now.month, 1),
        amount: 60000,
      );
      await state.addExpense(
        title: 'Rent',
        amount: 20000,
        category: ExpenseCategory.rent,
        date: now,
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      // Left = salary - spent, so publishing it would hand back the salary.
      expect(find.text('Rs 40,000'), findsWidgets);
      await tester.tap(find.byTooltip('Hide salary'));
      await tester.pumpAndSettle();

      expect(find.text('Rs 40,000'), findsNothing);
      // Spending itself is not private and stays put.
      expect(find.text('Rs 20,000'), findsWidgets);
    });

    test('the savings-goal insight goes quiet while hidden', () async {
      final state = await _freshState(payDay: 1);
      final now = DateTime.now();
      await state.setSalary(
        forMonth: now,
        receivedOn: DateTime(now.year, now.month, 1),
        amount: 100000,
      );
      await state.updateSettings(
        state.settings.copyWith(savingsGoalPercent: 20),
      );
      expect(
        InsightEngine(state).generate().map((i) => i.id),
        contains('savings-goal'),
      );

      // Its body spells the salary out, so it must not survive the switch.
      await state.updateSettings(state.settings.copyWith(salaryHidden: true));
      expect(
        InsightEngine(state).generate().map((i) => i.id),
        isNot(contains('savings-goal')),
      );
    });
  });
}
