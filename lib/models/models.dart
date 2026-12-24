import 'package:flutter/material.dart';

export 'trip.dart';

/// ---------------------------------------------------------------------------
/// Categories
/// ---------------------------------------------------------------------------

enum ExpenseCategory {
  food('Food & Drink', Icons.restaurant_rounded, Color(0xFFEF6C4D)),
  groceries('Groceries', Icons.local_grocery_store_rounded, Color(0xFF3FA796)),
  transport(
    'Transport',
    Icons.directions_bus_filled_rounded,
    Color(0xFF4C7DF0),
  ),
  bills('Bills & Utilities', Icons.receipt_long_rounded, Color(0xFF8B6FE8)),
  rent('Rent', Icons.home_rounded, Color(0xFF6C7A89)),
  shopping('Shopping', Icons.shopping_bag_rounded, Color(0xFFE0568A)),
  health('Health', Icons.favorite_rounded, Color(0xFFE04F5F)),
  entertainment('Entertainment', Icons.movie_rounded, Color(0xFFF2A03D)),
  education('Education', Icons.school_rounded, Color(0xFF2E9BD6)),
  travel('Travel', Icons.flight_takeoff_rounded, Color(0xFF16A0A0)),
  gifts('Gifts & Donations', Icons.card_giftcard_rounded, Color(0xFFB07CC6)),
  other('Other', Icons.category_rounded, Color(0xFF7F8C9B));

  const ExpenseCategory(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;

  static ExpenseCategory fromName(String? name) => ExpenseCategory.values
      .firstWhere((c) => c.name == name, orElse: () => ExpenseCategory.other);
}

enum PaymentMethod {
  cash('Cash', Icons.payments_rounded),
  wallet('Digital Wallet', Icons.account_balance_wallet_rounded),
  card('Card', Icons.credit_card_rounded),
  bank('Bank Transfer', Icons.account_balance_rounded);

  const PaymentMethod(this.label, this.icon);

  final String label;
  final IconData icon;

  static PaymentMethod fromName(String? name) => PaymentMethod.values
      .firstWhere((m) => m.name == name, orElse: () => PaymentMethod.cash);
}

/// ---------------------------------------------------------------------------
/// Expense
/// ---------------------------------------------------------------------------

/// A portion of an expense that a friend is responsible for.
class ExpenseSplit {
  const ExpenseSplit({required this.friendId, required this.amount});

  final String friendId;
  final double amount;

  Map<String, dynamic> toJson() => {'friendId': friendId, 'amount': amount};

  static ExpenseSplit fromJson(Map<String, dynamic> json) => ExpenseSplit(
    friendId: json['friendId'] as String,
    amount: (json['amount'] as num).toDouble(),
  );
}

class Expense {
  Expense({
    required this.id,
    required this.title,
    required this.amount,
    required this.category,
    required this.date,
    this.note = '',
    this.method = PaymentMethod.cash,
    this.splits = const [],
  });

  final String id;

  /// What the whole bill cost, including any friends' shares.
  final double amount;
  final String title;
  final ExpenseCategory category;
  final DateTime date;
  final String note;
  final PaymentMethod method;

  /// Portions of [amount] owed back to me by friends.
  final List<ExpenseSplit> splits;

  /// Total that friends owe me for this bill.
  double get splitTotal => splits.fold(0, (sum, s) => sum + s.amount);

  /// What this expense actually cost me once friends pay me back.
  double get myShare => (amount - splitTotal).clamp(0, double.infinity);

  bool get isShared => splits.isNotEmpty;

  Expense copyWith({
    String? title,
    double? amount,
    ExpenseCategory? category,
    DateTime? date,
    String? note,
    PaymentMethod? method,
    List<ExpenseSplit>? splits,
  }) => Expense(
    id: id,
    title: title ?? this.title,
    amount: amount ?? this.amount,
    category: category ?? this.category,
    date: date ?? this.date,
    note: note ?? this.note,
    method: method ?? this.method,
    splits: splits ?? this.splits,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'amount': amount,
    'category': category.name,
    'date': date.toIso8601String(),
    'note': note,
    'method': method.name,
    'splits': splits.map((s) => s.toJson()).toList(),
  };

  static Expense fromJson(Map<String, dynamic> json) => Expense(
    id: json['id'] as String,
    title: json['title'] as String,
    amount: (json['amount'] as num).toDouble(),
    category: ExpenseCategory.fromName(json['category'] as String?),
    date: DateTime.parse(json['date'] as String),
    note: (json['note'] as String?) ?? '',
    method: PaymentMethod.fromName(json['method'] as String?),
    splits: ((json['splits'] as List?) ?? const [])
        .map((e) => ExpenseSplit.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}

/// ---------------------------------------------------------------------------
/// Friends & the ledger ("khata")
/// ---------------------------------------------------------------------------

class Friend {
  const Friend({required this.id, required this.name, this.phone = ''});

  final String id;
  final String name;
  final String phone;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts.first.characters.first + parts.last.characters.first)
        .toUpperCase();
  }

  Friend copyWith({String? name, String? phone}) =>
      Friend(id: id, name: name ?? this.name, phone: phone ?? this.phone);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone};

  static Friend fromJson(Map<String, dynamic> json) => Friend(
    id: json['id'] as String,
    name: json['name'] as String,
    phone: (json['phone'] as String?) ?? '',
  );
}

enum LedgerKind {
  /// I gave money / paid on their behalf. More is coming back to me.
  ///
  /// The labels talk about covering and coming back rather than lending and
  /// owing on purpose. This is a khata between friends, not a loan book, and
  /// "you lent Sandip 320" reads far heavier than what actually happened.
  lent('You covered', Icons.north_east_rounded),

  /// They gave me money / paid on my behalf. More for me to return.
  borrowed('They covered', Icons.south_west_rounded),

  /// They sent money back. Less is coming back to me.
  received('They paid you back', Icons.check_circle_rounded),

  /// I sent money back. Less for me to return.
  paid('You paid back', Icons.check_circle_outline_rounded);

  const LedgerKind(this.label, this.icon);

  final String label;
  final IconData icon;

  static LedgerKind fromName(String? name) => LedgerKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => LedgerKind.lent,
  );
}

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.friendId,
    required this.kind,
    required this.amount,
    required this.date,
    this.note = '',
    this.expenseId,
    this.settlement = false,
  });

  final String id;
  final String friendId;
  final LedgerKind kind;
  final double amount;
  final DateTime date;
  final String note;

  /// Set when this entry was generated by splitting an expense.
  final String? expenseId;

  /// Set when "Settle up" wrote this row rather than the user recording a real
  /// payment. Flagged rather than inferred from [note], which the user can
  /// type anything into, so undoing a settlement cannot pick the wrong row.
  final bool settlement;

  /// Entries written by an older build carry no flag, so fall back to the note
  /// they were given. Only used for finding a settlement to undo, never to
  /// change what an entry means.
  bool get looksLikeSettlement => settlement || note == 'Settled up';

  /// [expenseId] and [settlement] are deliberately not editable here: what
  /// wrote a row is a fact about its history, not a field, and a corrected
  /// typo should not turn a settlement into an ordinary loan.
  LedgerEntry copyWith({
    LedgerKind? kind,
    double? amount,
    DateTime? date,
    String? note,
  }) => LedgerEntry(
    id: id,
    friendId: friendId,
    kind: kind ?? this.kind,
    amount: amount ?? this.amount,
    date: date ?? this.date,
    note: note ?? this.note,
    expenseId: expenseId,
    settlement: settlement,
  );

  /// Effect on "what this friend owes me". Positive = they owe me more.
  double get delta => switch (kind) {
    LedgerKind.lent => amount,
    LedgerKind.paid => amount,
    LedgerKind.borrowed => -amount,
    LedgerKind.received => -amount,
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'friendId': friendId,
    'kind': kind.name,
    'amount': amount,
    'date': date.toIso8601String(),
    'note': note,
    'expenseId': expenseId,
    'settlement': settlement,
  };

  static LedgerEntry fromJson(Map<String, dynamic> json) => LedgerEntry(
    id: json['id'] as String,
    friendId: json['friendId'] as String,
    kind: LedgerKind.fromName(json['kind'] as String?),
    amount: (json['amount'] as num).toDouble(),
    date: DateTime.parse(json['date'] as String),
    note: (json['note'] as String?) ?? '',
    expenseId: json['expenseId'] as String?,
    settlement: (json['settlement'] as bool?) ?? false,
  );
}

/// A friend plus their computed standing in the ledger.
class FriendBalance {
  const FriendBalance({
    required this.friend,
    required this.net,
    required this.entries,
  });

  final Friend friend;

  /// Positive = they owe me. Negative = I owe them. Zero = settled.
  final double net;
  final List<LedgerEntry> entries;

  bool get owesMe => net > 0.004;
  bool get iOwe => net < -0.004;
  bool get isSettled => !owesMe && !iOwe;

  DateTime? get oldestUnsettled {
    if (!owesMe) return null;
    final lends = entries.where((e) => e.kind == LedgerKind.lent).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return lends.isEmpty ? null : lends.first.date;
  }
}

/// One month's pay: how much, and when it actually landed.
///
/// [forMonth] and [receivedOn] are deliberately separate. A salary due at the
/// start of Bhadra that arrives in Ashoj is still Bhadra's salary, and the
/// point of recording it is to see exactly how late it was — collapsing the
/// two into one date would hide the worst cases, which are the ones that
/// matter.
class SalaryEntry {
  const SalaryEntry({
    required this.id,
    required this.forMonth,
    required this.receivedOn,
    required this.amount,
    this.note = '',
  });

  final String id;

  /// Any instant inside the month this pay belongs to. Normalised to that
  /// month's start by [AppState] before it is stored.
  final DateTime forMonth;

  /// The day the money actually arrived.
  final DateTime receivedOn;

  final double amount;
  final String note;

  SalaryEntry copyWith({
    DateTime? forMonth,
    DateTime? receivedOn,
    double? amount,
    String? note,
  }) => SalaryEntry(
    id: id,
    forMonth: forMonth ?? this.forMonth,
    receivedOn: receivedOn ?? this.receivedOn,
    amount: amount ?? this.amount,
    note: note ?? this.note,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'forMonth': forMonth.toIso8601String(),
    'receivedOn': receivedOn.toIso8601String(),
    'amount': amount,
    'note': note,
  };

  static SalaryEntry fromJson(Map<String, dynamic> json) => SalaryEntry(
    id: json['id'] as String,
    forMonth: DateTime.parse(json['forMonth'] as String),
    receivedOn: DateTime.parse(json['receivedOn'] as String),
    amount: (json['amount'] as num).toDouble(),
    note: (json['note'] as String?) ?? '',
  );
}

/// A salary measured against the day it was supposed to arrive.
class SalaryTiming {
  const SalaryTiming({
    required this.entry,
    required this.expectedOn,
    required this.daysLate,
  });

  final SalaryEntry entry;

  /// The pay day for [SalaryEntry.forMonth], clamped to the length of that
  /// month — a 31st pay day still resolves in a 29-day Bikram Sambat month.
  final DateTime expectedOn;

  /// Positive means late, negative means early, zero means on the day.
  final int daysLate;

  bool get isLate => daysLate > 0;
  bool get isEarly => daysLate < 0;
  bool get isOnTime => daysLate == 0;

  String get label => switch (daysLate) {
    0 => 'On time',
    1 => '1 day late',
    -1 => '1 day early',
    final d when d > 0 => '$d days late',
    final d => '${-d} days early',
  };
}
