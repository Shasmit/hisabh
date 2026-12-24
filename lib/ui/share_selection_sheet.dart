import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/common.dart';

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
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 6),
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

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Who goes on the image?', style: context.text.titleLarge),
                const SizedBox(height: 2),
                Text(
                  _picked.isEmpty
                      ? 'Nobody picked yet'
                      : '${pluralize(_picked.length, 'person', 'people')} '
                            'picked',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (widget.balances.length > 1)
            TextButton(
              onPressed: () => setState(() {
                if (_allPicked) {
                  _picked.clear();
                } else {
                  _picked.addAll(widget.balances.map((b) => b.friend.id));
                }
              }),
              child: Text(_allPicked ? 'Clear' : 'Select all'),
            ),
          IconButton(
            tooltip: 'Cancel',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _row(FriendBalance balance) {
    final s = context.semantic;
    final color = balance.isSettled
        ? context.colors.onSurfaceVariant
        : balance.owesMe
        ? s.positive
        : s.negative;

    return CheckboxListTile(
      value: _picked.contains(balance.friend.id),
      onChanged: (on) => setState(() {
        if (on ?? false) {
          _picked.add(balance.friend.id);
        } else {
          _picked.remove(balance.friend.id);
        }
      }),
      controlAffinity: ListTileControlAffinity.leading,
      secondary: Text(
        balance.isSettled ? context.money(0) : context.money(balance.net.abs()),
        style: context.text.titleSmall?.copyWith(color: color).numeric,
      ),
      title: Row(
        children: [
          FriendAvatar(friend: balance.friend, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(balance.friend.name, style: context.text.bodyLarge),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(left: 38),
        child: Text(
          balance.isSettled
              ? 'settled'
              : balance.owesMe
              ? 'coming back'
              : 'to return',
          style: context.text.labelSmall?.copyWith(color: color),
        ),
      ),
    );
  }

  Widget _footer() {
    final empty = _picked.isEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLowest,
        border: Border(top: BorderSide(color: context.semantic.subtleBorder)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The totals for the picked few, not for everyone — the number on
            // the button should be the number that lands on the image.
            if (!empty) ...[
              Row(
                children: [
                  Expanded(
                    child: _total(
                      'Coming back',
                      _comingBack,
                      context.semantic.positive,
                    ),
                  ),
                  Expanded(
                    child: _total(
                      'To return',
                      _toReturn,
                      context.semantic.negative,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: empty ? null : () => Navigator.pop(context, _chosen),
                icon: const Icon(Icons.image_rounded, size: 18),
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
      ),
    );
  }

  Widget _total(String label, double value, Color color) => Column(
    children: [
      Text(
        label,
        style: context.text.labelSmall?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        context.money(value),
        style: context.text.titleSmall?.copyWith(color: color).numeric,
      ),
    ],
  );
}
