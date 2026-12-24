import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/models/models.dart';

Future<AppState> _fresh() async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();
  return state;
}

/// A trip with the organiser, Sandip and Sarga in, and Ankit as a maybe.
Future<(AppState, Trip)> _pokhara() async {
  final state = await _fresh();
  final sandip = await state.addFriend('Sandip');
  final sarga = await state.addFriend('Sarga');
  final ankit = await state.addFriend('Ankit');
  final trip = await state.addTrip(
    name: 'Pokhara',
    startDate: DateTime(2026, 10, 10),
    endDate: DateTime(2026, 10, 13),
    targetPerHead: 5000,
    members: [
      const TripMember(friendId: kTripSelfId),
      TripMember(friendId: sandip.id),
      TripMember(friendId: sarga.id),
      TripMember(friendId: ankit.id, status: TripMemberStatus.maybe),
    ],
  );
  return (state, trip);
}

String _id(AppState s, String name) =>
    s.friends.firstWhere((f) => f.name == name).id;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the pool', () {
    test('raised is every advance added up', () async {
      final (state, trip) = await _pokhara();
      await state.addTripContribution(
        trip.id,
        friendId: kTripSelfId,
        amount: 5000,
        date: DateTime(2026, 9, 1),
      );
      await state.addTripContribution(
        trip.id,
        friendId: _id(state, 'Sandip'),
        amount: 3000,
        date: DateTime(2026, 9, 2),
      );

      expect(state.tripById(trip.id)!.raised, 8000);
    });

    test(
      'spending from the pool brings in hand down; fronting does not',
      () async {
        final (state, trip) = await _pokhara();
        await state.addTripContribution(
          trip.id,
          friendId: kTripSelfId,
          amount: 5000,
          date: DateTime(2026, 9, 1),
        );
        await state.addTripExpense(
          trip.id,
          title: 'Jeep',
          amount: 3000,
          date: DateTime(2026, 10, 10),
        );
        await state.addTripExpense(
          trip.id,
          title: 'Hotel deposit',
          amount: 2000,
          date: DateTime(2026, 10, 10),
          paidBy: _id(state, 'Sandip'),
        );

        final t = state.tripById(trip.id)!;
        expect(t.spent, 5000, reason: 'both count as spent');
        expect(
          t.spentFromPool,
          3000,
          reason: 'only the jeep came out of the pool',
        );
        expect(t.inHand, 2000);
      },
    );

    test('the pool can go negative, and says so', () async {
      final (state, trip) = await _pokhara();
      await state.addTripExpense(
        trip.id,
        title: 'Bus',
        amount: 1000,
        date: DateTime(2026, 10, 10),
      );
      expect(state.tripById(trip.id)!.inHand, -1000);
    });
  });

  group('who has put in what', () {
    test('an advance and a fronted spend both count', () async {
      final (state, trip) = await _pokhara();
      final sandip = _id(state, 'Sandip');
      await state.addTripContribution(
        trip.id,
        friendId: sandip,
        amount: 3000,
        date: DateTime(2026, 9, 2),
      );
      await state.addTripExpense(
        trip.id,
        title: 'Snacks',
        amount: 500,
        date: DateTime(2026, 10, 11),
        paidBy: sandip,
      );

      final t = state.tripById(trip.id)!;
      expect(t.advancesFrom(sandip), 3000);
      expect(t.frontedBy(sandip), 500);
      expect(t.putInBy(sandip), 3500);
    });

    test(
      'paid up is measured against the advance target, not the share',
      () async {
        final (state, trip) = await _pokhara();
        final sandip = _id(state, 'Sandip');
        await state.addTripContribution(
          trip.id,
          friendId: sandip,
          amount: 4999.995,
          date: DateTime(2026, 9, 2),
        );

        final t = state.tripById(trip.id)!;
        expect(t.hasPaidUp(sandip), isTrue, reason: 'within a paisa');
        expect(t.hasPaidUp(kTripSelfId), isFalse);
      },
    );

    test('still to collect only counts people who are in', () async {
      final (state, trip) = await _pokhara();
      // Three in at 5,000 each = 15,000 expected. Ankit is a maybe.
      expect(trip.stillToCollect, 15000);

      await state.addTripContribution(
        trip.id,
        friendId: _id(state, 'Sandip'),
        amount: 5000,
        date: DateTime(2026, 9, 2),
      );
      await state.addTripContribution(
        trip.id,
        friendId: kTripSelfId,
        amount: 7000,
        date: DateTime(2026, 9, 2),
      );

      // Sarga's 5,000 is all that is left; my 2,000 over does not offset it.
      expect(state.tripById(trip.id)!.stillToCollect, 5000);
    });

    test('no target means nothing to collect and nobody paid up', () async {
      final state = await _fresh();
      final trip = await state.addTrip(
        name: 'Loose',
        members: const [TripMember(friendId: kTripSelfId)],
      );
      expect(trip.stillToCollect, 0);
      expect(trip.hasPaidUp(kTripSelfId), isFalse);
    });
  });

  group('shares and balances', () {
    test('per head splits spending among those in, not maybes', () async {
      final (state, trip) = await _pokhara();
      await state.addTripExpense(
        trip.id,
        title: 'Jeep',
        amount: 9000,
        date: DateTime(2026, 10, 10),
      );

      final t = state.tripById(trip.id)!;
      expect(t.going.length, 3);
      expect(t.perHead, 3000);
    });

    test('balance is what you put in less your share', () async {
      final (state, trip) = await _pokhara();
      final sandip = _id(state, 'Sandip');
      final sarga = _id(state, 'Sarga');
      await state.addTripContribution(
        trip.id,
        friendId: sandip,
        amount: 5000,
        date: DateTime(2026, 9, 2),
      );
      await state.addTripContribution(
        trip.id,
        friendId: sarga,
        amount: 1000,
        date: DateTime(2026, 9, 2),
      );
      await state.addTripExpense(
        trip.id,
        title: 'Jeep',
        amount: 6000,
        date: DateTime(2026, 10, 10),
      );

      final t = state.tripById(trip.id)!;
      expect(t.perHead, 2000);
      expect(t.balanceOf(sandip), 3000, reason: 'put in 5,000, share 2,000');
      expect(t.balanceOf(sarga), -1000, reason: 'put in 1,000, share 2,000');
      expect(t.balanceOf(kTripSelfId), -2000, reason: 'put in nothing');
    });

    test('a maybe has no share and no balance, even with money in', () async {
      final (state, trip) = await _pokhara();
      final ankit = _id(state, 'Ankit');
      await state.addTripContribution(
        trip.id,
        friendId: ankit,
        amount: 1000,
        date: DateTime(2026, 9, 2),
      );
      await state.addTripExpense(
        trip.id,
        title: 'Jeep',
        amount: 3000,
        date: DateTime(2026, 10, 10),
      );

      final t = state.tripById(trip.id)!;
      expect(t.balanceOf(ankit), 0);
      expect(t.raised, 1000, reason: 'the money is still in the pool though');
    });

    test('balances across everyone in sum to the pool position', () async {
      // Whatever is put in minus whatever is spent is exactly what everyone
      // is owed or owes, netted — otherwise money is being invented.
      final (state, trip) = await _pokhara();
      await state.addTripContribution(
        trip.id,
        friendId: _id(state, 'Sandip'),
        amount: 4000,
        date: DateTime(2026, 9, 2),
      );
      await state.addTripContribution(
        trip.id,
        friendId: kTripSelfId,
        amount: 2500,
        date: DateTime(2026, 9, 2),
      );
      await state.addTripExpense(
        trip.id,
        title: 'Jeep',
        amount: 4500,
        date: DateTime(2026, 10, 10),
      );
      await state.addTripExpense(
        trip.id,
        title: 'Snacks',
        amount: 600,
        date: DateTime(2026, 10, 11),
        paidBy: _id(state, 'Sarga'),
      );

      final t = state.tripById(trip.id)!;
      final netBalances = t.going.fold<double>(
        0,
        (sum, m) => sum + t.balanceOf(m.friendId),
      );
      // Everyone in put in 4000 + 2500 + 600 = 7100; spent 5100.
      expect(netBalances, closeTo(2000, 0.001));
      expect(t.inHand, 2000);
    });
  });

  group('membership', () {
    test('paying in puts you on the trip if you were not already', () async {
      final state = await _fresh();
      final ram = await state.addFriend('Ram');
      final trip = await state.addTrip(name: 'Chitwan');

      await state.addTripContribution(
        trip.id,
        friendId: ram.id,
        amount: 500,
        date: DateTime(2026, 9, 1),
      );

      final t = state.tripById(trip.id)!;
      expect(t.memberFor(ram.id), isNotNull);
      expect(t.memberFor(ram.id)!.isGoing, isTrue);
    });

    test('setting members does not duplicate people already on it', () async {
      final (state, trip) = await _pokhara();
      final sandip = _id(state, 'Sandip');
      await state.setTripMembers(trip.id, [
        TripMember(friendId: sandip, status: TripMemberStatus.maybe),
      ]);

      final t = state.tripById(trip.id)!;
      expect(t.members.where((m) => m.friendId == sandip), hasLength(1));
      expect(t.memberFor(sandip)!.isGoing, isFalse, reason: 'status updated');
      expect(t.members, hasLength(4));
    });

    test('someone with money in the pool cannot just be removed', () async {
      final (state, trip) = await _pokhara();
      final sandip = _id(state, 'Sandip');
      await state.addTripContribution(
        trip.id,
        friendId: sandip,
        amount: 500,
        date: DateTime(2026, 9, 1),
      );

      expect(await state.removeTripMember(trip.id, sandip), isFalse);
      expect(state.tripById(trip.id)!.memberFor(sandip), isNotNull);
    });

    test(
      'removing someone who fronted a spend leaves it as a pool spend',
      () async {
        final (state, trip) = await _pokhara();
        final sarga = _id(state, 'Sarga');
        await state.addTripExpense(
          trip.id,
          title: 'Snacks',
          amount: 600,
          date: DateTime(2026, 10, 11),
          paidBy: sarga,
        );

        expect(await state.removeTripMember(trip.id, sarga), isTrue);
        final t = state.tripById(trip.id)!;
        expect(t.memberFor(sarga), isNull);
        expect(t.expenses.single.fromPool, isTrue, reason: 'still bought');
        expect(t.spent, 600);
      },
    );

    test('deleting a friend takes them off every trip', () async {
      final (state, trip) = await _pokhara();
      final sandip = _id(state, 'Sandip');
      await state.addTripContribution(
        trip.id,
        friendId: sandip,
        amount: 500,
        date: DateTime(2026, 9, 1),
      );

      await state.deleteFriend(sandip);

      final t = state.tripById(trip.id)!;
      expect(t.memberFor(sandip), isNull);
      expect(t.contributions, isEmpty);
      expect(t.raised, 0);
    });

    test('the organiser reads as You and a gone friend as Someone', () async {
      final (state, _) = await _pokhara();
      expect(state.tripMemberName(kTripSelfId), 'You');
      expect(state.tripMemberName('no-such-id'), 'Someone');
      expect(state.tripMemberName(_id(state, 'Sandip')), 'Sandip');
    });
  });

  group('the trips list', () {
    test('open before closed, newest start first, undated last', () async {
      final state = await _fresh();
      await state.addTrip(name: 'Undated');
      await state.addTrip(name: 'Old', startDate: DateTime(2025, 1, 1));
      final done = await state.addTrip(
        name: 'Done',
        startDate: DateTime(2026, 12, 1),
      );
      await state.addTrip(name: 'New', startDate: DateTime(2026, 6, 1));
      await state.updateTrip(done.copyWith(closed: true));

      expect(state.trips.map((t) => t.name).toList(), [
        'New',
        'Old',
        'Undated',
        'Done',
      ]);
    });

    test('corrections and deletions of entries stick', () async {
      final (state, trip) = await _pokhara();
      final c = await state.addTripContribution(
        trip.id,
        friendId: kTripSelfId,
        amount: 405,
        date: DateTime(2026, 9, 1),
      );
      await state.updateTripContribution(trip.id, c.copyWith(amount: 305));
      expect(state.tripById(trip.id)!.raised, 305);

      final e = await state.addTripExpense(
        trip.id,
        title: 'Jeep',
        amount: 1000,
        date: DateTime(2026, 10, 10),
      );
      await state.updateTripExpense(trip.id, e.copyWith(title: 'Jeep hire'));
      expect(state.tripById(trip.id)!.expenses.single.title, 'Jeep hire');

      await state.deleteTripContribution(trip.id, c.id);
      await state.deleteTripExpense(trip.id, e.id);
      final t = state.tripById(trip.id)!;
      expect(t.contributions, isEmpty);
      expect(t.expenses, isEmpty);
    });

    test('a trip survives a reload with everything on it', () async {
      final (state, trip) = await _pokhara();
      await state.addTripContribution(
        trip.id,
        friendId: kTripSelfId,
        amount: 5000,
        date: DateTime(2026, 9, 1),
        note: 'eSewa',
      );
      await state.addTripExpense(
        trip.id,
        title: 'Jeep',
        amount: 3000,
        date: DateTime(2026, 10, 10),
        paidBy: _id(state, 'Sandip'),
      );

      final again = AppState();
      await again.load();
      final t = again.tripById(trip.id)!;
      expect(t.name, 'Pokhara');
      expect(t.targetPerHead, 5000);
      expect(t.startDate, DateTime(2026, 10, 10));
      expect(t.members, hasLength(4));
      expect(t.maybes, hasLength(1));
      expect(t.contributions.single.note, 'eSewa');
      expect(t.expenses.single.paidBy, _id(state, 'Sandip'));
    });

    test('trips ride along in a backup and come back on import', () async {
      final (state, trip) = await _pokhara();
      final json = await state.store.exportJson();
      expect(jsonDecode(json)['trips'], hasLength(1));

      final blank = await _fresh();
      final result = await blank.importJson(json);
      expect(result.trips, 1);
      expect(blank.tripById(trip.id)?.name, 'Pokhara');
    });

    test('clearing everything clears trips too', () async {
      final (state, _) = await _pokhara();
      await state.clearAll();
      expect(state.trips, isEmpty);
    });
  });

  group('on screen', () {
    /// The trip page is three lists long; anything past the pool card starts
    /// below the fold of the test window.
    Future<void> reveal(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    Future<void> openTrips(WidgetTester tester, AppState state) async {
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.groups_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Trips'));
      await tester.pumpAndSettle();
    }

    testWidgets('the Friends page has a way in', (tester) async {
      final state = await _fresh();
      await openTrips(tester, state);
      expect(find.text('No trips yet'), findsOneWidget);
    });

    testWidgets('planning a trip lands you on it with yourself on board', (
      tester,
    ) async {
      final state = await _fresh();
      await openTrips(tester, state);

      await tester.tap(find.widgetWithText(FilledButton, 'Plan a trip'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Pokhara');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Create trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create trip'));
      await tester.pumpAndSettle();

      expect(state.trips.single.name, 'Pokhara');
      expect(state.trips.single.memberFor(kTripSelfId), isNotNull);
      // On the detail page, with the organiser listed.
      expect(find.text('Pokhara'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('1 person in'), findsOneWidget);
    });

    testWidgets('the pool card shows the numbers', (tester) async {
      final (state, trip) = await _pokhara();
      await state.addTripContribution(
        trip.id,
        friendId: kTripSelfId,
        amount: 5000,
        date: DateTime(2026, 9, 1),
      );
      await state.addTripExpense(
        trip.id,
        title: 'Jeep hire',
        amount: 3000,
        date: DateTime(2026, 10, 10),
      );

      await openTrips(tester, state);
      await tester.tap(find.text('Pokhara'));
      await tester.pumpAndSettle();

      expect(
        find.text('Rs 5,000'),
        findsWidgets,
      ); // raised, and the advance row
      expect(find.text('Rs 3,000'), findsWidgets); // spent
      expect(find.text('Rs 2,000'), findsWidgets); // in hand
      expect(find.text('Rs 1,000'), findsWidgets); // per head across 3
      expect(find.text('3 people in · 1 maybe'), findsOneWidget);
      await reveal(tester, find.text('Jeep hire'));
      expect(find.text('Jeep hire'), findsOneWidget);
    });

    testWidgets('recording an advance from the trip page', (tester) async {
      final (state, trip) = await _pokhara();
      await openTrips(tester, state);
      await tester.tap(find.text('Pokhara'));
      await tester.pumpAndSettle();

      // The Advances header is unique; its Record button is the first of two.
      await reveal(tester, find.text('Advances'));
      await tester.tap(find.widgetWithText(TextButton, 'Record').first);
      await tester.pumpAndSettle();
      expect(find.text('Advance paid in'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Sandip'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '2000');
      await tester.pumpAndSettle();
      expect(
        find.text('Leaves Rs 3,000 to go on the Rs 5,000 advance.'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Record advance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record advance'));
      await tester.pumpAndSettle();

      final t = state.tripById(trip.id)!;
      expect(t.advancesFrom(_id(state, 'Sandip')), 2000);
      await reveal(tester, find.text('Rs 2,000 raised'));
      expect(find.text('Rs 2,000 raised'), findsOneWidget);
    });

    testWidgets('tapping a status flips it', (tester) async {
      final (state, trip) = await _pokhara();
      await openTrips(tester, state);
      await tester.tap(find.text('Pokhara'));
      await tester.pumpAndSettle();

      // Ankit is the one maybe, and the last row.
      await reveal(tester, find.widgetWithText(ActionChip, 'Maybe'));
      await tester.tap(find.widgetWithText(ActionChip, 'Maybe'));
      await tester.pumpAndSettle();

      expect(state.tripById(trip.id)!.maybes, isEmpty);
      // Back up to the section header.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 800));
      await tester.pumpAndSettle();
      expect(find.text('4 people in'), findsOneWidget);
    });
  });
}
