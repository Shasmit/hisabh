import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/ui/widgets/app_logo.dart';
import 'package:hisabh/data/settings.dart';
import 'package:hisabh/insights/insight_engine.dart';
import 'package:hisabh/models/models.dart';

Future<AppState> _freshState() async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('expense maths', () {
    test('a split bill only costs me my share', () {
      final expense = Expense(
        id: '1',
        title: 'Dinner',
        amount: 3000,
        category: ExpenseCategory.food,
        date: DateTime.now(),
        splits: const [
          ExpenseSplit(friendId: 'a', amount: 1000),
          ExpenseSplit(friendId: 'b', amount: 1000),
        ],
      );
      expect(expense.splitTotal, 2000);
      expect(expense.myShare, 1000);
      expect(expense.isShared, isTrue);
    });

    test('splitting an expense puts the shares on the ledger', () async {
      final state = await _freshState();
      final friend = await state.addFriend('Ramesh');
      await state.addExpense(
        title: 'Lunch',
        amount: 900,
        category: ExpenseCategory.food,
        date: DateTime.now(),
        splits: [ExpenseSplit(friendId: friend.id, amount: 300)],
      );

      expect(state.balanceFor(friend.id).net, 300);
      expect(state.totalReceivable, 300);
      expect(AppState.netTotal(state.expenses), 600);
      expect(AppState.grossTotal(state.expenses), 900);
    });

    test('deleting an expense removes the shares it created', () async {
      final state = await _freshState();
      final friend = await state.addFriend('Sita');
      final expense = await state.addExpense(
        title: 'Cab',
        amount: 500,
        category: ExpenseCategory.transport,
        date: DateTime.now(),
        splits: [ExpenseSplit(friendId: friend.id, amount: 250)],
      );

      await state.deleteExpense(expense.id);
      expect(state.ledger, isEmpty);
      expect(state.totalReceivable, 0);
    });
  });

  group('ledger', () {
    test('repayments reduce the balance and settle-up zeroes it', () async {
      final state = await _freshState();
      final friend = await state.addFriend('Bikash');

      await state.addLedgerEntry(
        friendId: friend.id,
        kind: LedgerKind.lent,
        amount: 5000,
        date: DateTime.now(),
      );
      await state.addLedgerEntry(
        friendId: friend.id,
        kind: LedgerKind.received,
        amount: 2000,
        date: DateTime.now(),
      );
      expect(state.balanceFor(friend.id).net, 3000);

      await state.settleUp(friend.id);
      expect(state.balanceFor(friend.id).net, 0);
      expect(state.balanceFor(friend.id).isSettled, isTrue);
    });

    test('borrowing flips the balance to money I owe', () async {
      final state = await _freshState();
      final friend = await state.addFriend('Anita');
      await state.addLedgerEntry(
        friendId: friend.id,
        kind: LedgerKind.borrowed,
        amount: 800,
        date: DateTime.now(),
      );
      final balance = state.balanceFor(friend.id);
      expect(balance.iOwe, isTrue);
      expect(state.totalPayable, 800);
      expect(state.totalReceivable, 0);
    });
  });

  group('insights', () {
    test('flags an over-budget month', () async {
      final state = await _freshState();
      await state.updateSettings(const Settings(monthlyBudget: 1000));
      await state.addExpense(
        title: 'Splurge',
        amount: 2500,
        category: ExpenseCategory.shopping,
        date: DateTime.now(),
      );

      final insights = InsightEngine(state).generate();
      expect(insights.any((i) => i.id == 'over-budget'), isTrue);
      expect(insights.first.tone, InsightTone.alert);
    });

    test('health score stays inside 0-100 with no data', () async {
      final state = await _freshState();
      final score = InsightEngine(state).healthScore();
      expect(score.value, inInclusiveRange(0, 100));
    });
  });

  group('backup import', () {
    test('rejects a file it cannot read at all', () async {
      final state = await _freshState();
      expect(() => state.importJson('not json'), throwsFormatException);
      expect(() => state.importJson('[]'), throwsFormatException);
      expect(() => state.importJson('{"version": 1}'), throwsFormatException);
      expect(state.friends, isEmpty);
    });

    test('skips a record it cannot read and keeps the rest', () async {
      final state = await _freshState();
      final result = await state.importJson(
        '{"friends": [{"id": "f1", "name": "Ramesh"}, {"name": "No id"}], '
        '"expenses": [{"id": "e1", "title": "Chiya", "amount": 50, '
        '"category": "food", "date": "2026-10-01T00:00:00.000"}]}',
      );

      expect(result.friends, 1);
      expect(result.expenses, 1);
      expect(result.problems, hasLength(1));
      expect(result.problems.single.section, 'friends');
      expect(result.summary, contains('skipped 1 unreadable record'));
      expect(state.friends, hasLength(1));
      expect(state.expenses, hasLength(1));
    });

    test('a section that is not a list is reported, not fatal', () async {
      final state = await _freshState();
      final result = await state.importJson(
        '{"friends": [{"id": "f1", "name": "Ramesh"}], "trips": "nope"}',
      );
      expect(result.friends, 1);
      expect(result.problems.single.section, 'trips');
      expect(state.friends, hasLength(1));
    });

    test('reads a trip saved in the older member shape', () async {
      final state = await _freshState();
      // Older exports keyed members on "id", spelled the organiser "__me__"
      // and repeated the per-head target on every member as "budget".
      final result = await state.importJson(
        '{"trips": [{"id": "t1", "name": "Mandan Deupur", '
        '"startDate": "2026-10-03T00:00:00.000", '
        '"members": [{"id": "__me__", "budget": 1950.0}, '
        '{"id": "f1", "budget": 1950.0}]}]}',
      );

      expect(result.trips, 1);
      expect(result.problems, isEmpty);
      final trip = state.trips.single;
      expect(trip.members.map((m) => m.friendId), [kTripSelfId, 'f1']);
      // No status in the file meant everyone was going.
      expect(trip.members.every((m) => m.isGoing), isTrue);
      expect(trip.targetPerHead, 1950.0);
    });

    test('merges on id, so importing twice is not double counting', () async {
      final state = await _freshState();
      const doc =
          '{"friends": [{"id": "f1", "name": "Ramesh"}], '
          '"ledger": [{"id": "l1", "friendId": "f1", "kind": "lent", '
          '"amount": 500, "date": "2026-08-01T00:00:00.000"}]}';
      final first = await state.importJson(doc);
      expect(first.friends, 1);
      expect(first.ledger, 1);

      final second = await state.importJson(doc);
      expect(second.isEmpty, isTrue);
      expect(state.friends, hasLength(1));
      expect(state.ledger, hasLength(1));
      expect(state.balanceFor('f1').net, 500);
    });

    test('leaves settings alone when the payload has none', () async {
      final state = await _freshState();
      await state.updateSettings(const Settings(monthlyBudget: 45000));
      await state.importJson('{"friends": [{"id": "f1", "name": "Ramesh"}]}');
      expect(state.settings.monthlyBudget, 45000);
    });

    test('the seed marker survives erasing your data', () async {
      final state = await _freshState();
      expect(await state.store.isSeeded('bhadra-khata'), isFalse);
      await state.store.markSeeded('bhadra-khata');
      expect(await state.store.isSeeded('bhadra-khata'), isTrue);

      // Erasing should not make seeded entries come back on the next launch.
      await state.clearAll();
      expect(await state.store.isSeeded('bhadra-khata'), isTrue);
      expect(await state.store.isSeeded('something-else'), isFalse);
    });

    test('bhadra khata reproduces the sheet totals', () async {
      final state = await _freshState();
      final raw = File('assets/data/bhadra-khata.json').readAsStringSync();
      final result = await state.importJson(raw);
      expect(result.friends, 9);
      expect(result.ledger, 14);

      // The SUB TOTAL row of the settlement sheet.
      const expected = {
        'Sarga': 1489.0,
        'Ankit': 0.0,
        'Birat': 0.0,
        'Roshan': 0.0,
        'Diwas': 1057.0,
        'Sandip': 405.0,
        'Prabin': 0.0,
        'Pragyan Dai': 742.0,
        'Sandesh Dai': 110.0,
      };
      for (final b in state.balances) {
        expect(b.net, expected[b.friend.name], reason: b.friend.name);
      }
      expect(state.totalReceivable, 3803);
    });
  });

  testWidgets('app boots to the dashboard', (tester) async {
    final state = await _freshState();
    await state.addExpense(
      title: 'Morning coffee',
      amount: 180,
      category: ExpenseCategory.food,
      date: DateTime.now(),
    );
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();

    // The wordmark is the logo now, not a Text.
    expect(find.byType(AppLogo), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Add expense'), findsOneWidget);
  });

  testWidgets('every tab FAB has its own hero tag', (tester) async {
    // The tabs sit in one IndexedStack, so all their FABs are mounted at once.
    // Sharing the default hero tag throws "multiple heroes share the same tag".
    final state = await _freshState();
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();

    final tags = tester
        .widgetList<FloatingActionButton>(
          // IndexedStack marks the inactive tabs offstage, but their heroes
          // are still in the tree — which is the whole problem.
          find.byType(FloatingActionButton, skipOffstage: false),
        )
        .map((fab) => fab.heroTag)
        .toList();
    expect(tags, hasLength(greaterThan(1)));
    // Unset tags all share one const default, so requiring an explicit String
    // catches a new FAB that forgot one before it can collide with anything.
    expect(tags.every((t) => t is String), isTrue, reason: 'tags: $tags');
    expect(tags.toSet(), hasLength(tags.length), reason: 'tags: $tags');

    // Switching tabs is what actually drives the hero machinery.
    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('deleting an expense', () {
    Future<void> pumpWithExpense(WidgetTester tester, AppState state) async {
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
    }

    testWidgets('a swipe asks first and cancelling keeps it', (tester) async {
      final state = await _freshState();
      await state.addExpense(
        title: 'Momo',
        amount: 450,
        category: ExpenseCategory.food,
        date: DateTime.now(),
      );
      await pumpWithExpense(tester, state);

      await tester.drag(find.text('Momo'), const Offset(-500, 0));
      await tester.pumpAndSettle();

      // The sheet names the action and previews the row it will remove.
      expect(find.text('Delete this expense?'), findsOneWidget);
      expect(find.text('Momo'), findsWidgets);
      expect(find.text('Rs 450'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Backing out must leave the row where it was.
      expect(state.expenses, hasLength(1));
      expect(find.text('Momo'), findsWidgets);
    });

    testWidgets('confirming deletes it', (tester) async {
      final state = await _freshState();
      await state.addExpense(
        title: 'Momo',
        amount: 450,
        category: ExpenseCategory.food,
        date: DateTime.now(),
      );
      await pumpWithExpense(tester, state);

      await tester.drag(find.text('Momo'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(state.expenses, isEmpty);
    });

    testWidgets('a shared expense says the friends\' shares go too', (
      tester,
    ) async {
      final state = await _freshState();
      final friend = await state.addFriend('Ramesh');
      await state.addExpense(
        title: 'Team lunch',
        amount: 3000,
        category: ExpenseCategory.food,
        date: DateTime.now(),
        splits: [ExpenseSplit(friendId: friend.id, amount: 1000)],
      );
      await pumpWithExpense(tester, state);

      await tester.drag(find.text('Team lunch'), const Offset(-500, 0));
      await tester.pumpAndSettle();

      expect(find.textContaining('1 share'), findsOneWidget);
      expect(find.text('Team lunch'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(state.balanceFor(friend.id).net, 1000);
    });
  });

  group('settling and unsettling', () {
    test('settle up flags the row it writes', () async {
      final state = await _freshState();
      final f = await state.addFriend('Ramesh');
      await state.addLedgerEntry(
        friendId: f.id,
        kind: LedgerKind.lent,
        amount: 5000,
        date: DateTime(2026, 8, 1),
      );
      await state.settleUp(f.id);

      expect(state.balanceFor(f.id).isSettled, isTrue);
      final settlement = state.lastSettlementFor(f.id);
      expect(settlement, isNotNull);
      expect(settlement!.settlement, isTrue);
      expect(settlement.amount, 5000);
    });

    test('unsettling removes the row and restores the balance', () async {
      final state = await _freshState();
      final f = await state.addFriend('Ramesh');
      await state.addLedgerEntry(
        friendId: f.id,
        kind: LedgerKind.lent,
        amount: 5000,
        date: DateTime(2026, 8, 1),
      );
      await state.settleUp(f.id);
      expect(state.ledger, hasLength(2));

      final removed = await state.unsettle(f.id);
      expect(removed, isNotNull);
      // Removed, not compensated: an accidental settlement leaves no trace.
      expect(state.ledger, hasLength(1));
      expect(state.balanceFor(f.id).net, 5000);
      expect(state.lastSettlementFor(f.id), isNull);
    });

    test(
      'a settlement is still undoable once the balance is non-zero',
      () async {
        final state = await _freshState();
        final f = await state.addFriend('Ramesh');
        await state.addLedgerEntry(
          friendId: f.id,
          kind: LedgerKind.lent,
          amount: 5000,
          date: DateTime(2026, 8, 1),
        );
        await state.settleUp(f.id);
        // Lent again after settling, so the balance is no longer zero.
        await state.addLedgerEntry(
          friendId: f.id,
          kind: LedgerKind.lent,
          amount: 800,
          date: DateTime(2026, 8, 20),
        );
        expect(state.balanceFor(f.id).net, 800);

        expect(state.lastSettlementFor(f.id), isNotNull);
        await state.unsettle(f.id);
        // The later lending survives; only the settlement went.
        expect(state.balanceFor(f.id).net, 5800);
      },
    );

    test('only the most recent settlement is undone', () async {
      final state = await _freshState();
      final f = await state.addFriend('Ramesh');
      await state.addLedgerEntry(
        friendId: f.id,
        kind: LedgerKind.lent,
        amount: 1000,
        date: DateTime(2026, 6, 1),
      );
      await state.settleUp(f.id);
      await state.addLedgerEntry(
        friendId: f.id,
        kind: LedgerKind.lent,
        amount: 2000,
        date: DateTime(2026, 7, 1),
      );
      await state.settleUp(f.id);

      await state.unsettle(f.id);
      expect(state.balanceFor(f.id).net, 2000);
      // The older settlement is still there.
      expect(state.lastSettlementFor(f.id), isNotNull);
    });

    test('a settlement from an older build is still recognised', () async {
      final state = await _freshState();
      final f = await state.addFriend('Ramesh');
      await state.addLedgerEntry(
        friendId: f.id,
        kind: LedgerKind.lent,
        amount: 400,
        date: DateTime(2026, 8, 1),
      );
      // Written before the flag existed: note only, settlement false.
      await state.addLedgerEntry(
        friendId: f.id,
        kind: LedgerKind.received,
        amount: 400,
        date: DateTime(2026, 8, 2),
        note: 'Settled up',
      );
      expect(state.lastSettlementFor(f.id), isNotNull);
      await state.unsettle(f.id);
      expect(state.balanceFor(f.id).net, 400);
    });

    test('unsettling a friend who was never settled does nothing', () async {
      final state = await _freshState();
      final f = await state.addFriend('Ramesh');
      expect(await state.unsettle(f.id), isNull);
      expect(state.ledger, isEmpty);
    });

    test('the flag survives a backup round trip', () async {
      final state = await _freshState();
      final f = await state.addFriend('Ramesh');
      await state.addLedgerEntry(
        friendId: f.id,
        kind: LedgerKind.lent,
        amount: 900,
        date: DateTime(2026, 8, 1),
      );
      await state.settleUp(f.id);
      final json = await state.store.exportJson();

      final fresh = await _freshState();
      await fresh.importJson(json);
      expect(fresh.lastSettlementFor(f.id)?.settlement, isTrue);
    });
  });
}
