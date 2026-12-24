import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/common.dart';
import 'widgets/sheets.dart';

/// Picks which friends go on a shared image.
///
/// Sharing the whole khata puts everyone's balance in front of whoever
/// receives it, which is rarely what you want when you are chasing one group
/// about one trip. This narrows it to the people the message is actually for.
///
/// [initial] pre-ticks a sensible starting set — the page's current filter —
/// so the common case is open, glance, share. Returns the chosen balances in
/// the order they were given, or null if the user backed out.
Future<List<FriendBalance>?> showShareSelectionSheet(
  BuildContext context, {
  required List<FriendBalance> balances,
  required List<FriendBalance> initial,
}) {
  return showModalBottomSheet<List<FriendBalance>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ShareSelectionSheet(balances: balances, initial: initial),
  );
}

class _ShareSelectionSheet extends StatefulWidget {
  const _ShareSelectionSheet({required this.balances, required this.initial});

  final List<FriendBalance> balances;
  final List<FriendBalance> initial;

  @override
  State<_ShareSelectionSheet> createState() => _ShareSelectionSheetState();
}

class _ShareSelectionSheetState extends State<_ShareSelectionSheet> {
  late final Set<String> _picked = {
    for (final b in widget.initial) b.friend.id,
  };

  bool get _allPicked => _picked.length == widget.balances.length;

  /// In the page's order, not the order they were tapped — the image should
  /// read the same way the list behind it does.
  List<FriendBalance> get _chosen =>
      widget.balances.where((b) => _picked.contains(b.friend.id)).toList();

  double get _comingBack =>
      _chosen.where((b) => b.owesMe).fold(0, (sum, b) => sum + b.net);

  double get _toReturn =>
      _chosen.where((b) => b.iOwe).fold(0, (sum, b) => sum + b.net.abs());

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.88,
        alignment: Alignment.bottomCenter,
        child: Column(
          children: [
            _header(),
            if (widget.balances.length > 1) _selectAll(),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: widget.balances.length,
                itemBuilder: (context, i) => _row(widget.balances[i]),
              ),
            ),
            _footer(),
          ],
        ),
      ),
    );
  }

  Widget _header() => SheetHeader(
    title: 'Who goes on the image?',
    description: _picked.isEmpty
        ? 'Nobody picked yet'
        : '${pluralize(_picked.length, 'person', 'people')} picked',
    closeTooltip: 'Cancel',
    onClose: () => Navigator.pop(context),
  );

  Widget _selectAll() => Align(
    alignment: Alignment.centerRight,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(kGutter, 4, 10, 0),
      child: TextButton(
        onPressed: () => setState(() {
          if (_allPicked) {
            _picked.clear();
          } else {
            _picked.addAll(widget.balances.map((b) => b.friend.id));
          }
        }),
        child: Text(_allPicked ? 'Clear' : 'Select all'),
      ),
    ),
  );

  Widget _row(FriendBalance balance) {
    final on = _picked.contains(balance.friend.id);
    void toggle() => setState(() {
      if (on) {
        _picked.remove(balance.friend.id);
      } else {
        _picked.add(balance.friend.id);
      }
    });
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, kGutter, 0),
      child: LedgerRow(
        onTap: toggle,
        leading: Checkbox(value: on, onChanged: (_) => toggle()),
        title: balance.friend.name,
        amount: context.money(balance.isSettled ? 0 : balance.net.abs()),
        amountColor: balance.color(context),
        amountNote: balance.word,
        amountNoteColor: balance.color(context),
      ),
    );
  }

  Widget _footer() {
    final empty = _picked.isEmpty;
    return SheetFooter(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // The totals for the picked few, not for everyone — the number on
          // the button should be the number that lands on the image.
          if (!empty) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: StatTile(
                    label: 'Coming back',
                    value: context.money(_comingBack),
                    color: context.semantic.positive,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: StatTile(
                    label: 'To return',
                    value: context.money(_toReturn),
                    color: context.semantic.negative,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: empty ? null : () => Navigator.pop(context, _chosen),
              icon: const Icon(Icons.image_outlined, size: 18),
              label: Text(
                empty
                    ? 'Pick at least one'
                    : 'Preview image of '
                          '${pluralize(_picked.length, 'person', 'people')}',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
