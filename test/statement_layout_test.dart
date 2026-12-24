import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/models/models.dart';
import 'package:hisabh/ui/expense_editor.dart';
import 'package:hisabh/ui/friend_detail_page.dart';
import 'package:hisabh/ui/ledger_editor.dart';
import 'package:hisabh/ui/salary_page.dart';
import 'package:hisabh/ui/trip_detail_page.dart';
import 'package:hisabh/ui/trips_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every screen, at the sizes and settings most likely to break a layout.
/// An overflow or a layout assertion anywhere fails the case it happened in.
void main() {
  Future<AppState> seeded({required bool empty, required String theme}) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.load();
    await state.updateSettings(
      state.settings.copyWith(themeMode: theme, monthlyBudget: 60000),
    );
    if (empty) return state;

    final now = DateTime.now();
    final friend = await state.addFriend('Bishnu Prasad Adhikari Sharma');
    final other = await state.addFriend('Om');
    for (final (i, category) in ExpenseCategory.values.indexed) {
      await state.addExpense(
        title: 'A fairly long description of what this one was for $i',
        amount: 1234567.5 + i,
        category: category,
        date: now.subtract(Duration(days: i * 3)),
        splits: i == 0
            ? [
                ExpenseSplit(friendId: friend.id, amount: 400000),
                ExpenseSplit(friendId: other.id, amount: 300000),
              ]
            : const [],
      );
    }
    await state.addLedgerEntry(
      friendId: other.id,
      kind: LedgerKind.borrowed,
      amount: 9876543.21,
      date: now,
      note: 'A long note about where the money went',
    );
    await state.setSalary(
      forMonth: DateTime(now.year, now.month),
      receivedOn: DateTime(now.year, now.month, 4),
      amount: 74070000,
    );
    final trip = await state.addTrip(
      name: 'Annapurna Base Camp Trek With Everyone From The Office',
      startDate: now,
      endDate: now.add(const Duration(days: 5)),
      targetPerHead: 12345000,
      members: [
        const TripMember(friendId: kTripSelfId),
        TripMember(friendId: friend.id),
        TripMember(friendId: other.id, status: TripMemberStatus.maybe),
      ],
    );
    await state.addTripContribution(
      trip.id,
      friendId: friend.id,
      amount: 12345000,
      date: now,
    );
    await state.addTripExpense(
      trip.id,
      title: 'Jeep hire there and back again',
      amount: 8024250,
      date: now,
    );
    return state;
  }

  for (final (name, size, scale, theme, empty) in [
    ('narrow with long amounts', const Size(320, 640), 1.0, 'light', false),
    ('large text', const Size(360, 780), 2.0, 'light', false),
    ('dark', const Size(390, 844), 1.0, 'dark', false),
    ('just past the wide breakpoint', const Size(560, 900), 1.0, 'dark', false),
    ('landscape', const Size(844, 390), 1.0, 'light', false),
    ('nothing recorded, large text', const Size(320, 640), 2.0, 'light', true),
  ]) {
    testWidgets('screens lay out: $name', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final state = await seeded(empty: empty, theme: theme);
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      Future<void> sweep(String where) async {
        expect(tester.takeException(), isNull, reason: where);
        // Lists build lazily, so the rest only lays out once scrolled to.
        for (var i = 0; i < 12; i++) {
          await tester.dragFrom(
            Offset(size.width / 2, size.height * 0.6),
            Offset(0, -size.height * 0.5),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$where, scrolled');
        }
      }

      for (final tab in ['Expenses', 'Friends', 'Insights', 'Settings']) {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(tab),
          ),
        );
        await tester.pumpAndSettle();
        await sweep(tab);
      }
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      await sweep('Home');

      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      for (final (where, page) in [
        ('Salary', const SalaryPage() as Widget),
        ('Trips', const TripsPage()),
        if (!empty) ...[
          ('Friend', FriendDetailPage(friendId: state.friends.first.id)),
          ('Trip', TripDetailPage(tripId: state.trips.single.id)),
        ],
      ]) {
        navigator.push(MaterialPageRoute<void>(builder: (_) => page));
        await tester.pumpAndSettle();
        await sweep(where);
        navigator.pop();
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('shares stay editable and your share follows them', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 2000);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.load();
    final a = await state.addFriend('Sandip');
    final b = await state.addFriend('Sarga');
    await state.addExpense(
      title: 'Dinner',
      amount: 4000,
      category: ExpenseCategory.food,
      date: DateTime.now(),
      splits: [
        ExpenseSplit(friendId: a.id, amount: 1500),
        ExpenseSplit(friendId: b.id, amount: 1000),
      ],
    );
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();
    showExpenseEditor(
      tester.element(find.byType(Scaffold).last),
      existing: state.expenses.single,
    );
    await tester.pumpAndSettle();

    final editor = find.byType(ExpenseEditorSheet);
    Finder inEditor(String text) =>
        find.descendant(of: editor, matching: find.text(text));
    final share = find.descendant(
      of: editor,
      matching: find.widgetWithText(TextField, '1,500'),
    );
    expect(inEditor('Your share'), findsOneWidget);
    expect(inEditor('Rs 1,500'), findsOneWidget);

    await tester.enterText(share, '2,000');
    await tester.pumpAndSettle();
    expect(inEditor('Rs 1,000'), findsOneWidget, reason: '4000-2000-1000');

    await tester.enterText(
      find.descendant(
        of: editor,
        matching: find.widgetWithText(TextField, '2,000'),
      ),
      '3500',
    );
    await tester.pumpAndSettle();
    expect(inEditor('Over the bill by'), findsOneWidget);
    expect(inEditor('Rs 500'), findsOneWidget);

    await tester.tap(inEditor('Split equally'));
    await tester.pumpAndSettle();
    expect(inEditor('Your share'), findsOneWidget);
    expect(inEditor('Over the bill by'), findsNothing);
  });

  testWidgets('sheets opened from the dark header keep the light theme', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'flutter.hisabh.smsQueue.v1':
          '[{"sender":"Bank","body":"A/C 043#01 Debited by NPR 5,010.00 on '
          '28/08/2026 10:17:11,SDUIS:1@N.",'
          '"receivedAt":"2026-08-31T09:00:00.000"}]',
    });
    final state = AppState();
    await state.load();
    await state.updateSettings(
      state.settings.copyWith(themeMode: 'light', monthlyBudget: 0),
    );
    await state.addExpense(
      title: 'Momo',
      amount: 450,
      category: ExpenseCategory.food,
      date: DateTime.now(),
    );
    await state.ingestBankAlerts();
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();

    for (final (opener, inside) in [
      ('1 spend found in your bank alerts', 'Not an expense'),
      ('Set budget', 'Cancel'),
      ('Record', 'Save salary'),
    ]) {
      await tester.ensureVisible(find.text(opener));
      await tester.pumpAndSettle();
      await tester.tap(find.text(opener));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text(inside))).brightness,
        Brightness.light,
        reason: opener,
      );
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('chips stay the same size when picked, and easy to hit', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.load();
    await state.addFriend('Sandip');
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();
    showLedgerEditor(tester.element(find.byType(Scaffold).last));
    await tester.pumpAndSettle();

    for (final chip in [
      find.widgetWithText(FilterChip, 'Sandip'),
      find.widgetWithText(ChoiceChip, 'They covered'),
    ]) {
      final before = tester.getSize(chip);
      expect(before.height, greaterThanOrEqualTo(48));
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(tester.getSize(chip), before);
    }
  });
}
