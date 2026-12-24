import '../models/models.dart';

/// A spend the app believes it found in a bank SMS.
///
/// Deliberately not an [Expense]: nothing is written to the ledger until the
/// user says so, and keeping the two apart means a bad parse can be thrown
/// away without touching real data.
class DetectedTransaction {
  const DetectedTransaction({
    required this.id,
    required this.amount,
    required this.date,
    required this.description,
    required this.account,
    required this.method,
    required this.category,
    required this.raw,
    this.sender = '',
  });

  /// Stable across re-parses of the same message, so a message seen twice —
  /// a retried broadcast, a re-read inbox — cannot become two expenses.
  final String id;

  final double amount;
  final DateTime date;

  /// Merchant or purpose, whichever the message gave up.
  final String description;

  /// The masked account or card the money left, as the bank wrote it.
  final String account;

  final PaymentMethod method;
  final ExpenseCategory category;
  final String raw;
  final String sender;

  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'date': date.toIso8601String(),
    'description': description,
    'account': account,
    'method': method.name,
    'category': category.name,
    'raw': raw,
    'sender': sender,
  };

  static DetectedTransaction fromJson(Map<String, dynamic> json) =>
      DetectedTransaction(
        id: json['id'] as String,
        amount: (json['amount'] as num).toDouble(),
        date: DateTime.parse(json['date'] as String),
        description: (json['description'] as String?) ?? '',
        account: (json['account'] as String?) ?? '',
        method: PaymentMethod.fromName(json['method'] as String?),
        category: ExpenseCategory.fromName(json['category'] as String?),
        raw: (json['raw'] as String?) ?? '',
        sender: (json['sender'] as String?) ?? '',
      );
}

/// Reads Nepali bank debit alerts and pulls the spend out of them.
///
/// Every bank writes these differently and none of them are a documented
/// format, so this reads for the pieces that actually vary little — a NPR
/// figure, a timestamp, and a word that means money left the account — rather
/// than trying to match each bank's sentence whole. A message that does not
/// yield all three is returned as null and simply ignored.
class BankSmsParser {
  const BankSmsParser._();

  /// Words that mean money went out. A message needs one of these before
  /// anything else is believed.
  static final _debit = RegExp(
    r'\b(withdrawn|debited|debit|was used at|purchase of|spent|paid)\b',
    caseSensitive: false,
  );

  /// Words that mean money came in, or that the message is not a transaction
  /// at all. These win over [_debit]: "your account is credited" also contains
  /// no debit word, but a reversal or a failed payment notice can contain both,
  /// and treating those as spending is the expensive mistake.
  ///
  /// "credit card" is excluded by hand — it is the single most common way the
  /// word "credit" shows up in a message that really is a debit.
  static final _credit = RegExp(
    r'\b(credited|deposited|refund(ed)?|reversed|reversal|received|failed|'
    r'declined|unsuccessful|otp|balance enquiry)\b',
    caseSensitive: false,
  );

  static final _creditCard = RegExp(r'credit\s+card', caseSensitive: false);

  /// `NPR 5,010.00`, `NPR830`, `Rs. 310.00`.
  static final _amount = RegExp(
    r'\b(?:NPR|RS\.?)\s*([0-9][0-9,]*(?:\.[0-9]+)?)',
    caseSensitive: false,
  );

  /// `27/08/2026 18:25:56` — day first, which is how every sample writes it.
  static final _dmy = RegExp(
    r'\b(\d{1,2})[/-](\d{1,2})[/-](\d{4})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?',
  );

  /// `2026-08-24 08:23:43`.
  static final _ymd = RegExp(
    r'\b(\d{4})-(\d{1,2})-(\d{1,2})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?',
  );

  /// Where the money went, per message shape. First match wins, so the more
  /// specific patterns come first.
  static final _descriptions = <RegExp>[
    // "was used at THE WHEELS PVT KAUSH for purchase of"
    RegExp(r'used at\s+(.+?)\s+for\s+purchase', caseSensitive: false),
    // "withdrawn on <date> for Fund Trf to NABIL BANK LTD (ESEW-...)"
    RegExp(r'\bfor\s+(.+)$', caseSensitive: false),
    // "by:FonePay:FSK:2221222"
    RegExp(r'\bby:\s*(.+)$', caseSensitive: false),
    // "10:17:11,SDUIS:12123123@N."
    RegExp(r'\d{2}:\d{2}:\d{2}\s*,\s*(.+)$'),
  ];

  static final _account = <RegExp>[
    RegExp(r'\bcard\s+([\d*x#]{4,})', caseSensitive: false),
    RegExp(r'\bA/C\s*([\w#*]+)', caseSensitive: false),
    RegExp(r'\bAC\s+([\w#*]+)', caseSensitive: false),
    RegExp(r'\baccount\s+([\w#*]+)', caseSensitive: false),
  ];

  /// Returns the spend in [body], or null if it is not a debit alert.
  static DetectedTransaction? parse(
    String body, {
    String sender = '',
    DateTime? receivedAt,
  }) {
    final text = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) return null;

    // "credit card" must not read as a credit, so blank it before the test.
    final forCreditTest = text.replaceAll(_creditCard, 'card');
    if (_credit.hasMatch(forCreditTest)) return null;
    if (!_debit.hasMatch(text)) return null;

    final amount = _parseAmount(text);
    if (amount == null || amount <= 0) return null;

    // A message with no timestamp is still a real spend; fall back to when the
    // phone received it rather than dropping the transaction.
    final date = _parseDate(text) ?? receivedAt;
    if (date == null) return null;

    final account = _earliestGroup(_account, text) ?? '';
    final description = _describe(text, sender);
    final method = _method(text);

    return DetectedTransaction(
      id: _idFor(amount: amount, date: date, account: account, sender: sender),
      amount: amount,
      date: date,
      description: description,
      account: account,
      method: method,
      category: guessCategory(description, text),
      raw: body.trim(),
      sender: sender,
    );
  }

  static double? _parseAmount(String text) {
    final m = _amount.firstMatch(text);
    if (m == null) return null;
    return double.tryParse(m.group(1)!.replaceAll(',', ''));
  }

  static DateTime? _parseDate(String text) {
    final ymd = _ymd.firstMatch(text);
    if (ymd != null) {
      return _build(
        year: ymd.group(1)!,
        month: ymd.group(2)!,
        day: ymd.group(3)!,
        hour: ymd.group(4)!,
        minute: ymd.group(5)!,
        second: ymd.group(6),
      );
    }
    final dmy = _dmy.firstMatch(text);
    if (dmy != null) {
      return _build(
        year: dmy.group(3)!,
        month: dmy.group(2)!,
        day: dmy.group(1)!,
        hour: dmy.group(4)!,
        minute: dmy.group(5)!,
        second: dmy.group(6),
      );
    }
    return null;
  }

  static DateTime? _build({
    required String year,
    required String month,
    required String day,
    required String hour,
    required String minute,
    String? second,
  }) {
    final y = int.parse(year);
    final mo = int.parse(month);
    final d = int.parse(day);
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    final built = DateTime(
      y,
      mo,
      d,
      int.parse(hour),
      int.parse(minute),
      int.parse(second ?? '0'),
    );
    // DateTime rolls 31 February over into March rather than complaining, so
    // check the parts survived the trip.
    if (built.month != mo || built.day != d) return null;
    return built;
  }

  static String _describe(String text, String sender) {
    final raw = _firstGroup(_descriptions, text);
    if (raw == null || raw.trim().isEmpty) {
      return sender.isEmpty ? 'Bank transaction' : sender;
    }
    var out = raw.trim();
    // Trim the reference tails banks staple on: "(ESEW-17828282,21", "@N.".
    out = out.replaceFirst(RegExp(r'\s*\([^)]*$'), '');
    out = out.replaceFirst(RegExp(r'[.,;:]+$'), '');
    out = out.trim();
    if (out.isEmpty) return sender.isEmpty ? 'Bank transaction' : sender;
    // Long reference strings read worse than the bank's own name.
    if (out.length > 60) out = '${out.substring(0, 57).trimRight()}...';
    return out;
  }

  static PaymentMethod _method(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('card')) return PaymentMethod.card;
    if (RegExp(r'fonepay|esewa|khalti|ime ?pay|wallet').hasMatch(lower)) {
      return PaymentMethod.wallet;
    }
    return PaymentMethod.bank;
  }

  /// The account nearest the start of the message wins.
  ///
  /// Banks put the account up front and the destination in the description, so
  /// "AC ###213213 ... for Fund Trf to A/C PAYABLE NPS" must report the sender's
  /// account, not the payee's. Taking the first *pattern* to match would pick
  /// whichever regex happened to be listed first instead.
  static String? _earliestGroup(List<RegExp> patterns, String text) {
    String? best;
    var bestAt = text.length + 1;
    for (final p in patterns) {
      final m = p.firstMatch(text);
      final group = m?.group(1)?.trim();
      if (m != null && group != null && group.isNotEmpty && m.start < bestAt) {
        bestAt = m.start;
        best = group;
      }
    }
    return best;
  }

  static String? _firstGroup(List<RegExp> patterns, String text) {
    for (final p in patterns) {
      final m = p.firstMatch(text);
      if (m != null && (m.group(1)?.trim().isNotEmpty ?? false)) {
        return m.group(1);
      }
    }
    return null;
  }

  /// Keyword guess, only ever a starting point — the review sheet lets the
  /// user change it before anything is saved.
  static ExpenseCategory guessCategory(String description, String full) {
    final t = '$description $full'.toLowerCase();
    bool has(List<String> words) => words.any(t.contains);

    if (has([
      'restaurant',
      'cafe',
      'coffee',
      'bakery',
      'foods',
      'kitchen',
      'momo',
      'pizza',
      'burger',
      'hotel',
      'bhojanalaya',
    ])) {
      return ExpenseCategory.food;
    }
    if (has([
      'mart',
      'bhatbhateni',
      'salesberry',
      'grocer',
      'store',
      'supermarket',
      'kirana',
    ])) {
      return ExpenseCategory.groceries;
    }
    if (has([
      'pathao',
      'indrive',
      'uber',
      'taxi',
      'petrol',
      'fuel',
      'pump',
      'wheels',
      'transport',
      'bus',
    ])) {
      return ExpenseCategory.transport;
    }
    if (has([
      'ntc',
      'ncell',
      'worldlink',
      'vianet',
      'subisu',
      'electricity',
      'khanepani',
      'water',
      'internet',
      'recharge',
      'topup',
      'top-up',
    ])) {
      return ExpenseCategory.bills;
    }
    if (has(['pharmacy', 'hospital', 'clinic', 'medical', 'diagnostic'])) {
      return ExpenseCategory.health;
    }
    if (has(['cinema', 'movie', 'netflix', 'spotify', 'qfx'])) {
      return ExpenseCategory.entertainment;
    }
    if (has(['airlines', 'travel', 'tours', 'ticket'])) {
      return ExpenseCategory.travel;
    }
    if (has(['school', 'college', 'university', 'tuition', 'academy'])) {
      return ExpenseCategory.education;
    }
    if (has(['fund trf', 'transfer', 'trf to'])) return ExpenseCategory.other;
    return ExpenseCategory.other;
  }

  /// FNV-1a over the parts that identify a transaction. Not security — just a
  /// short, stable key that is the same every time the same alert is read.
  static String _idFor({
    required double amount,
    required DateTime date,
    required String account,
    required String sender,
  }) {
    final key =
        '${amount.toStringAsFixed(2)}|${date.toIso8601String()}|'
        '${account.toLowerCase()}|${sender.toLowerCase()}';
    var hash = 0xcbf29ce484222325;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return 'sms-${hash.toRadixString(16).padLeft(16, '0')}';
  }
}
