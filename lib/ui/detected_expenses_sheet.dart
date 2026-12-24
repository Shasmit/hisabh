import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../sms/bank_sms.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/common.dart';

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
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'From your bank alerts',
                          style: context.text.headlineSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          pending.isEmpty
                              ? 'Nothing waiting'
                              : '${pluralize(pending.length, 'spend')} found, '
                                    'none recorded yet',
                          style: context.text.bodySmall?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: pending.isEmpty
                  ? const EmptyState(
                      icon: Icons.sms_rounded,
                      title: 'All caught up',
                      message:
                          'New bank alerts will show up here the next time you '
                          'open the app.',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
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
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLowest,
        border: Border(top: BorderSide(color: context.semantic.subtleBorder)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final count = state.smsPending.length;
                  await state.dismissAllDetected();
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Dismissed ${pluralize(count, 'suggestion')}',
                      ),
                    ),
                  );
                },
                child: const Text('Dismiss all'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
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
                    SnackBar(
                      content: Text('Added ${pluralize(count, 'expense')}'),
                    ),
                  );
                },
                icon: const Icon(Icons.done_all_rounded, size: 18),
                label: const Text('Add all'),
              ),
            ),
          ],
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
    builder: (c) => AlertDialog(
      title: const Text('Some may be duplicates'),
      content: Text(
        '$dupes of these match an expense you already have on the same day. '
        'Adding them all will record them twice.',
      ),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CategoryAvatar(category: _category),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MoneyText(t.amount, style: context.text.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        '${context.fullDate(t.date)} · ${formatTime(t.date)}'
                        '${t.account.isEmpty ? '' : ' · ${t.account}'}',
                        style: context.text.bodySmall?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: _showRaw ? 'Hide the message' : 'Show the message',
                  visualDensity: VisualDensity.compact,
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
              Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: context.semantic.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You already have an expense for this amount on this '
                      'day — check before adding it again.',
                      style: context.text.bodySmall?.copyWith(
                        color: context.semantic.warning,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (_showRaw) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(t.raw, style: context.text.bodySmall),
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
              decoration: const InputDecoration(
                labelText: 'What was it for?',
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final cat in ExpenseCategory.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        selected: _category == cat,
                        onSelected: (_) => setState(() => _category = cat),
                        avatar: Icon(cat.icon, size: 15, color: cat.color),
                        label: Text(cat.label),
                        selectedColor: cat.color.withValues(alpha: 0.16),
                        showCheckmark: false,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                TextButton(
                  onPressed: () => widget.state.dismissDetected(t),
                  child: const Text('Not an expense'),
                ),
                const Spacer(),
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
          ],
        ),
      ),
    );
  }
}
