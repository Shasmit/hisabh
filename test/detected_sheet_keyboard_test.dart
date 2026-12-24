import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/ui/widgets/common.dart';

/// Enough alerts that the later cards start below the fold, which is where the
/// keyboard used to swallow them.
const _bodies = [
  'A/C 043#01 Debited by NPR 200.00 on 28/08/2026 10:17:11,SDUIS:1@N.',
  'A/C 043#01 Debited by NPR 300.00 on 28/08/2026 11:17:11,SDUIS:2@N.',
  'A/C 043#01 Debited by NPR 400.00 on 28/08/2026 12:17:11,SDUIS:3@N.',
];

/// The test view is 800x600 logical at a device pixel ratio of 3, so a 900px
/// physical inset is a 300px keyboard covering the bottom half.
const _keyboard = 900.0;
const _keyboardTop = 300.0;

Future<AppState> _pendingState() async {
  SharedPreferences.setMockInitialValues({
    'flutter.hisabh.smsQueue.v1': jsonEncode([
      for (final b in _bodies)
        {'sender': 'Bank', 'body': b, 'receivedAt': '2026-08-31T09:00:00.000'},
    ]),
  });
  final state = AppState();
  await state.load();
  await state.ingestBankAlerts();
  return state;
}

Future<void> _openSheet(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(HisabhApp(state: state));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining('spend').first);
  await tester.pumpAndSettle();
}

/// The one field the user is actually typing into, wherever the list has
/// scrolled it to.
Finder _focusedField() => find.byWidgetPredicate(
  (w) => w is TextField && (w.focusNode?.hasFocus ?? false),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the bank alerts sheet with the keyboard up', () {
    testWidgets('the field being typed into stays above the keyboard', (
      tester,
    ) async {
      final state = await _pendingState();
      await _openSheet(tester, state);

      // The second card starts under where the keyboard will land — this is
      // the case that used to be unreachable.
      final second = find.byType(TextField).at(1);
      expect(tester.getRect(second).top, greaterThan(_keyboardTop));

      await tester.showKeyboard(second);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      final focused = _focusedField();
      expect(focused, findsOneWidget, reason: 'the field must stay on screen');
      expect(
        tester.getRect(focused).bottom,
        lessThanOrEqualTo(_keyboardTop),
        reason: 'the keyboard must not be covering it',
      );
    });

    testWidgets('what you type still lands on the right card', (tester) async {
      final state = await _pendingState();
      await _openSheet(tester, state);

      await tester.showKeyboard(find.byType(TextField).at(1));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      await tester.enterText(_focusedField(), 'Momo at Sandip fund');
      await tester.pumpAndSettle();

      // The typing has to have gone to the card that was focused, not to
      // whichever one the scroll left at the top.
      final card = find.ancestor(
        of: _focusedField(),
        matching: find.byType(AppCard),
      );
      expect(
        find.descendant(of: card, matching: find.text('Rs 300')),
        findsOneWidget,
      );

      // With the keyboard down there is room for the whole card again, so
      // its own Add button is reachable.
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.descendant(
          of: card,
          matching: find.widgetWithText(FilledButton, 'Add'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: card,
          matching: find.widgetWithText(FilledButton, 'Add'),
        ),
      );
      await tester.pumpAndSettle();

      expect(state.expenses.single.title, 'Momo at Sandip fund');
      expect(state.expenses.single.amount, 300);
    });

    testWidgets('the footer is not buried under the keyboard', (tester) async {
      final state = await _pendingState();
      await _openSheet(tester, state);

      await tester.showKeyboard(find.byType(TextField).first);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      expect(
        tester.getRect(find.widgetWithText(FilledButton, 'Add all')).bottom,
        lessThanOrEqualTo(_keyboardTop),
      );
    });

    testWidgets('the sheet goes back to full height on dismiss', (
      tester,
    ) async {
      final state = await _pendingState();
      await _openSheet(tester, state);
      final before = tester.getRect(find.text('From your bank alerts'));

      await tester.showKeyboard(find.byType(TextField).first);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      expect(tester.getRect(find.text('From your bank alerts')), before);
    });
  });
}
