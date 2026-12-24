import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/calendar_picker.dart';

/// Records a lend / borrow / repayment. Pass [friend] to lock the sheet to one
/// person, or leave it null to let the user pick any number of them — the
/// amount is then written against each one, which is how lending the same sum
/// to a few people actually works.
///
/// Pass [entry] instead to correct a row that already exists. A typo is not a
/// new transaction, so editing rewrites that one row in place rather than
/// leaving the wrong figure standing next to a correction.
Future<bool?> showLedgerEditor(
  BuildContext context, {
  Friend? friend,
  LedgerKind kind = LedgerKind.lent,
  LedgerEntry? entry,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) =>
        LedgerEditorSheet(friend: friend, initialKind: kind, entry: entry),
  );
}

class LedgerEditorSheet extends StatefulWidget {
  const LedgerEditorSheet({
    super.key,
    this.friend,
    required this.initialKind,
    this.entry,
  });

  final Friend? friend;
  final LedgerKind initialKind;

  /// The row being corrected, or null when recording a new one.
  final LedgerEntry? entry;

  @override
  State<LedgerEditorSheet> createState() => _LedgerEditorSheetState();
}

class _LedgerEditorSheetState extends State<LedgerEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late LedgerKind _kind = widget.entry?.kind ?? widget.initialKind;
  final _friendIds = <String>{};
  late DateTime _date = widget.entry?.date ?? DateTime.now();
  bool _saving = false;

  LedgerEntry? get _editing => widget.entry;

  /// Correcting one row is about that row, so the multi-select is out of the
  /// way entirely in edit mode — moving a loan to a different person is a
  /// different intent, and deleting and re-recording says it more clearly.
  bool get _isEditing => _editing != null;

  @override
  void initState() {
    super.initState();
    final id = _editing?.friendId ?? widget.friend?.id;
    if (id != null) _friendIds.add(id);
    if (_editing != null) {
      _amount.text = formatAmount(
        _editing!.amount,
        decimals: _editing!.amount % 1 != 0,
      );
      _note.text = _editing!.note;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  double get _amountValue =>
      double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    if (_editing != null) {
      setState(() => _saving = true);
      await AppScope.read(context).updateLedgerEntry(
        _editing!.copyWith(
          kind: _kind,
          amount: _amountValue,
          date: _date,
          note: _note.text.trim(),
        ),
      );
      if (mounted) Navigator.pop(context, true);
      return;
    }

    if (_friendIds.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Pick a friend first.')));
      return;
    }
    // Held across the await: the sheet is gone by the time the snackbar goes
    // up, but the messenger above it is not.
    final messenger = ScaffoldMessenger.of(context);
    final symbol = AppScope.read(context).settings.currencySymbol;
    final each = formatMoney(_amountValue, symbol: symbol);

    setState(() => _saving = true);
    final written = await AppScope.read(context).addLedgerEntries(
      friendIds: _friendIds,
      kind: _kind,
      amount: _amountValue,
      date: _date,
      note: _note.text,
    );
    if (!mounted) return;
    Navigator.pop(context, true);

    // One entry speaks for itself on the list behind the sheet. Several at
    // once deserve saying out loud, so a mis-tap on "Select all" is caught
    // now rather than at the next argument about who owes what.
    if (written > 1) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '$each recorded against ${pluralize(written, 'friend')}',
          ),
        ),
      );
    }
  }

  Future<void> _addFriendInline() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add a friend'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (v) => Navigator.pop(dialogContext, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    final friend = await AppScope.read(context).addFriend(name);
    if (mounted) setState(() => _friendIds.add(friend.id));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final symbol = state.settings.currencySymbol;
    final insets = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isEditing ? 'Edit this entry' : 'Record a transaction',
                style: context.text.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                _subtitle(state),
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              _kindPicker(),
              const SizedBox(height: 18),
              if (widget.friend == null && !_isEditing) ...[
                _friendPicker(state),
                const SizedBox(height: 18),
              ],
              TextFormField(
                controller: _amount,
                autofocus: widget.friend != null || _isEditing,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                style: context.text.titleLarge,
                decoration: InputDecoration(
                  labelText: _friendIds.length > 1 ? 'Amount each' : 'Amount',
                  prefixText: '$symbol ',
                ),
                validator: (_) => _amountValue <= 0 ? 'Enter an amount' : null,
              ),
              if (_friendIds.length > 1 && _amountValue > 0)
                _perPersonNote(symbol),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await pickAppDate(
                    context: context,
                    initial: _date,
                    first: DateTime(2015),
                    last: DateTime.now(),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                label: Text(context.friendly(_date)),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'What for? (optional)',
                  hintText: 'Concert ticket',
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(
                    _isEditing
                        ? 'Save changes'
                        : _friendIds.length > 1
                        ? 'Save ${_friendIds.length} entries'
                        : 'Save to ledger',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _subtitle(AppState state) {
    if (_isEditing) {
      final name = state.friendById(_editing!.friendId)?.name;
      return name == null
          ? 'Correcting a row already in the ledger.'
          : 'Correcting a row with $name. The balance is recalculated from '
                'the new figure.';
    }
    return widget.friend != null
        ? 'With ${widget.friend!.name}.'
        : 'Money moving between you and your friends. Pick as many as this '
              'applies to.';
  }

  Widget _kindPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Type',
          style: context.text.labelLarge?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in LedgerKind.values)
              ChoiceChip(
                selected: _kind == kind,
                onSelected: (_) => setState(() => _kind = kind),
                avatar: Icon(kind.icon, size: 16),
                label: Text(kind.label),
                showCheckmark: false,
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          switch (_kind) {
            LedgerKind.lent => 'Adds to what is coming back to you.',
            LedgerKind.borrowed => 'Adds to what you have of theirs.',
            LedgerKind.received => 'Reduces what is coming back to you.',
            LedgerKind.paid => 'Reduces what you have of theirs.',
          },
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _friendPicker(AppState state) {
    final all = state.friends;
    final allPicked = all.isNotEmpty && _friendIds.length == all.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _friendIds.length > 1
                    ? 'Friends · ${_friendIds.length} picked'
                    : 'Friends',
                style: context.text.labelLarge?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
            // Only worth the space once there is more than one person to
            // sweep up, and once picking them all is not just tapping the one
            // chip that exists.
            if (all.length > 1)
              TextButton(
                onPressed: () => setState(() {
                  if (allPicked) {
                    _friendIds.clear();
                  } else {
                    _friendIds.addAll(all.map((f) => f.id));
                  }
                }),
                child: Text(allPicked ? 'Clear' : 'Select all'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final friend in all)
              FilterChip(
                selected: _friendIds.contains(friend.id),
                onSelected: (picked) => setState(() {
                  if (picked) {
                    _friendIds.add(friend.id);
                  } else {
                    _friendIds.remove(friend.id);
                  }
                }),
                label: Text(friend.name),
              ),
            ActionChip(
              onPressed: _addFriendInline,
              avatar: const Icon(Icons.person_add_alt_rounded, size: 16),
              label: const Text('New friend'),
            ),
          ],
        ),
      ],
    );
  }

  /// Says plainly that the amount is per person, because "500" against three
  /// selected friends could just as easily be read as 500 split three ways —
  /// and getting that wrong quietly is the kind of thing you only notice weeks
  /// later when someone disagrees with your khata.
  Widget _perPersonNote(String symbol) {
    final each = formatMoney(_amountValue, symbol: symbol);
    final total = formatMoney(_amountValue * _friendIds.length, symbol: symbol);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.groups_rounded, size: 18, color: context.colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$each each, one row per person — '
              '$total across ${pluralize(_friendIds.length, 'friend')}.',
              style: context.text.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// A short, polite reminder the user can copy into any messaging app.
Future<void> showReminderDialog(
  BuildContext context,
  FriendBalance balance,
) async {
  final symbol = AppScope.read(context).settings.currencySymbol;
  final amount = formatMoney(balance.net.abs(), symbol: symbol);
  final message = balance.owesMe
      ? 'Hey ${balance.friend.name}! Small reminder — there is $amount still '
            'open between us from our shared expenses. Whenever it is '
            'convenient for you, no rush.'
      : 'Hey ${balance.friend.name}! I still have $amount of yours — sending '
            'it across shortly.';

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Reminder message'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: dialogContext.colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(message, style: dialogContext.text.bodyMedium),
          ),
          const SizedBox(height: 10),
          Text(
            'Copy it and send from wherever you two normally talk.',
            style: dialogContext.text.bodySmall?.copyWith(
              color: dialogContext.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Close'),
        ),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: message));
            if (dialogContext.mounted) Navigator.pop(dialogContext);
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Reminder copied')));
            }
          },
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copy'),
        ),
      ],
    ),
  );
}
