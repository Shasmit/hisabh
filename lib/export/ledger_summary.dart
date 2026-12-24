import '../data/app_state.dart';
import '../models/models.dart';

/// One friend's ledger, totalled by kind.
///
/// Shared by the on-screen sheet view and both export formats, so an exported
/// spreadsheet and the table it was exported from can never disagree.
class LedgerSummaryRow {
  const LedgerSummaryRow({
    required this.balance,
    required this.lent,
    required this.borrowed,
    required this.received,
    required this.paid,
  });

  final FriendBalance balance;

  /// Money out to them.
  final double lent;

  /// Money in from them.
  final double borrowed;

  /// Repayments they made to me.
  final double received;

  /// Repayments I made to them.
  final double paid;

  Friend get friend => balance.friend;

  /// Positive means they owe me.
  double get net => balance.net;

  String get status => balance.owesMe
      ? 'Coming back'
      : balance.iOwe
      ? 'To return'
      : 'Settled';

  static LedgerSummaryRow of(FriendBalance balance) {
    double sumOf(LedgerKind kind) => balance.entries
        .where((e) => e.kind == kind)
        .fold(0, (sum, e) => sum + e.amount);
    return LedgerSummaryRow(
      balance: balance,
      lent: sumOf(LedgerKind.lent),
      borrowed: sumOf(LedgerKind.borrowed),
      received: sumOf(LedgerKind.received),
      paid: sumOf(LedgerKind.paid),
    );
  }
}

/// Everything an export needs, gathered once.
class LedgerSummary {
  const LedgerSummary({required this.rows, required this.currencySymbol});

  final List<LedgerSummaryRow> rows;
  final String currencySymbol;

  double get totalLent => rows.fold(0, (sum, r) => sum + r.lent);
  double get totalBorrowed => rows.fold(0, (sum, r) => sum + r.borrowed);
  double get totalReceived => rows.fold(0, (sum, r) => sum + r.received);
  double get totalPaid => rows.fold(0, (sum, r) => sum + r.paid);

  double get totalReceivable =>
      rows.where((r) => r.balance.owesMe).fold(0, (sum, r) => sum + r.net);

  double get totalPayable =>
      rows.where((r) => r.balance.iOwe).fold(0, (sum, r) => sum + r.net.abs());

  /// Net across everyone: positive means more is owed to me than by me.
  double get net => rows.fold(0, (sum, r) => sum + r.net);

  bool get isEmpty => rows.isEmpty;

  static LedgerSummary from(AppState state, {List<FriendBalance>? balances}) {
    return LedgerSummary(
      rows: (balances ?? state.balances).map(LedgerSummaryRow.of).toList(),
      currencySymbol: state.settings.currencySymbol,
    );
  }
}
