import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'settings.dart';

/// Everything the app persists, in one snapshot.
class AppSnapshot {
  const AppSnapshot({
    this.expenses = const [],
    this.friends = const [],
    this.ledger = const [],
    this.salaries = const [],
    this.trips = const [],
    this.settings = const Settings(),
  });

  final List<Expense> expenses;
  final List<Friend> friends;
  final List<LedgerEntry> ledger;
  final List<SalaryEntry> salaries;
  final List<Trip> trips;
  final Settings settings;
}

/// Local persistence backed by [SharedPreferences]. Small JSON documents are
/// plenty for a personal ledger, and this keeps the app working on every
/// platform Flutter targets without a native database dependency.
class Store {
  static const _kExpenses = 'hisabh.expenses.v1';
  static const _kFriends = 'hisabh.friends.v1';
  static const _kLedger = 'hisabh.ledger.v1';
  static const _kSalaries = 'hisabh.salaries.v1';
  static const _kTrips = 'hisabh.trips.v1';
  static const _kSettings = 'hisabh.settings.v1';
  static const _kSeeded = 'hisabh.seeded.v1';

  /// Raw bank alerts the Android receiver queued while the app was closed.
  /// Written from Kotlin, drained here — see [takeSmsQueue].
  static const _kSmsQueue = 'hisabh.smsQueue.v1';

  /// Parsed spends waiting for the user to accept or dismiss them.
  static const _kSmsPending = 'hisabh.smsPending.v1';

  /// Ids already accepted or dismissed, so a re-read inbox cannot offer the
  /// same transaction twice. Survives [clear] for the same reason [_kSeeded]
  /// does: erasing your expenses should not make old suggestions come back.
  static const _kSmsHandled = 'hisabh.smsHandled.v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _p async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<AppSnapshot> load() async {
    final prefs = await _p;
    return AppSnapshot(
      expenses: _decodeList(prefs.getString(_kExpenses), Expense.fromJson),
      friends: _decodeList(prefs.getString(_kFriends), Friend.fromJson),
      ledger: _decodeList(prefs.getString(_kLedger), LedgerEntry.fromJson),
      salaries: _decodeList(prefs.getString(_kSalaries), SalaryEntry.fromJson),
      trips: _decodeList(prefs.getString(_kTrips), Trip.fromJson),
      settings:
          _decodeOne(prefs.getString(_kSettings), Settings.fromJson) ??
          const Settings(),
    );
  }

  Future<void> saveExpenses(List<Expense> v) async =>
      (await _p).setString(_kExpenses, _encode(v.map((e) => e.toJson())));

  Future<void> saveFriends(List<Friend> v) async =>
      (await _p).setString(_kFriends, _encode(v.map((e) => e.toJson())));

  Future<void> saveLedger(List<LedgerEntry> v) async =>
      (await _p).setString(_kLedger, _encode(v.map((e) => e.toJson())));

  Future<void> saveSalaries(List<SalaryEntry> v) async =>
      (await _p).setString(_kSalaries, _encode(v.map((e) => e.toJson())));

  Future<void> saveTrips(List<Trip> v) async =>
      (await _p).setString(_kTrips, _encode(v.map((e) => e.toJson())));

  Future<void> saveSettings(Settings v) async =>
      (await _p).setString(_kSettings, jsonEncode(v.toJson()));

  /// One-shot markers for data the app loads on the user's behalf at startup.
  ///
  /// Deliberately survives [clear]: erasing your data should not make seeded
  /// records reappear on the next launch.
  Future<bool> isSeeded(String tag) async =>
      ((await _p).getStringList(_kSeeded) ?? const []).contains(tag);

  Future<void> markSeeded(String tag) async {
    final prefs = await _p;
    final seen = prefs.getStringList(_kSeeded) ?? const <String>[];
    if (seen.contains(tag)) return;
    await prefs.setStringList(_kSeeded, [...seen, tag]);
  }

  /// Reads and empties the queue the SMS receiver writes to.
  ///
  /// Draining rather than reading is deliberate: the receiver appends from
  /// outside the Dart isolate, so anything left behind would be parsed again
  /// on the next launch.
  Future<List<Map<String, dynamic>>> takeSmsQueue() async {
    final prefs = await _p;
    // SharedPreferences caches every value on the Dart side when it is first
    // opened, so the receiver's write — which happens in a different process
    // entirely — is invisible until the cache is refreshed. Without this the
    // queue only ever appears after a cold start, and a message that arrives
    // while the app sits in the background is never seen.
    await prefs.reload();
    final raw = prefs.getString(_kSmsQueue);
    if (raw == null || raw.isEmpty) return const [];
    await prefs.remove(_kSmsQueue);
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// When the inbox was last read, so each open only looks at what is new.
  static const _kSmsLastScan = 'hisabh.smsLastScan.v1';

  Future<DateTime?> loadSmsLastScan() async {
    final ms = (await _p).getInt(_kSmsLastScan);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> saveSmsLastScan(DateTime at) async =>
      (await _p).setInt(_kSmsLastScan, at.millisecondsSinceEpoch);

  Future<String?> loadSmsPending() async => (await _p).getString(_kSmsPending);

  Future<void> saveSmsPending(String json) async =>
      (await _p).setString(_kSmsPending, json);

  Future<Set<String>> loadSmsHandled() async =>
      ((await _p).getStringList(_kSmsHandled) ?? const []).toSet();

  Future<void> saveSmsHandled(Set<String> ids) async {
    // Unbounded growth would eventually make every launch slower for no gain;
    // the newest few hundred is far more history than dedupe needs.
    final trimmed = ids.length <= 500
        ? ids.toList()
        : ids.toList().sublist(ids.length - 500);
    await (await _p).setStringList(_kSmsHandled, trimmed);
  }

  Future<void> clear() async {
    final prefs = await _p;
    await Future.wait([
      prefs.remove(_kExpenses),
      prefs.remove(_kFriends),
      prefs.remove(_kLedger),
      prefs.remove(_kSalaries),
      prefs.remove(_kTrips),
      prefs.remove(_kSettings),
      prefs.remove(_kSmsQueue),
      prefs.remove(_kSmsPending),
    ]);
  }

  /// A single JSON blob of everything, for backup / sharing.
  Future<String> exportJson() async {
    final snap = await load();
    return const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'expenses': snap.expenses.map((e) => e.toJson()).toList(),
      'friends': snap.friends.map((e) => e.toJson()).toList(),
      'ledger': snap.ledger.map((e) => e.toJson()).toList(),
      'salaries': snap.salaries.map((e) => e.toJson()).toList(),
      'trips': snap.trips.map((e) => e.toJson()).toList(),
      'settings': snap.settings.toJson(),
    });
  }

  static String _encode(Iterable<Map<String, dynamic>> items) =>
      jsonEncode(items.toList());

  static List<T> _decodeList<T>(
    String? raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((e) => fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      // Corrupt or older-format data: start clean rather than crash on launch.
      return [];
    }
  }

  static T? _decodeOne<T>(String? raw, T Function(Map<String, dynamic>) f) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return f(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }
}
