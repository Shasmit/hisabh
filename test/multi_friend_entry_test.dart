import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/models/models.dart';

Future<AppState> _withFriends(List<String> names) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();
  for (final name in names) {
    await state.addFriend(name);
  }
  return state;
}

String _idOf(AppState s, String name) =>
    s.friends.firstWhere((f) => f.name == name).id;

double _owed(AppState s, String name) => s.balanceFor(_idOf(s, name)).net;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('lending the same amount to several people', () {
    test('every friend picked gets their own row', () async {
      final state = await _withFriends(['Sandip', 'Sarga', 'Ankit']);

      final written = await state.addLedgerEntries(
        friendIds: state.friends.map((f) => f.id),
        kind: LedgerKind.lent,
        amount: 500,
        date: DateTime(2026, 8, 1),
        note: 'Trek fund',
      );

      expect(written, 3);
      expect(state.ledger, hasLength(3));
      expect(_owed(state, 'Sandip'), 500);
      expect(_owed(state, 'Sarga'), 500);
      expect(_owed(state, 'Ankit'), 500);
    });

    test('the amount is per person, not a pot to divide', () async {
      final state = await _withFriends(['Sandip', 'Sarga']);

      await state.addLedgerEntries(
        friendIds: state.friends.map((f) => f.id),
        kind: LedgerKind.lent,
        amount: 500,
        date: DateTime(2026, 8, 1),
      );

      expect(state.totalReceivable, 1000);
    });

    test('each row stands alone afterwards', () async {
      final state = await _withFriends(['Sandip', 'Sarga']);
      await state.addLedgerEntries(
        friendIds: state.friends.map((f) => f.id),
        kind: LedgerKind.lent,
        amount: 500,
        date: DateTime(2026, 8, 1),
      );

      // Sandip pays back; Sarga's loan is untouched.
      await state.settleUp(_idOf(state, 'Sandip'));
      expect(_owed(state, 'Sandip'), 0);
      expect(_owed(state, 'Sarga'), 500);
    });

    test('the note and kind carry to every row', () async {
      final state = await _withFriends(['Sandip', 'Sarga']);

      await state.addLedgerEntries(
        friendIds: state.friends.map((f) => f.id),
        kind: LedgerKind.borrowed,
        amount: 200,
        date: DateTime(2026, 8, 1),
        note: '  Taxi  ',
      );

      expect(state.ledger.every((e) => e.note == 'Taxi'), isTrue);
      expect(state.ledger.every((e) => e.kind == LedgerKind.borrowed), isTrue);
      expect(_owed(state, 'Sandip'), -200);
    });

    test('a repeated id is written once, not twice', () async {
      final state = await _withFriends(['Sandip']);
      final id = _idOf(state, 'Sandip');

      final written = await state.addLedgerEntries(
        friendIds: [id, id, id],
        kind: LedgerKind.lent,
        amount: 500,
        date: DateTime(2026, 8, 1),
      );

      expect(written, 1);
      expect(_owed(state, 'Sandip'), 500);
    });

    test('nobody picked writes nothing', () async {
      final state = await _withFriends(['Sandip']);

      expect(
        await state.addLedgerEntries(
          friendIds: const [],
          kind: LedgerKind.lent,
          amount: 500,
          date: DateTime(2026, 8, 1),
        ),
        0,
      );
      expect(state.ledger, isEmpty);
    });

    test('rows written together get distinct ids', () async {
      final state = await _withFriends(['Sandip', 'Sarga', 'Ankit']);
      await state.addLedgerEntries(
        friendIds: state.friends.map((f) => f.id),
        kind: LedgerKind.lent,
        amount: 500,
        date: DateTime(2026, 8, 1),
      );

      expect(state.ledger.map((e) => e.id).toSet(), hasLength(3));
    });

    test('one friend still goes through the single-entry door', () async {
      final state = await _withFriends(['Sandip']);
      await state.addLedgerEntry(
        friendId: _idOf(state, 'Sandip'),
        kind: LedgerKind.lent,
        amount: 500,
        date: DateTime(2026, 8, 1),
      );

      expect(state.ledger, hasLength(1));
      expect(_owed(state, 'Sandip'), 500);
    });
  });

  group('the ledger editor sheet', () {
    Future<void> openEditor(WidgetTester tester, AppState state) async {
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.groups_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Record'));
      await tester.pumpAndSettle();
    }

    /// The sheet is taller than the test window, so the save button starts
    /// below the fold.
    Future<void> tapSave(WidgetTester tester, String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    testWidgets('picking several writes one row each', (tester) async {
      final state = await _withFriends(['Sandip', 'Sarga', 'Ankit']);
      await openEditor(tester, state);

      await tester.tap(find.widgetWithText(FilterChip, 'Sandip'));
      await tester.tap(find.widgetWithText(FilterChip, 'Sarga'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '500');
      await tester.pumpAndSettle();

      expect(find.text('Amount each'), findsOneWidget);
      expect(
        find.text(
          'Rs 500 each, one row per person — Rs 1,000 across '
          '2 friends.',
        ),
        findsOneWidget,
      );

      await tapSave(tester, 'Save 2 entries');

      expect(_owed(state, 'Sandip'), 500);
      expect(_owed(state, 'Sarga'), 500);
      expect(_owed(state, 'Ankit'), 0);
    });

    testWidgets('a chip tapped twice comes back off', (tester) async {
      final state = await _withFriends(['Sandip', 'Sarga']);
      await openEditor(tester, state);

      await tester.tap(find.widgetWithText(FilterChip, 'Sandip'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Sandip'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '500');
      await tester.pumpAndSettle();
      await tapSave(tester, 'Save to ledger');

      expect(find.text('Pick a friend first.'), findsOneWidget);
      expect(state.ledger, isEmpty);
    });

    testWidgets('Select all picks everyone, then clears', (tester) async {
      final state = await _withFriends(['Sandip', 'Sarga', 'Ankit']);
      await openEditor(tester, state);

      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('Friends · 3 picked'), findsOneWidget);

      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('Friends · 3 picked'), findsNothing);
      expect(find.text('Save to ledger'), findsOneWidget);

      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '500');
      await tester.pumpAndSettle();
      await tapSave(tester, 'Save 3 entries');

      expect(state.totalReceivable, 1500);
      expect(find.text('Rs 500 recorded against 3 friends'), findsOneWidget);
    });

    testWidgets('opened from a friend it stays locked to them', (tester) async {
      final state = await _withFriends(['Sandip', 'Sarga']);
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.groups_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sandip').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Add entry'));
      await tester.pumpAndSettle();

      expect(find.text('With Sandip.'), findsOneWidget);
      expect(find.byType(FilterChip), findsNothing);

      await tester.enterText(find.byType(TextFormField).first, '500');
      await tester.pumpAndSettle();
      await tapSave(tester, 'Save to ledger');

      expect(_owed(state, 'Sandip'), 500);
      expect(_owed(state, 'Sarga'), 0);
    });
  });
}
