import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/calendar_picker.dart';
import 'widgets/chips.dart';
import 'widgets/common.dart';
import 'widgets/sheets.dart';

// ---------------------------------------------------------------------------
// People
// ---------------------------------------------------------------------------

/// Adds people to a trip. Lists everyone not already on it, each with an
/// In / Maybe toggle, and writes the additions straight to the trip.
///
/// Taking people off, or flipping someone from Maybe to In, happens on the
/// trip page itself where their money is in view — so the rule about not
/// removing someone who still has an advance in the pool lives in one place.
Future<void> showTripMembersSheet(BuildContext context, Trip trip) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MembersSheet(tripId: trip.id),
  );
}

class _MembersSheet extends StatefulWidget {
  const _MembersSheet({required this.tripId});

  final String tripId;

  @override
  State<_MembersSheet> createState() => _MembersSheetState();
}

class _MembersSheetState extends State<_MembersSheet> {
  /// Who has been ticked, and as what.
  final _picked = <String, TripMemberStatus>{};
  bool _saving = false;

  Future<void> _addFriendInline() async {
    final name = await showAddFriendPrompt(context);
    if (name == null || name.trim().isEmpty || !mounted) return;
    final friend = await AppScope.read(context).addFriend(name);
    if (mounted) setState(() => _picked[friend.id] = TripMemberStatus.going);
  }

  Future<void> _save() async {
    if (_picked.isEmpty) return;
    setState(() => _saving = true);
    await AppScope.read(context).setTripMembers(widget.tripId, [
      for (final e in _picked.entries)
        TripMember(friendId: e.key, status: e.value),
    ]);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final trip = state.tripById(widget.tripId);
    final onTrip = {
      for (final m in trip?.members ?? const <TripMember>[]) m.friendId,
    };
    final candidates = <(String id, String name)>[
      if (!onTrip.contains(kTripSelfId)) (kTripSelfId, 'You'),
      for (final f in state.friends)
        if (!onTrip.contains(f.id)) (f.id, f.name),
    ];
    final insets = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: FractionallySizedBox(
        heightFactor: 0.85,
        alignment: Alignment.bottomCenter,
        child: Column(
          children: [
            SheetHeader(
              title: "Who's coming?",
              description: 'Tick people, then say if they are in or a maybe.',
              closeTooltip: 'Cancel',
              onClose: () => Navigator.pop(context),
            ),
            Expanded(
              child: candidates.isEmpty
                  ? EmptyState(
                      title: 'Everyone is already on it',
                      message: 'Add a new friend to bring someone else along.',
                      action: OutlinedButton.icon(
                        onPressed: _addFriendInline,
                        icon: const Icon(
                          Icons.person_add_alt_rounded,
                          size: 16,
                        ),
                        label: const Text('New friend'),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(8, 4, kGutter, 12),
                      children: [
                        for (final (id, name) in candidates)
                          _candidate(id, name),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: AddChip(
                              label: 'New friend',
                              onPressed: _addFriendInline,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            _footer(),
          ],
        ),
      ),
    );
  }

  Widget _candidate(String id, String name) {
    final status = _picked[id];
    void toggle() => setState(() {
      if (status == null) {
        _picked[id] = TripMemberStatus.going;
      } else {
        _picked.remove(id);
      }
    });
    return LedgerRow(
      onTap: toggle,
      leading: Checkbox(value: status != null, onChanged: (_) => toggle()),
      title: name,
      titleLines: 2,
      trailing: status == null
          ? null
          : SegmentedButton<TripMemberStatus>(
              showSelectedIcon: false,
              segments: [
                for (final s in TripMemberStatus.values)
                  ButtonSegment(value: s, label: Text(s.label)),
              ],
              selected: {status},
              onSelectionChanged: (v) => setState(() => _picked[id] = v.first),
            ),
    );
  }

  Widget _footer() {
    final n = _picked.length;
    return SheetFooter(
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: n == 0 || _saving ? null : _save,
          icon: const Icon(Icons.group_add_outlined, size: 18),
          label: Text(
            n == 0
                ? 'Tick someone first'
                : 'Add ${pluralize(n, 'person', 'people')}',
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Advance paid in
// ---------------------------------------------------------------------------

/// Records money one member put into the pool, or corrects such a record.
Future<bool?> showTripContributionSheet(
  BuildContext context,
  Trip trip, {
  TripContribution? existing,
  String? presetFriendId,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ContributionSheet(
      tripId: trip.id,
      existing: existing,
      presetFriendId: presetFriendId,
    ),
  );
}

class _ContributionSheet extends StatefulWidget {
  const _ContributionSheet({
    required this.tripId,
    this.existing,
    this.presetFriendId,
  });

  final String tripId;
  final TripContribution? existing;
  final String? presetFriendId;

  @override
  State<_ContributionSheet> createState() => _ContributionSheetState();
}

class _ContributionSheetState extends State<_ContributionSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.existing == null
        ? ''
        : formatAmount(
            widget.existing!.amount,
            decimals: widget.existing!.amount % 1 != 0,
          ),
  );
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  late String? _friendId = widget.existing?.friendId ?? widget.presetFriendId;
  late DateTime _date = widget.existing?.date ?? DateTime.now();
  bool _saving = false;

  bool get _isEditing => widget.existing != null;

  double get _amountValue =>
      double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_friendId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Who paid it in?')));
      return;
    }
    setState(() => _saving = true);
    final state = AppScope.read(context);
    if (_isEditing) {
      await state.updateTripContribution(
        widget.tripId,
        widget.existing!.copyWith(
          friendId: _friendId,
          amount: _amountValue,
          date: _date,
          note: _note.text.trim(),
        ),
      );
    } else {
      await state.addTripContribution(
        widget.tripId,
        friendId: _friendId!,
        amount: _amountValue,
        date: _date,
        note: _note.text,
      );
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final trip = state.tripById(widget.tripId);
    final symbol = state.settings.currencySymbol;
    final members = trip?.members ?? const <TripMember>[];

    return FormSheet(
      formKey: _formKey,
      title: _isEditing ? 'Edit advance' : 'Advance paid in',
      description: 'Money handed over for the trip. It goes into the pool.',
      footer: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: Text(_isEditing ? 'Save changes' : 'Record advance'),
        ),
      ),
      children: [
        const FieldLabel('From'),
        ChipGroup(
          children: [
            for (final m in members)
              PersonChip.single(
                name: state.tripMemberName(m.friendId),
                friend: state.friendById(m.friendId),
                selected: _friendId == m.friendId,
                onPicked: () => setState(() => _friendId = m.friendId),
              ),
          ],
        ),
        if (members.isEmpty)
          Text(
            'Add people to the trip first.',
            style: context.text.bodySmall?.copyWith(
              color: context.semantic.warning,
            ),
          ),
        const SizedBox(height: 24),
        TextFormField(
          controller: _amount,
          autofocus: _friendId != null,
          // The target hint below reads the amount live.
          onChanged: (_) => setState(() {}),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: context.text.titleLarge,
          decoration: InputDecoration(
            labelText: 'Amount',
            prefixText: '$symbol ',
          ),
          validator: (_) => _amountValue <= 0 ? 'Enter an amount' : null,
        ),
        if (trip?.targetPerHead != null && _friendId != null)
          _targetHint(trip!),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () async {
              final picked = await pickAppDate(
                context: context,
                initial: _date,
                first: DateTime(2015),
                last: DateTime.now(),
              );
              if (picked != null) setState(() => _date = picked);
            },
            icon: const Icon(Icons.calendar_today_outlined, size: 16),
            label: Text(context.friendly(_date)),
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Note (optional)',
            hintText: 'eSewa, first half',
          ),
        ),
      ],
    );
  }

  /// With a target set, say where this leaves them — "Rs 2,000 more to go"
  /// is the question the person typing this is about to be asked.
  Widget _targetHint(Trip trip) {
    final target = trip.targetPerHead!;
    final before =
        trip.advancesFrom(_friendId!) -
        (_isEditing && widget.existing!.friendId == _friendId
            ? widget.existing!.amount
            : 0);
    final after = before + _amountValue;
    final short = target - after;
    final String text;
    if (_amountValue <= 0) {
      text = short > 0.004
          ? '${context.money(short)} still to go on the '
                '${context.money(target)} advance.'
          : 'Already paid up.';
    } else if (short > 0.004) {
      text =
          'Leaves ${context.money(short)} to go on the '
          '${context.money(target)} advance.';
    } else if (short < -0.004) {
      text =
          'That is ${context.money(-short)} over the advance — it will '
          'count towards their share.';
    } else {
      text = 'That makes them paid up.';
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        text,
        style: context.text.bodySmall?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Spent
// ---------------------------------------------------------------------------

/// Records something the trip paid for, or corrects such a record.
Future<bool?> showTripExpenseSheet(
  BuildContext context,
  Trip trip, {
  TripExpense? existing,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ExpenseSheet(tripId: trip.id, existing: existing),
  );
}

class _ExpenseSheet extends StatefulWidget {
  const _ExpenseSheet({required this.tripId, this.existing});

  final String tripId;
  final TripExpense? existing;

  @override
  State<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<_ExpenseSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _amount = TextEditingController(
    text: widget.existing == null
        ? ''
        : formatAmount(
            widget.existing!.amount,
            decimals: widget.existing!.amount % 1 != 0,
          ),
  );
  late final _note = TextEditingController(text: widget.existing?.note ?? '');

  /// Null is the pool.
  late String? _paidBy = widget.existing?.paidBy;
  late DateTime _date = widget.existing?.date ?? DateTime.now();
  bool _saving = false;

  bool get _isEditing => widget.existing != null;

  double get _amountValue =>
      double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final state = AppScope.read(context);
    if (_isEditing) {
      await state.updateTripExpense(
        widget.tripId,
        widget.existing!.copyWith(
          title: _title.text.trim(),
          amount: _amountValue,
          date: _date,
          paidBy: _paidBy,
          clearPaidBy: _paidBy == null,
          note: _note.text.trim(),
        ),
      );
    } else {
      await state.addTripExpense(
        widget.tripId,
        title: _title.text,
        amount: _amountValue,
        date: _date,
        paidBy: _paidBy,
        note: _note.text,
      );
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final trip = state.tripById(widget.tripId);
    final symbol = state.settings.currencySymbol;
    final members = trip?.members ?? const <TripMember>[];

    return FormSheet(
      formKey: _formKey,
      title: _isEditing ? 'Edit spend' : 'Spent on the trip',
      description: 'What it went on, and whether the pool or a person paid.',
      footer: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: Text(_isEditing ? 'Save changes' : 'Record spend'),
        ),
      ),
      children: [
        TextFormField(
          controller: _title,
          autofocus: !_isEditing,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'What for?',
            hintText: 'Jeep hire, hotel deposit',
          ),
          validator: (v) =>
              (v ?? '').trim().isEmpty ? 'Say what it was for' : null,
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: context.text.titleLarge,
          decoration: InputDecoration(
            labelText: 'Amount',
            prefixText: '$symbol ',
          ),
          validator: (_) => _amountValue <= 0 ? 'Enter an amount' : null,
        ),
        const SizedBox(height: 18),
        const FieldLabel('Paid by'),
        ChipGroup(
          children: [
            PickChip(
              label: 'The pool',
              icon: Icons.savings_outlined,
              selected: _paidBy == null,
              onPicked: () => setState(() => _paidBy = null),
            ),
            for (final m in members)
              PersonChip.single(
                name: state.tripMemberName(m.friendId),
                friend: state.friendById(m.friendId),
                selected: _paidBy == m.friendId,
                onPicked: () => setState(() => _paidBy = m.friendId),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _paidBy == null
              ? 'Comes out of the advances collected.'
              : 'Out of their own pocket — it counts as them putting '
                    'that much in.',
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () async {
              final picked = await pickAppDate(
                context: context,
                initial: _date,
                first: DateTime(2015),
                last: DateTime(DateTime.now().year + 3),
              );
              if (picked != null) setState(() => _date = picked);
            },
            icon: const Icon(Icons.calendar_today_outlined, size: 16),
            label: Text(context.friendly(_date)),
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Note (optional)',
            hintText: 'Receipt with Sandip',
          ),
        ),
      ],
    );
  }
}
