import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../export/excel_export.dart';
import '../export/export_service.dart';
import '../export/ledger_summary.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'export_preview.dart';
import 'friend_detail_page.dart';
import 'ledger_editor.dart';
import 'share_selection_sheet.dart';
import 'trips_page.dart';
import 'widgets/common.dart';
import 'widgets/share_cards.dart';

enum _LedgerFilter { all, owesMe, iOwe, settled }

/// The "khata": who owes whom, as cards or as a spreadsheet-style sheet.
class LedgerPage extends StatefulWidget {
  const LedgerPage({super.key});

  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> {
  _LedgerFilter _filter = _LedgerFilter.all;
  bool _sheetView = false;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.balances;
    final visible = all
        .where(
          (b) => switch (_filter) {
            _LedgerFilter.all => true,
            _LedgerFilter.owesMe => b.owesMe,
            _LedgerFilter.iOwe => b.iOwe,
            _LedgerFilter.settled => b.isSettled,
          },
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
        actions: [
          IconButton(
            tooltip: 'Trips',
            onPressed: () => _openTrips(context),
            icon: const Icon(Icons.luggage_rounded),
          ),
          IconButton(
            tooltip: _sheetView ? 'Card view' : 'Sheet view',
            onPressed: () => setState(() => _sheetView = !_sheetView),
            icon: Icon(
              _sheetView ? Icons.view_agenda_rounded : Icons.table_rows_rounded,
            ),
          ),
          IconButton(
            tooltip: 'Copy sheet',
            onPressed: all.isEmpty ? null : () => _copySheet(context, all),
            icon: const Icon(Icons.copy_all_rounded),
          ),
          IconButton(
            tooltip: 'Export',
            onPressed: all.isEmpty
                ? null
                : () => _export(context, state, all, visible),
            icon: const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      // Tabs live together in an IndexedStack, so every FAB needs its own
      // hero tag — the default tag is shared and collides.
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'ledger-fab',
        onPressed: () => showLedgerEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Record'),
        elevation: 0,
      ),
      body: all.isEmpty
          ? EmptyState(
              icon: Icons.groups_rounded,
              title: 'No friends on the sheet yet',
              message:
                  'Add someone here, or split an expense with them — either way '
                  'their balance shows up on this page.',
              action: FilledButton.icon(
                onPressed: () => showLedgerEditor(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Record a transaction'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                _summary(context, state),
                const SizedBox(height: 12),
                _tripsEntry(context, state),
                const SizedBox(height: 18),
                _filters(),
                const SizedBox(height: 14),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Center(
                      child: Text(
                        'Nobody in this group right now.',
                        style: context.text.bodyMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else if (_sheetView)
                  _sheet(context, visible)
                else
                  ...visible.map(
                    (b) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _friendCard(context, b),
                    ),
                  ),
              ],
            ),
    );
  }

  void _openTrips(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const TripsPage()));

  /// One row into the trips section. Trips are friends plus a pool of money,
  /// so this is where they live — but they have their own pages, since a trip
  /// page has three lists on it and this one already has one.
  Widget _tripsEntry(BuildContext context, AppState state) {
    final open = state.trips.where((t) => !t.closed).toList();
    final String line;
    if (open.isEmpty) {
      line = state.trips.isEmpty
          ? 'Plan one: who is in, advances, what it went on'
          : 'Nothing on right now';
    } else if (open.length == 1) {
      final t = open.single;
      line =
          '${t.name} · ${context.money(t.raised)} raised, '
          '${context.money(t.inHand)} in hand';
    } else {
      line = '${open.length} on the go';
    }
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onTap: () => _openTrips(context),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.luggage_rounded,
              size: 19,
              color: context.colors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Trips', style: context.text.titleSmall),
                const SizedBox(height: 1),
                Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            color: context.colors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }

  Widget _summary(BuildContext context, AppState state) {
    final receivable = state.totalReceivable;
    final payable = state.totalPayable;
    final net = receivable - payable;
    final s = context.semantic;
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            'Net position',
            style: context.text.labelLarge?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${net < 0 ? '−' : ''}${context.money(net.abs())}',
            style: context.text.displaySmall
                ?.copyWith(color: net >= 0 ? s.positive : s.negative)
                .numeric,
          ),
          const SizedBox(height: 4),
          Text(
            net > 0
                ? 'coming back to you across all friends'
                : net < 0
                ? 'for you to return across all friends'
                : 'everything is square',
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _half(
                  context,
                  'Coming back',
                  context.money(receivable),
                  s.positive,
                  Icons.south_west_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _half(
                  context,
                  'To return',
                  context.money(payable),
                  s.negative,
                  Icons.north_east_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Amounts in the table body, in the numeric face like every other figure.
  Widget _moneyCell(BuildContext context, double value) => Text(
    context.money(value),
    style: DefaultTextStyle.of(context).style.numeric,
  );

  Widget _half(
    BuildContext context,
    String label,
    String value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: context.text.labelMedium?.copyWith(color: color),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: context.text.titleLarge?.numeric),
          ),
        ],
      ),
    );
  }

  Widget _filters() {
    const labels = {
      _LedgerFilter.all: 'Everyone',
      _LedgerFilter.owesMe: 'Coming back',
      _LedgerFilter.iOwe: 'To return',
      _LedgerFilter.settled: 'Settled',
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final entry in labels.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                selected: _filter == entry.key,
                onSelected: (_) => setState(() => _filter = entry.key),
                label: Text(entry.value),
                showCheckmark: false,
              ),
            ),
        ],
      ),
    );
  }

  Widget _friendCard(BuildContext context, FriendBalance balance) {
    final s = context.semantic;
    final color = balance.isSettled
        ? context.colors.onSurfaceVariant
        : balance.owesMe
        ? s.positive
        : s.negative;
    final lastEntry = balance.entries.isEmpty
        ? null
        : (List<LedgerEntry>.from(
            balance.entries,
          )..sort((a, b) => b.date.compareTo(a.date))).first;

    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => FriendDetailPage(friendId: balance.friend.id),
        ),
      ),
      child: Row(
        children: [
          FriendAvatar(friend: balance.friend, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  balance.friend.name,
                  style: context.text.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  lastEntry == null
                      ? 'No transactions yet'
                      : '${lastEntry.kind.label} · ${context.friendly(lastEntry.date)}',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                balance.isSettled
                    ? context.money(0)
                    : context.money(balance.net.abs()),
                style: context.text.titleMedium?.copyWith(color: color).numeric,
              ),
              const SizedBox(height: 2),
              Text(
                balance.isSettled
                    ? 'settled'
                    : balance.owesMe
                    ? 'coming back'
                    : 'to return',
                style: context.text.labelSmall?.copyWith(color: color),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Spreadsheet-style view: one row per friend, columns that add up.
  Widget _sheet(BuildContext context, List<FriendBalance> balances) {
    // Same model the exports use, so the sheet on screen and the spreadsheet
    // that comes out of it cannot drift apart.
    final rows = balances.map(LedgerSummaryRow.of).toList();

    final s = context.semantic;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 42,
          dataRowMinHeight: 46,
          dataRowMaxHeight: 52,
          columnSpacing: 22,
          headingTextStyle: context.text.labelMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
          columns: const [
            DataColumn(label: Text('Friend')),
            DataColumn(label: Text('You covered'), numeric: true),
            DataColumn(label: Text('Got back'), numeric: true),
            DataColumn(label: Text('They covered'), numeric: true),
            DataColumn(label: Text('Repaid'), numeric: true),
            DataColumn(label: Text('Net'), numeric: true),
          ],
          rows: [
            for (final row in rows)
              // Navigation hangs off the cells, not DataRow.onSelectChanged:
              // that one turns the table into a selectable list with a
              // select-all checkbox in the header, and tapping it fires the
              // callback once per row — opening every friend at once.
              DataRow(
                cells: [
                  DataCell(
                    Row(
                      children: [
                        FriendAvatar(friend: row.balance.friend, size: 28),
                        const SizedBox(width: 8),
                        Text(row.balance.friend.name),
                      ],
                    ),
                    onTap: () => _openFriend(context, row.balance.friend.id),
                  ),
                  DataCell(
                    _moneyCell(context, row.lent),
                    onTap: () => _openFriend(context, row.balance.friend.id),
                  ),
                  DataCell(
                    _moneyCell(context, row.received),
                    onTap: () => _openFriend(context, row.balance.friend.id),
                  ),
                  DataCell(
                    _moneyCell(context, row.borrowed),
                    onTap: () => _openFriend(context, row.balance.friend.id),
                  ),
                  DataCell(
                    _moneyCell(context, row.paid),
                    onTap: () => _openFriend(context, row.balance.friend.id),
                  ),
                  DataCell(
                    Text(
                      '${row.balance.iOwe ? '−' : ''}'
                      '${context.money(row.balance.net.abs())}',
                      style:
                          const TextStyle(
                            fontFamily: AppTheme.numericFontFamily,
                            fontFamilyFallback: AppTheme.fontFamilyFallback,
                          ).copyWith(
                            fontWeight: FontWeight.w700,
                            color: row.balance.isSettled
                                ? context.colors.onSurfaceVariant
                                : row.balance.owesMe
                                ? s.positive
                                : s.negative,
                          ),
                    ),
                    onTap: () => _openFriend(context, row.balance.friend.id),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  void _openFriend(BuildContext context, String friendId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FriendDetailPage(friendId: friendId),
      ),
    );
  }

  /// Offers the khata as a spreadsheet, as a picture of everyone, or as a
  /// picture of just the people the message is actually for.
  Future<void> _export(
    BuildContext context,
    AppState state,
    List<FriendBalance> balances,
    List<FriendBalance> visible,
  ) async {
    final summary = LedgerSummary.from(state, balances: balances);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.table_chart_rounded),
              title: const Text('Excel spreadsheet'),
              subtitle: const Text(
                'A summary sheet plus every entry behind it',
              ),
              onTap: () => Navigator.pop(c, 'excel'),
            ),
            ListTile(
              leading: const Icon(Icons.image_rounded),
              title: const Text('Image of the whole list'),
              subtitle: const Text('One picture, everyone on it'),
              onTap: () => Navigator.pop(c, 'image'),
            ),
            ListTile(
              leading: const Icon(Icons.checklist_rounded),
              title: const Text('Image of chosen friends'),
              subtitle: const Text(
                'Pick who goes on it — nobody else\'s balance travels',
              ),
              onTap: () => Navigator.pop(c, 'some'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;

    if (choice == 'image') {
      await _shareImage(context, summary);
      return;
    }

    if (choice == 'some') {
      final chosen = await showShareSelectionSheet(
        context,
        balances: balances,
        // The filter the user is already looking at is the best guess at who
        // they mean, and it is one tap to change.
        initial: visible,
      );
      if (chosen == null || chosen.isEmpty || !context.mounted) return;
      await _shareImage(
        context,
        LedgerSummary.from(state, balances: chosen),
        subtitle: chosen.length == balances.length
            ? null
            : '${pluralize(chosen.length, 'person', 'people')} of '
                  '${balances.length} on the khata',
      );
      return;
    }

    try {
      final bytes = LedgerExcel.build(state, summary: summary);
      final box = context.findRenderObject() as RenderBox?;
      await ExportService.share(
        bytes: bytes,
        filename: ExportService.stamped('hisabh-friends', 'xlsx'),
        mimeType: ExportService.xlsxMime,
        subject: 'Money between friends',
        originRect: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not export: $e')));
      }
    }
  }

  /// One path to the preview for both the whole list and a chosen few, so the
  /// note-and-picture step cannot end up on only one of them.
  Future<void> _shareImage(
    BuildContext context,
    LedgerSummary summary, {
    String? subtitle,
  }) {
    return showExportPreview(
      context,
      title: 'Money between friends',
      noteHint: 'Add a message (optional)',
      cardBuilder: (extras) => LedgerShareCard(
        summary: summary,
        extras: extras,
        subtitleOverride: subtitle,
      ),
      filenameBase: 'hisabh-friends',
      subject: 'Money between friends',
    );
  }

  /// Puts the whole sheet on the clipboard as tab-separated text, which pastes
  /// straight into Sheets or Excel.
  Future<void> _copySheet(
    BuildContext context,
    List<FriendBalance> balances,
  ) async {
    final symbol = AppScope.read(context).settings.currencySymbol;
    final buffer = StringBuffer('Friend\tNet ($symbol)\tStatus\n');
    for (final b in balances) {
      buffer.writeln(
        '${b.friend.name}\t${b.net.toStringAsFixed(2)}\t'
        '${b.isSettled
            ? 'settled'
            : b.owesMe
            ? 'coming back'
            : 'to return'}',
      );
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sheet copied — paste into any spreadsheet'),
        ),
      );
    }
  }
}
