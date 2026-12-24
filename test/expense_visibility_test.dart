import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/insights/insight_engine.dart';
import 'package:hisabh/models/models.dart';
import 'package:hisabh/ui/expenses_page.dart';
import 'package:hisabh/utils/formatters.dart';

Future<AppState> _freshState() async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('hiding expenses', () {
    testWidgets('the eye masks spending and survives a reload', (tester) async {
      final state = await _freshState();
      await state.addExpense(
        title: 'Rent',
        amount: 20000,
        category: ExpenseCategory.rent,
        date: DateTime.now(),
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      expect(find.text('Rs 20,000'), findsWidgets);
      expect(find.text(kHiddenAmount), findsNothing);

      // Every tab is built at once inside the shell's IndexedStack, so the
      // switch has to be the same switch wherever it is tapped.
      await tester.tap(find.byTooltip('Hide amounts').first);
      await tester.pumpAndSettle();

      expect(find.text('Rs 20,000'), findsNothing);
      expect(find.text(kHiddenAmount), findsWidgets);
      expect(state.settings.expensesHidden, isTrue);

      // A privacy switch that forgets itself is not one.
      final reloaded = AppState();
      await reloaded.load();
      expect(reloaded.settings.expensesHidden, isTrue);

      await tester.tap(find.byTooltip('Show amounts').first);
      await tester.pumpAndSettle();
      expect(find.text('Rs 20,000'), findsWidgets);
    });

    testWidgets('"Left" goes too, since the salary stays on show', (
      tester,
    ) async {
      final state = await _freshState();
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

      expect(find.text('Rs 40,000'), findsWidgets);
      await tester.tap(find.byTooltip('Hide amounts').first);
      await tester.pumpAndSettle();

      // 60,000 - 40,000 would have handed the spend straight back.
      expect(find.text('Rs 40,000'), findsNothing);
      // Pay has its own switch and is untouched by this one.
      expect(find.text('Rs 60,000'), findsWidgets);
    });

    testWidgets('the eye is on the expenses tab itself', (tester) async {
      final state = await _freshState();
      await state.addExpense(
        title: 'Rent',
        amount: 20000,
        category: ExpenseCategory.rent,
        date: DateTime.now(),
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Expenses').last);
      await tester.pumpAndSettle();

      // Scoped to the expenses scaffold: the dashboard has one of its own,
      // and both are offstage-visible inside the shell's IndexedStack.
      final onThisTab = find.descendant(
        of: find.byType(ExpensesPage),
        matching: find.byTooltip('Hide amounts'),
      );
      expect(onThisTab, findsOneWidget);

      await tester.tap(onThisTab);
      await tester.pumpAndSettle();

      expect(state.settings.expensesHidden, isTrue);
      expect(find.text('Rs 20,000'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ExpensesPage),
          matching: find.text(kHiddenAmount),
        ),
        findsWidgets,
      );
    });

    test('insight prose is masked with everything else', () async {
      final state = await _freshState();
      await state.addExpense(
        title: 'Rent',
        amount: 20000,
        category: ExpenseCategory.rent,
        date: DateTime.now(),
      );
      expect(InsightEngine(state).headline(), contains('Rs 20,000'));

      await state.updateSettings(state.settings.copyWith(expensesHidden: true));
      final headline = InsightEngine(state).headline();
      expect(headline, isNot(contains('Rs 20,000')));
      expect(headline, contains(kHiddenAmount));
    });
  });
}
