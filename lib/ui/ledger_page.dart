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
import 'widgets/sheets.dart';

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

    return StatementPage(
      title: 'Friends',
      barActions: [
        IconButton(
          tooltip: _sheetView ? 'Card view' : 'Sheet view',
          onPressed: () => setState(() => _sheetView = !_sheetView),
          icon: Icon(
            _sheetView ? Icons.view_agenda_outlined : Icons.table_rows_outlined,
          ),
        ),
        IconButton(
          tooltip: 'Copy sheet',
          onPressed: all.isEmpty ? null : () => _copySheet(context, all),
          icon: const Icon(Icons.copy_all_outlined),
        ),
        IconButton(
          tooltip: 'Export',
          onPressed: all.isEmpty
              ? null
              : () => _export(context, state, all, visible),
          icon: const Icon(Icons.ios_share_rounded),
        ),
      ],
      action: PageAction(
        label: 'Record',
        onPressed: () => showLedgerEditor(context),
      ),
      header: all.isEmpty ? null : (context) => _summary(context, state),
      children: [
        _tripsEntry(context, state),
        if (all.isEmpty)
          const EmptyState(
            title: 'No friends on the sheet yet',
            message:
                'Record a transaction with someone, or split an expense with '
                'them — either way their balance shows up on this page.',
          )
        else ...[
          _filters(context),
          if (visible.isEmpty)
            const EmptyState(
              title: 'Nobody in this group right now',
              message: 'Balances move here as money goes back and forth.',
            )
          else
            Padding(
              padding: EdgeInsets.fromLTRB(
                pageGutter(context),
                22,
                pageGutter(context),
                0,
              ),
              child: _sheetView
                  ? _sheet(context, visible)
                  : Column(
                      children: [
                        const LedgerHeading(left: 'Friend', right: 'Balance'),
                        for (final b in visible) _friendRow(context, b),
                      ],
                    ),
            ),
        ],
      ],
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
          ? 'Plan one with a shared pool'
          : 'Nothing on right now';
    } else if (open.length == 1) {
      final t = open.single;
      line =
          '${t.name} · ${context.money(t.raised)} raised, '
          '${context.money(t.inHand)} in hand';
    } else {
      line = '${open.length} on the go';
    }
    return Container(
      padding: EdgeInsets.symmetric(horizontal: pageGutter(context)),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.statement.strongLine)),
      ),
      child: LedgerRow(
        title: 'Trips',
        meta: line,
        divider: false,
        onTap: () => _openTrips(context),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: context.colors.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _summary(BuildContext context, AppState state) {
    final receivable = state.totalReceivable;
    final payable = state.totalPayable;
    final net = receivable - payable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Text('Net position', style: context.statement.caption),
        MoneyFigure(
          '${net < 0 ? '−' : ''}${context.money(net.abs())}',
          size: 60,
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
        const SizedBox(height: 20),
        FigureColumns(
          children: [
            StatTile(
              label: 'Coming back',
              value: context.money(receivable),
              color: context.semantic.positive,
            ),
            StatTile(
              label: 'To return',
              value: context.money(payable),
              color: context.semantic.negative,
            ),
          ],
        ),
      ],
    );
  }

  /// Amounts in the table body, in the numeric face like every other figure.
  Widget _moneyCell(BuildContext context, double value) =>
      Text(context.money(value), style: ledgerAmountStyle(context));

  Widget _filters(BuildContext context) => UnderlineTabs<_LedgerFilter>(
    padding: EdgeInsets.symmetric(horizontal: pageGutter(context)),
    items: const [
      (value: _LedgerFilter.all, label: 'Everyone'),
      (value: _LedgerFilter.owesMe, label: 'Coming back'),
      (value: _LedgerFilter.iOwe, label: 'To return'),
      (value: _LedgerFilter.settled, label: 'Settled'),
    ],
    selected: _filter,
    onSelected: (f) => setState(() => _filter = f),
  );

  Widget _friendRow(BuildContext context, FriendBalance balance) {
    final lastEntry = balance.entries.isEmpty
        ? null
        : (List<LedgerEntry>.from(
            balance.entries,
          )..sort((a, b) => b.date.compareTo(a.date))).first;

    return LedgerRow(
      onTap: () => _openFriend(context, balance.friend.id),
      leading: FriendAvatar(friend: balance.friend),
      title: balance.friend.name,
      meta: lastEntry == null
          ? 'No transactions yet'
          : '${lastEntry.kind.label} · ${context.friendly(lastEntry.date)}',
      amount: context.money(balance.isSettled ? 0 : balance.net.abs()),
      amountColor: balance.color(context),
      amountNote: balance.word,
      amountNoteColor: balance.color(context),
    );
  }

  /// Spreadsheet-style view: one row per friend, columns that add up.
  Widget _sheet(BuildContext context, List<FriendBalance> balances) {
    // Same model the exports use, so the sheet on screen and the spreadsheet
    // that comes out of it cannot drift apart.
    final rows = balances.map(LedgerSummaryRow.of).toList();

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.statement.strongLine)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 40,
          dataRowMinHeight: 52,
          dataRowMaxHeight: 64,
          columnSpacing: 28,
          border: TableBorder(
            horizontalInside: BorderSide(color: context.semantic.subtleBorder),
          ),
          columns: const [
            DataColumn(label: MonoLabel('Friend')),
            DataColumn(label: MonoLabel('You covered'), numeric: true),
            DataColumn(label: MonoLabel('Got back'), numeric: true),
            DataColumn(label: MonoLabel('They covered'), numeric: true),
            DataColumn(label: MonoLabel('Repaid'), numeric: true),
            DataColumn(label: MonoLabel('Net'), numeric: true),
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
                        const SizedBox(width: 10),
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
                      style: ledgerAmountStyle(
                        context,
                        color: row.balance.color(context),
                      ).copyWith(fontWeight: FontWeight.w600),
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
    final choice = await showOptionsSheet<String>(
      context,
      title: 'Export',
      options: const [
        SheetOption(
          value: 'excel',
          icon: Icons.table_chart_outlined,
          title: 'Excel spreadsheet',
          subtitle: 'A summary sheet plus every entry behind it',
        ),
        SheetOption(
          value: 'image',
          icon: Icons.image_outlined,
          title: 'Image of the whole list',
          subtitle: 'One picture, everyone on it',
        ),
        SheetOption(
          value: 'some',
          icon: Icons.checklist_rounded,
          title: 'Image of chosen friends',
          subtitle: 'Pick who goes on it — nobody else\'s balance travels',
        ),
      ],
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
