import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../export/ledger_summary.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'export_preview.dart';
import 'ledger_editor.dart';
import 'settle_sheet.dart';
import 'widgets/common.dart';
import 'widgets/confirm_sheet.dart';
import 'widgets/share_cards.dart';
import 'widgets/sheets.dart';

/// The full history with one friend, newest first, with a running balance.
class FriendDetailPage extends StatelessWidget {
  const FriendDetailPage({super.key, required this.friendId});

  final String friendId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final friend = state.friendById(friendId);
    if (friend == null) {
      return const StatementPage(title: 'Friend not found', children: []);
    }
    final balance = state.balanceFor(friendId);
    final entries = List<LedgerEntry>.from(balance.entries)
      ..sort((a, b) => b.date.compareTo(a.date));

    // Running balance after each entry, working backwards from the current net.
    final running = <String, double>{};
    var acc = balance.net;
    for (final entry in entries) {
      running[entry.id] = acc;
      acc -= entry.delta;
    }

    // Offered whenever a settlement exists, not only when the balance reads
    // zero: settling and then lending again leaves a non-zero balance, and
    // that settlement is still the one someone would want back if it was a
    // mistake.
    final lastSettlement = state.lastSettlementFor(friendId);

    return StatementPage(
      title: friend.name,
      eyebrow: balance.oldestUnsettled == null
          ? null
          : 'Oldest open item ${context.fullDate(balance.oldestUnsettled!)}',
      barActions: [
        IconButton(
          tooltip: 'Export as image',
          onPressed: () => showExportPreview(
            context,
            title: friend.name,
            noteHint: 'Add a message for ${friend.name} (optional)',
            cardBuilder: (extras) => FriendShareCard(
              row: LedgerSummaryRow.of(balance),
              extras: extras,
            ),
            filenameBase:
                'hisabh-${friend.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}',
            subject: '${friend.name} — ledger',
          ),
          icon: const Icon(Icons.ios_share_rounded),
        ),
        PopupMenuButton<String>(
          onSelected: (value) async {
            switch (value) {
              case 'rename':
                await _rename(context, state, friend);
              case 'delete':
                await _confirmDelete(context, state, friend);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'rename', child: Text('Rename')),
            PopupMenuItem(value: 'delete', child: Text('Remove friend')),
          ],
        ),
      ],
      action: PageAction(
        label: 'Add entry',
        onPressed: () => showLedgerEditor(context, friend: friend),
      ),
      secondaryActions: [
        if (!balance.isSettled) ...[
          FilledButton.icon(
            // Second to Add entry, so it is drawn as an outline here.
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: AppPalette.paper,
              side: const BorderSide(color: AppPalette.lineOnInk),
            ),
            onPressed: () => _confirmSettle(context, state, balance),
            icon: const Icon(Icons.done_all_rounded, size: 17),
            label: const Text('Settle up'),
          ),
          OutlinedButton.icon(
            onPressed: () => showReminderDialog(context, balance),
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
            label: const Text('Remind'),
          ),
        ],
        if (lastSettlement != null)
          TextButton.icon(
            onPressed: () =>
                _confirmUnsettle(context, state, balance, lastSettlement),
            icon: const Icon(Icons.undo_rounded, size: 16),
            label: Text(
              'Undo settlement of ${context.money(lastSettlement.amount)}',
            ),
          ),
      ],
      header: (context) => _summary(context, balance),
      children: [
        StatementSection(
          title: 'History',
          subtitle: pluralize(entries.length, 'transaction'),
          divider: false,
          child: entries.isEmpty
              ? const EmptyState(
                  padding: EdgeInsets.zero,
                  title: 'Nothing recorded yet',
                  message:
                      'Add an entry when money moves between you, or split an '
                      'expense with them.',
                )
              : Column(
                  children: [
                    const LedgerHeading(left: 'Entry', right: 'Amount'),
                    for (final entry in entries)
                      _entryTile(context, state, entry, running[entry.id]!),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _summary(BuildContext context, FriendBalance balance) {
    double sum(LedgerKind kind) => balance.entries
        .where((e) => e.kind == kind)
        .fold<double>(0, (sum, e) => sum + e.amount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Text(
          balance.isSettled
              ? 'All settled'
              : balance.owesMe
              ? 'Coming back to you'
              : 'For you to return',
          style: context.statement.caption,
        ),
        MoneyFigure(
          context.money(balance.net.abs()),
          size: 64,
          color: balance.isSettled ? null : balance.color(context),
        ),
        const SizedBox(height: 18),
        FigureColumns(
          children: [
            StatTile(
              label: 'You covered',
              value: context.money(sum(LedgerKind.lent)),
            ),
            StatTile(
              label: 'Paid back',
              value: context.money(sum(LedgerKind.received)),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _confirmSettle(
    BuildContext context,
    AppState state,
    FriendBalance balance,
  ) async {
    final amount = await showSettleSheet(context, balance: balance);
    if (amount == null || !context.mounted) return;

    final recorded = await state.settleUp(balance.friend.id, amount: amount);
    if (recorded <= 0 || !context.mounted) return;

    // Read the balance again rather than subtracting: the ledger is the
    // authority, and it may have moved while the sheet was open.
    final after = state.balanceFor(balance.friend.id);
    final left = after.net.abs();
    final name = balance.friend.name;
    final flipped = after.owesMe != balance.owesMe && !after.isSettled;

    final outcome = after.isSettled
        ? 'Settled up with $name'
        : flipped
        ? '${context.money(recorded)} recorded · '
              '${after.owesMe ? '$name has ${context.money(left)} of yours now' : 'you have ${context.money(left)} of $name\'s now'}'
        : '${context.money(recorded)} recorded · '
              '${context.money(left)} still open';

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(outcome)));
  }

  Future<void> _confirmUnsettle(
    BuildContext context,
    AppState state,
    FriendBalance balance,
    LedgerEntry settlement,
  ) async {
    // What the balance goes back to once the row is gone.
    final restored = balance.net - settlement.delta;
    final ok = await showConfirmSheet(
      context,
      title: 'Undo this settlement?',
      message:
          'The settlement row is removed, so the balance goes back to what it '
          'was before. Anything recorded since stays put.',
      confirmLabel: 'Undo',
      icon: Icons.undo_rounded,
      preview: ConfirmPreview(
        title: restored > 0.004
            ? 'Coming back from ${balance.friend.name}'
            : restored < -0.004
            ? 'For you to return to ${balance.friend.name}'
            : 'Settled',
        detail: 'Balance becomes',
        amount: context.money(restored.abs()),
      ),
    );
    if (!ok || !context.mounted) return;

    await state.unsettle(balance.friend.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Settlement undone')));
  }

  Widget _entryTile(
    BuildContext context,
    AppState state,
    LedgerEntry entry,
    double runningBalance,
  ) {
    final s = context.semantic;
    final increasesDebt = entry.delta > 0;
    return Dismissible(
      key: ValueKey(entry.id),
      direction: entry.expenseId == null
          ? DismissDirection.endToStart
          : DismissDirection.none,
      background: const DeleteBackground(),
      confirmDismiss: (_) => _confirmDeleteEntry(context, entry),
      onDismissed: (_) => state.deleteLedgerEntry(entry.id),
      child: LedgerRow(
        onTap: () => _editEntry(context, entry),
        title: entry.note.isEmpty ? entry.kind.label : entry.note,
        meta:
            '${entry.kind.label} · ${context.friendly(entry.date)}'
            '${entry.expenseId != null ? ' · from an expense' : ''}',
        amount: '${increasesDebt ? '+' : '−'}${context.money(entry.amount)}',
        amountColor: increasesDebt ? s.positive : s.negative,
        amountNote: 'bal ${context.money(runningBalance.abs())}',
      ),
    );
  }

  /// Rows built from an expense are rebuilt from that expense every time it is
  /// edited, so a correction made here would not survive the next edit. Say so
  /// rather than opening an editor whose work would be quietly thrown away.
  void _editEntry(BuildContext context, LedgerEntry entry) {
    if (entry.expenseId != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This row comes from a shared expense — edit the expense to '
            'change it.',
          ),
        ),
      );
      return;
    }
    showLedgerEditor(context, entry: entry);
  }

  Future<bool> _confirmDeleteEntry(BuildContext context, LedgerEntry entry) =>
      showConfirmSheet(
        context,
        title: 'Delete this entry?',
        message: 'The balance will be recalculated without it.',
        preview: ConfirmPreview(
          title: entry.kind.label,
          detail: entry.note.isEmpty
              ? context.fullDate(entry.date)
              : '${entry.note} · ${context.fullDate(entry.date)}',
          amount: context.money(entry.amount),
        ),
      );

  Future<void> _rename(
    BuildContext context,
    AppState state,
    Friend friend,
  ) async {
    final name = await showTextPrompt(
      context,
      title: 'Rename friend',
      label: 'Name',
      initial: friend.name,
      capitalization: TextCapitalization.words,
    );
    if (name != null && name.trim().isNotEmpty) {
      await state.updateFriend(friend.copyWith(name: name.trim()));
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AppState state,
    Friend friend,
  ) async {
    final ok = await showConfirmSheet(
      context,
      title: 'Remove ${friend.name}?',
      message:
          'Their whole ledger history goes with them, and any expense shares '
          'become fully yours. This cannot be undone.',
      confirmLabel: 'Remove',
      icon: Icons.person_remove_outlined,
      preview: LedgerRow(
        leading: FriendAvatar(friend: friend),
        title: friend.name,
        divider: false,
      ),
    );
    if (ok) {
      await state.deleteFriend(friend.id);
      if (context.mounted) Navigator.pop(context);
    }
  }
}
