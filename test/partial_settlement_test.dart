import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/models/models.dart';

Future<AppState> _withDebt(double amount) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();
  final friend = await state.addFriend('Sarga');
  await state.addLedgerEntry(
    friendId: friend.id,
    kind: LedgerKind.lent,
    amount: amount,
    date: DateTime(2026, 8, 1),
  );
  return state;
}

String _friendId(AppState s) => s.friends.single.id;
double _owed(AppState s) => s.balanceFor(_friendId(s)).net;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('paying back in instalments', () {
    test('a part payment leaves the rest open', () async {
      final state = await _withDebt(1000);

      expect(await state.settleUp(_friendId(state), amount: 300), 300);
      expect(_owed(state), 700);
      expect(state.balanceFor(_friendId(state)).isSettled, isFalse);
    });

    test('instalments add up until the balance closes', () async {
      final state = await _withDebt(1000);

      await state.settleUp(_friendId(state), amount: 300);
      await state.settleUp(_friendId(state), amount: 200);
      expect(_owed(state), 500);

      await state.settleUp(_friendId(state), amount: 500);
      expect(_owed(state), 0);
      expect(state.balanceFor(_friendId(state)).isSettled, isTrue);
    });

    test('no amount still means settle in full, as it always did', () async {
      final state = await _withDebt(1000);

      expect(await state.settleUp(_friendId(state)), 1000);
      expect(_owed(state), 0);
    });

    test('overpaying flips the balance the other way', () async {
      final state = await _withDebt(320);

      // Sandip owes 320 but hands over 390, because he already covered 70 of
      // my share somewhere else. I am now 70 down to him.
      expect(await state.settleUp(_friendId(state), amount: 390), 390);
      expect(_owed(state), -70);
      expect(state.balanceFor(_friendId(state)).iOwe, isTrue);
    });

    test('an overpayment goes in as the one payment that happened', () async {
      final state = await _withDebt(320);
      await state.settleUp(_friendId(state), amount: 390);

      final settlements = state.ledger
          .where((e) => e.looksLikeSettlement)
          .toList();
      expect(settlements, hasLength(1));
      expect(settlements.single.amount, 390);
      expect(settlements.single.note, 'Settled up, overpaid');
    });

    test('an overpayment is undoable in one step', () async {
      final state = await _withDebt(320);
      await state.settleUp(_friendId(state), amount: 390);

      await state.unsettle(_friendId(state));
      expect(_owed(state), 320);
    });

    test('overpaying works when I am the one who owes', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.load();
      final friend = await state.addFriend('Ankit');
      await state.addLedgerEntry(
        friendId: friend.id,
        kind: LedgerKind.borrowed,
        amount: 320,
        date: DateTime(2026, 8, 1),
      );

      expect(await state.settleUp(friend.id, amount: 390), 390);
      expect(state.balanceFor(friend.id).net, 70);
      expect(state.balanceFor(friend.id).owesMe, isTrue);
    });

    test('a sliver over the balance still just closes it', () async {
      final state = await _withDebt(1000);

      await state.settleUp(_friendId(state), amount: 1000.005);
      expect(_owed(state), 0);
      expect(state.lastSettlementFor(_friendId(state))?.note, 'Settled up');
    });

    test('a near-full payment closes it rather than leaving paisa', () async {
      final state = await _withDebt(1000);

      // Rounded splits leave remainders that could never be cleared by hand.
      await state.settleUp(_friendId(state), amount: 999.995);
      expect(_owed(state), 0);
      expect(state.balanceFor(_friendId(state)).isSettled, isTrue);
    });

    test('nothing is recorded for a zero or settled balance', () async {
      final state = await _withDebt(1000);

      expect(await state.settleUp(_friendId(state), amount: 0), 0);
      expect(_owed(state), 1000);

      await state.settleUp(_friendId(state));
      expect(await state.settleUp(_friendId(state), amount: 100), 0);
    });

    test('it works the same way when I am the one who owes', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.load();
      final friend = await state.addFriend('Ankit');
      await state.addLedgerEntry(
        friendId: friend.id,
        kind: LedgerKind.borrowed,
        amount: 800,
        date: DateTime(2026, 8, 1),
      );

      await state.settleUp(friend.id, amount: 300);
      expect(state.balanceFor(friend.id).net, -500);
      expect(state.balanceFor(friend.id).iOwe, isTrue);
    });

    test('a part payment is undoable like any settlement', () async {
      final state = await _withDebt(1000);
      await state.settleUp(_friendId(state), amount: 400);

      expect(state.lastSettlementFor(_friendId(state))?.amount, 400);
      await state.unsettle(_friendId(state));
      expect(_owed(state), 1000);
    });

    test('part payments are labelled as such in the ledger', () async {
      final state = await _withDebt(1000);
      await state.settleUp(_friendId(state), amount: 400);
      await state.settleUp(_friendId(state), amount: 600);

      final notes = state.ledger
          .where((e) => e.looksLikeSettlement)
          .map((e) => e.note)
          .toList();
      expect(notes, containsAll(['Part payment', 'Settled up']));
    });
  });

  group('the settle sheet', () {
    Future<void> openSheet(WidgetTester tester, AppState state) async {
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.groups_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sarga').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Settle up'));
      await tester.pumpAndSettle();
    }

    testWidgets('it opens prefilled with the whole balance', (tester) async {
      final state = await _withDebt(1000);
      await openSheet(tester, state);

      expect(find.text('Settle up with Sarga'), findsOneWidget);
      final field = tester.widget<TextFormField>(find.byType(TextFormField));
      expect(field.controller!.text, '1,000');
      expect(find.text('This closes the balance.'), findsOneWidget);
    });

    testWidgets('typing less shows what stays open', (tester) async {
      final state = await _withDebt(1000);
      await openSheet(tester, state);

      await tester.enterText(find.byType(TextFormField), '300');
      await tester.pumpAndSettle();

      expect(find.text('Rs 700 stays open after this.'), findsOneWidget);
      expect(find.text('Record part payment'), findsOneWidget);

      await tester.tap(find.text('Record part payment'));
      await tester.pumpAndSettle();

      expect(_owed(state), 700);
    });

    testWidgets('more than is owed shows the balance turning around', (
      tester,
    ) async {
      final state = await _withDebt(320);
      await openSheet(tester, state);

      await tester.enterText(find.byType(TextFormField), '390');
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Sarga will have Rs 70 coming back'),
        findsOneWidget,
      );

      await tester.tap(find.text('Record overpayment'));
      await tester.pumpAndSettle();

      expect(_owed(state), -70);
    });

    testWidgets('zero is still refused', (tester) async {
      final state = await _withDebt(1000);
      await openSheet(tester, state);

      await tester.enterText(find.byType(TextFormField), '0');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record part payment'));
      await tester.pumpAndSettle();

      expect(find.text('Enter an amount'), findsOneWidget);
      expect(_owed(state), 1000, reason: 'nothing should have been recorded');
    });

    testWidgets('the Half shortcut fills in half', (tester) async {
      final state = await _withDebt(1000);
      await openSheet(tester, state);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Half'));
      await tester.pumpAndSettle();

      final field = tester.widget<TextFormField>(find.byType(TextFormField));
      expect(field.controller!.text, '500');
    });
  });
}
