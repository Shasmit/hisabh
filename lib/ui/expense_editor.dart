import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/calendar_picker.dart';
import 'widgets/common.dart';

/// Opens the add/edit expense sheet. Returns true if something was saved.
Future<bool?> showExpenseEditor(BuildContext context, {Expense? existing}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ExpenseEditorSheet(existing: existing),
  );
}

class ExpenseEditorSheet extends StatefulWidget {
  const ExpenseEditorSheet({super.key, this.existing});

  final Expense? existing;

  @override
  State<ExpenseEditorSheet> createState() => _ExpenseEditorSheetState();
}

class _ExpenseEditorSheetState extends State<ExpenseEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _title;
  late final TextEditingController _note;
  late ExpenseCategory _category;
  late PaymentMethod _method;
  late DateTime _date;

  /// friendId -> their share. Present means "included in the split".
  final Map<String, double> _splits = {};

  /// Long-lived controllers so typing a share does not fight with rebuilds.
  final Map<String, TextEditingController> _splitFields = {};

  /// While true, shares are recomputed evenly whenever the total changes.
  bool _equalSplit = true;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(
      text: e == null
          ? ''
          : formatAmount(e.amount, decimals: e.amount % 1 != 0),
    );
    _title = TextEditingController(text: e?.title ?? '');
    _note = TextEditingController(text: e?.note ?? '');
    _category = e?.category ?? ExpenseCategory.food;
    _method = e?.method ?? PaymentMethod.cash;
    _date = e?.date ?? DateTime.now();
    for (final s in e?.splits ?? const <ExpenseSplit>[]) {
      _splits[s.friendId] = s.amount;
      _splitFields[s.friendId] = TextEditingController(
        text: formatAmount(s.amount, decimals: s.amount % 1 != 0),
      );
    }
    if (_splits.isNotEmpty) _equalSplit = false;
    _amount.addListener(_onAmountChanged);
  }

  @override
  void dispose() {
    _amount.removeListener(_onAmountChanged);
    _amount.dispose();
    _title.dispose();
    _note.dispose();
    for (final c in _splitFields.values) {
      c.dispose();
    }
    super.dispose();
  }

  double get _amountValue =>
      double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;

  double get _splitTotal => _splits.values.fold(0, (s, v) => s + v);

  double get _myShare => (_amountValue - _splitTotal).clamp(0, double.infinity);

  void _onAmountChanged() {
    if (_equalSplit && _splits.isNotEmpty) _recomputeEqualShares();
    setState(() {});
  }

  /// Splits the bill between me and everyone selected.
  void _recomputeEqualShares() {
    if (_splits.isEmpty) return;
    final ways = _splits.length + 1;
    final each = _amountValue <= 0 ? 0.0 : (_amountValue / ways);
    for (final id in _splits.keys.toList()) {
      final share = double.parse(each.toStringAsFixed(2));
      _splits[id] = share;
      _splitFields[id]?.text = share == 0
          ? ''
          : formatAmount(share, decimals: share % 1 != 0);
    }
  }

  void _toggleFriend(Friend friend) {
    setState(() {
      if (_splits.containsKey(friend.id)) {
        _splits.remove(friend.id);
        _splitFields.remove(friend.id)?.dispose();
      } else {
        _splits[friend.id] = 0;
        _splitFields[friend.id] = TextEditingController();
        _equalSplit = true;
      }
      if (_equalSplit) _recomputeEqualShares();
    });
  }

  Future<void> _pickDate() async {
    final picked = await pickAppDate(
      context: context,
      initial: _date,
      first: DateTime(2015),
      last: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _date.hour,
        _date.minute,
      );
    });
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
    if (!mounted) return;
    _toggleFriend(friend);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_splitTotal > _amountValue + 0.01) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Friends' shares add up to more than the bill."),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    final state = AppScope.read(context);
    final splits = _splits.entries
        .where((e) => e.value > 0)
        .map((e) => ExpenseSplit(friendId: e.key, amount: e.value))
        .toList();

    if (_isEdit) {
      await state.updateExpense(
        widget.existing!.copyWith(
          title: _title.text,
          amount: _amountValue,
          category: _category,
          date: _date,
          note: _note.text,
          method: _method,
          splits: splits,
        ),
      );
    } else {
      await state.addExpense(
        title: _title.text,
        amount: _amountValue,
        category: _category,
        date: _date,
        note: _note.text,
        method: _method,
        splits: splits,
      );
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final symbol = state.settings.currencySymbol;
    final insets = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => Form(
          key: _formKey,
          child: Column(
            children: [
              _header(),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  children: [
                    _amountField(symbol),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _title,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'What was it for?',
                        hintText: 'Lunch at Bhatbhateni',
                        prefixIcon: Icon(Icons.edit_note_rounded),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Give it a name'
                          : null,
                    ),
                    const SizedBox(height: 22),
                    _label('Category'),
                    const SizedBox(height: 10),
                    _categoryPicker(),
                    const SizedBox(height: 22),
                    _label('When'),
                    const SizedBox(height: 10),
                    _datePicker(),
                    const SizedBox(height: 22),
                    _label('Paid with'),
                    const SizedBox(height: 10),
                    _methodPicker(),
                    const SizedBox(height: 22),
                    _splitSection(state, symbol),
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: _note,
                      maxLines: 2,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
              _footer(symbol),
            ],
          ),
        ),
      ),
    );
  }

  /// Title and the way out. Pinned above the scrolling form rather than sitting
  /// in it: a cancel you have to scroll back up to find is not much of one.
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _isEdit ? 'Edit expense' : 'New expense',
              style: context.text.headlineSmall,
            ),
          ),
          IconButton(
            tooltip: 'Cancel',
            // Closing mid-save would pop the route out from under _save, which
            // pops it itself once the write lands.
            onPressed: _saving ? null : () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Text(
    text,
    style: context.text.labelLarge?.copyWith(
      color: context.colors.onSurfaceVariant,
    ),
  );

  Widget _amountField(String symbol) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: context.colors.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: context.colors.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            symbol,
            style: context.text.headlineSmall?.copyWith(
              color: context.colors.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextFormField(
              controller: _amount,
              autofocus: !_isEdit,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              style: context.text.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              decoration: const InputDecoration(
                hintText: '0',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                isDense: true,
              ),
              validator: (_) => _amountValue <= 0 ? 'Enter an amount' : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryPicker() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final cat in ExpenseCategory.values)
          ChoiceChip(
            selected: _category == cat,
            onSelected: (_) => setState(() => _category = cat),
            avatar: Icon(
              cat.icon,
              size: 17,
              color: _category == cat
                  ? cat.color
                  : context.colors.onSurfaceVariant,
            ),
            label: Text(cat.label),
            selectedColor: cat.color.withValues(alpha: 0.16),
            side: BorderSide(
              color: _category == cat
                  ? cat.color.withValues(alpha: 0.6)
                  : context.semantic.subtleBorder,
            ),
            showCheckmark: false,
          ),
      ],
    );
  }

  Widget _datePicker() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = DateTime(_date.year, _date.month, _date.day);
    final isToday = picked == today;
    final isYesterday = picked == today.subtract(const Duration(days: 1));
    return Row(
      children: [
        ChoiceChip(
          selected: isToday,
          onSelected: (_) => setState(() => _date = now),
          label: const Text('Today'),
          showCheckmark: false,
        ),
        const SizedBox(width: 8),
        ChoiceChip(
          selected: isYesterday,
          onSelected: (_) =>
              setState(() => _date = now.subtract(const Duration(days: 1))),
          label: const Text('Yesterday'),
          showCheckmark: false,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_rounded, size: 16),
            label: Text(
              isToday || isYesterday ? 'Pick a date' : context.fullDate(_date),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }

  Widget _methodPicker() {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<PaymentMethod>(
        segments: [
          for (final m in PaymentMethod.values)
            ButtonSegment(
              value: m,
              icon: Icon(m.icon, size: 17),
              tooltip: m.label,
            ),
        ],
        selected: {_method},
        showSelectedIcon: false,
        onSelectionChanged: (s) => setState(() => _method = s.first),
      ),
    );
  }

  Widget _splitSection(AppState state, String symbol) {
    final selected = _splits.keys.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _label('ExpenseSplit with friends')),
            if (_splits.isNotEmpty)
              TextButton.icon(
                onPressed: () => setState(() {
                  _equalSplit = true;
                  _recomputeEqualShares();
                }),
                icon: const Icon(Icons.balance_rounded, size: 16),
                label: const Text('ExpenseSplit equally'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final friend in state.friends)
              FilterChip(
                selected: _splits.containsKey(friend.id),
                onSelected: (_) => _toggleFriend(friend),
                label: Text(friend.name),
                showCheckmark: true,
              ),
            ActionChip(
              onPressed: _addFriendInline,
              avatar: const Icon(Icons.person_add_alt_rounded, size: 16),
              label: const Text('New friend'),
            ),
          ],
        ),
        if (selected.isNotEmpty) ...[
          const SizedBox(height: 14),
          AppCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Column(
              children: [
                for (final id in selected)
                  _splitRow(state.friendById(id), id, symbol),
                const Divider(height: 18),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Your share',
                          style: context.text.labelLarge,
                        ),
                      ),
                      Text(
                        formatMoney(_myShare, symbol: symbol),
                        style: context.text.titleMedium?.copyWith(
                          color: context.colors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Each share goes onto that friend\'s khata as money coming back '
            'to you.',
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _splitRow(Friend? friend, String id, String symbol) {
    if (friend == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          FriendAvatar(friend: friend, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              friend.name,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodyMedium,
            ),
          ),
          SizedBox(
            width: 112,
            child: TextField(
              controller: _splitFields[id],
              textAlign: TextAlign.end,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: InputDecoration(
                isDense: true,
                prefixText: '$symbol ',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
              ),
              onChanged: (v) {
                _equalSplit = false;
                setState(() => _splits[id] = double.tryParse(v) ?? 0);
              },
            ),
          ),
          IconButton(
            tooltip: 'Remove from split',
            onPressed: () => _toggleFriend(friend),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _footer(String symbol) {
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
            if (_splits.isNotEmpty)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Coming back to you',
                      style: context.text.labelSmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      formatMoney(_splitTotal, symbol: symbol),
                      style: context.text.titleMedium?.copyWith(
                        color: context.semantic.positive,
                      ),
                    ),
                  ],
                ),
              )
            else
              const Spacer(),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded, size: 18),
              label: Text(_isEdit ? 'Save changes' : 'Add expense'),
            ),
          ],
        ),
      ),
    );
  }
}
