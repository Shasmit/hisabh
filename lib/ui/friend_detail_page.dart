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

/// The full history with one friend, newest first, with a running balance.
class FriendDetailPage extends StatelessWidget {
  const FriendDetailPage({super.key, required this.friendId});

  final String friendId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final friend = state.friendById(friendId);
    if (friend == null) {
      return const Scaffold(body: Center(child: Text('Friend not found')));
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

    return Scaffold(
      appBar: AppBar(
        title: Text(friend.name),
        actions: [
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
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          _header(context, balance),
          const SizedBox(height: 16),
          _actions(context, state, balance),
          const SizedBox(height: 22),
          SectionHeader(
            title: 'History',
            subtitle: pluralize(entries.length, 'transaction'),
          ),
          if (entries.isEmpty)
            const AppCard(child: Text('Nothing recorded with this friend yet.'))
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < entries.length; i++) ...[
                    _entryTile(
                      context,
                      state,
                      entries[i],
                      running[entries[i].id]!,
                    ),
                    if (i != entries.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
            ),
        ],
      ),
      // Pushed over the ledger tab, whose FAB would otherwise share the
      // default tag and get animated into this one.
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'friend-detail-fab',
        onPressed: () => showLedgerEditor(context, friend: friend),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add entry'),
        elevation: 0,
      ),
    );
  }

  Widget _header(BuildContext context, FriendBalance balance) {
    final s = context.semantic;
    final color = balance.isSettled
        ? context.colors.onSurfaceVariant
        : balance.owesMe
        ? s.positive
        : s.negative;
    final lent = balance.entries
        .where((e) => e.kind == LedgerKind.lent)
        .fold<double>(0, (sum, e) => sum + e.amount);
    final received = balance.entries
        .where((e) => e.kind == LedgerKind.received)
        .fold<double>(0, (sum, e) => sum + e.amount);

    return AppCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          FriendAvatar(friend: balance.friend, size: 64),
          const SizedBox(height: 14),
          Text(
            balance.isSettled
                ? 'All settled'
                : balance.owesMe
                ? 'Coming back to you'
                : 'For you to return',
            style: context.text.labelLarge?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.money(balance.net.abs()),
            style: context.text.displaySmall?.copyWith(color: color).numeric,
          ),
          if (balance.oldestUnsettled != null) ...[
            const SizedBox(height: 8),
            Text(
              'Oldest open item from ${context.fullDate(balance.oldestUnsettled!)}',
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _miniStat(context, 'You covered', context.money(lent)),
              ),
              Container(
                width: 1,
                height: 32,
                color: context.semantic.subtleBorder,
              ),
              Expanded(
                child: _miniStat(context, 'Paid back', context.money(received)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStat(BuildContext context, String label, String value) => Column(
    children: [
      Text(
        label,
        style: context.text.labelSmall?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 2),
      Text(value, style: context.text.titleMedium),
    ],
  );

  Widget _actions(BuildContext context, AppState state, FriendBalance balance) {
    // Offered whenever a settlement exists, not only when the balance reads
    // zero: settling and then lending again leaves a non-zero balance, and
    // that settlement is still the one someone would want back if it was a
    // mistake.
    final lastSettlement = state.lastSettlementFor(balance.friend.id);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: balance.isSettled
                    ? null
                    : () => showReminderDialog(context, balance),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                label: const Text('Remind'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: balance.isSettled
                    ? null
                    : () => _confirmSettle(context, state, balance),
                icon: const Icon(Icons.done_all_rounded, size: 16),
                label: const Text('Settle up'),
              ),
            ),
          ],
        ),
        if (lastSettlement != null) ...[
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () =>
                _confirmUnsettle(context, state, balance, lastSettlement),
            icon: const Icon(Icons.undo_rounded, size: 16),
            label: Text(
              'Undo settlement of ${context.money(lastSettlement.amount)}',
            ),
          ),
        ],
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
      preview: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Balance becomes',
                  style: context.text.labelSmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  restored > 0.004
                      ? 'Coming back from ${balance.friend.name}'
                      : restored < -0.004
                      ? 'For you to return to ${balance.friend.name}'
                      : 'Settled',
                  style: context.text.bodyMedium,
                ),
              ],
            ),
          ),
          Text(
            context.money(restored.abs()),
            style: context.text.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700)
                .numeric,
          ),
        ],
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
    final color = increasesDebt ? s.positive : s.negative;
    return Dismissible(
      key: ValueKey(entry.id),
      direction: entry.expenseId == null
          ? DismissDirection.endToStart
          : DismissDirection.none,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: s.negativeSurface,
        child: Icon(Icons.delete_outline_rounded, color: s.negative),
      ),
      confirmDismiss: (_) => _confirmDeleteEntry(context, entry),
      onDismissed: (_) => state.deleteLedgerEntry(entry.id),
      child: ListTile(
        onTap: () => _editEntry(context, entry),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(entry.kind.icon, size: 19, color: color),
        ),
        title: Text(
          entry.note.isEmpty ? entry.kind.label : entry.note,
          style: context.text.bodyLarge,
        ),
        subtitle: Text(
          '${entry.kind.label} · ${context.friendly(entry.date)}'
          '${entry.expenseId != null ? ' · from an expense' : ' · tap to edit'}',
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${increasesDebt ? '+' : '−'}${context.money(entry.amount)}',
              style: context.text.titleSmall?.copyWith(color: color).numeric,
            ),
            Text(
              'bal ${context.money(runningBalance.abs())}',
              style: context.text.labelSmall
                  ?.copyWith(color: context.colors.onSurfaceVariant)
                  .numeric,
            ),
          ],
        ),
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

  Future<bool> _confirmDeleteEntry(
    BuildContext context,
    LedgerEntry entry,
  ) => showConfirmSheet(
    context,
    title: 'Delete this entry?',
    message: 'The balance will be recalculated without it.',
    preview: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entry.kind.label, style: context.text.titleSmall),
              const SizedBox(height: 1),
              Text(
                entry.note.isEmpty
                    ? context.fullDate(entry.date)
                    : '${entry.note} \u00b7 ${context.fullDate(entry.date)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelSmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          context.money(entry.amount),
          style: context.text.titleSmall
              ?.copyWith(fontWeight: FontWeight.w700)
              .numeric,
        ),
      ],
    ),
  );

  Future<void> _rename(
    BuildContext context,
    AppState state,
    Friend friend,
  ) async {
    final controller = TextEditingController(text: friend.name);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Rename friend'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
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
      preview: Row(
        children: [
          FriendAvatar(friend: friend, size: 34),
          const SizedBox(width: 12),
          Expanded(child: Text(friend.name, style: context.text.titleSmall)),
        ],
      ),
    );
    if (ok) {
      await state.deleteFriend(friend.id);
      if (context.mounted) Navigator.pop(context);
    }
  }
}
