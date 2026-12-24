import 'package:flutter/material.dart';

/// ---------------------------------------------------------------------------
/// Trips
/// ---------------------------------------------------------------------------
///
/// A trip is a small kitty: people say they are in, put an advance into the
/// pool, and the pool pays for things. Everything here is computed from three
/// lists — who, what came in, what went out — so there is no separate
/// "balance" field that can drift from the entries behind it.

/// The organiser is a member too, and pays advances like everyone else, but
/// has no [Friend] record. This id stands in for them wherever a friend id is
/// expected on a trip.
const kTripSelfId = 'me';

enum TripMemberStatus {
  /// Counted for the per-head share.
  going('In', Icons.check_circle_rounded),

  /// Listed, but not yet counted — their share only exists once they commit.
  maybe('Maybe', Icons.help_outline_rounded);

  const TripMemberStatus(this.label, this.icon);

  final String label;
  final IconData icon;

  static TripMemberStatus fromName(String? name) => TripMemberStatus.values
      .firstWhere((s) => s.name == name, orElse: () => TripMemberStatus.maybe);
}

class TripMember {
  const TripMember({
    required this.friendId,
    this.status = TripMemberStatus.going,
  });

  /// A [Friend.id], or [kTripSelfId] for the organiser.
  final String friendId;
  final TripMemberStatus status;

  bool get isSelf => friendId == kTripSelfId;
  bool get isGoing => status == TripMemberStatus.going;

  TripMember copyWith({TripMemberStatus? status}) =>
      TripMember(friendId: friendId, status: status ?? this.status);

  Map<String, dynamic> toJson() => {
    'friendId': friendId,
    'status': status.name,
  };

  /// Older exports wrote a member as `{"id": …, "budget": …}` with `__me__`
  /// for the organiser and no status at all, so both spellings are read here.
  static TripMember fromJson(Map<String, dynamic> json) => TripMember(
    friendId: _readFriendId(json),
    // An old file saying nothing about status meant everyone was going; only
    // trust [TripMemberStatus.fromName]'s "maybe" default when the key exists.
    status: json.containsKey('status')
        ? TripMemberStatus.fromName(json['status'] as String?)
        : TripMemberStatus.going,
  );

  static String _readFriendId(Map<String, dynamic> json) {
    final raw = (json['friendId'] ?? json['id']) as String?;
    if (raw == null || raw.isEmpty) {
      throw const FormatException('a trip member has no friendId');
    }
    return raw == '__me__' ? kTripSelfId : raw;
  }
}

/// Money put into the pool by one member — an advance, a top-up, whatever.
class TripContribution {
  const TripContribution({
    required this.id,
    required this.friendId,
    required this.amount,
    required this.date,
    this.note = '',
  });

  final String id;
  final String friendId;
  final double amount;
  final DateTime date;
  final String note;

  TripContribution copyWith({
    String? friendId,
    double? amount,
    DateTime? date,
    String? note,
  }) => TripContribution(
    id: id,
    friendId: friendId ?? this.friendId,
    amount: amount ?? this.amount,
    date: date ?? this.date,
    note: note ?? this.note,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'friendId': friendId,
    'amount': amount,
    'date': date.toIso8601String(),
    'note': note,
  };

  static TripContribution fromJson(Map<String, dynamic> json) =>
      TripContribution(
        id: json['id'] as String,
        friendId: json['friendId'] as String,
        amount: (json['amount'] as num).toDouble(),
        date: DateTime.parse(json['date'] as String),
        note: (json['note'] as String?) ?? '',
      );
}

/// Money spent on the trip, and what for.
class TripExpense {
  const TripExpense({
    required this.id,
    required this.title,
    required this.amount,
    required this.date,
    this.paidBy,
    this.note = '',
  });

  final String id;
  final String title;
  final double amount;
  final DateTime date;

  /// Null means it came out of the pool. A member id means that person paid
  /// from their own pocket — which counts as them putting that much in, since
  /// the pool would otherwise have had to cover it.
  final String? paidBy;

  final String note;

  bool get fromPool => paidBy == null;

  TripExpense copyWith({
    String? title,
    double? amount,
    DateTime? date,
    String? paidBy,
    bool clearPaidBy = false,
    String? note,
  }) => TripExpense(
    id: id,
    title: title ?? this.title,
    amount: amount ?? this.amount,
    date: date ?? this.date,
    paidBy: clearPaidBy ? null : (paidBy ?? this.paidBy),
    note: note ?? this.note,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'amount': amount,
    'date': date.toIso8601String(),
    'paidBy': paidBy,
    'note': note,
  };

  static TripExpense fromJson(Map<String, dynamic> json) => TripExpense(
    id: json['id'] as String,
    title: json['title'] as String,
    amount: (json['amount'] as num).toDouble(),
    date: DateTime.parse(json['date'] as String),
    paidBy: json['paidBy'] as String?,
    note: (json['note'] as String?) ?? '',
  );
}

class Trip {
  const Trip({
    required this.id,
    required this.name,
    this.note = '',
    this.startDate,
    this.endDate,
    this.targetPerHead,
    this.members = const [],
    this.contributions = const [],
    this.expenses = const [],
    this.closed = false,
  });

  final String id;
  final String name;
  final String note;
  final DateTime? startDate;
  final DateTime? endDate;

  /// How much each person is asked to put in up front. Optional — some trips
  /// collect as they go — but when set, it is what "paid up" means.
  final double? targetPerHead;

  final List<TripMember> members;
  final List<TripContribution> contributions;
  final List<TripExpense> expenses;

  /// Done and dusted. Kept rather than deleted so the numbers stay lookable.
  final bool closed;

  // --- Membership --------------------------------------------------------

  List<TripMember> get going => members.where((m) => m.isGoing).toList();
  List<TripMember> get maybes => members.where((m) => !m.isGoing).toList();

  TripMember? memberFor(String friendId) {
    for (final m in members) {
      if (m.friendId == friendId) return m;
    }
    return null;
  }

  // --- Money in ----------------------------------------------------------

  /// Everything paid into the pool as an advance.
  double get raised => contributions.fold(0, (sum, c) => sum + c.amount);

  /// Advances from one person.
  double advancesFrom(String friendId) => contributions
      .where((c) => c.friendId == friendId)
      .fold(0, (sum, c) => sum + c.amount);

  /// Things one person paid for out of their own pocket.
  double frontedBy(String friendId) => expenses
      .where((e) => e.paidBy == friendId)
      .fold(0, (sum, e) => sum + e.amount);

  /// What one person has put in altogether: advances plus anything they paid
  /// for directly. This is the figure their share is measured against.
  double putInBy(String friendId) =>
      advancesFrom(friendId) + frontedBy(friendId);

  // --- Money out ---------------------------------------------------------

  double get spent => expenses.fold(0, (sum, e) => sum + e.amount);

  /// Spending that actually came out of the pool, as opposed to being fronted
  /// by someone. This is what depletes [raised].
  double get spentFromPool =>
      expenses.where((e) => e.fromPool).fold(0, (sum, e) => sum + e.amount);

  /// Cash left in the pool right now.
  double get inHand => raised - spentFromPool;

  // --- Settling ----------------------------------------------------------

  /// Each going person's slice of everything spent so far. Maybes are not
  /// counted: a share that might not exist should not shrink everyone else's.
  double get perHead => going.isEmpty ? 0 : spent / going.length;

  /// Positive: they have put in more than their share and are owed the
  /// difference back. Negative: they still need to put that much in.
  /// Zero for maybes, who have no share yet.
  double balanceOf(String friendId) {
    final m = memberFor(friendId);
    if (m == null || !m.isGoing) return 0;
    return putInBy(friendId) - perHead;
  }

  /// Whether someone has paid the advance they were asked for. Only meaningful
  /// when [targetPerHead] is set.
  bool hasPaidUp(String friendId) =>
      targetPerHead != null && advancesFrom(friendId) >= targetPerHead! - 0.01;

  /// Advances still expected, given the target. Zero without one.
  double get stillToCollect {
    final target = targetPerHead;
    if (target == null) return 0;
    return going.fold(0, (sum, m) {
      final short = target - advancesFrom(m.friendId);
      return sum + (short > 0 ? short : 0);
    });
  }

  bool get hasDates => startDate != null;

  Trip copyWith({
    String? name,
    String? note,
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
    double? targetPerHead,
    bool clearTarget = false,
    List<TripMember>? members,
    List<TripContribution>? contributions,
    List<TripExpense>? expenses,
    bool? closed,
  }) => Trip(
    id: id,
    name: name ?? this.name,
    note: note ?? this.note,
    startDate: clearStartDate ? null : (startDate ?? this.startDate),
    endDate: clearEndDate ? null : (endDate ?? this.endDate),
    targetPerHead: clearTarget ? null : (targetPerHead ?? this.targetPerHead),
    members: members ?? this.members,
    contributions: contributions ?? this.contributions,
    expenses: expenses ?? this.expenses,
    closed: closed ?? this.closed,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'note': note,
    'startDate': startDate?.toIso8601String(),
    'endDate': endDate?.toIso8601String(),
    'targetPerHead': targetPerHead,
    'members': members.map((m) => m.toJson()).toList(),
    'contributions': contributions.map((c) => c.toJson()).toList(),
    'expenses': expenses.map((e) => e.toJson()).toList(),
    'closed': closed,
  };

  static Trip fromJson(Map<String, dynamic> json) => Trip(
    id: json['id'] as String,
    name: json['name'] as String,
    note: (json['note'] as String?) ?? '',
    startDate: _date(json['startDate']),
    endDate: _date(json['endDate']),
    targetPerHead:
        (json['targetPerHead'] as num?)?.toDouble() ??
        _legacyPerHead(json['members']),
    members: _list(json['members'], TripMember.fromJson),
    contributions: _list(json['contributions'], TripContribution.fromJson),
    expenses: _list(json['expenses'], TripExpense.fromJson),
    closed: (json['closed'] as bool?) ?? false,
  );

  static DateTime? _date(Object? raw) =>
      raw is String && raw.isNotEmpty ? DateTime.tryParse(raw) : null;

  /// Older exports repeated the per-head target on every member as `budget`
  /// instead of storing it once on the trip. Keep it when they all agreed.
  static double? _legacyPerHead(Object? members) {
    if (members is! List) return null;
    final budgets = members
        .whereType<Map>()
        .map((m) => (m['budget'] as num?)?.toDouble())
        .toSet();
    return budgets.length == 1 ? budgets.first : null;
  }

  static List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) f) =>
      ((raw as List?) ?? const [])
          .map((e) => f(Map<String, dynamic>.from(e as Map)))
          .toList();
}
