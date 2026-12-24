import 'package:flutter_test/flutter_test.dart';

import 'package:hisabh/models/models.dart';
import 'package:hisabh/sms/bank_sms.dart';

void main() {
  group('the four formats seen in the wild', () {
    test('Siddhartha: withdrawn ... for <purpose>', () {
      final t = BankSmsParser.parse(
        'Dear SHASMIT, AC ###556, NPR 310.00 withdrawn on 27/08/2026 18:25:56 '
        'for Fund Trf to NABIL BANK LTD (ESEW-17828282,21',
        sender: 'Siddhartha Bank',
      )!;
      expect(t.amount, 310.00);
      expect(t.date, DateTime(2026, 8, 27, 18, 25, 56));
      expect(t.account, '###556');
      expect(t.description, 'Fund Trf to NABIL BANK LTD');
      expect(t.method, PaymentMethod.bank);
    });

    test('account debited by ... on <iso date> by:<rail>', () {
      final t = BankSmsParser.parse(
        'Dear user, Your account ##33 is debited by NPR 850 on '
        '2026-08-24 08:23:43 by:FonePay:FSK:2221222',
      )!;
      expect(t.amount, 850);
      expect(t.date, DateTime(2026, 8, 24, 8, 23, 43));
      expect(t.account, '##33');
      expect(t.description, 'FonePay:FSK:2221222');
      // FonePay is a wallet rail, not a card.
      expect(t.method, PaymentMethod.wallet);
    });

    test('credit card used at <merchant>', () {
      final t = BankSmsParser.parse(
        'Dear customer, your Siddhartha  Fonepay credit card 445******554 was '
        'used at THE WHEELS PVT KAUSH for purchase of NPR 830.0 on '
        '2026-08-31 16:24:03.',
      )!;
      expect(t.amount, 830.0);
      expect(t.date, DateTime(2026, 8, 31, 16, 24, 3));
      expect(t.account, '445******554');
      expect(t.description, 'THE WHEELS PVT KAUSH');
      expect(t.method, PaymentMethod.card);
      // "credit card" must not read as money coming in.
    });

    test('Kumari: A/C debited, amount carries thousands separators', () {
      final t = BankSmsParser.parse(
        'A/C 043#01 Debited by NPR 5,010.00 on 28/08/2026 10:17:11,'
        'SDUIS:12123123@N. Kumari Bank',
        sender: 'Kumari Bank',
      )!;
      expect(t.amount, 5010.00);
      expect(t.date, DateTime(2026, 8, 28, 10, 17, 11));
      expect(t.account, '043#01');
    });
  });

  group('messages that must not become expenses', () {
    test('money coming in', () {
      expect(
        BankSmsParser.parse(
          'A/C 043#01 is credited by NPR 60,000.00 on 28/08/2026 10:17:11',
        ),
        isNull,
      );
    });

    test('a refund, even though it says the account moved', () {
      expect(
        BankSmsParser.parse(
          'NPR 830.00 refunded to your card 445******554 on '
          '2026-08-31 16:24:03',
        ),
        isNull,
      );
    });

    test('a failed payment', () {
      expect(
        BankSmsParser.parse(
          'Your purchase of NPR 830.0 at THE WHEELS was declined on '
          '2026-08-31 16:24:03',
        ),
        isNull,
      );
    });

    test('an OTP that happens to quote an amount', () {
      expect(
        BankSmsParser.parse(
          'Your OTP for a purchase of NPR 830.0 on 2026-08-31 16:24:03 is '
          '994211',
        ),
        isNull,
      );
    });

    test('anything with no amount, and anything not a transaction', () {
      expect(BankSmsParser.parse('Your account was debited today'), isNull);
      expect(BankSmsParser.parse('Happy Dashain from Kumari Bank!'), isNull);
      expect(BankSmsParser.parse(''), isNull);
    });
  });

  group('identity', () {
    const msg =
        'A/C 043#01 Debited by NPR 5,010.00 on 28/08/2026 10:17:11,SDUIS:1@N.';

    test('the same alert read twice yields the same id', () {
      final a = BankSmsParser.parse(msg, sender: 'Kumari')!;
      final b = BankSmsParser.parse(msg, sender: 'Kumari')!;
      expect(a.id, b.id);
    });

    test('a different amount or time is a different transaction', () {
      final a = BankSmsParser.parse(msg, sender: 'Kumari')!;
      final b = BankSmsParser.parse(
        msg.replaceAll('5,010.00', '5,011.00'),
        sender: 'Kumari',
      )!;
      final c = BankSmsParser.parse(
        msg.replaceAll('10:17:11', '10:17:12'),
        sender: 'Kumari',
      )!;
      expect({a.id, b.id, c.id}, hasLength(3));
    });

    test('survives a JSON round trip', () {
      final a = BankSmsParser.parse(msg, sender: 'Kumari')!;
      final b = DetectedTransaction.fromJson(a.toJson());
      expect(b.id, a.id);
      expect(b.amount, a.amount);
      expect(b.date, a.date);
      expect(b.description, a.description);
      expect(b.method, a.method);
    });
  });

  _accountRegression();

  group('robustness', () {
    test('a missing timestamp falls back to when the phone got it', () {
      final at = DateTime(2026, 8, 31, 9, 30);
      final t = BankSmsParser.parse(
        'A/C 043#01 Debited by NPR 250.00 at CITY CAFE',
        receivedAt: at,
      )!;
      expect(t.date, at);
      expect(t.amount, 250);
    });

    test('an impossible date is rejected rather than rolled over', () {
      expect(
        BankSmsParser.parse('A/C 1 Debited by NPR 10 on 31/02/2026 10:00:00'),
        isNull,
      );
    });

    test('categories are guessed from the merchant', () {
      ExpenseCategory cat(String merchant) => BankSmsParser.parse(
        'your card 445******554 was used at $merchant for purchase of '
        'NPR 500 on 2026-08-31 16:24:03',
      )!.category;

      expect(cat('HIMALAYAN JAVA COFFEE'), ExpenseCategory.food);
      expect(cat('BHATBHATENI SUPERMARKET'), ExpenseCategory.groceries);
      expect(cat('NEPAL OIL PETROL PUMP'), ExpenseCategory.transport);
      expect(cat('WORLDLINK COMMUNICATIONS'), ExpenseCategory.bills);
      expect(cat('QFX CINEMAS'), ExpenseCategory.entertainment);
      expect(cat('SOME UNKNOWN VENDOR'), ExpenseCategory.other);
    });
  });
}

void _accountRegression() {
  group('the account is the one the money left', () {
    test('a transfer names the payee too, and the sender still wins', () {
      final t = BankSmsParser.parse(
        'Dear SHASMIT, AC ###213213, NPR 100.00 withdrawn on 31/08/2026 '
        '18:43:16 for Fund Trf to A/C PAYABLE NPS (NEP-transfer',
        sender: 'Siddhartha Bank',
      )!;
      expect(t.account, '###213213');
      expect(t.amount, 100.00);
      expect(t.date, DateTime(2026, 8, 31, 18, 43, 16));
      expect(t.description, 'Fund Trf to A/C PAYABLE NPS');
    });
  });
}
