import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/models/models.dart';
import 'package:hisabh/ui/expense_editor.dart';

Future<AppState> _freshState() async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('cancelling the expense sheet', () {
    testWidgets('the cross closes a new expense without saving it', (
      tester,
    ) async {
      final state = await _freshState();
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add your first expense'));
      await tester.pumpAndSettle();
      expect(find.text('New expense'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, '450');
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();

      expect(find.byType(ExpenseEditorSheet), findsNothing);
      expect(state.expenses, isEmpty);
    });

    testWidgets('an edit is discarded, leaving the original alone', (
      tester,
    ) async {
      final state = await _freshState();
      await state.addExpense(
        title: 'Momo',
        amount: 300,
        category: ExpenseCategory.food,
        date: DateTime.now(),
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      // The dashboard's Recent list sits below the fold and is never built,
      // so open the row from the expenses tab.
      await tester.tap(find.byIcon(Icons.receipt_long_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Momo').first);
      await tester.pumpAndSettle();
      expect(find.text('Edit expense'), findsOneWidget);

      // Field 0 is the amount, field 1 is the title.
      await tester.enterText(find.byType(TextFormField).at(1), 'Pizza');
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();

      expect(find.byType(ExpenseEditorSheet), findsNothing);
      expect(state.expenses.single.title, 'Momo');
      expect(state.expenses.single.amount, 300);
    });

    testWidgets('the cross stays reachable once the form is scrolled', (
      tester,
    ) async {
      final state = await _freshState();
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add your first expense'));
      await tester.pumpAndSettle();

      // The chip rows are horizontal Scrollables inside the form, so reach
      // for the list's own vertical one rather than the last in the tree.
      final form = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      final cancelBefore = tester.getRect(find.byTooltip('Cancel')).top;

      // A plain drag is swallowed whole by the DraggableScrollableSheet
      // growing from 0.92 to 0.95; a fling is what reaches the list.
      await tester.fling(
        find.byType(ListView).last,
        const Offset(0, -300),
        2000,
      );
      await tester.pumpAndSettle();

      final scrolled = tester.state<ScrollableState>(form).position.pixels;
      final cancelMoved =
          (tester.getRect(find.byTooltip('Cancel')).top - cancelBefore).abs();

      // The form scrolled a long way. The header did not scroll with it — it
      // only rode the sheet's own growth from 0.92 to 0.95 of the screen.
      expect(scrolled, greaterThan(200));
      expect(cancelMoved, lessThan(30));

      // Still the way out, with no scrolling back up to find it.
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseEditorSheet), findsNothing);
    });
  });
}
