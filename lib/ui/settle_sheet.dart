import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/chips.dart';
import 'widgets/sheets.dart';
import 'widgets/statement.dart';

/// Asks how much of a balance was actually paid.
///
/// Defaults to the whole outstanding amount, because settling in full is still
/// the common case — but people pay each other back in instalments, so the
/// figure is editable. Anything less leaves the remainder open; anything more
/// flips the balance, since covering more than your share leaves the other
/// person out of pocket.
///
/// Returns the amount to record, or null if the user backed out.
Future<double?> showSettleSheet(
  BuildContext context, {
  required FriendBalance balance,
}) {
  return showModalBottomSheet<double>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _SettleSheet(balance: balance),
  );
}

class _SettleSheet extends StatefulWidget {
  const _SettleSheet({required this.balance});

  final FriendBalance balance;

  @override
  State<_SettleSheet> createState() => _SettleSheetState();
}

class _SettleSheetState extends State<_SettleSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;

  double get _outstanding => widget.balance.net.abs();

  double get _entered =>
      double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;

  /// What is still owed in the original direction after this payment.
  /// Negative once the payment overshoots and the balance turns around.
  double get _left => _outstanding - _entered;

  /// A paisa either way is nothing: rounded splits should not leave a
  /// remainder that can never be cleared, and a payment over by the same
  /// sliver is not really a flip.
  bool get _closesIt => _left.abs() < 0.01;

  bool get _flips => _left < -0.01;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: formatAmount(_outstanding, decimals: _outstanding % 1 != 0),
    );
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _set(double value) {
    _amount.text = formatAmount(value, decimals: value % 1 != 0);
    _amount.selection = TextSelection.collapsed(offset: _amount.text.length);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.balance;
    final symbol = AppScope.of(context).settings.currencySymbol;

    return FormSheet(
      formKey: _formKey,
      title: 'Settle up with ${b.friend.name}',
      description: b.owesMe
          ? '${b.friend.name} has ${context.money(_outstanding)} of yours'
          : 'You have ${context.money(_outstanding)} of ${b.friend.name}\'s',
      footer: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, _entered);
          },
          icon: Icon(_actionIcon, size: 18),
          label: Text(
            _closesIt
                ? 'Settle up'
                : _flips
                ? 'Record overpayment'
                : 'Record part payment',
          ),
        ),
      ),
      children: [
        FieldLabel(
          b.owesMe
              ? 'How much did they send back?'
              : 'How much did you send back?',
        ),
        const SizedBox(height: 4),
        AmountField(
          controller: _amount,
          symbol: symbol,
          autofocus: true,
          // No upper bound: paying past the balance is a real thing that
          // happens, and the note below spells out which way the khata ends
          // up pointing.
          validator: (_) => _entered <= 0 ? 'Enter an amount' : null,
        ),
        const SizedBox(height: 14),
        ChipGroup(
          children: [
            PickChip(
              label: 'Half',
              selected: (_entered - _outstanding / 2).abs() < 0.01,
              onPicked: () =>
                  _set(double.parse((_outstanding / 2).toStringAsFixed(2))),
            ),
            PickChip(
              label: 'Everything',
              selected: _closesIt,
              onPicked: () => _set(_outstanding),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _outcome(b),
      ],
    );
  }

  /// The button says what you are about to do; the note says what it leaves
  /// behind. Only the flip case wants the same icon in both places.
  IconData get _actionIcon => _closesIt
      ? Icons.done_all_rounded
      : _flips
      ? Icons.swap_horiz_rounded
      : Icons.add_rounded;

  IconData get _outcomeIcon => _closesIt
      ? Icons.done_all_rounded
      : _flips
      ? Icons.swap_horiz_rounded
      : Icons.schedule_rounded;

  /// Spells out where the khata lands, because an overpayment quietly turning
  /// the balance around is exactly the kind of thing you want to read before
  /// you tap, not after.
  Widget _outcome(FriendBalance b) {
    final flipped = -_left;
    final (Color ink, String message) = switch (_closesIt) {
      true => (context.semantic.positive, 'This closes the balance.'),
      false when _flips => (
        context.semantic.warning,
        b.owesMe
            ? 'That is ${context.money(flipped)} more than they had of '
                  'yours — ${b.friend.name} will have '
                  '${context.money(flipped)} coming back.'
            : 'That is ${context.money(flipped)} more than you had of '
                  'theirs — ${context.money(flipped)} will be coming back '
                  'to you.',
      ),
      false => (
        context.colors.onSurface,
        '${context.money(_left)} stays open after this.',
      ),
    };

    return NoteLine(message, icon: _outcomeIcon, color: ink);
  }
}
