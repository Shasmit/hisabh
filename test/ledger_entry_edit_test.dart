import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/models/models.dart';

Future<AppState> _withEntry(double amount) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();
  final friend = await state.addFriend('Sandip');
  await state.addLedgerEntry(
    friendId: friend.id,
    kind: LedgerKind.lent,
    amount: amount,
    date: DateTime(2026, 8, 1),
    note: 'Concert ticket',
  );
  return state;
}

String _friendId(AppState s) => s.friends.single.id;
double _owed(AppState s) => s.balanceFor(_friendId(s)).net;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('correcting a ledger row', () {
    test('a mistyped amount can be fixed in place', () async {
      final state = await _withEntry(405);
      expect(_owed(state), 405);

      final fixed = state.ledger.single.copyWith(amount: 305);
      expect(await state.updateLedgerEntry(fixed), isTrue);

      expect(_owed(state), 305);
      expect(state.ledger, hasLength(1), reason: 'corrected, not duplicated');
    });

    test('the row keeps its identity through the correction', () async {
      final state = await _withEntry(405);
      final before = state.ledger.single;

      await state.updateLedgerEntry(before.copyWith(amount: 305));

      expect(state.ledger.single.id, before.id);
      expect(state.ledger.single.friendId, before.friendId);
      expect(state.ledger.single.note, 'Concert ticket');
    });

    test('the kind, date and note are editable too', () async {
      final state = await _withEntry(405);

      await state.updateLedgerEntry(
        state.ledger.single.copyWith(
          kind: LedgerKind.borrowed,
          amount: 305,
          date: DateTime(2026, 7, 20),
          note: 'Taxi',
        ),
      );

      final entry = state.ledger.single;
      expect(entry.kind, LedgerKind.borrowed);
      expect(entry.date, DateTime(2026, 7, 20));
      expect(entry.note, 'Taxi');
      expect(_owed(state), -305, reason: 'borrowed flips the direction');
    });

    test('a corrected settlement is still a settlement', () async {
      final state = await _withEntry(405);
      await state.settleUp(_friendId(state), amount: 200);
      final settlement = state.lastSettlementFor(_friendId(state))!;

      await state.updateLedgerEntry(settlement.copyWith(amount: 100));

      expect(state.lastSettlementFor(_friendId(state))?.amount, 100);
      expect(_owed(state), 305);
    });

    test('rows generated from an expense are refused', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.load();
      final friend = await state.addFriend('Sandip');
      await state.addExpense(
        title: 'Dinner',
        amount: 900,
        category: ExpenseCategory.food,
        date: DateTime(2026, 8, 1),
        splits: [ExpenseSplit(friendId: friend.id, amount: 405)],
      );

      final derived = state.ledger.single;
      expect(derived.expenseId, isNotNull);
      expect(
        await state.updateLedgerEntry(derived.copyWith(amount: 305)),
        isFalse,
      );
      expect(_owed(state), 405, reason: 'the expense is the source of truth');
    });

    test('an unknown row changes nothing', () async {
      final state = await _withEntry(405);
      final ghost = LedgerEntry(
        id: 'not-a-real-id',
        friendId: _friendId(state),
        kind: LedgerKind.lent,
        amount: 1,
        date: DateTime(2026, 8, 1),
      );

      expect(await state.updateLedgerEntry(ghost), isFalse);
      expect(state.ledger, hasLength(1));
      expect(_owed(state), 405);
    });

    test('a corrected date re-sorts the ledger', () async {
      final state = await _withEntry(405);
      await state.addLedgerEntry(
        friendId: _friendId(state),
        kind: LedgerKind.lent,
        amount: 100,
        date: DateTime(2026, 8, 10),
        note: 'Later',
      );
      expect(state.ledger.first.note, 'Later');

      final ticket = state.ledger.firstWhere((e) => e.note == 'Concert ticket');
      await state.updateLedgerEntry(
        ticket.copyWith(date: DateTime(2026, 9, 1)),
      );

      expect(state.ledger.first.note, 'Concert ticket');
    });

    test('the correction survives a reload', () async {
      final state = await _withEntry(405);
      await state.updateLedgerEntry(state.ledger.single.copyWith(amount: 305));

      final reloaded = AppState();
      await reloaded.load();
      expect(reloaded.ledger.single.amount, 305);
    });
  });

  group('editing from the friend page', () {
    Future<void> openEntry(WidgetTester tester, AppState state) async {
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.groups_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sandip').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Concert ticket'));
      await tester.pumpAndSettle();
    }

    testWidgets('tapping a row opens it prefilled', (tester) async {
      final state = await _withEntry(405);
      await openEntry(tester, state);

      expect(find.text('Edit this entry'), findsOneWidget);
      expect(
        find.textContaining('Correcting a row with Sandip'),
        findsOneWidget,
      );
      expect(find.text('Save changes'), findsOneWidget);

      final amount = tester.widget<TextFormField>(
        find.byType(TextFormField).first,
      );
      expect(amount.controller!.text, '405');
    });

    testWidgets('the friend picker is out of the way', (tester) async {
      final state = await _withEntry(405);
      await openEntry(tester, state);

      expect(find.byType(FilterChip), findsNothing);
    });

    testWidgets('saving a new figure updates the balance', (tester) async {
      final state = await _withEntry(405);
      await openEntry(tester, state);

      await tester.enterText(find.byType(TextFormField).first, '305');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save changes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(_owed(state), 305);
      expect(state.ledger, hasLength(1));
      expect(find.text('Rs 305'), findsWidgets);
    });

    testWidgets('an expense-derived row says where to fix it', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.load();
      final friend = await state.addFriend('Sandip');
      await state.addExpense(
        title: 'Dinner',
        amount: 900,
        category: ExpenseCategory.food,
        date: DateTime(2026, 8, 1),
        splits: [ExpenseSplit(friendId: friend.id, amount: 405)],
      );

      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.groups_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sandip').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share of "Dinner"'));
      await tester.pumpAndSettle();

      expect(find.text('Edit this entry'), findsNothing);
      expect(
        find.textContaining('edit the expense to change it'),
        findsOneWidget,
      );
    });
  });
}
