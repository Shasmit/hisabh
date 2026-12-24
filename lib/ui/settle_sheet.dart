import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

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
    final insets = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Settle up with ${b.friend.name}',
                        style: context.text.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cancel',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  b.owesMe
                      ? '${b.friend.name} has ${context.money(_outstanding)} of yours'
                      : 'You have ${context.money(_outstanding)} of '
                            '${b.friend.name}\'s',
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  b.owesMe
                      ? 'How much did they send back?'
                      : 'How much did you send back?',
                  style: context.text.labelLarge?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                _amountField(symbol),
                const SizedBox(height: 12),
                Row(
                  children: [
                    ChoiceChip(
                      selected: (_entered - _outstanding / 2).abs() < 0.01,
                      onSelected: (_) => _set(
                        double.parse((_outstanding / 2).toStringAsFixed(2)),
                      ),
                      label: const Text('Half'),
                      showCheckmark: false,
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      selected: _closesIt,
                      onSelected: (_) => _set(_outstanding),
                      label: const Text('Everything'),
                      showCheckmark: false,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _outcome(b),
                const SizedBox(height: 18),
                SizedBox(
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The button says what you are about to do; the card says what it leaves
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
    final (Color tint, Color ink, String message) = switch (_closesIt) {
      true => (
        context.semantic.positiveSurface,
        context.semantic.positive,
        'This closes the balance.',
      ),
      false when _flips => (
        context.semantic.warningSurface,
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
        context.colors.primary.withValues(alpha: 0.07),
        context.colors.primary,
        '${context.money(_left)} stays open after this.',
      ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(_outcomeIcon, size: 18, color: ink),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: context.text.bodySmall)),
        ],
      ),
    );
  }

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
              autofocus: true,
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
              // No upper bound: paying past the balance is a real thing that
              // happens, and the outcome card below spells out which way the
              // khata ends up pointing.
              validator: (_) => _entered <= 0 ? 'Enter an amount' : null,
            ),
          ),
        ],
      ),
    );
  }
}
