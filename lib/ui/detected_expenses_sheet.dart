import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../sms/bank_sms.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/chips.dart';
import 'widgets/common.dart';
import 'widgets/sheets.dart';

/// Reviews the spends read out of bank alerts before any of them are recorded.
///
/// Nothing here is automatic. A parse can be wrong — a transfer between the
/// user's own accounts is not spending, and a merchant string is a poor title —
/// so every row is accepted or dismissed by hand, with the title and category
/// editable first.
Future<void> showDetectedExpenses(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const DetectedExpensesSheet(),
  );
}

class DetectedExpensesSheet extends StatelessWidget {
  const DetectedExpensesSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pending = state.smsPending;

    // Three things about the keyboard, and all of them were needed.
    //
    // The padding is what stops the sheet sitting under the keyboard: it gives
    // up that share of the screen, so the list viewport genuinely shrinks and
    // the card being typed into can be scrolled into what is left.
    //
    // It is a plain Padding rather than an animated one because the platform
    // already reports the keyboard's height a frame at a time as it slides up.
    // Animating on top of that leaves the measured layout lagging the value
    // the cards aim at, so they aim at a viewport that no longer exists.
    //
    // And the fixed height is why this is not a DraggableScrollableSheet any
    // more: that widget routes the list's scrolling through its own extent
    // first, so an ensureVisible aimed at a field spends itself resizing the
    // sheet and the field never arrives. Drag-to-dismiss still works; only
    // drag-to-resize is gone, and it was never worth a field you cannot see.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.92,
        alignment: Alignment.bottomCenter,
        child: Column(
          children: [
            SheetHeader(
              title: 'From your bank alerts',
              description: pending.isEmpty
                  ? 'Nothing waiting'
                  : '${pluralize(pending.length, 'spend')} found, none '
                        'recorded yet',
              closeTooltip: 'Close',
              onClose: () => Navigator.pop(context),
            ),
            Expanded(
              child: pending.isEmpty
                  ? const EmptyState(
                      title: 'All caught up',
                      message:
                          'New bank alerts will show up here the next time you '
                          'open the app.',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        kGutter,
                        0,
                        kGutter,
                        12,
                      ),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      // The sheet shrinks out from under the keyboard, which
                      // would otherwise dispose the very card you are typing
                      // into before it can be scrolled back into view. Keeping
                      // a screen's worth built either side is what lets it
                      // come back.
                      cacheExtent: 1000,
                      itemCount: pending.length,
                      // Keyed by transaction, not position. Without this the
                      // cards are matched by index, so accepting one hands its
                      // State — the title you just typed included — to whichever
                      // transaction moves up into that slot.
                      itemBuilder: (context, i) => _DetectedCard(
                        key: ValueKey(pending[i].id),
                        transaction: pending[i],
                        state: state,
                      ),
                    ),
            ),
            if (pending.isNotEmpty) _footer(context, state),
          ],
        ),
      ),
    );
  }

  Widget _footer(BuildContext context, AppState state) {
    return SheetFooter(
      child: FooterPair(
        first: OutlinedButton(
          onPressed: () async {
            final count = state.smsPending.length;
            await state.dismissAllDetected();
            if (!context.mounted) return;
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Dismissed ${pluralize(count, 'suggestion')}'),
              ),
            );
          },
          child: const Text('Dismiss all'),
        ),
        second: FilledButton.icon(
          onPressed: () async {
            final all = state.smsPending;
            final dupes = all.where(state.looksAlreadyRecorded).length;
            if (dupes > 0 && !await _confirmDuplicates(context, dupes)) {
              return;
            }
            final count = all.length;
            for (final t in [...all]) {
              await state.acceptDetected(t);
            }
            if (!context.mounted) return;
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Added ${pluralize(count, 'expense')}')),
            );
          },
          icon: const Icon(Icons.done_all_rounded, size: 18),
          label: const Text('Add all'),
        ),
      ),
    );
  }
}

/// "Add all" over suggestions that look already recorded is the one action
/// here that can quietly create duplicates, so it asks first.
Future<bool> _confirmDuplicates(BuildContext context, int dupes) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatementDialog(
      title: 'Some may be duplicates',
      description:
          '$dupes of these match an expense you already have on the same day. '
          'Adding them all will record them twice.',
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Let me check'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Add anyway'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class _DetectedCard extends StatefulWidget {
  const _DetectedCard({
    super.key,
    required this.transaction,
    required this.state,
  });

  final DetectedTransaction transaction;
  final AppState state;

  @override
  State<_DetectedCard> createState() => _DetectedCardState();
}

class _DetectedCardState extends State<_DetectedCard> {
  late final TextEditingController _title = TextEditingController(
    text: widget.transaction.description,
  );
  final _titleFocus = FocusNode();
  final _titleKey = GlobalKey();
  late ExpenseCategory _category = widget.transaction.category;

  /// The suggested category leads, so what is picked is in view without
  /// scrolling the row. Fixed from there on: chips do not move when tapped.
  late final List<ExpenseCategory> _categories = [
    widget.transaction.category,
    for (final c in ExpenseCategory.values)
      if (c != widget.transaction.category) c,
  ];
  bool _showRaw = false;

  @override
  void initState() {
    super.initState();
    _titleFocus.addListener(_revealTitle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reading the insets here is what subscribes this card to them — without
    // the read nothing wakes it when the keyboard arrives, and it was the
    // parent that shrank, not this. The height comes in over several frames
    // and each one makes the sheet shorter, so re-aim on every one rather
    // than trusting wherever the first frame left the field.
    MediaQuery.viewInsetsOf(context);
    if (_titleFocus.hasFocus) _revealTitle();
  }

  @override
  void dispose() {
    _titleFocus.removeListener(_revealTitle);
    _titleFocus.dispose();
    _title.dispose();
    super.dispose();
  }

  /// Giving up the keyboard's share of the screen is only half of it: the
  /// shorter sheet keeps its scroll offset, so a field that was in the lower
  /// half is simply scrolled off rather than covered. Pull it back to the
  /// middle of what is left.
  void _revealTitle() {
    if (!_titleFocus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _titleKey.currentContext;
      if (box == null || !mounted) return;
      Scrollable.ensureVisible(
        box,
        alignment: 0.5,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.money(t.amount),
                      style: context.text.headlineMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${context.fullDate(t.date)} · ${formatTime(t.date)}'
                      '${t.account.isEmpty ? '' : ' · ${t.account}'}',
                      style: context.text.labelSmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: _showRaw ? 'Hide the message' : 'Show the message',
                onPressed: () => setState(() => _showRaw = !_showRaw),
                icon: Icon(
                  _showRaw
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 20,
                ),
              ),
            ],
          ),
          if (widget.state.looksAlreadyRecorded(t)) ...[
            const SizedBox(height: 10),
            NoteLine(
              'You already have an expense for this amount on this day — '
              'check before adding it again.',
              icon: Icons.info_outline_rounded,
              color: context.semantic.warning,
            ),
          ],
          if (_showRaw) ...[
            const SizedBox(height: 10),
            Text(
              t.raw,
              style: context.text.labelSmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: _titleKey,
            controller: _title,
            focusNode: _titleFocus,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _titleFocus.unfocus(),
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'What was it for?'),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(20) + 28,
            child: ListView(
              scrollDirection: Axis.horizontal,
              // Runs on into the page margin instead of stopping dead at it.
              clipBehavior: Clip.none,
              children: [
                for (final cat in _categories)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PickChip.category(
                      cat,
                      selected: _category == cat,
                      onPicked: () => setState(() => _category = cat),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => widget.state.dismissDetected(t),
                  child: const Text('Not an expense'),
                ),
                FilledButton.icon(
                  onPressed: () => widget.state.acceptDetected(
                    t,
                    title: _title.text,
                    category: _category,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
