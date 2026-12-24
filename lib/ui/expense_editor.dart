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

  /// Negative once the shares add up to more than the bill.
  double get _myShare => _amountValue - _splitTotal;

  /// Rounded shares can overshoot by a paisa without anyone being wrong.
  bool get _overBill => _myShare < -0.01;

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
    final name = await showAddFriendPrompt(context);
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
              // Pinned above the scrolling form rather than sitting in it: a
              // cancel you have to scroll back up to find is not much of one.
              SheetHeader(
                title: _isEdit ? 'Edit expense' : 'New expense',
                description: _isEdit
                    ? 'Shares on the friends khata follow the change.'
                    : 'What you paid, and who shares it.',
                closeTooltip: 'Cancel',
                // Closing mid-save would pop the route out from under _save,
                // which pops it itself once the write lands.
                onClose: _saving ? null : () => Navigator.pop(context),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(kGutter, 24, kGutter, 24),
                  children: [
                    AmountField(
                      controller: _amount,
                      symbol: symbol,
                      autofocus: !_isEdit,
                      validator: (_) =>
                          _amountValue <= 0 ? 'Enter an amount' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _title,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'What was it for?',
                        hintText: 'Lunch at Bhatbhateni',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Give it a name'
                          : null,
                    ),
                    const SizedBox(height: 26),
                    const FieldLabel('Category'),
                    _categoryPicker(),
                    const SizedBox(height: 26),
                    const FieldLabel('When'),
                    _datePicker(),
                    const SizedBox(height: 26),
                    FieldLabel(
                      'Paid with',
                      action: Text(
                        _method.label,
                        style: context.text.labelMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _methodPicker(),
                    const SizedBox(height: 26),
                    _splitSection(state, symbol),
                    const SizedBox(height: 26),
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

  Widget _categoryPicker() {
    return ChipGroup(
      children: [
        for (final cat in ExpenseCategory.values)
          PickChip.category(
            cat,
            selected: _category == cat,
            onPicked: () => setState(() => _category = cat),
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
    return ChipGroup(
      children: [
        PickChip(
          label: 'Today',
          selected: isToday,
          onPicked: () => setState(() => _date = now),
        ),
        PickChip(
          label: 'Yesterday',
          selected: isYesterday,
          onPicked: () =>
              setState(() => _date = now.subtract(const Duration(days: 1))),
        ),
        PickChip(
          label: isToday || isYesterday
              ? 'Pick a date'
              : context.fullDate(_date),
          icon: Icons.calendar_today_outlined,
          selected: !isToday && !isYesterday,
          onPicked: _pickDate,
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
        const FieldLabel('Split with friends'),
        ChipGroup(
          children: [
            for (final friend in state.friends)
              PersonChip.multiple(
                friend: friend,
                selected: _splits.containsKey(friend.id),
                onPicked: () => _toggleFriend(friend),
              ),
            AddChip(label: 'New friend', onPressed: _addFriendInline),
          ],
        ),
        if (selected.isNotEmpty) ...[
          const SizedBox(height: 18),
          _shares(state, selected, symbol),
          const SizedBox(height: 10),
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

  /// One editable share per friend, and what that leaves for you, live.
  Widget _shares(AppState state, List<String> selected, String symbol) {
    final style = context.statement;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 2, 6, 0),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        border: Border.all(color: style.strongLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Share per friend', style: context.text.titleSmall),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _equalSplit = true;
                  _recomputeEqualShares();
                }),
                child: const Text('Split equally'),
              ),
            ],
          ),
          const Divider(),
          const SizedBox(height: 8),
          for (final id in selected) _splitRow(state.friendById(id), id),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 13, 8, 13),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _overBill ? 'Over the bill by' : 'Your share',
                    style: context.text.titleSmall?.copyWith(
                      color: _overBill ? context.colors.error : null,
                    ),
                  ),
                ),
                AmountColumn(
                  amount: formatMoney(
                    _overBill ? -_myShare : _myShare.clamp(0, double.infinity),
                    symbol: symbol,
                    decimals: _myShare.abs() % 1 > 0.004,
                  ),
                  color: _overBill ? context.colors.error : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _splitRow(Friend? friend, String id) {
    if (friend == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              friend.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodyMedium,
            ),
          ),
          SizedBox(
            width: (MediaQuery.textScalerOf(
              context,
            ).scale(118)).clamp(118, MediaQuery.sizeOf(context).width * 0.42),
            child: TextField(
              controller: _splitFields[id],
              textAlign: TextAlign.end,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              style: context.text.labelMedium?.copyWith(fontSize: 15),
              decoration: const InputDecoration(hintText: '0'),
              // Grouped like every other amount when it is filled in, so the
              // commas have to come back out when it is edited.
              onChanged: (v) {
                _equalSplit = false;
                setState(
                  () => _splits[id] =
                      double.tryParse(v.replaceAll(',', '').trim()) ?? 0,
                );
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
    final save = FilledButton.icon(
      onPressed: _saving ? null : _save,
      icon: _saving
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.check_rounded, size: 18),
      label: Text(_isEdit ? 'Save changes' : 'Add expense'),
    );
    if (_splits.isEmpty) {
      return SheetFooter(
        child: Align(
          alignment: Alignment.centerRight,
          heightFactor: 1,
          child: save,
        ),
      );
    }
    final caption = Text(
      'Coming back to you',
      style: context.text.bodySmall?.copyWith(
        fontSize: 13,
        color: context.colors.onSurfaceVariant,
      ),
    );
    final total = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        formatMoney(_splitTotal, symbol: symbol),
        style: ledgerAmountStyle(context, color: context.semantic.positive),
      ),
    );
    return SheetFooter(
      child: LayoutBuilder(
        builder: (context, box) {
          final words = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [caption, total],
          );
          // Too tight for the caption and the button side by side.
          if (MediaQuery.textScalerOf(context).scale(310) > box.maxWidth) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [words, const SizedBox(height: 10), save],
            );
          }
          return Row(
            children: [
              Expanded(child: words),
              const SizedBox(width: 12),
              save,
            ],
          );
        },
      ),
    );
  }
}
