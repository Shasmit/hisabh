import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/models/models.dart';
import 'package:hisabh/sms/sms_permission.dart';

const _kumari =
    'A/C 043#01 Debited by NPR 5,010.00 on 28/08/2026 10:17:11,SDUIS:1@N.';
const _card =
    'Dear customer, your Siddhartha Fonepay credit card 445******554 was used '
    'at THE WHEELS PVT KAUSH for purchase of NPR 830.0 on 2026-08-31 16:24:03.';
const _credited =
    'A/C 043#01 is credited by NPR 60,000.00 on 28/08/2026 10:17:11';

/// Stands in for what the Android receiver writes while the app is closed.
void _queue(List<String> bodies, {String sender = 'Kumari Bank'}) {
  SharedPreferences.setMockInitialValues({
    'flutter.hisabh.smsQueue.v1': jsonEncode([
      for (final b in bodies)
        {
          'sender': sender,
          'body': b,
          'receivedAt': DateTime(2026, 8, 31, 9).toIso8601String(),
        },
    ]),
  });
}

/// Adds to the queue without resetting the store, the way a real alert
/// arriving after the app has already run once would.
Future<void> _enqueue(
  List<String> bodies, {
  String sender = 'Kumari Bank',
}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
    'hisabh.smsQueue.v1',
    jsonEncode([
      for (final b in bodies)
        {
          'sender': sender,
          'body': b,
          'receivedAt': DateTime(2026, 8, 31, 9).toIso8601String(),
        },
    ]),
  );
}

Future<AppState> _loaded() async {
  final state = AppState();
  await state.load();
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  _backfillTests();

  group('draining the queue', () {
    test('spends are picked up, incoming money is not', () async {
      _queue([_kumari, _credited, _card]);
      final state = await _loaded();

      expect(await state.ingestBankAlerts(), 2);
      expect(state.smsPending.map((t) => t.amount), [830.0, 5010.00]);
    });

    test('the queue is drained, so a second pass finds nothing', () async {
      _queue([_kumari]);
      final state = await _loaded();

      expect(await state.ingestBankAlerts(), 1);
      expect(await state.ingestBankAlerts(), 0);
      expect(state.smsPending, hasLength(1));
    });

    test('the same alert arriving twice yields one suggestion', () async {
      _queue([_kumari, _kumari]);
      final state = await _loaded();

      expect(await state.ingestBankAlerts(), 1);
    });

    test('pending spends survive a restart', () async {
      _queue([_kumari]);
      final state = await _loaded();
      await state.ingestBankAlerts();

      final reopened = await _loaded();
      expect(reopened.smsPending, hasLength(1));
      expect(reopened.smsPending.single.amount, 5010.00);
    });
  });

  group('acting on a suggestion', () {
    test('accepting writes a real expense and clears the suggestion', () async {
      _queue([_card]);
      final state = await _loaded();
      await state.ingestBankAlerts();

      final expense = await state.acceptDetected(state.smsPending.single);

      expect(state.smsPending, isEmpty);
      expect(state.expenses.single.id, expense.id);
      expect(expense.amount, 830.0);
      expect(expense.title, 'THE WHEELS PVT KAUSH');
      expect(expense.date, DateTime(2026, 8, 31, 16, 24, 3));
      expect(expense.method, PaymentMethod.card);
      expect(expense.note, contains('445******554'));
    });

    test('the user can override the guessed title and category', () async {
      _queue([_card]);
      final state = await _loaded();
      await state.ingestBankAlerts();

      final expense = await state.acceptDetected(
        state.smsPending.single,
        title: 'New tyres',
        category: ExpenseCategory.transport,
      );
      expect(expense.title, 'New tyres');
      expect(expense.category, ExpenseCategory.transport);
    });

    test('dismissing records nothing and does not offer it again', () async {
      _queue([_kumari]);
      final state = await _loaded();
      await state.ingestBankAlerts();
      await state.dismissDetected(state.smsPending.single);

      expect(state.smsPending, isEmpty);
      expect(state.expenses, isEmpty);

      // The same alert lands again — a re-delivered broadcast, say.
      await _enqueue([_kumari]);
      final reopened = await _loaded();
      expect(await reopened.ingestBankAlerts(), 0);
    });

    test('an accepted spend is not offered again either', () async {
      _queue([_kumari]);
      final state = await _loaded();
      await state.ingestBankAlerts();
      await state.acceptDetected(state.smsPending.single);

      await _enqueue([_kumari]);
      final reopened = await _loaded();
      expect(await reopened.ingestBankAlerts(), 0);
      expect(reopened.expenses, hasLength(1));
    });

    test('dismiss all clears the lot at once', () async {
      _queue([_kumari, _card]);
      final state = await _loaded();
      await state.ingestBankAlerts();
      expect(state.smsPending, hasLength(2));

      await state.dismissAllDetected();
      expect(state.smsPending, isEmpty);
      expect(state.expenses, isEmpty);
    });
  });

  test('a corrupt queue is ignored rather than crashing the launch', () async {
    SharedPreferences.setMockInitialValues({
      'flutter.hisabh.smsQueue.v1': 'not json at all',
    });
    final state = await _loaded();
    expect(await state.ingestBankAlerts(), 0);
  });
}

/// The inbox backfill goes through a platform channel. These drive that
/// channel directly, standing in for what Android's SMS provider returns.
void _backfillTests() {
  const channel = MethodChannel('hisabh/sms');

  group('inbox backfill', () {
    late List<Map<String, Object>> inbox;
    late List<DateTime> askedSince;

    setUp(() {
      inbox = [];
      askedSince = [];
      SmsCapture.debugSupportedOverride = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'readInbox') {
              final args = Map<String, dynamic>.from(call.arguments as Map);
              askedSince.add(
                DateTime.fromMillisecondsSinceEpoch(args['since'] as int),
              );
              return inbox;
            }
            return null;
          });
    });

    tearDown(() {
      SmsCapture.debugSupportedOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    Future<AppState> enabled() async {
      final state = AppState();
      await state.load();
      await state.updateSettings(
        state.settings.copyWith(smsCaptureEnabled: true),
      );
      return state;
    }

    test('a message the receiver missed is picked up on open', () async {
      SharedPreferences.setMockInitialValues({});
      inbox = [
        {
          'sender': 'Siddhartha Bank',
          'body':
              'Dear SHASMIT, AC ###213213, NPR 100.00 withdrawn on 31/08/2026 '
              '18:43:16 for Fund Trf to A/C PAYABLE NPS (NEP-transfer',
          'receivedAt': '2026-08-31T18:43:16.000',
        },
      ];
      final state = await enabled();

      expect(await state.ingestBankAlerts(), 1);
      expect(state.smsPending.single.amount, 100.00);
      expect(state.smsPending.single.account, '###213213');
    });

    test('the receiver and the inbox cannot double-count one message', () async {
      const body =
          'A/C 043#01 Debited by NPR 5,010.00 on 28/08/2026 10:17:11,SDUIS:1@N.';
      SharedPreferences.setMockInitialValues({
        'flutter.hisabh.smsQueue.v1': jsonEncode([
          {
            'sender': 'Kumari',
            'body': body,
            'receivedAt': '2026-08-28T10:17:11.000',
          },
        ]),
      });
      inbox = [
        {
          'sender': 'Kumari',
          'body': body,
          'receivedAt': '2026-08-28T10:17:11.000',
        },
      ];
      final state = await enabled();

      expect(await state.ingestBankAlerts(), 1);
    });

    test(
      'the first scan looks back days, later ones only since last time',
      () async {
        SharedPreferences.setMockInitialValues({});
        final state = await enabled();

        await state.ingestBankAlerts();
        final first = askedSince.single;
        expect(
          DateTime.now().difference(first).inDays,
          greaterThanOrEqualTo(6),
          reason: 'a first scan should reach back about a week',
        );

        await state.ingestBankAlerts();
        expect(
          DateTime.now().difference(askedSince.last).inMinutes,
          lessThan(60),
          reason: 'a later scan should only cover what is new',
        );
      },
    );

    test('nothing is read while the feature is switched off', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.load();

      await state.ingestBankAlerts();
      expect(askedSince, isEmpty);
    });
  });
}
