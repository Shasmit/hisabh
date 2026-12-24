import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/calendar_picker.dart';
import 'widgets/common.dart';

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
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Add a friend'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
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
    final candidates = <(String id, String name, Friend? friend)>[
      if (!onTrip.contains(kTripSelfId)) (kTripSelfId, 'You', null),
      for (final f in state.friends)
        if (!onTrip.contains(f.id)) (f.id, f.name, f),
    ];
    final insets = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: FractionallySizedBox(
        heightFactor: 0.85,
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
                        Text("Who's coming?", style: context.text.titleLarge),
                        const SizedBox(height: 2),
                        Text(
                          'Tick people, then say if they are in or a maybe.',
                          style: context.text.bodySmall?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cancel',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: candidates.isEmpty
                  ? EmptyState(
                      icon: Icons.groups_rounded,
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
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                      children: [
                        for (final (id, name, friend) in candidates)
                          _candidate(id, name, friend),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ActionChip(
                              onPressed: _addFriendInline,
                              avatar: const Icon(
                                Icons.person_add_alt_rounded,
                                size: 16,
                              ),
                              label: const Text('New friend'),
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

  Widget _candidate(String id, String name, Friend? friend) {
    final status = _picked[id];
    return ListTile(
      leading: Checkbox(
        value: status != null,
        onChanged: (on) => setState(() {
          if (on ?? false) {
            _picked[id] = TripMemberStatus.going;
          } else {
            _picked.remove(id);
          }
        }),
      ),
      title: Row(
        children: [
          if (friend != null)
            FriendAvatar(friend: friend, size: 28)
          else
            CircleAvatar(
              radius: 14,
              backgroundColor: context.colors.primary.withValues(alpha: 0.14),
              child: Icon(
                Icons.person_rounded,
                size: 16,
                color: context.colors.primary,
              ),
            ),
          const SizedBox(width: 10),
          Expanded(child: Text(name, style: context.text.bodyLarge)),
        ],
      ),
      trailing: status == null
          ? null
          : SegmentedButton<TripMemberStatus>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              segments: [
                for (final s in TripMemberStatus.values)
                  ButtonSegment(value: s, label: Text(s.label)),
              ],
              selected: {status},
              onSelectionChanged: (v) => setState(() => _picked[id] = v.first),
            ),
      onTap: () => setState(() {
        if (status == null) {
          _picked[id] = TripMemberStatus.going;
        } else {
          _picked.remove(id);
        }
      }),
    );
  }

  Widget _footer() {
    final n = _picked.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLowest,
        border: Border(top: BorderSide(color: context.semantic.subtleBorder)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: n == 0 || _saving ? null : _save,
            icon: const Icon(Icons.group_add_rounded, size: 18),
            label: Text(
              n == 0
                  ? 'Tick someone first'
                  : 'Add ${pluralize(n, 'person', 'people')}',
            ),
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
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final members = trip?.members ?? const <TripMember>[];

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
                _isEditing ? 'Edit advance' : 'Advance paid in',
                style: context.text.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Money handed over for the trip. It goes into the pool.',
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              _label('From'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in members)
                    ChoiceChip(
                      selected: _friendId == m.friendId,
                      onSelected: (_) => setState(() => _friendId = m.friendId),
                      label: Text(state.tripMemberName(m.friendId)),
                      showCheckmark: false,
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
              const SizedBox(height: 18),
              TextFormField(
                controller: _amount,
                autofocus: _friendId != null,
                // The target hint below reads the amount live.
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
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
                  labelText: 'Note (optional)',
                  hintText: 'eSewa, first half',
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(_isEditing ? 'Save changes' : 'Record advance'),
                ),
              ),
            ],
          ),
        ),
      ),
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

  Widget _label(String text) => Text(
    text,
    style: context.text.labelLarge?.copyWith(
      color: context.colors.onSurfaceVariant,
    ),
  );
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
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final members = trip?.members ?? const <TripMember>[];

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
                _isEditing ? 'Edit spend' : 'Spent on the trip',
                style: context.text.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'What it went on, and whether the pool or a person paid.',
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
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
              const SizedBox(height: 14),
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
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
              Text(
                'Paid by',
                style: context.text.labelLarge?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    selected: _paidBy == null,
                    onSelected: (_) => setState(() => _paidBy = null),
                    avatar: const Icon(Icons.savings_rounded, size: 16),
                    label: const Text('The pool'),
                    showCheckmark: false,
                  ),
                  for (final m in members)
                    ChoiceChip(
                      selected: _paidBy == m.friendId,
                      onSelected: (_) => setState(() => _paidBy = m.friendId),
                      label: Text(state.tripMemberName(m.friendId)),
                      showCheckmark: false,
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
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await pickAppDate(
                    context: context,
                    initial: _date,
                    first: DateTime(2015),
                    last: DateTime(DateTime.now().year + 3),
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
                  labelText: 'Note (optional)',
                  hintText: 'Receipt with Sandip',
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(_isEditing ? 'Save changes' : 'Record spend'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
