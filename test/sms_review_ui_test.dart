import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/models/models.dart';

const _card =
    'Dear customer, your Siddhartha Fonepay credit card 445******554 was used '
    'at THE WHEELS PVT KAUSH for purchase of NPR 830.0 on 2026-08-31 16:24:03.';
const _kumari =
    'A/C 043#01 Debited by NPR 5,010.00 on 28/08/2026 10:17:11,SDUIS:1@N.';

Future<AppState> _stateWithQueue(List<String> bodies) async {
  SharedPreferences.setMockInitialValues({
    'flutter.hisabh.smsQueue.v1': jsonEncode([
      for (final b in bodies)
        {'sender': 'Bank', 'body': b, 'receivedAt': '2026-08-31T09:00:00.000'},
    ]),
  });
  final state = AppState();
  await state.load();
  await state.ingestBankAlerts();
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  _duplicateTests();
  _cardIdentityTests();

  testWidgets('the dashboard offers what was found, and adding records it', (
    tester,
  ) async {
    final state = await _stateWithQueue([_card]);
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('1 spend found in your bank alerts'), findsOneWidget);

    await tester.tap(find.text('1 spend found in your bank alerts'));
    await tester.pumpAndSettle();

    expect(find.text('From your bank alerts'), findsOneWidget);
    expect(find.text('Rs 830'), findsOneWidget);
    expect(find.text('THE WHEELS PVT KAUSH'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(state.expenses, hasLength(1));
    expect(state.expenses.single.title, 'THE WHEELS PVT KAUSH');
    expect(state.expenses.single.amount, 830.0);
    expect(state.smsPending, isEmpty);
  });

  testWidgets('nothing is recorded until it is confirmed', (tester) async {
    final state = await _stateWithQueue([_card, _kumari]);
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();

    // Two spends are waiting and the ledger is still untouched.
    expect(find.text('2 spends found in your bank alerts'), findsOneWidget);
    expect(state.expenses, isEmpty);
  });

  testWidgets('"Not an expense" drops it without recording anything', (
    tester,
  ) async {
    final state = await _stateWithQueue([_kumari]);
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();

    await tester.tap(find.text('1 spend found in your bank alerts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not an expense'));
    await tester.pumpAndSettle();

    expect(state.smsPending, isEmpty);
    expect(state.expenses, isEmpty);
  });

  testWidgets('the prompt is absent when nothing was found', (tester) async {
    final state = await _stateWithQueue([
      'A/C 043#01 is credited by NPR 60,000.00 on 28/08/2026 10:17:11',
    ]);
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();

    expect(find.textContaining('found in your bank alerts'), findsNothing);
  });

  testWidgets('the category can be changed before adding', (tester) async {
    final state = await _stateWithQueue([_kumari]);
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();

    await tester.tap(find.text('1 spend found in your bank alerts'));
    await tester.pumpAndSettle();

    // The picker scrolls horizontally; Transport is among the rendered chips.
    // The suggested category leads the row, which can leave this one off its
    // far end.
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Transport'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Transport'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(state.expenses.single.category, ExpenseCategory.transport);
  });
}

void _duplicateTests() {
  group('duplicate protection', () {
    testWidgets('a suggestion matching an existing expense is flagged', (
      tester,
    ) async {
      final state = await _stateWithQueue([_card]);
      // The same 830 on the same day, entered by hand earlier.
      await state.addExpense(
        title: 'Tyres',
        amount: 830.0,
        category: ExpenseCategory.transport,
        date: DateTime(2026, 8, 31, 12),
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('1 spend found in your bank alerts'));
      await tester.pumpAndSettle();

      expect(find.textContaining('already have an expense'), findsOneWidget);
    });

    testWidgets('"Add all" asks before creating duplicates', (tester) async {
      final state = await _stateWithQueue([_card]);
      await state.addExpense(
        title: 'Tyres',
        amount: 830.0,
        category: ExpenseCategory.transport,
        date: DateTime(2026, 8, 31, 12),
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('1 spend found in your bank alerts'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add all'));
      await tester.pumpAndSettle();

      expect(find.text('Some may be duplicates'), findsOneWidget);

      await tester.tap(find.text('Let me check'));
      await tester.pumpAndSettle();

      // Backing out records nothing and keeps the suggestion.
      expect(state.expenses, hasLength(1));
      expect(state.smsPending, hasLength(1));
    });

    testWidgets('with nothing matching, "Add all" just adds', (tester) async {
      final state = await _stateWithQueue([_card, _kumari]);
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('2 spends found in your bank alerts'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add all'));
      await tester.pumpAndSettle();

      expect(find.text('Some may be duplicates'), findsNothing);
      expect(state.expenses, hasLength(2));
      expect(state.smsPending, isEmpty);
    });
  });
}

void _cardIdentityTests() {
  group('each card keeps its own edits', () {
    testWidgets('adding one does not leak its title into the next', (
      tester,
    ) async {
      final state = await _stateWithQueue([_card, _kumari]);
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('2 spends found in your bank alerts'));
      await tester.pumpAndSettle();

      // Newest first: the card purchase, then the Kumari transfer.
      String titleAt(int i) => tester
          .widget<TextField>(find.byType(TextField).at(i))
          .controller!
          .text;

      expect(titleAt(0), 'THE WHEELS PVT KAUSH');
      expect(titleAt(1), 'SDUIS:1@N');

      await tester.enterText(find.byType(TextField).first, 'New tyres');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add').first);
      await tester.pumpAndSettle();

      expect(state.expenses.single.title, 'New tyres');
      // The remaining card must still be its own transaction, untouched.
      expect(state.smsPending, hasLength(1));
      expect(titleAt(0), 'SDUIS:1@N');
    });

    testWidgets('nor its category', (tester) async {
      final state = await _stateWithQueue([_card, _kumari]);
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('2 spends found in your bank alerts'));
      await tester.pumpAndSettle();

      // Set the first card to Transport, then accept it.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Transport').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add').first);
      await tester.pumpAndSettle();

      // The survivor keeps its own guess rather than inheriting Transport.
      await tester.tap(find.widgetWithText(FilledButton, 'Add').first);
      await tester.pumpAndSettle();

      final kumari = state.expenses.firstWhere((e) => e.amount == 5010.00);
      expect(kumari.category, ExpenseCategory.other);
    });
  });
}
