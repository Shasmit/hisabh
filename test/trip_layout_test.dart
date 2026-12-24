import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/models/models.dart';
import 'package:hisabh/ui/trip_detail_page.dart';
import 'package:hisabh/ui/trips_page.dart';

/// The trip screens carry a name, a chip, a figure and a menu on one row, so
/// they are laid out at a small phone's width with the longest values that
/// could plausibly turn up. An overflow here is a stripe on a real phone.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AppState> worstCase() async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.load();
    final long = await state.addFriend('Bishnu Prasad Adhikari Sharma');
    final short = await state.addFriend('Om');
    final trip = await state.addTrip(
      name: 'Annapurna Base Camp Trek With Everyone From The Office',
      startDate: DateTime(2026, 10, 10),
      endDate: DateTime(2026, 10, 20),
      targetPerHead: 25000,
      note: 'Bus leaves 6am from Kalanki. Bring warm clothes.',
      members: [
        const TripMember(friendId: kTripSelfId),
        TripMember(friendId: long.id),
        TripMember(friendId: short.id, status: TripMemberStatus.maybe),
      ],
    );
    await state.addTripContribution(
      trip.id,
      friendId: long.id,
      amount: 1234567,
      date: DateTime(2026, 9, 1),
      note: 'Paid over eSewa in three instalments over a week',
    );
    await state.addTripExpense(
      trip.id,
      title: 'Helicopter evacuation deposit for the whole group',
      amount: 987654,
      date: DateTime(2026, 10, 10),
      paidBy: long.id,
      note: 'Receipt is with the agency in Pokhara',
    );
    return state;
  }

  void smallPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340); // 360 x 780 logical
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pumpPage(
    WidgetTester tester,
    AppState state,
    Widget page,
  ) async {
    // Through the app once so the theme and scope are the real ones.
    await tester.pumpWidget(HisabhApp(state: state));
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(home: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> scrollWholePage(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('the trip page does not overflow on a small phone', (
    tester,
  ) async {
    smallPhone(tester);
    final state = await worstCase();
    await pumpPage(
      tester,
      state,
      TripDetailPage(tripId: state.trips.single.id),
    );
    await scrollWholePage(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the trips list does not overflow on a small phone', (
    tester,
  ) async {
    smallPhone(tester);
    final state = await worstCase();
    await pumpPage(tester, state, const TripsPage());
    expect(tester.takeException(), isNull);
  });
}
