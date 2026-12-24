import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../models/models.dart';
import '../sms/bank_sms.dart';
import '../sms/sms_permission.dart';
import 'settings.dart';
import 'store.dart';

/// Single source of truth for the app. Owns the in-memory lists, writes every
/// mutation straight through to [Store], and notifies listeners so the UI
/// rebuilds.
class AppState extends ChangeNotifier {
  AppState({Store? store}) : _store = store ?? Store();

  final Store _store;
  final _rand = Random();

  List<Expense> _expenses = [];
  List<Friend> _friends = [];
  List<LedgerEntry> _ledger = [];
  List<SalaryEntry> _salaries = [];
  List<Trip> _trips = [];
  Settings _settings = const Settings();
  bool _loading = true;

  List<DetectedTransaction> _smsPending = [];
  Set<String> _smsHandled = {};

  bool get isLoading => _loading;
  Settings get settings => _settings;
  Store get store => _store;

  /// Newest first.
  List<Expense> get expenses => List.unmodifiable(_expenses);
  List<Friend> get friends => List.unmodifiable(_friends);
  List<LedgerEntry> get ledger => List.unmodifiable(_ledger);

  /// Newest month first.
  List<SalaryEntry> get salaries => List.unmodifiable(_salaries);

  /// Open trips first, then closed; newest start date first within each.
  List<Trip> get trips => List.unmodifiable(_trips);

  /// Spends read out of bank alerts that the user has not yet accepted or
  /// dismissed. Newest first.
  List<DetectedTransaction> get smsPending => List.unmodifiable(_smsPending);

  Future<void> load() async {
    final snap = await _store.load();
    _expenses = snap.expenses..sort((a, b) => b.date.compareTo(a.date));
    _friends = snap.friends;
    _ledger = snap.ledger..sort((a, b) => b.date.compareTo(a.date));
    _salaries = snap.salaries..sort((a, b) => b.forMonth.compareTo(a.forMonth));
    _trips = _sortTrips(snap.trips);
    _settings = snap.settings;
    _smsHandled = await _store.loadSmsHandled();
    _smsPending = _decodePending(await _store.loadSmsPending());
    _loading = false;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Bank SMS capture
  // ---------------------------------------------------------------------------

  /// Collects bank alerts from both routes and adds anything new to the
  /// pending list. Safe to call on every launch and every resume: the queue is
  /// drained as it is read, the inbox scan only looks at what is new, and ids
  /// already accepted or dismissed are skipped either way.
  ///
  /// Two sources because neither is sufficient alone. The receiver catches
  /// messages the instant they arrive but only while the OS lets the app live;
  /// the inbox scan catches whatever it missed but only once the app is opened.
  ///
  /// Returns how many new spends were found.
  Future<int> ingestBankAlerts() async {
    final queued = [...await _store.takeSmsQueue(), ...await _scanInbox()];
    if (queued.isEmpty) return 0;

    final known = {..._smsHandled, ..._smsPending.map((t) => t.id)};
    final found = <DetectedTransaction>[];
    for (final message in queued) {
      final at = DateTime.tryParse((message['receivedAt'] as String?) ?? '');
      final parsed = BankSmsParser.parse(
        (message['body'] as String?) ?? '',
        sender: (message['sender'] as String?) ?? '',
        receivedAt: at,
      );
      if (parsed == null || known.contains(parsed.id)) continue;
      known.add(parsed.id);
      found.add(parsed);
    }
    if (found.isEmpty) return 0;

    _smsPending = [..._smsPending, ...found]
      ..sort((a, b) => b.date.compareTo(a.date));
    await _persistSmsPending();
    notifyListeners();
    return found.length;
  }

  /// Recent inbox messages, or nothing when the feature is off, unsupported,
  /// or unpermitted. Scanning back only as far as the last look keeps every
  /// open cheap; the platform caps a first scan to the last few days so
  /// switching the feature on does not dredge up months of history.
  Future<List<Map<String, dynamic>>> _scanInbox() async {
    if (!_settings.smsCaptureEnabled || !SmsCapture.isSupported) {
      return const [];
    }
    final last = await _store.loadSmsLastScan();
    final now = DateTime.now();
    // A small overlap absorbs clock skew between the phone and the SMS centre;
    // anything seen twice is dropped by id anyway.
    final since = (last ?? now.subtract(const Duration(days: 7))).subtract(
      const Duration(minutes: 5),
    );
    final messages = await SmsCapture.readInbox(since);
    await _store.saveSmsLastScan(now);
    return messages;
  }

  /// Whether an expense that looks like [t] is already recorded.
  ///
  /// Matched on same amount, same day, because that is what a person would
  /// spot. It is a warning on the review card, never a filter: two identical
  /// coffees on one day are perfectly real, so the call stays with the user.
  bool looksAlreadyRecorded(DetectedTransaction t) => _expenses.any(
    (e) =>
        (e.amount - t.amount).abs() < 0.01 &&
        e.date.year == t.date.year &&
        e.date.month == t.date.month &&
        e.date.day == t.date.day,
  );

  /// Turns a detected spend into a real expense and takes it off the list.
  Future<Expense> acceptDetected(
    DetectedTransaction t, {
    String? title,
    ExpenseCategory? category,
  }) async {
    final expense = await addExpense(
      title: (title ?? t.description).trim(),
      amount: t.amount,
      category: category ?? t.category,
      date: t.date,
      note:
          'From ${t.sender.isEmpty ? 'a bank alert' : t.sender}'
          '${t.account.isEmpty ? '' : ' · ${t.account}'}',
      method: t.method,
    );
    await _retireDetected(t.id);
    return expense;
  }

  /// Drops a detected spend without recording it. It will not be offered
  /// again, even if the same alert is read a second time.
  Future<void> dismissDetected(DetectedTransaction t) => _retireDetected(t.id);

  Future<void> dismissAllDetected() async {
    if (_smsPending.isEmpty) return;
    _smsHandled = {..._smsHandled, ..._smsPending.map((t) => t.id)};
    _smsPending = [];
    await _persistSmsPending();
    await _store.saveSmsHandled(_smsHandled);
    notifyListeners();
  }

  Future<void> _retireDetected(String id) async {
    _smsPending = _smsPending.where((t) => t.id != id).toList();
    _smsHandled = {..._smsHandled, id};
    await _persistSmsPending();
    await _store.saveSmsHandled(_smsHandled);
    notifyListeners();
  }

  Future<void> _persistSmsPending() => _store.saveSmsPending(
    jsonEncode(_smsPending.map((t) => t.toJson()).toList()),
  );

  static List<DetectedTransaction> _decodePending(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map(
            (e) => DetectedTransaction.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_rand.nextInt(1 << 20)}';

  // ---------------------------------------------------------------------------
  // Expenses
  // ---------------------------------------------------------------------------

  Future<Expense> addExpense({
    required String title,
    required double amount,
    required ExpenseCategory category,
    required DateTime date,
    String note = '',
    PaymentMethod method = PaymentMethod.cash,
    List<ExpenseSplit> splits = const [],
  }) async {
    final expense = Expense(
      id: _newId(),
      title: title.trim(),
      amount: amount,
      category: category,
      date: date,
      note: note.trim(),
      method: method,
      splits: splits,
    );
    _expenses = [expense, ..._expenses]
      ..sort((a, b) => b.date.compareTo(a.date));
    _syncSplitsToLedger(expense);
    await _persistExpenses();
    notifyListeners();
    return expense;
  }

  Future<void> updateExpense(Expense updated) async {
    final i = _expenses.indexWhere((e) => e.id == updated.id);
    if (i == -1) return;
    _expenses[i] = updated;
    _expenses.sort((a, b) => b.date.compareTo(a.date));
    // Rebuild this expense's auto-generated ledger rows from scratch; any
    // repayments the user recorded by hand are untouched.
    _ledger.removeWhere((e) => e.expenseId == updated.id);
    _syncSplitsToLedger(updated);
    await _persistExpenses();
    notifyListeners();
  }

  Future<void> deleteExpense(String id) async {
    _expenses.removeWhere((e) => e.id == id);
    _ledger.removeWhere((e) => e.expenseId == id);
    await _persistExpenses();
    notifyListeners();
  }

  void _syncSplitsToLedger(Expense expense) {
    for (final split in expense.splits) {
      if (split.amount <= 0) continue;
      _ledger.insert(
        0,
        LedgerEntry(
          id: _newId(),
          friendId: split.friendId,
          kind: LedgerKind.lent,
          amount: split.amount,
          date: expense.date,
          note: 'Share of "${expense.title}"',
          expenseId: expense.id,
        ),
      );
    }
    _ledger.sort((a, b) => b.date.compareTo(a.date));
  }

  Future<void> _persistExpenses() async {
    await _store.saveExpenses(_expenses);
    await _store.saveLedger(_ledger);
  }

  // ---------------------------------------------------------------------------
  // Friends & ledger
  // ---------------------------------------------------------------------------

  Future<Friend> addFriend(String name, {String phone = ''}) async {
    final friend = Friend(id: _newId(), name: name.trim(), phone: phone.trim());
    _friends = [..._friends, friend];
    await _store.saveFriends(_friends);
    notifyListeners();
    return friend;
  }

  Future<void> updateFriend(Friend friend) async {
    final i = _friends.indexWhere((f) => f.id == friend.id);
    if (i == -1) return;
    _friends[i] = friend;
    await _store.saveFriends(_friends);
    notifyListeners();
  }

  /// Removes the friend and every ledger row tied to them. Splits recorded on
  /// expenses are dropped too, so those bills fall back to being fully mine.
  Future<void> deleteFriend(String friendId) async {
    _friends.removeWhere((f) => f.id == friendId);
    _ledger.removeWhere((e) => e.friendId == friendId);
    // Off every trip as well. Their advances go with them: money the pool no
    // longer knows who it came from is not money it can account for. What they
    // fronted stays as a pool expense, because the thing was still bought.
    _trips = _trips
        .map(
          (t) => t.members.any((m) => m.friendId == friendId)
              ? t.copyWith(
                  members: t.members
                      .where((m) => m.friendId != friendId)
                      .toList(),
                  contributions: t.contributions
                      .where((c) => c.friendId != friendId)
                      .toList(),
                  expenses: t.expenses
                      .map(
                        (e) => e.paidBy == friendId
                            ? e.copyWith(clearPaidBy: true)
                            : e,
                      )
                      .toList(),
                )
              : t,
        )
        .toList();
    await _store.saveTrips(_trips);
    _expenses = _expenses
        .map(
          (e) => e.splits.any((s) => s.friendId == friendId)
              ? e.copyWith(
                  splits: e.splits
                      .where((s) => s.friendId != friendId)
                      .toList(),
                )
              : e,
        )
        .toList();
    await _store.saveFriends(_friends);
    await _persistExpenses();
    notifyListeners();
  }

  Friend? friendById(String id) {
    for (final f in _friends) {
      if (f.id == id) return f;
    }
    return null;
  }

  Future<void> addLedgerEntry({
    required String friendId,
    required LedgerKind kind,
    required double amount,
    required DateTime date,
    String note = '',
    bool settlement = false,
  }) => addLedgerEntries(
    friendIds: [friendId],
    kind: kind,
    amount: amount,
    date: date,
    note: note,
    settlement: settlement,
  );

  /// Writes the same transaction against several friends in one go.
  ///
  /// [amount] is what each of them gets a row for, not a pot to be divided:
  /// lending four people 500 each is one decision made once, and it should not
  /// have to be typed four times. Splitting a single bill between people is a
  /// different thing entirely, and that already lives on [Expense.splits].
  ///
  /// Duplicate ids collapse, so nobody ends up with two rows for one loan.
  /// Returns how many rows were written.
  Future<int> addLedgerEntries({
    required Iterable<String> friendIds,
    required LedgerKind kind,
    required double amount,
    required DateTime date,
    String note = '',
    bool settlement = false,
  }) async {
    final ids = friendIds.toSet();
    if (ids.isEmpty) return 0;

    _ledger = [
      for (final friendId in ids)
        LedgerEntry(
          id: _newId(),
          friendId: friendId,
          kind: kind,
          amount: amount,
          date: date,
          note: note.trim(),
          settlement: settlement,
        ),
      ..._ledger,
    ]..sort((a, b) => b.date.compareTo(a.date));
    await _store.saveLedger(_ledger);
    notifyListeners();
    return ids.length;
  }

  /// Corrects a row in place: a mistyped 405 that should have been 305 is the
  /// same loan, not a new one, so the id, the date it was written against and
  /// anything that generated it all stay put.
  ///
  /// Rows generated from an expense split are refused. They are rebuilt from
  /// the expense every time it is edited, so a correction made here would be
  /// silently thrown away — the expense is the place to fix those.
  ///
  /// Returns true if the row was replaced.
  Future<bool> updateLedgerEntry(LedgerEntry updated) async {
    final i = _ledger.indexWhere((e) => e.id == updated.id);
    if (i == -1 || _ledger[i].expenseId != null) return false;

    _ledger[i] = updated;
    _ledger.sort((a, b) => b.date.compareTo(a.date));
    await _store.saveLedger(_ledger);
    notifyListeners();
    return true;
  }

  Future<void> deleteLedgerEntry(String id) async {
    _ledger.removeWhere((e) => e.id == id);
    await _store.saveLedger(_ledger);
    notifyListeners();
  }

  /// Records money changing hands to close a balance, in full, in part, or
  /// past it.
  ///
  /// [amount] defaults to whatever is outstanding. A smaller figure records a
  /// part payment and leaves the rest open, which is how people actually pay
  /// each other back.
  ///
  /// A larger figure is recorded in full and flips the balance: if Sandip owes
  /// you 320 and hands over 390 because he covered 70 of your share somewhere
  /// else, you owe him 70 once the dust settles. The whole 390 goes in as one
  /// row because that is what changed hands, and one row stays undoable in a
  /// single step.
  ///
  /// Returns what was actually recorded, or 0 if there was nothing to settle.
  Future<double> settleUp(String friendId, {double? amount}) async {
    final balance = balanceFor(friendId);
    if (balance.isSettled) return 0;

    final outstanding = balance.net.abs();
    final paid = amount ?? outstanding;
    if (paid <= 0) return 0;

    // Within a paisa either way is the full amount — otherwise a rounded
    // split leaves a balance of 0.004 that can never be cleared, and a payment
    // over by the same sliver reads as a flip it never really was.
    final closesIt = (paid - outstanding).abs() < 0.01;
    final recorded = closesIt ? outstanding : paid;
    await addLedgerEntry(
      friendId: friendId,
      kind: balance.owesMe ? LedgerKind.received : LedgerKind.paid,
      amount: recorded,
      date: DateTime.now(),
      note: closesIt
          ? 'Settled up'
          : recorded > outstanding
          ? 'Settled up, overpaid'
          : 'Part payment',
      settlement: true,
    );
    return recorded;
  }

  /// The settlement row that would be undone next: the most recent one for
  /// this friend, or null if they have never been settled.
  ///
  /// Deliberately not conditional on the balance being zero — a settlement
  /// followed by new lending leaves a non-zero balance, and that settlement is
  /// exactly the one someone would want back if it was a mistake.
  LedgerEntry? lastSettlementFor(String friendId) {
    final settlements =
        _ledger
            .where((e) => e.friendId == friendId && e.looksLikeSettlement)
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return settlements.isEmpty ? null : settlements.first;
  }

  /// Reverses a settlement by removing the row it wrote, restoring whatever
  /// was owed before it. Removing beats writing a compensating entry: an
  /// accidental settlement should leave no trace, not two rows that cancel.
  ///
  /// Returns the entry that was removed, or null if there was none.
  Future<LedgerEntry?> unsettle(String friendId) async {
    final entry = lastSettlementFor(friendId);
    if (entry == null) return null;
    await deleteLedgerEntry(entry.id);
    return entry;
  }

  FriendBalance balanceFor(String friendId) {
    final entries = _ledger.where((e) => e.friendId == friendId).toList();
    final net = entries.fold<double>(0, (sum, e) => sum + e.delta);
    return FriendBalance(
      friend: friendById(friendId) ?? Friend(id: friendId, name: 'Unknown'),
      net: net,
      entries: entries,
    );
  }

  /// Friends sorted by who owes me the most, then by who I owe, then settled.
  List<FriendBalance> get balances {
    final list = _friends.map((f) => balanceFor(f.id)).toList();
    list.sort((a, b) {
      if (a.owesMe != b.owesMe) return a.owesMe ? -1 : 1;
      if (a.isSettled != b.isSettled) return a.isSettled ? 1 : -1;
      final byAmount = b.net.abs().compareTo(a.net.abs());
      if (byAmount != 0) return byAmount;
      return a.friend.name.toLowerCase().compareTo(b.friend.name.toLowerCase());
    });
    return list;
  }

  /// Everything friends owe me, summed.
  double get totalReceivable =>
      balances.where((b) => b.owesMe).fold(0, (sum, b) => sum + b.net);

  /// Everything I owe friends, summed (positive number).
  double get totalPayable =>
      balances.where((b) => b.iOwe).fold(0, (sum, b) => sum + b.net.abs());

  // ---------------------------------------------------------------------------
  // Spending queries
  // ---------------------------------------------------------------------------

  List<Expense> expensesBetween(DateTime start, DateTime endExclusive) =>
      _expenses
          .where(
            (e) => !e.date.isBefore(start) && e.date.isBefore(endExclusive),
          )
          .toList();

  /// Month boundaries follow the user's calendar, so in Nepali mode this is
  /// 1 Bhadra to 1 Ashoj rather than 1 to 31 August.
  List<Expense> expensesInMonth(DateTime month) {
    final cal = _settings.calendar;
    final start = cal.monthStart(month);
    return expensesBetween(start, cal.monthStep(start, 1));
  }

  /// Sum of what the expenses actually cost me (friends' shares excluded).
  static double netTotal(Iterable<Expense> items) =>
      items.fold(0, (sum, e) => sum + e.myShare);

  /// Sum of the full bills, friends' shares included.
  static double grossTotal(Iterable<Expense> items) =>
      items.fold(0, (sum, e) => sum + e.amount);

  Map<ExpenseCategory, double> categoryTotals(Iterable<Expense> items) {
    final map = <ExpenseCategory, double>{};
    for (final e in items) {
      map[e.category] = (map[e.category] ?? 0) + e.myShare;
    }
    return map;
  }

  /// Per-day totals across [days] ending today, oldest first.
  List<MapEntry<DateTime, double>> dailyTotals(int days) {
    final today = DateTime.now();
    final start = DateTime(
      today.year,
      today.month,
      today.day,
    ).subtract(Duration(days: days - 1));
    final buckets = <DateTime, double>{
      for (var i = 0; i < days; i++)
        DateTime(start.year, start.month, start.day + i): 0,
    };
    for (final e in _expenses) {
      final key = DateTime(e.date.year, e.date.month, e.date.day);
      if (buckets.containsKey(key)) buckets[key] = buckets[key]! + e.myShare;
    }
    return buckets.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  }

  /// Per-month totals for the last [months] months, oldest first.
  List<MapEntry<DateTime, double>> monthlyTotals(int months) {
    final cal = _settings.calendar;
    final now = DateTime.now();
    final out = <MapEntry<DateTime, double>>[];
    for (var i = months - 1; i >= 0; i--) {
      final month = cal.monthStep(now, -i);
      out.add(MapEntry(month, netTotal(expensesInMonth(month))));
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Settings & data management
  // ---------------------------------------------------------------------------

  Future<void> updateSettings(Settings next) async {
    _settings = next;
    await _store.saveSettings(next);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Salary
  // ---------------------------------------------------------------------------

  /// One entry per month. Recording a month that already has pay replaces it,
  /// so "salary for Bhadra" cannot end up meaning two different things.
  Future<SalaryEntry> setSalary({
    required DateTime forMonth,
    required DateTime receivedOn,
    required double amount,
    String note = '',
  }) async {
    final month = _settings.calendar.monthStart(forMonth);
    final existing = salaryForMonth(month);
    final entry = SalaryEntry(
      id: existing?.id ?? _newId(),
      forMonth: month,
      receivedOn: receivedOn,
      amount: amount,
      note: note.trim(),
    );
    _salaries = [..._salaries.where((s) => s.id != entry.id), entry]
      ..sort((a, b) => b.forMonth.compareTo(a.forMonth));
    await _store.saveSalaries(_salaries);
    notifyListeners();
    return entry;
  }

  Future<void> deleteSalary(String id) async {
    _salaries = _salaries.where((s) => s.id != id).toList();
    await _store.saveSalaries(_salaries);
    notifyListeners();
  }

  /// The pay recorded for the month containing [month], or null. Matching is
  /// done on the active calendar's month, so the same entry is found whether
  /// you ask with 20 August or 4 Bhadra.
  SalaryEntry? salaryForMonth(DateTime month) {
    final cal = _settings.calendar;
    final start = cal.monthStart(month);
    for (final s in _salaries) {
      if (cal.monthStart(s.forMonth) == start) return s;
    }
    return null;
  }

  /// When pay for [month] was due: the configured day of that month, clamped
  /// to how long the month actually is.
  DateTime expectedPayDate(DateTime month) {
    final cal = _settings.calendar;
    final start = cal.monthStart(month);
    final day = _settings.expectedPayDay.clamp(1, cal.daysInMonth(start));
    return DateTime(start.year, start.month, start.day + (day - 1));
  }

  /// How late [entry] was against its own month's pay day.
  SalaryTiming timingOf(SalaryEntry entry) {
    final expected = expectedPayDate(entry.forMonth);
    final received = DateTime(
      entry.receivedOn.year,
      entry.receivedOn.month,
      entry.receivedOn.day,
    );
    return SalaryTiming(
      entry: entry,
      expectedOn: expected,
      daysLate: received.difference(expected).inDays,
    );
  }

  List<SalaryTiming> get salaryTimings => _salaries.map(timingOf).toList();

  /// Pay for the month containing [month], for the savings goal and income
  /// figures. Zero when nothing has been recorded yet.
  double incomeForMonth(DateTime month) => salaryForMonth(month)?.amount ?? 0;

  // ---------------------------------------------------------------------------
  // Trips
  // ---------------------------------------------------------------------------

  Trip? tripById(String id) {
    for (final t in _trips) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// The name to show for a trip member: a friend's name, "You" for the
  /// organiser, or a placeholder if the friend has since been removed.
  String tripMemberName(String friendId) {
    if (friendId == kTripSelfId) return 'You';
    return friendById(friendId)?.name ?? 'Someone';
  }

  Future<Trip> addTrip({
    required String name,
    String note = '',
    DateTime? startDate,
    DateTime? endDate,
    double? targetPerHead,
    List<TripMember> members = const [],
  }) async {
    final trip = Trip(
      id: _newId(),
      name: name.trim(),
      note: note.trim(),
      startDate: startDate,
      endDate: endDate,
      targetPerHead: targetPerHead,
      members: members,
    );
    _trips = _sortTrips([trip, ..._trips]);
    await _store.saveTrips(_trips);
    notifyListeners();
    return trip;
  }

  /// Replaces a trip wholesale. Every finer-grained trip operation below
  /// builds a new [Trip] and comes through here, so there is exactly one place
  /// that saves and one sort order.
  Future<void> updateTrip(Trip updated) async {
    final i = _trips.indexWhere((t) => t.id == updated.id);
    if (i == -1) return;
    _trips[i] = updated;
    _trips = _sortTrips(_trips);
    await _store.saveTrips(_trips);
    notifyListeners();
  }

  Future<void> deleteTrip(String id) async {
    _trips = _trips.where((t) => t.id != id).toList();
    await _store.saveTrips(_trips);
    notifyListeners();
  }

  // --- Members ---

  /// Adds people, or changes the status of people already on the trip. Passing
  /// someone who is already there does not duplicate them.
  Future<void> setTripMembers(String tripId, List<TripMember> members) async {
    final trip = tripById(tripId);
    if (trip == null) return;
    final byId = {for (final m in trip.members) m.friendId: m};
    for (final m in members) {
      byId[m.friendId] = m;
    }
    await updateTrip(trip.copyWith(members: byId.values.toList()));
  }

  /// Takes someone off the trip. Their advances are kept only if they have
  /// none — otherwise the money is real and needs a home, so the caller has
  /// to decide (refund it, or keep them as a maybe) before this succeeds.
  ///
  /// Returns false if they still have money in the pool.
  Future<bool> removeTripMember(String tripId, String friendId) async {
    final trip = tripById(tripId);
    if (trip == null) return false;
    if (trip.advancesFrom(friendId) > 0) return false;
    await updateTrip(
      trip.copyWith(
        members: trip.members.where((m) => m.friendId != friendId).toList(),
        // Anything they fronted becomes a pool expense: it was still bought.
        expenses: trip.expenses
            .map(
              (e) => e.paidBy == friendId ? e.copyWith(clearPaidBy: true) : e,
            )
            .toList(),
      ),
    );
    return true;
  }

  // --- Money in ---

  Future<TripContribution> addTripContribution(
    String tripId, {
    required String friendId,
    required double amount,
    required DateTime date,
    String note = '',
  }) async {
    final trip = tripById(tripId);
    if (trip == null) {
      throw StateError('No trip $tripId');
    }
    final c = TripContribution(
      id: _newId(),
      friendId: friendId,
      amount: amount,
      date: date,
      note: note.trim(),
    );
    // Paying in is as good as saying you are in.
    final members = trip.memberFor(friendId) == null
        ? [...trip.members, TripMember(friendId: friendId)]
        : trip.members;
    await updateTrip(
      trip.copyWith(
        members: members,
        contributions: _newestFirst([c, ...trip.contributions], (x) => x.date),
      ),
    );
    return c;
  }

  Future<void> updateTripContribution(
    String tripId,
    TripContribution updated,
  ) async {
    final trip = tripById(tripId);
    if (trip == null) return;
    await updateTrip(
      trip.copyWith(
        contributions: _newestFirst(
          trip.contributions
              .map((c) => c.id == updated.id ? updated : c)
              .toList(),
          (x) => x.date,
        ),
      ),
    );
  }

  Future<void> deleteTripContribution(String tripId, String id) async {
    final trip = tripById(tripId);
    if (trip == null) return;
    await updateTrip(
      trip.copyWith(
        contributions: trip.contributions.where((c) => c.id != id).toList(),
      ),
    );
  }

  // --- Money out ---

  Future<TripExpense> addTripExpense(
    String tripId, {
    required String title,
    required double amount,
    required DateTime date,
    String? paidBy,
    String note = '',
  }) async {
    final trip = tripById(tripId);
    if (trip == null) {
      throw StateError('No trip $tripId');
    }
    final e = TripExpense(
      id: _newId(),
      title: title.trim(),
      amount: amount,
      date: date,
      paidBy: paidBy,
      note: note.trim(),
    );
    await updateTrip(
      trip.copyWith(
        expenses: _newestFirst([e, ...trip.expenses], (x) => x.date),
      ),
    );
    return e;
  }

  Future<void> updateTripExpense(String tripId, TripExpense updated) async {
    final trip = tripById(tripId);
    if (trip == null) return;
    await updateTrip(
      trip.copyWith(
        expenses: _newestFirst(
          trip.expenses.map((e) => e.id == updated.id ? updated : e).toList(),
          (x) => x.date,
        ),
      ),
    );
  }

  Future<void> deleteTripExpense(String tripId, String id) async {
    final trip = tripById(tripId);
    if (trip == null) return;
    await updateTrip(
      trip.copyWith(expenses: trip.expenses.where((e) => e.id != id).toList()),
    );
  }

  static List<T> _newestFirst<T>(List<T> items, DateTime Function(T) date) =>
      items..sort((a, b) => date(b).compareTo(date(a)));

  /// Open trips ahead of closed ones, then by start date newest first; trips
  /// with no date sink below dated ones so the calendar reads top to bottom.
  static List<Trip> _sortTrips(List<Trip> trips) => trips
    ..sort((a, b) {
      if (a.closed != b.closed) return a.closed ? 1 : -1;
      final ad = a.startDate, bd = b.startDate;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return bd.compareTo(ad);
    });

  // ---------------------------------------------------------------------------
  // Import
  // ---------------------------------------------------------------------------

  /// Merges a backup produced by [Store.exportJson] into the current data.
  ///
  /// Records are matched on `id`: a known id overwrites the existing record, an
  /// unknown one is appended. That makes this work both as a restore (same ids,
  /// nothing duplicated if you run it twice) and as a way to bolt on a batch of
  /// entries prepared elsewhere. `settings` are applied only when the payload
  /// carries them, so a partial file never clobbers your budget or currency.
  ///
  /// A record the parser cannot read is skipped and reported in
  /// [ImportResult.problems] rather than taking the rest of the file down with
  /// it — one stale trip should not cost you a year of expenses. Only a file
  /// that is not readable at all (bad JSON, not an object, no recognised
  /// section) throws [FormatException].
  Future<ImportResult> importJson(String raw) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      throw FormatException('That is not valid JSON (${e.message}).');
    }
    if (decoded is! Map) {
      throw const FormatException('Expected a backup object at the top level.');
    }
    final map = Map<String, dynamic>.from(decoded);
    if (!map.containsKey('expenses') &&
        !map.containsKey('friends') &&
        !map.containsKey('ledger') &&
        !map.containsKey('salaries') &&
        !map.containsKey('trips')) {
      throw const FormatException(
        'No expenses, friends, ledger, salaries or trips in that file.',
      );
    }

    final problems = <ImportProblem>[];
    final expenses = _parseList(
      map['expenses'],
      'expenses',
      Expense.fromJson,
      problems,
    );
    final friends = _parseList(
      map['friends'],
      'friends',
      Friend.fromJson,
      problems,
    );
    final ledger = _parseList(
      map['ledger'],
      'ledger',
      LedgerEntry.fromJson,
      problems,
    );
    final salaries = _parseList(
      map['salaries'],
      'salaries',
      SalaryEntry.fromJson,
      problems,
    );
    final trips = _parseList(map['trips'], 'trips', Trip.fromJson, problems);

    final result = ImportResult(
      expenses: _countNew(
        _expenses.map((e) => e.id),
        expenses.map((e) => e.id),
      ),
      friends: _countNew(_friends.map((e) => e.id), friends.map((e) => e.id)),
      ledger: _countNew(_ledger.map((e) => e.id), ledger.map((e) => e.id)),
      salaries: _countNew(
        _salaries.map((e) => e.id),
        salaries.map((e) => e.id),
      ),
      trips: _countNew(_trips.map((e) => e.id), trips.map((e) => e.id)),
      problems: problems,
    );

    _expenses = _mergeById(_expenses, expenses, (e) => e.id)
      ..sort((a, b) => b.date.compareTo(a.date));
    _friends = _mergeById(_friends, friends, (e) => e.id);
    _ledger = _mergeById(_ledger, ledger, (e) => e.id)
      ..sort((a, b) => b.date.compareTo(a.date));
    _salaries = _mergeById(_salaries, salaries, (e) => e.id)
      ..sort((a, b) => b.forMonth.compareTo(a.forMonth));
    _trips = _sortTrips(_mergeById(_trips, trips, (e) => e.id));

    if (map['settings'] is Map) {
      _settings = Settings.fromJson(
        Map<String, dynamic>.from(map['settings'] as Map),
      );
      await _store.saveSettings(_settings);
    }

    await Future.wait([
      _store.saveExpenses(_expenses),
      _store.saveFriends(_friends),
      _store.saveLedger(_ledger),
      _store.saveSalaries(_salaries),
      _store.saveTrips(_trips),
    ]);
    notifyListeners();
    return result;
  }

  /// Reads what it can out of one section, adding anything it has to leave
  /// behind to [problems].
  static List<T> _parseList<T>(
    Object? raw,
    String field,
    T Function(Map<String, dynamic>) fromJson,
    List<ImportProblem> problems,
  ) {
    if (raw == null) return [];
    if (raw is! List) {
      problems.add(ImportProblem(section: field, detail: 'not a list'));
      return [];
    }
    final out = <T>[];
    for (final (i, item) in raw.indexed) {
      if (item is! Map) {
        problems.add(
          ImportProblem(
            section: field,
            detail: 'entry ${i + 1} is not an object',
          ),
        );
        continue;
      }
      try {
        out.add(fromJson(Map<String, dynamic>.from(item)));
      } catch (e) {
        problems.add(
          ImportProblem(
            section: field,
            detail: 'entry ${i + 1}: ${_reason(e)}',
          ),
        );
      }
    }
    return out;
  }

  /// Exception text without the Dart noise, so it can go in front of a user.
  static String _reason(Object error) {
    final text = error is FormatException
        ? error.message
        : error.toString().replaceFirst('Exception: ', '');
    return text.contains("subtype of type 'String'")
        ? 'a required field is missing'
        : text;
  }

  /// Incoming ids that the current data has never seen.
  static int _countNew(Iterable<String> existing, Iterable<String> incoming) {
    final known = existing.toSet();
    return incoming.where((id) => !known.contains(id)).length;
  }

  static List<T> _mergeById<T>(
    List<T> current,
    List<T> incoming,
    String Function(T) idOf,
  ) {
    final byId = {for (final item in current) idOf(item): item};
    for (final item in incoming) {
      byId[idOf(item)] = item;
    }
    return byId.values.toList();
  }

  Future<void> clearAll() async {
    _expenses = [];
    _friends = [];
    _ledger = [];
    _salaries = [];
    _trips = [];
    _settings = const Settings();
    await _store.clear();
    notifyListeners();
  }
}

/// Makes [AppState] available to the widget tree without a DI package.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope found in context');
    return scope!.notifier!;
  }

  /// Reads without subscribing — for callbacks that only mutate state.
  static AppState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope found in context');
    return scope!.notifier!;
  }
}

/// One record, or one whole section, the importer could not read and left out.
class ImportProblem {
  const ImportProblem({required this.section, required this.detail});

  /// The top-level key it came from: expenses, friends, ledger, salaries, trips.
  final String section;

  /// Plain-language reason, safe to show in the UI.
  final String detail;

  @override
  String toString() => '$section — $detail';
}

/// What an [AppState.importJson] run actually added, and what it had to skip.
class ImportResult {
  const ImportResult({
    required this.expenses,
    required this.friends,
    required this.ledger,
    required this.salaries,
    this.trips = 0,
    this.problems = const [],
  });

  /// Counts of records whose id was not already present; anything not counted
  /// here overwrote an existing record of the same id.
  final int expenses;
  final int friends;
  final int ledger;
  final int salaries;
  final int trips;

  /// Records the file contained but the parser could not read.
  final List<ImportProblem> problems;

  bool get hasProblems => problems.isNotEmpty;

  /// The sections that lost something, for a one-line mention.
  String get skippedSections =>
      problems.map((p) => p.section).toSet().join(', ');

  bool get isEmpty =>
      expenses == 0 &&
      friends == 0 &&
      ledger == 0 &&
      salaries == 0 &&
      trips == 0;

  String get summary {
    final parts = <String>[
      if (friends > 0) '$friends friend${friends == 1 ? '' : 's'}',
      if (expenses > 0) '$expenses expense${expenses == 1 ? '' : 's'}',
      if (ledger > 0) '$ledger ledger entr${ledger == 1 ? 'y' : 'ies'}',
      if (salaries > 0) '$salaries salar${salaries == 1 ? 'y' : 'ies'}',
      if (trips > 0) '$trips trip${trips == 1 ? '' : 's'}',
    ];
    final skipped = hasProblems
        ? 'skipped ${problems.length} unreadable '
              'record${problems.length == 1 ? '' : 's'} ($skippedSections)'
        : '';
    if (parts.isEmpty) {
      return hasProblems
          ? 'Nothing added — $skipped'
          : 'Nothing new — existing records were updated';
    }
    return hasProblems
        ? 'Added ${parts.join(', ')} · $skipped'
        : 'Added ${parts.join(', ')}';
  }
}
